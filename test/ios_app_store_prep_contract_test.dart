import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Proyecto iOS guardado en `ios/`. Fija decisiones que no deben cambiar sin
/// revisión: inicio con Apple en iOS, permisos declarados, solo iPhone en
/// vertical y ninguna subida a TestFlight sin orden explícita.
void main() {
  String read(String path) => File(path).readAsStringSync();

  late String auth;
  late String info;
  late String project;
  late String workflow;
  late String entitlements;

  setUpAll(() {
    auth = read('lib/auth_entry.dart');
    info = read('ios/Runner/Info.plist');
    project = read('ios/Runner.xcodeproj/project.pbxproj');
    workflow = read('.github/workflows/build-ios.yml');
    entitlements = read('ios/Runner/Runner.entitlements');
  });

  /// Valor XML que sigue a una clave del Info.plist.
  String value(String key) {
    final start = info.indexOf('<key>$key</key>');
    expect(start, greaterThan(0), reason: 'falta $key en Info.plist');
    final from = start + '<key>$key</key>'.length;
    final next = info.indexOf('\n\t<key>', from);
    return info.substring(from, next < 0 ? info.length : next);
  }

  test('el inicio con Apple se ofrece solo en iOS y junto a Google', () {
    expect(auth, contains('SignInWithAppleButton('));
    expect(
      auth,
      contains('defaultTargetPlatform == TargetPlatform.iOS) ...['),
    );
    expect(auth, contains('_googleAuthEnabled &&'));
  });

  test('el login con Apple usa signInWithIdToken con nonce', () {
    expect(auth, contains('provider: OAuthProvider.apple'));
    expect(auth, contains('nonce: rawNonce'));
    expect(auth, contains('nonce: expressAppleNonceHash(rawNonce)'));
    expect(auth, contains('AuthorizationErrorCode.canceled'));
  });

  test('el login con Apple completa el mismo control de acceso que el correo', () {
    final start = auth.indexOf('Future<void> _signInWithApple()');
    final end = auth.indexOf('Future<void> _clearLoginGuard()');
    expect(start, greaterThan(0));
    expect(end, greaterThan(start));
    final body = auth.substring(start, end);
    expect(body, contains('_validateRuntimeAccess()'));
    expect(body, contains('_clearLoginGuard()'));
  });

  test('Google en iOS se abre dentro de la app y vuelve por el esquema', () {
    expect(auth, contains('LaunchMode.inAppBrowserView'));
    expect(auth, contains('closeInAppWebView()'));
    expect(value('CFBundleURLTypes'), contains('<string>com.express.usuario1</string>'));
    // Los enlaces los atiende app_links, no el navegador de pantallas de Flutter.
    expect(value('FlutterDeepLinkingEnabled'), contains('<false/>'));
  });

  test('Info.plist declara nombre, permisos y cifrado exento', () {
    expect(value('CFBundleDisplayName'), contains('<string>Express</string>'));
    expect(value('ITSAppUsesNonExemptEncryption'), contains('<false/>'));
    for (final key in const [
      'NSCameraUsageDescription',
      'NSMicrophoneUsageDescription',
      'NSLocationWhenInUseUsageDescription',
      // El plugin de ubicación referencia «siempre»; sin el texto, App Store
      // Connect rechaza la subida. La app no lo pide.
      'NSLocationAlwaysAndWhenInUseUsageDescription',
      'NSPhotoLibraryUsageDescription',
      'NSPhotoLibraryAddUsageDescription',
      // Impresora de boletas por la red del local.
      'NSLocalNetworkUsageDescription',
    ]) {
      expect(value(key), contains('<string>Express'), reason: key);
    }
    expect(info, isNot(contains('no se sigue tu ubicación en segundo plano')));
  });

  test('modos en segundo plano y apps que se pueden consultar', () {
    final modes = value('UIBackgroundModes');
    for (final mode in const ['remote-notification', 'location', 'audio']) {
      expect(modes, contains('<string>$mode</string>'));
    }
    final schemes = value('LSApplicationQueriesSchemes');
    for (final scheme in const ['whatsapp', 'waze', 'comgooglemaps', 'tel']) {
      expect(schemes, contains('<string>$scheme</string>'));
    }
  });

  test('solo iPhone, en vertical y desde iOS 15', () {
    expect(project, contains('TARGETED_DEVICE_FAMILY = 1;'));
    expect(project, isNot(contains('TARGETED_DEVICE_FAMILY = "1,2"')));
    expect(project, contains('IPHONEOS_DEPLOYMENT_TARGET = 15.0;'));
    expect(read('ios/Podfile'), contains("platform :ios, '15.0'"));
    expect(value('UISupportedInterfaceOrientations'), contains('Portrait'));
    expect(info, isNot(contains('Landscape')));
    expect(project, contains('PRODUCT_BUNDLE_IDENTIFIER = com.express.usuario1;'));
  });

  test('el icono está completo y sin transparencia', () {
    const folder = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    final names = RegExp(r'"filename": "([^"]+)"')
        .allMatches(read('$folder/Contents.json'))
        .map((m) => m.group(1)!)
        .toList();
    expect(names, contains('Icon-App-1024x1024@1x.png'));
    for (final name in names) {
      // Cabecera PNG: el byte 25 es el tipo de color; 2 = RGB sin canal alfa.
      expect(File('$folder/$name').readAsBytesSync()[25], 2, reason: name);
    }
  });

  test('permission_handler recibe los permisos en el Podfile y en CI', () {
    final podfile = read('ios/Podfile');
    for (final definition in const [
      'PERMISSION_CAMERA=1',
      'PERMISSION_MICROPHONE=1',
      'PERMISSION_LOCATION=1',
      'PERMISSION_NOTIFICATIONS=1',
    ]) {
      expect(podfile, contains(definition));
    }
    // Con Swift Package Manager los lee del Info.plist.
    expect(workflow, contains('PERMISSION_HANDLER_INFO_PLIST:'));
  });

  test('entitlements solo incluyen Sign in with Apple y push', () {
    expect(entitlements, contains('com.apple.developer.applesignin'));
    expect(entitlements, contains('aps-environment'));
    expect(entitlements, isNot(contains('com.apple.developer.associated-domains')));
    expect(project, contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'));
  });

  test('el manifiesto de privacidad no rastrea y va dentro de la app', () {
    final manifest = read('ios/Runner/PrivacyInfo.xcprivacy');
    expect(manifest, contains('<key>NSPrivacyTracking</key>\n\t<false/>'));
    expect(manifest, isNot(contains('<true/>\n\t<key>NSPrivacyTrackingDomains')));
    for (final type in const [
      'NSPrivacyCollectedDataTypeName',
      'NSPrivacyCollectedDataTypeEmailAddress',
      'NSPrivacyCollectedDataTypePhoneNumber',
      'NSPrivacyCollectedDataTypePreciseLocation',
      'NSPrivacyCollectedDataTypePhotosorVideos',
      'NSPrivacyCollectedDataTypeUserID',
      'NSPrivacyCollectedDataTypeDeviceID',
      'NSPrivacyAccessedAPICategoryUserDefaults',
    ]) {
      expect(manifest, contains(type));
    }
    expect(project, contains('PrivacyInfo.xcprivacy in Resources'));
  });

  test('el sonido de la llamada entrante va dentro de la app', () {
    // zego-call lo pide por nombre en el aviso de iPhone.
    const sound = 'express_llamada_entrante.wav';
    expect(File('ios/Runner/$sound').existsSync(), isTrue);
    expect(project, contains('$sound in Resources'));
  });

  test('el workflow usa ios/ guardado y no lo regenera', () {
    expect(workflow, isNot(contains('flutter create')));
    expect(workflow, isNot(contains('rm -rf ios')));
    expect(Directory('ios_overlay').existsSync(), isFalse);
  });

  test('ZEGO se prepara antes de compilar para iPhone', () {
    final workflow = File('.github/workflows/build-ios.yml').readAsStringSync();
    final preparar = workflow.indexOf('tool/ios/preparar_zego.sh');
    expect(preparar, greaterThan(workflow.indexOf('flutter pub get')));
    expect(preparar, lessThan(workflow.indexOf('flutter build')));
  });

  test('el workflow no se dispara por push y el PR solo compila sin firmar', () {
    expect(workflow, contains('workflow_dispatch:'));
    expect(workflow, isNot(contains('\n  push:')));
    for (final path in const ["'ios/**'", "'pubspec.yaml'", "'pubspec.lock'"]) {
      expect(workflow, contains(path));
    }
    // Ningún secreto llega a una ejecución de pull request.
    for (final line in workflow.split('\n').where((l) => l.contains('secrets.'))) {
      expect(line, contains("github.event_name == 'workflow_dispatch' && secrets."));
    }
    expect(workflow, contains("if: github.event_name == 'workflow_dispatch'"));
    expect(workflow, contains('--no-codesign'));
  });

  test('la subida a TestFlight requiere la casilla explícita', () {
    expect(workflow, contains('inputs.upload_testflight == true'));
    expect(workflow, contains('default: false'));
  });

  test('el workflow no imprime secretos', () {
    for (final line in workflow.split('\n')) {
      if (line.contains('echo') || line.contains('printf')) {
        expect(
          line.contains('PRIVATE_KEY') && !line.contains('> "\$KEY_FILE"'),
          isFalse,
          reason: 'no se debe imprimir la clave privada: $line',
        );
      }
    }
  });

  test('el número de build de iOS se puede fijar al lanzar el workflow', () {
    expect(workflow, contains('build_number:'));
    expect(workflow, contains('IOS_BUILD_NUMBER: \${{ inputs.build_number }}'));
    expect(workflow, contains('--build-number="\$IOS_BUILD_NUMBER"'));
  });
}
