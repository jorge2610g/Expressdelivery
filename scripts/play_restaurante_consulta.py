#!/usr/bin/env python3
"""Consulta en Google Play la app Express Restaurante. No publica ni cambia nada:
la edición que abre para leer se descarta siempre."""
import json
import os

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PACKAGE = "com.expressdelivery.restaurante"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"

session = AuthorizedSession(service_account.Credentials.from_service_account_info(
    json.loads(os.environ["GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"]),
    scopes=["https://www.googleapis.com/auth/androidpublisher"]))

edit = session.post(f"{API}/edits", json={}, timeout=60)
if not edit.ok:
    print(f"SIN ACCESO: HTTP {edit.status_code}: {edit.json().get('error', {}).get('message', '')[:400]}")
    raise SystemExit(0)
base = f"{API}/edits/{edit.json()['id']}"
try:
    print("CON ACCESO")
    for track in session.get(f"{base}/tracks", timeout=60).json().get("tracks", []):
        for release in track.get("releases", []):
            print("pista", track["track"], "|", release.get("name"), "|", release.get("status"),
                  "| códigos", release.get("versionCodes"))
    for kind in ("bundles", "apks"):
        items = session.get(f"{base}/{kind}", timeout=60).json().get(kind, [])
        print(kind, sorted(int(item["versionCode"]) for item in items))
    for item in session.get(f"{base}/listings", timeout=60).json().get("listings", []):
        print("ficha", item.get("language"), "|", item.get("title"))
finally:
    print("edición descartada:", session.delete(base, timeout=60).status_code)
