#!/usr/bin/env python3
"""Muestra el estado de los builds en TestFlight. Solo lectura; no imprime secretos ni correos."""
import json
import os
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from preparar_firma import API, crear_token

APPS = ("com.express.usuario1", "com.expressdelivery.restaurante")


def ficha(leer, app_id):
    """Qué falta en la ficha de la App Store. Dice si cada dato está, nunca su contenido."""
    def si(dato):
        return "sí" if dato else "FALTA"

    def opcional(ruta, **filtros):
        try:
            return leer(ruta, **filtros).get("data")
        except SystemExit as e:
            return [] if " 404 " in str(e) else print(f"  {e}")

    for v in opcional(f"apps/{app_id}/appStoreVersions", limit=3) or []:
        a = v["attributes"]
        print(f"  ficha {a['versionString']} ({a['platform']}): {a.get('appVersionState') or a.get('appStoreState')}"
              f" · copyright {si(a.get('copyright'))} · publicación {a.get('releaseType')}")
        b = opcional(f"appStoreVersions/{v['id']}/build")
        print(f"    build elegido: {b['attributes']['version'] if b else 'FALTA'}")
        for x in opcional(f"appStoreVersions/{v['id']}/appStoreVersionLocalizations") or []:
            t = x["attributes"]
            juegos = opcional(f"appStoreVersionLocalizations/{x['id']}/appScreenshotSets") or []
            capturas = [f"{g['attributes']['screenshotDisplayType']}="
                        f"{len(opcional('appScreenshotSets/' + g['id'] + '/appScreenshots') or [])}" for g in juegos]
            print(f"    {t['locale']}: descripción {si(t.get('description'))} · palabras clave {si(t.get('keywords'))}"
                  f" · soporte {si(t.get('supportUrl'))} · capturas {', '.join(capturas) or 'FALTA'}")
        r = opcional(f"appStoreVersions/{v['id']}/appStoreReviewDetail")
        d = r["attributes"] if r else {}
        print(f"    revisión: contacto {si(d.get('contactEmail') and d.get('contactPhone'))}"
              f" · cuenta de prueba {si(d.get('demoAccountName'))} · notas {si(d.get('notes'))}")
    for info in opcional(f"apps/{app_id}/appInfos") or []:
        print(f"  datos de la app: {info['attributes'].get('state') or info['attributes'].get('appStoreState')}")
        c = opcional(f"appInfos/{info['id']}/primaryCategory")
        print(f"    categoría: {c['id'] if c else 'FALTA'}")
        for x in opcional(f"appInfos/{info['id']}/appInfoLocalizations") or []:
            t = x["attributes"]
            print(f"    {t['locale']}: subtítulo {si(t.get('subtitle'))} · privacidad {si(t.get('privacyPolicyUrl'))}")
        e = opcional(f"appInfos/{info['id']}/ageRatingDeclaration")
        vacios = sum(1 for k in e["attributes"].values() if k is None) if e else 0
        print(f"    clasificación por edad: {f'{vacios} respuestas vacías' if e else 'FALTA'}")
    precio = opcional(f"apps/{app_id}/appPriceSchedule")
    print(f"  precio: {si(precio)}")
    paises = opcional(f"apps/{app_id}/appAvailabilityV2")
    print(f"  países: {si(paises)}")


def main():
    env = os.environ
    with tempfile.TemporaryDirectory() as temp:
        clave = Path(temp) / "asc_api.p8"
        clave.touch(mode=0o600)
        clave.write_text(env["APP_STORE_CONNECT_PRIVATE_KEY"])
        token = crear_token(clave, env["APP_STORE_CONNECT_KEY_ID"].strip(),
                            env["APP_STORE_CONNECT_ISSUER_ID"].strip())

    def leer(ruta, **filtros):
        url = f"{API}/{ruta}?" + urllib.parse.urlencode(filtros)
        pedido = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
        try:
            with urllib.request.urlopen(pedido, timeout=30) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            raise SystemExit(f"Apple respondió {e.code} en {ruta}: {e.read().decode()[:500]}")

    for bundle in APPS:
        apps = [a for a in leer("apps", **{"filter[bundleId]": bundle})["data"]
                if a["attributes"]["bundleId"] == bundle]
        if not apps:
            print(f"{bundle}: no existe en App Store Connect")
            continue
        app = apps[0]
        print(f"{bundle}: «{app['attributes']['name']}»")
        builds = leer("builds", **{"filter[app]": app["id"], "sort": "-uploadedDate", "limit": 5,
                                   "include": "preReleaseVersion,buildBetaDetail"})
        extra = {(x["type"], x["id"]): x["attributes"] for x in builds.get("included", [])}
        if not builds["data"]:
            print("  sin builds visibles todavía")
        for b in builds["data"]:
            a = b["attributes"]

            def rel(nombre):
                d = (b["relationships"].get(nombre) or {}).get("data") or {}
                return extra.get((d.get("type"), d.get("id")), {})

            beta = rel("buildBetaDetail")
            print(f"  {rel('preReleaseVersion').get('version')} ({a['version']}) subido {a['uploadedDate']}"
                  f" · proceso {a['processingState']} · cifrado {a.get('usesNonExemptEncryption')}"
                  f" · interna {beta.get('internalBuildState')} · externa {beta.get('externalBuildState')}")
        ficha(leer, app["id"])
        grupos = leer("betaGroups", **{"filter[app]": app["id"], "limit": 20})["data"]
        for g in grupos:
            tipo = "interno" if g["attributes"]["isInternalGroup"] else "externo"
            total = leer(f"betaGroups/{g['id']}/betaTesters", limit=1)["meta"]["paging"]["total"]
            print(f"  grupo {tipo}: {total} probadores")
        if not grupos:
            print("  sin grupos de prueba")


if __name__ == "__main__":
    main()
