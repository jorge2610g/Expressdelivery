#!/usr/bin/env python3
"""Cambia solo el icono de la ficha de Google Play (orden del propietario, 2026-12-22).

No toca pistas, versiones, textos ni capturas. Guarda antes el icono publicado para
poder volver atrás. Con DRY_RUN=true sube y valida dentro de una edición que descarta.
"""
from __future__ import annotations

import hashlib
import json
import os
import struct
import sys
from pathlib import Path

PACKAGE = "com.express.usuario1"
SERVICE_ACCOUNT = "play-publisher@blue-app-a077b.iam.gserviceaccount.com"
PATH = f"androidpublisher/v3/applications/{PACKAGE}/edits"
API_ROOT = f"https://androidpublisher.googleapis.com/{PATH}"
UPLOAD_ROOT = f"https://androidpublisher.googleapis.com/upload/{PATH}"
ICONS = {
    "navidad": "docs/maquetas/icono-navidad/final/play-store-512.png",
    "normal": "assets/branding/express_app_icon.png",
}


def read_icon(path: str) -> bytes:
    data = Path(path).read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", data[16:24]) != (512, 512):
        raise RuntimeError("El icono debe ser un PNG de 512 x 512")
    if len(data) > 1024 * 1024:
        raise RuntimeError("El icono supera 1 MB")
    return data


def check(response) -> dict:
    if not response.ok:
        # Solo el mensaje: GitHub oculta el JSON completo porque comparte llaves con el secreto.
        try:
            reason = response.json()["error"]["message"]
        except Exception:
            reason = "sin detalle"
        step = response.url.split("?")[0].rsplit("/", 1)[-1].rsplit(":", 1)[-1]
        raise RuntimeError(f"Google Play respondió {response.status_code} en «{step}»: {reason[:500]}")
    return response.json() if response.content else {}


def main() -> None:
    icon = read_icon(ICONS[os.environ["ICON"]])
    digest = hashlib.sha256(icon).hexdigest()
    dry_run = os.environ.get("DRY_RUN", "true").strip().lower() != "false"
    backup = Path(os.environ.get("BACKUP_DIR", "icono-anterior"))
    raw = os.environ.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON", "").strip()
    if not raw:
        raise RuntimeError("Falta el secreto de Google Play configurado en GitHub Actions")
    account = json.loads(raw)
    if account.get("type") != "service_account" or account.get("client_email") != SERVICE_ACCOUNT:
        raise RuntimeError("La cuenta de Google Play no es la autorizada")

    import requests
    from google.auth.transport.requests import AuthorizedSession
    from google.oauth2 import service_account

    session = AuthorizedSession(
        service_account.Credentials.from_service_account_info(
            account, scopes=["https://www.googleapis.com/auth/androidpublisher"]
        )
    )
    edit_id = ""
    committed = False
    try:
        edit_id = str(check(session.post(API_ROOT, json={}, timeout=60))["id"])
        edit = f"{API_ROOT}/{edit_id}"
        default = check(session.get(f"{edit}/details", timeout=60)).get("defaultLanguage")
        listings = check(session.get(f"{edit}/listings", timeout=60)).get("listings", [])
        languages = [item["language"] for item in listings]
        print("Idiomas de la ficha:", languages, "| principal:", default)

        def icons(language: str) -> list:
            url = f"{edit}/listings/{language}/icon"
            return check(session.get(url, timeout=60)).get("images", [])

        # Un idioma sin icono propio muestra el del principal: no se le crea uno.
        current = {language: icons(language) for language in languages}
        targets = [lang for lang in languages if current[lang] or lang == default]
        if not targets:
            raise RuntimeError("La ficha no tiene ningún idioma con icono")
        for language in targets:
            for image in current[language]:
                old = requests.get(image["url"] + "=s512", timeout=60)
                old.raise_for_status()
                backup.mkdir(parents=True, exist_ok=True)
                (backup / f"icono-{language}.png").write_bytes(old.content)
                print("Icono actual guardado:", language, image.get("sha256"))

        if all([i.get("sha256") for i in current[lang]] == [digest] for lang in targets):
            print("La ficha ya tiene este icono; nada que hacer.")
            return
        for language in targets:
            check(
                session.post(
                    f"{UPLOAD_ROOT}/{edit_id}/listings/{language}/icon?uploadType=media",
                    data=icon,
                    headers={"Content-Type": "image/png"},
                    timeout=120,
                )
            )
            result = [i.get("sha256") for i in icons(language)]
            if result != [digest]:
                raise RuntimeError(f"El icono de {language} no quedó como se esperaba: {result}")
            print("Icono nuevo listo en la edición:", language)
        check(session.post(f"{edit}:validate", timeout=60))
        print("Google Play validó la edición.")
        if dry_run:
            print("DRY_RUN: no se confirma ningún cambio.")
            return
        check(session.post(f"{edit}:commit", timeout=120))
        committed = True
        print("Enviado: icono", os.environ["ICON"], "en", targets)
    finally:
        if edit_id and not committed:
            try:
                session.delete(f"{API_ROOT}/{edit_id}", timeout=30)
            except Exception:
                pass


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # No imprimir el JSON de la cuenta de servicio.
        print(f"No se cambió el icono: {exc}", file=sys.stderr)
        raise SystemExit(1)
