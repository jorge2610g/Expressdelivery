import 'dart:async';

import 'package:expressdelivery/driver_photo_upload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  ImagePickerOptions? options;
  ImageSource? source;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    this.source = source;
    this.options = options;
    return null;
  }
}

void main() {
  test('la foto se reduce al elegirla: lado y calidad acotados', () async {
    final fake = _FakePicker();
    ImagePickerPlatform.instance = fake;
    await pickDriverPhoto(ImagePicker(), source: ImageSource.camera);
    expect(fake.options!.maxWidth, kDriverPhotoMaxSide.toDouble());
    expect(fake.options!.maxHeight, kDriverPhotoMaxSide.toDouble());
    expect(fake.options!.imageQuality, kDriverPhotoQuality);
    expect(kDriverPhotoMaxSide, lessThanOrEqualTo(1600));
    expect(kDriverPhotoQuality, inInclusiveRange(80, 85));
    expect(fake.options!.preferredCameraDevice, CameraDevice.rear);
    await pickDriverPhoto(ImagePicker(),
        source: ImageSource.camera, frontCamera: true);
    expect(fake.options!.preferredCameraDevice, CameraDevice.front);
  });

  test('límite de bytes y formato', () {
    expect(driverPhotoTooLarge(kDriverPhotoMaxBytes), isFalse);
    expect(driverPhotoTooLarge(kDriverPhotoMaxBytes + 1), isTrue);
    expect(driverPhotoFormat('a.PNG').contentType, 'image/png');
    expect(driverPhotoFormat('a.webp').ext, 'webp');
    expect(driverPhotoFormat('IMG_1.HEIC').contentType, 'image/jpeg');
  });

  test('la miniatura se decodifica al doble del tamaño visible', () {
    expect(driverThumbnailCacheExtent(56), 112);
    expect(driverThumbnailCacheExtent(48), 96);
  });

  test('las subidas van en serie, nunca en paralelo', () async {
    final queue = DriverUploadQueue();
    final order = <String>[];
    final gates = [Completer<void>(), Completer<void>(), Completer<void>()];
    final futures = [
      for (var i = 0; i < 3; i++)
        queue.run(() async {
          order.add('start$i');
          await gates[i].future;
          order.add('end$i');
          return i;
        }),
    ];
    await Future<void>.delayed(Duration.zero);
    expect(order, ['start0']);
    gates[0].complete();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(order, ['start0', 'end0', 'start1']);
    gates[1].complete();
    gates[2].complete();
    expect(await Future.wait(futures), [0, 1, 2]);
    expect(queue.maxActive, 1);
  });

  test('una subida que falla no bloquea las siguientes', () async {
    final queue = DriverUploadQueue();
    final failed = queue.run<int>(() async => throw StateError('x'));
    final next = queue.run(() async => 7);
    await expectLater(failed, throwsStateError);
    expect(await next, 7);
  });

  group('borrador del formulario', () {
    final now = DateTime(2026, 12, 6, 12);
    Map<String, dynamic> raw({DateTime? at}) => {
          'saved_at': (at ?? now).millisecondsSinceEpoch,
          'profile_photo_path': 'u1/profile/profile-1.jpg',
          'docs': {
            'r1': {
              'number': ' 123 ',
              'front': 'u1/documents/r1/front-1.jpg',
              'back': 'otro/documents/r1/back-1.jpg',
              'selfie': 'u1/../x/selfie.jpg',
              'mirror': 'u1/profile/profile-2.jpg',
              'expiry': '2027-05-01',
            },
            'r2': {'number': '', 'front': null},
          },
        };

    test('conserva solo rutas propias y descarta lo vacío', () {
      final clean = sanitizeDriverFormDraft(raw(), userId: 'u1', now: now)!;
      final docs = clean['docs'] as Map;
      expect(docs.keys, ['r1']);
      final r1 = docs['r1'] as Map;
      expect(r1['number'], '123');
      expect(r1['front'], 'u1/documents/r1/front-1.jpg');
      expect(r1['back'], isNull);
      expect(r1['selfie'], isNull);
      expect(r1['mirror'], 'u1/profile/profile-2.jpg');
      expect(r1['expiry'], '2027-05-01');
      expect(clean['profile_photo_path'], 'u1/profile/profile-1.jpg');
    });

    test('caduca y rechaza datos ajenos', () {
      expect(
        sanitizeDriverFormDraft(
          raw(at: now.subtract(kDriverDraftTtl + const Duration(minutes: 1))),
          userId: 'u1',
          now: now,
        ),
        isNull,
      );
      expect(sanitizeDriverFormDraft('x', userId: 'u1', now: now), isNull);
    });

    test('se guarda y se restaura tras recargar; se borra al enviar', () async {
      SharedPreferences.setMockInitialValues({});
      final saved = raw(at: DateTime.now());
      await DriverFormDraftStore.save('u1', saved);
      final back = await DriverFormDraftStore.load('u1');
      expect((back!['docs'] as Map)['r1']['front'],
          'u1/documents/r1/front-1.jpg');
      expect(await DriverFormDraftStore.load('u2'), isNull);
      await DriverFormDraftStore.clear('u1');
      expect(await DriverFormDraftStore.load('u1'), isNull);
    });

    test('la foto pendiente se recupera una sola vez y caduca', () async {
      SharedPreferences.setMockInitialValues({});
      await DriverFormDraftStore.markPendingPick('u1',
          folder: 'documents/r1', slot: 'selfie', mirrorFolder: 'profile');
      final first = await DriverFormDraftStore.takePendingPick('u1');
      expect(first!['slot'], 'selfie');
      expect(await DriverFormDraftStore.takePendingPick('u1'), isNull);
      await DriverFormDraftStore.markPendingPick('u1',
          folder: 'profile', slot: 'profile');
      expect(
        await DriverFormDraftStore.takePendingPick('u1',
            now: DateTime.now().add(const Duration(hours: 2))),
        isNull,
      );
    });
  });
}
