import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import 'core/supabase_client.dart';

typedef DocumentReadInvoker =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> body);
typedef DocumentReadPicker = Future<Uint8List?> Function();

/// Una línea de dato leído para mostrar al conductor de Prueba.
class DocumentReadLine {
  const DocumentReadLine(this.label, this.value, {this.unsure = false});
  final String label;
  final String value;
  final bool unsure;
}

/// Resultado simple de la prueba de lectura del carnet.
class DocumentReadOutcome {
  const DocumentReadOutcome({
    this.error,
    this.notDocument = false,
    this.lines = const [],
    this.matchesTyped,
    this.numberExistsElsewhere,
    this.otherAccounts,
  });

  final String? error;
  final bool notDocument;
  final List<DocumentReadLine> lines;
  final String? matchesTyped;
  final bool? numberExistsElsewhere;
  final int? otherAccounts;

  static const _countries = {
    'BO': 'Bolivia',
    'CL': 'Chile',
    'PA': 'Panamá',
    'OTHER': 'Otro país',
    'UNKNOWN': 'No se pudo saber',
  };
  static const _types = {
    'cedula_identidad': 'Cédula de identidad',
    'licencia_conducir': 'Licencia de conducir',
    'cedula_extranjero': 'Cédula de extranjero',
    'otro': 'Otro documento',
    'desconocido': 'No se pudo saber',
  };

  factory DocumentReadOutcome.fromResponse(Map<String, dynamic> data) {
    if (data['ok'] != true) {
      return DocumentReadOutcome(error: documentReadErrorMessage(data));
    }
    if (data['is_identity_document'] == false) {
      return const DocumentReadOutcome(notDocument: true);
    }
    final read = data['read'] is Map
        ? Map<String, dynamic>.from(data['read'] as Map)
        : <String, dynamic>{};
    final conf = data['confidence'] is Map
        ? Map<String, dynamic>.from(data['confidence'] as Map)
        : <String, dynamic>{};
    bool unsure(String k) => conf[k] is num && (conf[k] as num) < 0.7;
    String? text(String k) {
      final v = read[k];
      return v == null || v.toString().trim().isEmpty ? null : v.toString();
    }

    final lines = <DocumentReadLine>[
      DocumentReadLine(
        'País',
        _countries[data['country']] ?? 'No se pudo saber',
        unsure: unsure('country'),
      ),
      DocumentReadLine(
        'Documento',
        _types[data['document_type']] ?? 'No se pudo saber',
        unsure: unsure('document_type'),
      ),
    ];
    void add(String label, String key) {
      final v = text(key);
      lines.add(
        DocumentReadLine(label, v ?? 'No se pudo leer', unsure: v != null && unsure(key)),
      );
    }

    add('Número', 'number');
    if (text('complement') != null) add('Complemento', 'complement');
    add('Apellidos', 'surnames');
    add('Nombres', 'given_names');
    add('Nacimiento', 'birth_date');
    add('Emisión', 'issue_date');
    add('Vencimiento', 'expiry_date');
    final other = data['other_accounts_count'];
    return DocumentReadOutcome(
      lines: lines,
      matchesTyped: data['matches_typed']?.toString(),
      numberExistsElsewhere: data['number_exists_elsewhere'] is bool
          ? data['number_exists_elsewhere'] as bool
          : null,
      otherAccounts: other is num ? other.toInt() : null,
    );
  }
}

String documentReadErrorMessage(Map<String, dynamic> data) {
  switch (data['error']?.toString()) {
    case 'monthly_cap':
      return 'Se alcanzó el límite de lecturas de este mes.';
    case 'daily_limit':
      return 'Hiciste demasiadas lecturas hoy. Intenta mañana.';
    case 'too_soon':
      return 'Espera unos segundos antes de probar de nuevo.';
    case 'invalid_image':
      return 'La foto debe ser JPG o PNG.';
    case 'image_too_large':
      return 'La foto pesa demasiado. Elige una más liviana.';
    case 'missing_photos':
      return 'No tienes un carnet guardado.';
    case 'not_configured':
      return 'La prueba todavía no está lista.';
    case 'disabled':
    case 'not_allowed':
      return 'Esta prueba no está disponible.';
    case 'bad_model_output':
    case 'blocked':
      return 'No se pudo entender la lectura. Prueba con otra foto.';
  }
  return 'No se pudo leer el carnet. Inténtalo otra vez.';
}

