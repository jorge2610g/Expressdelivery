#!/usr/bin/env python3
"""Pruebas de la subida automática de Express Aliados. Sin red: GitHub y Google son dobles."""
import contextlib
import datetime
import hashlib
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import play_restaurante_buscar as buscador  # noqa: E402
import play_restaurante_subir as subida  # noqa: E402

AHORA = datetime.datetime(2026, 12, 27, 12, 0, tzinfo=datetime.timezone.utc)
AAB = b"paquete firmado"


def ejecucion(**cambios) -> dict:
    return {"id": 7, "head_branch": "main", "event": "push", "conclusion": "success", "path": buscador.WORKFLOW,
            "head_repository": {"full_name": buscador.REPO}, "created_at": "2026-12-27T10:00:00Z", **cambios}


class Buscar(unittest.TestCase):
    def buscar(self, *ejecuciones, nombre="express-restaurante-aab", caducado=False):
        def pedir(url):
            if "/artifacts" in url:
                return {"artifacts": [{"name": nombre, "expired": caducado}]}
            return {"workflow_runs": list(ejecuciones)}
        return buscador.buscar(AHORA, pedir)

    def test_compilacion_nueva(self):
        self.assertEqual(self.buscar(ejecucion()), 7)

    def test_toma_la_mas_nueva(self):
        self.assertEqual(self.buscar(ejecucion(), ejecucion(id=8, created_at="2026-12-27T11:00:00Z")), 8)

    def test_ignora_otra_rama_repositorio_flujo_o_fecha(self):
        for cambios in ({"head_branch": "otra"}, {"head_repository": {"full_name": "otro/Express_Restaurante"}},
                        {"head_repository": None}, {"path": ".github/workflows/otro.yml"},
                        {"event": "workflow_dispatch"}, {"conclusion": "failure"},
                        {"created_at": "2026-12-26T11:59:00Z"}):
            with self.subTest(cambios):
                self.assertIsNone(self.buscar(ejecucion(**cambios)))

    def test_sin_aab_o_caducado(self):
        self.assertIsNone(self.buscar(ejecucion(), nombre="express-restaurante-certificado"))
        self.assertIsNone(self.buscar(ejecucion(), caducado=True))
        self.assertIsNone(self.buscar())


def paquete(con_pedido=True, **cambios) -> zipfile.ZipFile:
    datos = {"version": "2.0.11", "codigo": 2011, "sha256": hashlib.sha256(AAB).hexdigest(), "notas": "Cambios."}
    datos.update(cambios)
    memoria = io.BytesIO()
    with zipfile.ZipFile(memoria, "w") as archivo:
        archivo.writestr("Express-Aliados-2.0.11+2011.aab", AAB)
        if con_pedido:
            archivo.writestr("pedido.json", json.dumps(datos))
    return zipfile.ZipFile(memoria)


class Google:
    """Doble de Google Play: anota lo que se le pide."""

    def __init__(self, en_prueba=(2010,), usados=(2010,)):
        self.en_prueba, self.usados, self.pedidos = en_prueba, usados, []

    def responder(self, sesion, metodo, url, **_):
        self.pedidos.append((metodo, url))
        if url.endswith("/edits"):
            return {"id": "e1"}
        if "uploadType=media" in url:
            return {"versionCode": 2011}
        if url.endswith("/bundles"):
            return {"bundles": [{"versionCode": c} for c in self.usados]}
        if metodo == "GET":
            return {"releases": [{"status": "completed", "versionCodes": [str(c) for c in self.en_prueba]}]}
        return {}

    def delete(self, url, **_):
        self.pedidos.append(("DELETE", url))

    def subio(self) -> bool:
        return any("uploadType=media" in url for _, url in self.pedidos)


class Subir(unittest.TestCase):
    def correr(self, archivo, google, evento="schedule"):
        with tempfile.TemporaryDirectory() as carpeta, contextlib.redirect_stdout(io.StringIO()), \
                patch.dict(os.environ, {"GITHUB_EVENT_NAME": evento, "EJECUCION": "7", "RUNNER_TEMP": carpeta}), \
                patch.object(subida, "bajar_paquete", lambda _: archivo), \
                patch.object(subida, "google_session", lambda: google), \
                patch.object(subida, "request_json", google.responder):
            subida.main()

    def test_nuevo_se_sube_sin_reiniciar_revisiones(self):
        google = Google()
        self.correr(paquete(), google)
        self.assertTrue(google.subio())
        self.assertTrue(google.pedidos[-1][1].endswith(":commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW"))

    def test_ya_subido_o_menor_termina_sin_subir(self):
        for en_prueba in ((2011,), (2012,)):
            with self.subTest(en_prueba):
                google = Google(en_prueba=en_prueba, usados=en_prueba)
                self.correr(paquete(), google)
                self.assertFalse(google.subio())
                self.assertEqual(google.pedidos[-1][0], "DELETE")

    def test_numero_usado_fuera_de_la_prueba_interna_es_error(self):
        google = Google(usados=(2010, 2011))
        with self.assertRaises(ValueError):
            self.correr(paquete(), google)
        self.assertFalse(google.subio())

    def test_sin_pedido_json_no_toca_google(self):
        google = Google()
        self.correr(paquete(con_pedido=False), google)
        self.assertEqual(google.pedidos, [])

    def test_sha_distinto_o_pedido_malo_no_toca_google(self):
        for cambios in ({"sha256": "0" * 64}, {"notas": ""}, {"notas": "a" * 501}, {"codigo": "2011"},
                        {"version": "2.0"}):
            with self.subTest(cambios):
                google = Google()
                with self.assertRaises(ValueError):
                    self.correr(paquete(**cambios), google)
                self.assertEqual(google.pedidos, [])

    def test_a_mano_ya_subido_sigue_siendo_error(self):
        pedido = {"version": "2.0.11", "codigo": 2011, "sha256": hashlib.sha256(AAB).hexdigest(),
                  "notas": "Cambios.", "ejecucion": 7, "publicar": True}
        with patch.object(subida, "leer_pedido", lambda _: pedido), self.assertRaises(ValueError):
            self.correr(paquete(), Google(en_prueba=(2011,), usados=(2011,)), evento="push")


if __name__ == "__main__":
    unittest.main()
