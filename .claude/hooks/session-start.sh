#!/bin/bash
# Prepara cada sesión en la nube: instala Graphify, que usa scripts/mapa_codigo/mapa.py.
# Si algo falla, avisa y deja que la sesión empiece igual.
# No ejecuta `graphify install`: ese paso cambia la configuración de Claude y
# bloquea lecturas, y su mapa de Dart no es fiable en este proyecto.
set -uo pipefail

[ "${CLAUDE_CODE_REMOTE:-}" = "true" ] || exit 0

VERSION=0.9.134
FECHA=2026-12-27T00:00:00Z # ninguna dependencia publicada después de esta fecha
export PATH="$HOME/.local/bin:$PATH"

instalada() { uv tool list 2>/dev/null | grep -qx "graphifyy v$VERSION" && command -v graphify >/dev/null; }

if ! command -v uv >/dev/null; then
  echo "Graphify no se instaló: falta uv. El mapa del código funciona con las tablas guardadas."
elif ! instalada; then
  timeout 120 uv tool install --quiet --force --exclude-newer "$FECHA" "graphifyy[sql]==$VERSION" >&2
  instalada || echo "Graphify no se pudo instalar. El mapa del código funciona con las tablas guardadas."
fi

if [ -n "${CLAUDE_ENV_FILE:-}" ] && ! grep -qs '\.local/bin' "$CLAUDE_ENV_FILE"; then
  echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$CLAUDE_ENV_FILE"
fi
exit 0
