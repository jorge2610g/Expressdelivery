#!/bin/bash
# Capturas de Express para la App Store (iPhone de 6,9 pulgadas). Se usa en la Mac.
# Uso: bash capturas.sh     Salen en Escritorio/Capturas-Express
set -e
# Busca la app recién bajada en Descargas (carpeta express-simulador o el zip suelto).
Z=$(find "$HOME/Downloads" -maxdepth 3 -name 'Express-simulador*.zip' -print0 2>/dev/null | xargs -0 ls -t 2>/dev/null | head -1)
[ -n "$Z" ] || { echo "No encuentro Express-simulador.zip en Descargas"; exit 1; }
T=$(mktemp -d); ditto -x -k "$Z" "$T"; APP="$T/Runner.app"
V=$(plutil -extract CFBundleShortVersionString raw "$APP/Info.plist"); echo "App encontrada: versión $V"
[ "$V" = 1.6.34 ] || { echo "Esa es una versión anterior. Baja la 1.6.34 y repite."; exit 1; }
SALIDA="$HOME/Desktop/Capturas-Express"; mkdir -p "$SALIDA"
NOMBRE="Express Capturas"
ID=$(xcrun simctl list devices available | grep "$NOMBRE (" | head -1 | grep -oE '[0-9A-F-]{36}' || true)
if [ -z "$ID" ]; then
  TIPO=$(xcrun simctl list devicetypes | grep -E "iPhone 1[67] Pro Max" | tail -1 | grep -oE 'com\.apple[^)]*')
  [ -n "$TIPO" ] || { echo "Falta un iPhone Pro Max en Xcode"; exit 1; }
  ID=$(xcrun simctl create "$NOMBRE" "$TIPO")
fi
xcrun simctl boot "$ID" 2>/dev/null || true
open -a Simulator --args -CurrentDeviceUDID "$ID"
xcrun simctl bootstatus "$ID" -b >/dev/null
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
xcrun simctl install "$ID" "$APP"
xcrun simctl location "$ID" set -20.2307,-70.1357 || echo "Pon la ubicación desde Features > Location"
xcrun simctl launch "$ID" com.express.usuario1 >/dev/null || true
n=1
for p in "Inicio del pasajero" "Mapa con origen y destino y los precios" "Viaje en curso con el conductor en el mapa" "Historial o perfil" "Inicio del conductor en línea"; do
  printf '\n%s. Abre: %s\n   Cuando se vea bien, pulsa Enter aquí (o escribe s para saltarla): ' "$n" "$p"
  read -r r; [ "$r" = s ] || xcrun simctl io "$ID" screenshot "$SALIDA/$n.png"
  n=$((n+1))
done
echo; sips -g pixelWidth -g pixelHeight "$SALIDA"/*.png | grep pixel | sort | uniq -c
echo "Listo: $SALIDA"
