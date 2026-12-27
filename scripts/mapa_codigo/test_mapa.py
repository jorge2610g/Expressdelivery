"""python3 scripts/mapa_codigo/test_mapa.py"""
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mapa  # noqa: E402

BD = {'funciones_sql': {'pedir': ['pedidos'], 'ver_saldo': ['saldos']}}


class MapaTest(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.r = Path(t.name)
        for ruta, texto in {
            'pubspec.yaml': 'name: demo\n',
            'lib/a.dart': "import 'b.dart';\nimport 'c_stub.dart'\n    if (dart.library.io) 'c_io.dart';\n",
            'lib/b.dart': "import 'package:demo/core/d.dart';\npart 'e.dart';\n",
            'lib/c_stub.dart': "g() => _llama('ver_saldo');\n", 'lib/c_io.dart': '',
            'lib/core/d.dart': "f() { x.rpc<void>(\n 'pedir'); x.rpc('otra'); x.from('usuarios'); "
                               "s.storage.from('fotos'); s.functions.invoke('pago'); }\n",
            'lib/e.dart': "part of 'b.dart';\n",
            'supabase/functions/pago/index.ts': 'db.from("pagos"); db.rpc("pedir");\n',
            'supabase/migrations/1.sql': 'create table pedidos();\n',
            'test/x_test.dart': "File('lib/core/d.dart');\n",
        }.items():
            (self.r / ruta).parent.mkdir(parents=True, exist_ok=True)
            (self.r / ruta).write_text(texto)
        self.m = mapa.Mapa((self.r,), BD)

    def test_conexiones(self):
        self.assertEqual(set(self.m.usa['lib/a.dart']), {'lib/b.dart', 'lib/c_stub.dart', 'lib/c_io.dart'})
        self.assertEqual(set(self.m.usa['lib/b.dart']), {'lib/core/d.dart', 'lib/e.dart'})
        self.assertNotIn('lib/e.dart', self.m.usa)
        self.assertEqual({k: set(v) for k, v in self.m.usa['lib/core/d.dart'].items()},
                         {'tabla:pedidos': {'pedir'}, 'tabla:usuarios': set(), 'edge:pago': set()})
        self.assertEqual(set(self.m.usa['edge:pago']), {'tabla:pagos', 'tabla:pedidos'})
        self.assertEqual(dict(self.m.usa['lib/c_stub.dart']), {'tabla:saldos': {'ver_saldo'}})
        self.assertEqual(self.m.sin_tablas, {'otra'})

    def test_alcance_y_pruebas(self):
        self.assertEqual(self.m.alcance('tabla:pagos'),
                         {'edge:pago', 'lib/core/d.dart', 'lib/b.dart', 'lib/a.dart'})
        self.assertEqual(self.m.pruebas('lib/core/d.dart'), ['test/x_test.dart'])
        self.assertEqual(self.m.pruebas('lib/b.dart'), [])

    def test_varios_repositorios(self):
        panel = self.r / 'panel'
        (panel / 'lib').mkdir(parents=True)
        (panel / 'pubspec.yaml').write_text('name: adminexpress\n')
        (panel / 'lib/a.dart').write_text("import 'package:adminexpress/b.dart';\nf() { x.functions.invoke('pago'); }\n")
        (panel / 'lib/b.dart').write_text("g() => x.rpc('pedir');\n")
        (self.r / 'pubspec.yaml').write_text('name: expressdelivery\n')
        solo = mapa.Mapa((panel,), {**BD, 'edge_functions': {'pago': ['pagos']}})
        self.assertEqual(set(solo.usa['lib/a.dart']), {'lib/b.dart', 'edge:pago'})
        self.assertIn('lib/a.dart', solo.alcance('tabla:pagos'))
        juntos = mapa.Mapa((panel, self.r), BD)
        self.assertEqual(set(juntos.usado['tabla:pedidos']),
                         {'Adminexpress/lib/b.dart', 'Expressdelivery/lib/core/d.dart', 'edge:pago'})
        self.assertIn('Adminexpress/lib/b.dart', juntos.usa['Adminexpress/lib/a.dart'])

    def test_huella_cambia_con_la_migracion(self):
        antes = mapa.huella_bd((self.r,))
        (self.r / 'supabase/migrations/2.sql').write_text('x')
        self.assertNotEqual(antes, mapa.huella_bd((self.r,)))

    def test_revisar_detecta_tablas_atrasadas(self):
        g = self.r / 'g.json'
        g.write_text('{"huella": "%s", "funciones_sql": {}}' % mapa.huella_bd((self.r,)))
        self.assertTrue(mapa.al_dia((self.r,), g))
        (self.r / 'supabase/migrations/2.sql').write_text('x')
        self.assertFalse(mapa.al_dia((self.r,), g))

    def test_buscar_en_espanol(self):
        (self.r / 'lib/business_hours.dart').write_text('')
        self.assertEqual(mapa.Mapa((self.r,), BD).buscar('Horarios')[0], ['lib/business_hours.dart'])

    def test_sin_graphify_usa_lo_guardado(self):
        g = self.r / 'g.json'
        g.write_text('{"huella": "vieja", "funciones_sql": {"f": ["t"]}}')
        original, mapa.graphify = mapa.graphify, lambda: None
        self.addCleanup(setattr, mapa, 'graphify', original)
        self.assertEqual(mapa.base_datos((self.r,), g, self.r / 'l')['funciones_sql'], {'f': ['t']})


if __name__ == '__main__':
    unittest.main()
