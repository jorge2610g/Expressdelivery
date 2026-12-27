#!/usr/bin/env python3
"""Sube un AAB firmado de Express Aliados a la prueba interna de Google Play. Nunca a otra pista.

A mano (push): lee .github/play-restaurante-subir.json: version, codigo, ejecucion (la de «firma y
versión final» en Express_Restaurante), sha256 del AAB, notas y publicar (false = solo comprueba).
Automático (schedule): la ejecución llega en EJECUCION y lo demás en el pedido.json de su artefacto.
Sin pedido.json, o si la prueba interna ya tiene ese número o uno mayor, termina sin subir.
Si Google está revisando otros cambios de la app, se detiene: no reinicia esa revisión."""
import io
import json
import os
import pathlib
import re
import sys
import zipfile

import requests

from play_internal_upload import google_session, releases_for_internal_update, request_json, sha256_file

PAQUETE = "com.expressdelivery.restaurante"
PISTA = "internal"
REPO = "jorge2610g/Express_Restaurante"
BASE = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/" + PAQUETE
SUBIDA = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/" + PAQUETE


def leer_pedido(ruta: pathlib.Path) -> dict:
    return validar_pedido(json.loads(ruta.read_text(encoding="utf-8")))


def validar_pedido(pedido: dict) -> dict:
    if not re.fullmatch(r"\d+\.\d+\.\d+", pedido["version"]) or not re.fullmatch(r"[0-9a-f]{64}", pedido["sha256"]):
        raise ValueError("La versión o el sha256 del pedido no son válidos.")
    if type(pedido["codigo"]) is not int or type(pedido["ejecucion"]) is not int or type(pedido["publicar"]) is not bool:
        raise ValueError("codigo y ejecucion son números; publicar es true o false.")
    if not isinstance(pedido["notas"], str) or not 0 < len(pedido["notas"]) <= 500:
        raise ValueError("Las notas van de 1 a 500 caracteres.")
    return pedido


def bajar_paquete(ejecucion: int) -> zipfile.ZipFile:
    cabeceras = {"Authorization": f"Bearer {os.environ['GITHUB_TOKEN']}", "Accept": "application/vnd.github+json"}
    lista = requests.get(f"https://api.github.com/repos/{REPO}/actions/runs/{ejecucion}/artifacts",
                         headers=cabeceras, timeout=60)
    lista.raise_for_status()
    enlace = next(a["archive_download_url"] for a in lista.json()["artifacts"] if a["name"] == "express-restaurante-aab")
    paquete = requests.get(enlace, headers=cabeceras, timeout=300)
    if not paquete.ok:
        raise RuntimeError(f"GitHub no entregó el AAB: HTTP {paquete.status_code}")
    return zipfile.ZipFile(io.BytesIO(paquete.content))


def pedido_automatico(archivo: zipfile.ZipFile, ejecucion: int) -> dict | None:
    """El pedido que dejó la compilación, o None si es una anterior a la subida automática."""
    if "pedido.json" not in archivo.namelist():
        return None
    datos = json.loads(archivo.read("pedido.json").decode("utf-8"))
    return validar_pedido({**{c: datos[c] for c in ("version", "codigo", "sha256", "notas")},
                           "ejecucion": ejecucion, "publicar": True})


def extraer_aab(archivo: zipfile.ZipFile, pedido: dict, destino: pathlib.Path) -> pathlib.Path:
    nombre = f"Express-Aliados-{pedido['version']}+{pedido['codigo']}.aab"
    # Hasta la 2.0.7 el archivo llevaba el nombre anterior.
    dentro = [n for n in archivo.namelist() if n in (nombre, nombre.replace("Aliados", "Restaurante"))]
    if len(dentro) != 1:
        raise ValueError(f"No está {nombre} en el paquete.")
    ruta = destino / nombre
    ruta.write_bytes(archivo.read(dentro[0]))
    if sha256_file(ruta) != pedido["sha256"]:
        raise ValueError("El AAB no es el del pedido (sha256 distinto).")
    return ruta


def main() -> None:
    automatico = os.environ.get("GITHUB_EVENT_NAME") == "schedule"
    if automatico:
        ejecucion = int(os.environ["EJECUCION"])
        archivo = bajar_paquete(ejecucion)
        pedido = pedido_automatico(archivo, ejecucion)
        if pedido is None:
            print("Esa compilación no trae pedido.json: es anterior a la subida automática. No se sube.")
            return
    else:
        pedido = leer_pedido(pathlib.Path(".github/play-restaurante-subir.json"))
        archivo = bajar_paquete(pedido["ejecucion"])
    aab = extraer_aab(archivo, pedido, pathlib.Path(os.environ["RUNNER_TEMP"]))
    print("AAB comprobado:", aab.name)
    google = google_session()
    edicion = f"{BASE}/edits/{request_json(google, 'POST', f'{BASE}/edits', json={})['id']}"
    guardada = False
    try:
        pista = request_json(google, "GET", f"{edicion}/tracks/{PISTA}")
        usados = {int(b["versionCode"]) for b in request_json(google, "GET", f"{edicion}/bundles").get("bundles", [])}
        print("Prueba interna hoy:", [(r.get("name"), r.get("status")) for r in pista.get("releases", [])],
              "| número más alto:", max(usados, default=0))
        if not pedido["publicar"]:
            print("Solo comprobación: no se sube nada.")
            return
        # Google guarda paquetes de la app anterior (2024) con números mucho más altos: solo cuenta la pista.
        actuales = {int(c) for r in pista.get("releases", []) for c in r.get("versionCodes", [])}
        if automatico and (pedido["codigo"] in actuales or pedido["codigo"] < max(actuales, default=0)):
            print(f"La prueba interna ya tiene el número {pedido['codigo']} o uno mayor. No se sube nada.")
            return
        if pedido["codigo"] in usados or pedido["codigo"] <= max(actuales, default=0):
            raise ValueError("Ese número de versión ya se usó o es menor que el de la prueba interna.")
        with aab.open("rb") as datos:
            subido = request_json(google, "POST", f"{SUBIDA}/edits/{edicion.rsplit('/', 1)[1]}/bundles?uploadType=media",
                                  headers={"Content-Type": "application/octet-stream"}, data=datos)
        if int(subido.get("versionCode", 0)) != pedido["codigo"]:
            raise RuntimeError("Google recibió otro número de versión.")
        nueva = {"name": f"{pedido['version']} ({pedido['codigo']})", "versionCodes": [str(pedido["codigo"])],
                 "status": "completed", "releaseNotes": [{"language": "es-419", "text": pedido["notas"]}]}
        request_json(google, "PUT", f"{edicion}/tracks/{PISTA}",
                     json={"track": PISTA, "releases": releases_for_internal_update(pista, nueva)})
        request_json(google, "POST", f"{edicion}:validate", json={})
        request_json(google, "POST", f"{edicion}:commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW", json={})
        guardada = True
        print(f"Express Aliados {pedido['version']} ({pedido['codigo']}) está en prueba interna. Producción no cambia.")
    finally:
        if not guardada:
            google.delete(edicion, timeout=60)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, RuntimeError, KeyError, TypeError, StopIteration, zipfile.BadZipFile,
            requests.RequestException) as error:
        print(f"ERROR: {type(error).__name__}: {error}", file=sys.stderr)
        raise SystemExit(1)