String documentReadMatchText(String? m) {
  switch (m) {
    case 'coincide':
      return 'sí';
    case 'no_coincide':
      return 'no';
    case 'revisar':
      return 'hay que revisarlo';
    case 'sin_tecleado':
      return 'no escribiste ese dato';
  }
  return 'sin dato';
}

/// Tarjeta del piloto «Probar lectura del carnet». Solo se muestra con las mismas condiciones
/// que la prueba facial (cuenta de Prueba e interruptor del piloto encendido).
class DocumentReadCard extends StatefulWidget {
  const DocumentReadCard({super.key, this.invoker, this.picker});

  final DocumentReadInvoker? invoker;
  final DocumentReadPicker? picker;

  @override
  State<DocumentReadCard> createState() => _DocumentReadCardState();
}

class _DocumentReadCardState extends State<DocumentReadCard> {
  bool _busy = false;
  DocumentReadOutcome? _outcome;

  Future<Uint8List?> _pick() async {
    final custom = widget.picker;
    if (custom != null) return custom();
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1600,
    );
    return image?.readAsBytes();
  }

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final custom = widget.invoker;
    if (custom != null) return custom(body);
    try {
      final response = await supabase.functions.invoke(
        'document-read-pilot',
        body: body,
      );
      return response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
    } on FunctionException catch (e) {
      if (e.details is Map) return Map<String, dynamic>.from(e.details as Map);
      if (e.status == 503) return {'ok': false, 'error': 'not_configured'};
      return <String, dynamic>{};
    }
  }

  Future<void> _run({required bool upload}) async {
    if (_busy) return;
    Map<String, dynamic> body = const {};
    if (upload) {
      try {
        final bytes = await _pick();
        if (bytes == null || !mounted) return;
        body = {'image_base64': base64Encode(bytes)};
      } catch (_) {
        if (!mounted) return;
        setState(
          () => _outcome = const DocumentReadOutcome(
            error: 'No pudimos abrir las fotos.',
          ),
        );
        return;
      }
    }
    setState(() {
      _busy = true;
      _outcome = null;
    });
    DocumentReadOutcome outcome;
    try {
      outcome = DocumentReadOutcome.fromResponse(await _invoke(body));
    } catch (_) {
      outcome = const DocumentReadOutcome(
        error: 'No se pudo leer el carnet. Inténtalo otra vez.',
      );
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _outcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final o = _outcome;
    return Card(
      key: const ValueKey('document-read-card'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.badge_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Probar lectura del carnet',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Elige una foto de tu carnet o lee el que ya guardaste. Es solo una prueba del equipo.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('document-read-upload'),
                  onPressed: _busy ? null : () => _run(upload: true),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Elegir foto del carnet'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('document-read-stored'),
                  onPressed: _busy ? null : () => _run(upload: false),
                  icon: const Icon(Icons.badge_outlined),
                  label: const Text('Leer mi carnet guardado'),
                ),
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 12),
              const Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text('Leyendo el carnet…'),
                ],
              ),
            ],
            if (o != null) ...[
              const SizedBox(height: 12),
              if (o.error != null)
                Text(o.error!, key: const ValueKey('document-read-error'))
              else if (o.notDocument)
                const Text(
                  'Esa foto no parece un carnet o una licencia. Prueba con otra.',
                  key: ValueKey('document-read-not-document'),
                )
              else ...[
                for (final l in o.lines)
                  Text(
                    '${l.label}: ${l.value}${l.unsure ? ' (poco seguro)' : ''}',
                    key: ValueKey('document-read-${l.label}'),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Coincide con lo que escribiste: ${documentReadMatchText(o.matchesTyped)}',
                  key: const ValueKey('document-read-match'),
                ),
                Text(
                  'Este número ya existe en otra cuenta: ${o.numberExistsElsewhere == null ? 'sin dato' : (o.numberExistsElsewhere! ? 'sí' : 'no')}',
                  key: const ValueKey('document-read-exists'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Es solo una prueba del equipo.',
                  key: const ValueKey('document-read-note'),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
