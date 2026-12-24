#!/usr/bin/env bash
# Maqueta y panel de comercios lado a lado, con datos inventados. uso: comparar.sh <carpeta de salida>
# Rehace también test/design/goldens/restaurante_*.png con el código actual.
set -eu
D=$(cd "$(dirname "$0")" && pwd); O=$(mkdir -p "$1/pares" && cd "$1" && pwd); cd "$D/../../../.."
export NODE_PATH="${NODE_PATH:-$(npm root -g)}"
node "$D/maqueta.js" "$D/../proyecto/index.html" "$O/maqueta" A1 B1 B4 B7 B8 B11 C1 C3 C14 C20 C22 D1 D4 E1 E4 E7 E9 F1 F4 F5 F8 F9 G1 G3 G4 & M=$!
# Ventanas y estados vacíos, con el alto real de la pantalla.
DLG=1 node "$D/maqueta.js" "$D/../proyecto/index.html" "$O/ventanas" $(python3 -I "$D/pares.py" --codigos) & V=$!
EXPRESS_GOLDEN=1 TZ=America/Santiago flutter test --no-pub --update-goldens -j 3 test/design/restaurant_*_shot_test.dart test/design/marketplace_settlement_shot_test.dart | tail -3
wait $M; wait $V; python3 -I "$D/pares.py" "$O" test/design/goldens; ls "$O/pares"
