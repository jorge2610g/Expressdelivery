#!/usr/bin/env python3
"""Promote a build already on the Google Play Internal track to Production.

Orden explícita del propietario (build 185). Solo promueve un versionCode que ya está en
Prueba interna; no sube artefactos. Con DRY_RUN=true no confirma nada: imprime el plan y
descarta la edición.
"""
from __future__ import annotations

import json
import os
import sys

PACKAGE = "com.express.usuario1"
SERVICE_ACCOUNT = "play-publisher@blue-app-a077b.iam.gserviceaccount.com"
API_ROOT = (
    "https://androidpublisher.googleapis.com/androidpublisher/v3/"
    f"applications/{PACKAGE}"
)


def main() -> None:
    version_code = int(os.environ["VERSION_CODE"])
    dry_run = os.environ.get("DRY_RUN", "true").strip().lower() != "false"
    raw = os.environ.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON", "").strip()
    if not raw:
        raise RuntimeError("Falta el secreto de Google Play configurado en GitHub Actions")
    account = json.loads(raw)
    if account.get("type") != "service_account" or account.get("client_email") != SERVICE_ACCOUNT:
        raise RuntimeError("La cuenta de Google Play no es la autorizada")

    from google.auth.transport.requests import AuthorizedSession
    from google.oauth2 import service_account

    credentials = service_account.Credentials.from_service_account_info(
        account, scopes=["https://www.googleapis.com/auth/androidpublisher"]
    )
    session = AuthorizedSession(credentials)
    edit_id = ""
    committed = False
    try:
        response = session.post(API_ROOT + "/edits", json={}, timeout=60)
        response.raise_for_status()
        edit_id = str(response.json()["id"])

        def track(name: str) -> dict:
            r = session.get(f"{API_ROOT}/edits/{edit_id}/tracks/{name}", timeout=60)
            if r.status_code == 404:
                return {"track": name, "releases": []}
            r.raise_for_status()
            return r.json()

        internal = track("internal")
        source = next(
            (
                rel
                for rel in internal.get("releases", [])
                if version_code in [int(c) for c in rel.get("versionCodes", [])]
            ),
            None,
        )
        if source is None:
            raise RuntimeError(f"El versionCode {version_code} no está en la pista Interna")

        production = track("production")
        print("Producción actual:", json.dumps(production.get("releases", []), ensure_ascii=False))
        print("Origen (Interna):", json.dumps(source, ensure_ascii=False))

        current_codes = [
            int(c) for rel in production.get("releases", []) for c in rel.get("versionCodes", [])
        ]
        if version_code in current_codes:
            print(f"El versionCode {version_code} ya está en Producción; nada que hacer.")
            return
        if current_codes and version_code <= max(current_codes):
            raise RuntimeError(
                f"El versionCode {version_code} no es mayor que el de Producción ({max(current_codes)})"
            )

        release = {
            "name": source.get("name") or f"{version_code}",
            "versionCodes": [str(version_code)],
            "status": "completed",
        }
        if source.get("releaseNotes"):
            release["releaseNotes"] = source["releaseNotes"]
        body = {"track": "production", "releases": [release]}
        print("Plan:", json.dumps(body, ensure_ascii=False))
        if dry_run:
            print("DRY_RUN: no se confirma ningún cambio.")
            return

        r = session.put(f"{API_ROOT}/edits/{edit_id}/tracks/production", json=body, timeout=60)
        r.raise_for_status()
        r = session.post(f"{API_ROOT}/edits/{edit_id}:validate", timeout=60)
        r.raise_for_status()
        r = session.post(f"{API_ROOT}/edits/{edit_id}:commit", timeout=120)
        r.raise_for_status()
        committed = True
        print("Commit correcto: Producción ahora apunta al versionCode", version_code)
    finally:
        if edit_id and not committed:
            try:
                session.delete(f"{API_ROOT}/edits/{edit_id}", timeout=30)
            except Exception:
                pass


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # No imprimir el JSON de la cuenta de servicio.
        print(f"Promoción a Producción falló: {exc}", file=sys.stderr)
        raise SystemExit(1)
