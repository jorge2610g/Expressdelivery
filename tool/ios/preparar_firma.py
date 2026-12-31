#!/usr/bin/env python3
"""Deja lista en CI la firma de App Store: certificado, perfil y opciones de exportación.

Solo firma el target Runner. Forzar la identidad para todo el proyecto choca con los paquetes
de Swift, y la firma automática pide un iPhone registrado. No imprime secretos.
"""
import base64
import json
import os
import plistlib
import re
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

API = "https://api.appstoreconnect.apple.com/v1"


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_a_raw(der):
    """Firma ECDSA de DER (openssl) a r||s de 64 bytes (JWT ES256)."""
    pos = 2
    partes = []
    for _ in range(2):
        largo = der[pos + 1]
        partes.append(int.from_bytes(der[pos + 2:pos + 2 + largo], "big").to_bytes(32, "big"))
        pos += 2 + largo
    return b"".join(partes)


def crear_token(clave, key_id, issuer):
    ahora = int(time.time())
    cabecera = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    datos = {"iss": issuer, "iat": ahora, "exp": ahora + 900, "aud": "appstoreconnect-v1"}
    texto = ".".join(b64url(json.dumps(x).encode()) for x in (cabecera, datos))
    firma = subprocess.run(["openssl", "dgst", "-sha256", "-sign", str(clave)],
                           input=texto.encode(), capture_output=True, check=True).stdout
    return f"{texto}.{b64url(der_a_raw(firma))}"


def main():
    env = os.environ
    bundle, equipo = env["BUNDLE_ID"], env["APPLE_TEAM_ID"].strip()
    temp = Path(env["RUNNER_TEMP"])

    clave = temp / "asc_api.p8"
    p12 = temp / "distribucion.p12"
    try:
        for ruta in (clave, p12):
            ruta.touch(mode=0o600)
        clave.write_text(env["APP_STORE_CONNECT_PRIVATE_KEY"])
        p12.write_bytes(base64.b64decode("".join(env["IOS_DISTRIBUTION_CERT_BASE64"].split())))
        token = crear_token(clave, env["APP_STORE_CONNECT_KEY_ID"].strip(),
                            env["APP_STORE_CONNECT_ISSUER_ID"].strip())
        certificados = importar_certificado(p12, env["IOS_DISTRIBUTION_CERT_PASSWORD"], temp)
    finally:
        clave.unlink(missing_ok=True)
        p12.unlink(missing_ok=True)

    def api(metodo, ruta, cuerpo=None, **filtros):
        url = f"{API}/{ruta}" + ("?" + urllib.parse.urlencode(filtros) if filtros else "")
        pedido = urllib.request.Request(
            url, method=metodo, data=json.dumps(cuerpo).encode() if cuerpo else None,
            headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(pedido, timeout=60) as r:
                texto = r.read()
        except urllib.error.HTTPError as e:
            sys.exit(f"::error::Apple respondió {e.code} en {metodo} {ruta}: {e.read().decode()[:600]}")
        return json.loads(texto)["data"] if texto else None

    propios = [c["id"] for c in api("GET", "certificates", limit=200)
               if base64.b64decode(c["attributes"]["certificateContent"]) in certificados]
    if not propios:
        sys.exit("::error::El certificado de distribución no está en la cuenta de esa clave de Apple.")

    ids = [b for b in api("GET", "bundleIds", **{"filter[identifier]": bundle, "limit": 200})
           if b["attributes"]["identifier"] == bundle]
    if not ids:
        sys.exit(f"::error::Falta registrar el App ID {bundle} en Apple Developer.")
    app_id = ids[0]["id"]

    activas = {c["attributes"]["capabilityType"]
               for c in api("GET", f"bundleIds/{app_id}/bundleIdCapabilities")}
    faltan = {"PUSH_NOTIFICATIONS", "APPLE_ID_AUTH"} - activas
    if faltan:
        sys.exit(f"::error::Al App ID {bundle} le falta activar en Apple Developer: {', '.join(sorted(faltan))}")

    nombre = f"Express CI {bundle}"
    for p in api("GET", "profiles", **{"filter[name]": nombre, "limit": 200}):
        if p["attributes"]["name"] == nombre:
            api("DELETE", f"profiles/{p['id']}")
    perfil = api("POST", "profiles", {"data": {
        "type": "profiles",
        "attributes": {"name": nombre, "profileType": "IOS_APP_STORE"},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": app_id}},
            "certificates": {"data": [{"type": "certificates", "id": propios[0]}]},
        }}})["attributes"]
    for carpeta in ("Library/MobileDevice/Provisioning Profiles",
                    "Library/Developer/Xcode/UserData/Provisioning Profiles"):
        destino = Path.home() / carpeta
        destino.mkdir(parents=True, exist_ok=True)
        (destino / f"{perfil['uuid']}.mobileprovision").write_bytes(
            base64.b64decode(perfil["profileContent"]))

    # Release.xcconfig solo lo usa el target Runner.
    with open("ios/Flutter/Release.xcconfig", "a") as f:
        f.write(f"\nCODE_SIGN_STYLE = Manual\nDEVELOPMENT_TEAM = {equipo}\n"
                "CODE_SIGN_IDENTITY = Apple Distribution\n"
                "CODE_SIGN_IDENTITY[sdk=iphoneos*] = Apple Distribution\n"
                f"PROVISIONING_PROFILE_SPECIFIER = {nombre}\n")
    with open(temp / "ExportOptions.plist", "wb") as f:
        plistlib.dump({"method": "app-store-connect", "signingStyle": "manual", "teamID": equipo,
                       "signingCertificate": "Apple Distribution",
                       "provisioningProfiles": {bundle: nombre}, "uploadSymbols": True}, f)
    print(f"Firma lista: perfil «{nombre}», vence {perfil['expirationDate']}")


def importar_certificado(p12, clave_p12, temp):
    """Importa el .p12 a un llavero temporal y devuelve sus certificados en DER."""
    llavero, clave = str(temp / "firma.keychain-db"), secrets.token_hex(16)

    def security(*args):
        r = subprocess.run(["security", *args], capture_output=True, text=True)
        if r.returncode:
            sys.exit(f"::error::security {args[0]}: {r.stderr.strip()}")
        return r.stdout

    security("create-keychain", "-p", clave, llavero)
    security("set-keychain-settings", "-t", "7200", "-u", llavero)
    security("unlock-keychain", "-p", clave, llavero)
    security("import", str(p12), "-k", llavero, "-P", clave_p12,
             "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
    security("set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s", "-k", clave, llavero)
    actuales = re.findall(r'"([^"]+)"', security("list-keychains", "-d", "user"))
    security("list-keychains", "-d", "user", "-s", llavero, *actuales)
    pems = re.findall(r"-----BEGIN CERTIFICATE-----(.+?)-----END CERTIFICATE-----",
                      security("find-certificate", "-a", "-p", llavero), re.S)
    return {base64.b64decode("".join(p.split())) for p in pems}


if __name__ == "__main__":
    main()
