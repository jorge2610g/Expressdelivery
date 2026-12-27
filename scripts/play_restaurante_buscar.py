#!/usr/bin/env python3
"""Busca la última compilación de Express Aliados para la prueba interna. Solo biblioteca estándar.

Deja en GITHUB_OUTPUT «ejecucion=<número>» si en las últimas 24 horas hay una ejecución correcta de
«firma y versión final» (push a main de Express_Restaurante) con el AAB sin caducar. Si no, nada."""
import datetime
import json
import os
import urllib.parse
import urllib.request

REPO = "jorge2610g/Express_Restaurante"
WORKFLOW = ".github/workflows/android-release.yml"
ARTEFACTO = "express-restaurante-aab"
API = f"https://api.github.com/repos/{REPO}/actions"


def pedir(url: str) -> dict:
    cabeceras = {"Authorization": f"Bearer {os.environ['GITHUB_TOKEN']}", "Accept": "application/vnd.github+json"}
    with urllib.request.urlopen(urllib.request.Request(url, headers=cabeceras), timeout=60) as respuesta:
        return json.load(respuesta)


def es_valida(ejecucion: dict, desde: datetime.datetime) -> bool:
    creada = datetime.datetime.fromisoformat(ejecucion["created_at"].replace("Z", "+00:00"))
    return (ejecucion.get("head_branch") == "main" and ejecucion.get("event") == "push"
            and ejecucion.get("conclusion") == "success" and ejecucion.get("path") == WORKFLOW
            and (ejecucion.get("head_repository") or {}).get("full_name") == REPO and creada >= desde)


def buscar(ahora: datetime.datetime, pedir=pedir) -> int | None:
    desde = ahora - datetime.timedelta(hours=24)
    filtro = urllib.parse.urlencode({"branch": "main", "event": "push", "status": "success",
                                     "created": f">={desde:%Y-%m-%dT%H:%M:%SZ}", "per_page": 30})
    ejecuciones = pedir(f"{API}/workflows/{WORKFLOW.rsplit('/', 1)[1]}/runs?{filtro}")["workflow_runs"]
    # La más nueva primero: una anterior no puede pasar por delante.
    for ejecucion in sorted(ejecuciones, key=lambda e: e["created_at"], reverse=True):
        if not es_valida(ejecucion, desde):
            continue
        artefactos = pedir(f"{API}/runs/{int(ejecucion['id'])}/artifacts?per_page=100")["artifacts"]
        if any(a["name"] == ARTEFACTO and not a["expired"] for a in artefactos):
            return int(ejecucion["id"])
    return None


def main() -> None:
    ejecucion = buscar(datetime.datetime.now(datetime.timezone.utc))
    if ejecucion is None:
        print("No hay ninguna compilación nueva de Express Aliados.")
        return
    print("Compilación encontrada:", ejecucion)
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as salida:
        salida.write(f"ejecucion={ejecucion}\n")


if __name__ == "__main__":
    main()
