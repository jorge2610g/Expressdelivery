#!/bin/bash
# Prepara ZEGO para compilar en iPhone. Ejecutar después de `flutter pub get`.
#
# `zego_express_engine_for_uikit` trae Swift Package Manager y CocoaPods, pero
# `zego_uikit` solo CocoaPods: Flutter instala el primero con SwiftPM y el segundo
# no lo encuentra. Sin su Package.swift, Flutter usa CocoaPods para los dos.
# CocoaPods no ejecuta `prepare_command` en complementos locales, así que el
# motor nativo se descarga aquí. Solo cambia la copia de este equipo; Android igual.
set -euo pipefail
cd "$(dirname "$0")/../.."

carpeta=$(python3 - <<'P'
import json, os, sys, urllib.parse
base = os.path.abspath('.dart_tool')
for p in json.load(open('.dart_tool/package_config.json'))['packages']:
    if p['name'] == 'zego_express_engine_for_uikit':
        uri = urllib.parse.urlparse(p['rootUri'])
        ruta = urllib.parse.unquote(uri.path)
        print(ruta if uri.scheme == 'file' else os.path.normpath(os.path.join(base, ruta)))
        break
else:
    sys.exit('No está zego_express_engine_for_uikit: ejecuta antes flutter pub get')
P
)

rm -f "$carpeta/ios/zego_express_engine_for_uikit/Package.swift"
bash "$carpeta/ios/download.sh"
test -f "$carpeta/ios/libs/ZegoExpressEngine.xcframework/Info.plist" || {
  echo "No se descargó el motor de ZEGO" >&2
  exit 1
}
echo "ZEGO listo en $carpeta"
