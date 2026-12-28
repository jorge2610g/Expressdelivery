import 'dart:async';
import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lado máximo de una foto de documento. La foto se reduce al elegirla, antes
/// de leer sus bytes, para no cargar en memoria fotos de cámara de 12 a 50 MP.
const int kDriverPhotoMaxSide = 1600;
const int kDriverPhotoQuality = 82;

/// Tope de bytes ya reducidos. Una foto normal queda muy por debajo.
const int kDriverPhotoMaxBytes = 8 * 1024 * 1024;

/// Tamaño en píxeles con el que se decodifica una miniatura: el doble del
/// tamaño visible, nunca la imagen completa.
int driverThumbnailCacheExtent(double logicalSize) =>
    (logicalSize * 2).ceil().clamp(2, 1024);

/// Límite de decodificación del visor a pantalla completa.
const int kDriverViewerCacheWidth = 1800;

bool driverPhotoTooLarge(int bytes) => bytes > kDriverPhotoMaxBytes;

({String ext, String contentType}) driverPhotoFormat(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.png')) return (ext: 'png', contentType: 'image/png');
  if (lower.endsWith('.webp')) return (ext: 'webp', contentType: 'image/webp');
  return (ext: 'jpg', contentType: 'image/jpeg');
}

/// Elige o captura una foto ya reducida (lado máximo y calidad acotados).
Future<XFile?> pickDriverPhoto(
  ImagePicker picker, {
  required ImageSource source,
  bool frontCamera = false,
}) {
  return picker.pickImage(
    source: source,
    maxWidth: kDriverPhotoMaxSide.toDouble(),
    maxHeight: kDriverPhotoMaxSide.toDouble(),
    imageQuality: kDriverPhotoQuality,
    preferredCameraDevice:
        frontCamera ? CameraDevice.front : CameraDevice.rear,
  );
}

/// Ejecuta las subidas una a la vez, en el orden en que se piden.
class DriverUploadQueue {
  Future<void> _tail = Future<void>.value();
  int _active = 0;
  int maxActive = 0;

  Future<T> run<T>(Future<T> Function() task) {
    final done = Completer<T>();
    _tail = _tail.then((_) async {
      _active++;
      if (_active > maxActive) maxActive = _active;
      try {
        done.complete(await task());
      } catch (e, s) {
        done.completeError(e, s);
      } finally {
        _active--;
      }
    });
    return done.future;
  }
}

/// Vigencia del borrador guardado en el dispositivo.
const Duration kDriverDraftTtl = Duration(hours: 6);

String? _ownPath(Object? value, String userId) {
  final path = value?.toString().trim() ?? '';
  if (path.isEmpty || path.contains('..')) return null;
  return path.startsWith('$userId/') ? path : null;
}

/// Limpia un borrador leído del almacenamiento: caduca, y solo conserva rutas
/// de archivos que el propio conductor ya subió (nunca imágenes ni bytes).
Map<String, dynamic>? sanitizeDriverFormDraft(
  Object? raw, {
  required String userId,
  DateTime? now,
}) {
  if (raw is! Map) return null;
  final savedAt = DateTime.fromMillisecondsSinceEpoch(
    (raw['saved_at'] as num?)?.toInt() ?? 0,
  );
  final current = now ?? DateTime.now();
  if (current.difference(savedAt) > kDriverDraftTtl ||
      savedAt.isAfter(current.add(const Duration(minutes: 5)))) {
    return null;
  }
  final docs = <String, Map<String, dynamic>>{};
  final rawDocs = raw['docs'];
  if (rawDocs is Map) {
    rawDocs.forEach((id, value) {
      if (value is! Map || id.toString().isEmpty) return;
      final entry = <String, dynamic>{
        'number': (value['number']?.toString() ?? '').trim(),
        'front': _ownPath(value['front'], userId),
        'back': _ownPath(value['back'], userId),
        'selfie': _ownPath(value['selfie'], userId),
        'mirror': _ownPath(value['mirror'], userId),
        'expiry': DateTime.tryParse(value['expiry']?.toString() ?? '') == null
            ? null
            : value['expiry'].toString(),
      };
      final empty = entry['number'] == '' &&
          entry['front'] == null &&
          entry['back'] == null &&
          entry['selfie'] == null &&
          entry['expiry'] == null;
      if (!empty) docs[id.toString()] = entry;
    });
  }
  final rawVehicle = raw['vehicle'];
  List<String> texts(Object? list) => [
        if (list is List)
          for (final item in list)
            if (item is String && item.isNotEmpty) item,
      ];
  return <String, dynamic>{
    'saved_at': savedAt.millisecondsSinceEpoch,
    'profile_photo_path': _ownPath(raw['profile_photo_path'], userId),
    'docs': docs,
    if (rawVehicle is Map)
      'vehicle': <String, dynamic>{
        for (final key in ['brand', 'model', 'color', 'plate', 'year'])
          key: (rawVehicle[key]?.toString() ?? '').trim(),
        'photos': [
          for (final path in texts(rawVehicle['photos']))
            if (_ownPath(path, userId) != null) path,
        ],
        'services': texts(rawVehicle['services']),
        'work': texts(rawVehicle['work']),
        'type': (rawVehicle['type']?.toString() ?? '').trim(),
      },
  };
}

/// Guarda en el teléfono lo que el conductor ya escribió y subió, para
/// recuperarlo si el navegador descarta la pestaña mientras abre la cámara.
class DriverFormDraftStore {
  const DriverFormDraftStore._();

  static String _key(String userId) => 'driver_form_draft_v1_$userId';
  static String _pendingKey(String userId) => 'driver_pick_pending_v1_$userId';

  static Future<void> save(String userId, Map<String, dynamic> draft) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(userId), jsonEncode(draft));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> load(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_key(userId));
      if (text == null) return null;
      return sanitizeDriverFormDraft(jsonDecode(text), userId: userId);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(userId));
      await prefs.remove(_pendingKey(userId));
    } catch (_) {}
  }

  /// Marca que la cámara o la galería se abrió para esta foto. Si Android
  /// cierra la app mientras tanto, la foto se recupera al volver.
  static Future<void> markPendingPick(
    String userId, {
    required String folder,
    required String slot,
    String? mirrorFolder,
    String? mirrorSlot,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _pendingKey(userId),
        jsonEncode(<String, dynamic>{
          'folder': folder,
          'slot': slot,
          'mirror_folder': mirrorFolder,
          'mirror_slot': mirrorSlot,
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}
  }

  static Future<void> clearPendingPick(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingKey(userId));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> takePendingPick(
    String userId, {
    DateTime? now,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_pendingKey(userId));
      if (text == null) return null;
      await prefs.remove(_pendingKey(userId));
      final map = jsonDecode(text);
      if (map is! Map) return null;
      final at = DateTime.fromMillisecondsSinceEpoch(
        (map['at'] as num?)?.toInt() ?? 0,
      );
      if ((now ?? DateTime.now()).difference(at) > const Duration(minutes: 30)) {
        return null;
      }
      return Map<String, dynamic>.from(map);
    } catch (_) {
      return null;
    }
  }
}
