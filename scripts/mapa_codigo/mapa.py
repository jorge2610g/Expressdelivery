#!/usr/bin/env python3
"""Mapa del código de Express: dónde está algo, quién lo usa y qué puede afectar un cambio.

  python3 scripts/mapa_codigo/mapa.py buscar billetera
  python3 scripts/mapa_codigo/mapa.py ver lib/services/express_service.dart
  python3 scripts/mapa_codigo/mapa.py impacto marketplace_orders
  python3 scripts/mapa_codigo/mapa.py actualizar     guarda la parte de base de datos
  python3 scripts/mapa_codigo/mapa.py html           página interactiva en .mapa-codigo/

La app y las Edge Functions se leen en cada consulta, así que siempre están al
día. Qué tablas usa cada función SQL lo saca Graphify. Se guarda en
base_datos.json y, si las migraciones cambian, se recalcula en .mapa-codigo/.
"""
import argparse
import collections
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
AQUI = Path(__file__).resolve().parent
GUARDADO = AQUI / 'base_datos.json'
LOCAL = RAIZ / '.mapa-codigo'
MIGRACIONES = 'supabase/migrations'

AREAS = {
    'viajes': 'Viajes y pasajero', 'conductor': 'Conductor', 'restaurante': 'Restaurantes',
    'market': 'Market', 'cuenta': 'Cuenta y acceso', 'envios': 'Envíos', 'sistema': 'Base común',
    'mapas': 'Mapas', 'comunica': 'Llamadas y avisos', 'servidor': 'Servicios del servidor',
    'datos': 'Base de datos',
}
# Se usa la primera regla que coincide con el nombre del archivo.
REGLAS_AREA = (
    ('restaurante', r'^(restaurant_|merchant_|marketplace_merchant|marketplace_settle)'),
    ('envios', r'^(shipping|parcel)|shipment'),
    ('conductor', r'^(driver|extra_moto|document_|face_|sales_)'),
    ('mapas', r'map|location|street|coverage|rain|geo|compass|route'),
    ('comunica', r'call|push|voice|stream|meeting|notif|avisos|zego|ringtone|sound|audio'),
    ('market', r'^(market|local_store_(page|link)|tracked_market|express_delivery|express_marketplace|delivery_)'),
    ('cuenta', r'auth|account|profile|whatsapp|saved_addr|phone|startup_perm|benefit|coupon|session|login|password'),
    ('viajes', r'passenger|trip|ride|video_style|connected|fare|offer|fixed_dispatch|mode_chooser|journey|boarding|schedule|service'),
)
ALIAS = {
    'billetera': 'wallet', 'pedido': 'order', 'conductor': 'driver', 'pasajero': 'passenger',
    'viaje': 'trip', 'restaurante': 'restaurant', 'comercio': 'merchant', 'mapa': 'map',
    'llamada': 'call', 'cupon': 'coupon', 'envio': 'shipping', 'cuenta': 'account',
    'perfil': 'profile', 'pago': 'pay', 'aviso': 'push', 'documento': 'document', 'foto': 'photo',
    'ubicacion': 'location', 'recibo': 'receipt', 'usuario': 'user', 'retiro': 'withdraw',
    'oferta': 'offer', 'suscripcion': 'subscription', 'tarifa': 'fare', 'direccion': 'address',
}


def leer(p):
    return Path(p).read_text(encoding='utf-8', errors='replace')


# --- Base de datos (Graphify) -------------------------------------------------

def huella_bd(raiz):
    h = hashlib.sha256()
    for f in sorted((raiz / MIGRACIONES).glob('*.sql')):
        h.update(f.relative_to(raiz).as_posix().encode() + b'\0' + f.read_bytes() + b'\0')
    return h.hexdigest()


def graphify():
    return shutil.which('graphify') or next(
        (str(p) for p in [Path.home() / '.local/bin/graphify'] if p.exists()), None)


def nombre_sql(s):
    return re.sub(r'\(.*', '', s).replace('public.', '').replace('"', '').strip().lower()


def extraer_bd(raiz, programa):
    """Función SQL → tablas, según la última migración que la define."""
    with tempfile.TemporaryDirectory() as d:
        shutil.copytree(raiz / MIGRACIONES, Path(d) / MIGRACIONES)
        # Sin claves en el entorno: la extracción es local y no llama a ninguna IA.
        env = {k: v for k, v in os.environ.items() if not k.endswith('_API_KEY')}
        env['GRAPHIFY_QUERY_LOG_DISABLE'] = '1'
        r = subprocess.run([programa, 'extract', '.', '--code-only'], cwd=d, env=env,
                           capture_output=True, text=True, timeout=300)
        salida = Path(d) / 'graphify-out/graph.json'
        if r.returncode or not salida.exists():
            raise RuntimeError('Graphify falló: ' + (r.stderr or r.stdout)[-600:])
        g = json.loads(leer(salida))
    nodos = {n['id']: n for n in g['nodes']}
    sql = collections.defaultdict(lambda: collections.defaultdict(set))
    for e in g.get('links') or g['edges']:
        if e.get('relation') not in ('reads_from', 'writes_to'):
            continue
        a, b = nodos[e['source']], nodos[e['target']]
        f = a.get('source_file') or e.get('source_file') or ''
        sql[nombre_sql(a['label'])][f.rsplit('/', 1)[-1]].add(nombre_sql(b['label']))
    # «alter table» añade las tablas que ya existían antes de la primera migración.
    conocidas = {t.lower() for p in (raiz / MIGRACIONES).glob('*.sql') for t in re.findall(
        r'(?:create|alter)\s+table\s+(?:if\s+(?:not\s+)?exists\s+)?(?:only\s+)?(?:public\.)?"?([a-z0-9_]+)\b(?!\.)', leer(p), re.I)}
    if not sql:
        raise RuntimeError('Graphify no devolvió ninguna función SQL')
    ultima = {k: v[max(v)] & conocidas for k, v in sorted(sql.items())}
    return {'huella': huella_bd(raiz), 'funciones_sql': {k: sorted(v) for k, v in ultima.items() if v}}


def base_datos(raiz=RAIZ, guardado=GUARDADO, local=LOCAL):
    h = huella_bd(raiz)
    ultimo = None
    for p in (guardado, local / 'base_datos.json'):
        if p.exists():
            d = json.loads(leer(p))
            if d['huella'] == h:
                return d
            ultimo = ultimo or d
    motivo = 'falta Graphify (ver .claude/hooks/session-start.sh)'
    if graphify():
        try:
            d = extraer_bd(raiz, graphify())
            local.mkdir(exist_ok=True)
            (local / 'base_datos.json').write_text(json.dumps(d), encoding='utf-8')
            return d
        except (RuntimeError, subprocess.SubprocessError, OSError) as e:
            motivo = str(e)
    print(f'AVISO: las tablas pueden estar atrasadas: {motivo}', file=sys.stderr)
    return ultimo or {'funciones_sql': {}}


# --- App (se lee directo) -----------------------------------------------------

def area(ruta):
    if re.match(r'lib/(core|design|widgets)/', ruta):
        return 'sistema'
    n = ruta.rsplit('/', 1)[-1]
    return next((a for a, r in REGLAS_AREA if re.search(r, n)), 'sistema')


class Mapa:
    """nodos: id → {area, lineas}. usa/usado: id → {id: {por qué función}}."""

    def __init__(self, raiz=RAIZ, bd=None):
        bd = bd if bd is not None else base_datos(raiz)
        self.raiz, self.nodos = raiz, {}
        self.usa = collections.defaultdict(lambda: collections.defaultdict(set))
        self.usado = collections.defaultdict(lambda: collections.defaultdict(set))
        self.rpc = collections.defaultdict(set)
        self.sin_tablas = set()
        texto = {p.relative_to(raiz).as_posix(): leer(p) for p in sorted((raiz / 'lib').rglob('*.dart'))}
        paquete = re.search(r'^name:\s*(\S+)', leer(raiz / 'pubspec.yaml'), re.M)[1]
        for p, t in texto.items():
            self.nodos[p] = {'area': area(p), 'lineas': t.count('\n')}
        for d in sorted((raiz / 'supabase/functions').iterdir()):
            if d.is_dir() and d.name != '_shared':
                t = '\n'.join(leer(f) for f in sorted(d.rglob('*.ts')) if 'test' not in f.name)
                texto['edge:' + d.name] = t
                self.nodos['edge:' + d.name] = {'area': 'servidor', 'lineas': t.count('\n')}
        for p, t in texto.items():
            for m in re.finditer(r"^\s*(?:import|export|part)\s+(?!of\b)[^;]*;", t if p.startswith('lib/') else '', re.M):
                for u in re.findall(r"'([^']+)'", m[0]):
                    q = 'lib/' + u.split('/', 1)[1] if u.startswith(f'package:{paquete}/') else \
                        os.path.normpath(os.path.join(os.path.dirname(p), u)).replace(os.sep, '/')
                    if q in texto and q != p:
                        self._une(p, q)
            # Muchas pantallas llaman con ayudantes propios (_rpc, _deps.rpc…): también
            # cuenta todo texto que sea el nombre de una función SQL conocida.
            llamadas = set(re.findall(r"rpc(?:<[^(]*>)?\(\s*['\"]([a-z0-9_]+)['\"]", t))
            llamadas |= {x for x in re.findall(r"['\"]([a-z0-9]+_[a-z0-9_]+)['\"]", t) if x in bd['funciones_sql']}
            for f in sorted(llamadas):
                self.rpc[f].add(p)
                tablas = bd['funciones_sql'].get(f)
                if tablas is None:
                    self.sin_tablas.add(f)
                for x in tablas or ():
                    self._une(p, 'tabla:' + x, f)
            for m in re.finditer(r"(storage\s*)?\.from\(\s*['\"]([a-z0-9_]+)['\"]", t):
                if not m[1]:
                    self._une(p, 'tabla:' + m[2])
            for f in re.findall(r"(?:functions\s*\.invoke\(\s*['\"]|/functions/v1/)([a-z0-9_-]+)", t):
                if 'edge:' + f in self.nodos and 'edge:' + f != p:
                    self._une(p, 'edge:' + f)

    def _une(self, a, b, via=None):
        if b.startswith('tabla:'):
            self.nodos.setdefault(b, {'area': 'datos', 'lineas': 0})
        for m, x, y in ((self.usa, a, b), (self.usado, b, a)):
            m[x][y].update([via] if via else [])

    def alcance(self, i):
        vistos, cola = {i}, [i]
        while cola:
            for x in self.usado.get(cola.pop(), {}):
                if x not in vistos:
                    vistos.add(x)
                    cola.append(x)
        return vistos - {i}

    def buscar(self, q):
        q = unicodedata.normalize('NFD', q.lower())
        q = re.sub(r'[\u0300-\u036f]', '', q).strip().replace(' ', '_')
        claves = {q} | {ALIAS[x] for x in (q, q.removesuffix('s'), q.removesuffix('es')) if x in ALIAS}
        ok = lambda s: any(c in s.lower() for c in claves)
        return (sorted((i for i in self.nodos if ok(i)), key=lambda i: (-len(self.usado.get(i, {})), i)),
                sorted(f for f in self.rpc if ok(f)))

    def resolver(self, q):
        exactos = [i for i in self.nodos if q in (i, i.split(':')[-1], i.rsplit('/', 1)[-1],
                                                  i.rsplit('/', 1)[-1].removesuffix('.dart'))]
        if len(exactos) == 1:
            return exactos[0]
        opciones = exactos or self.buscar(q)[0]
        if len(opciones) == 1:
            return opciones[0]
        sys.exit(f'«{q}» no está en el mapa.' if not opciones else
                 f'«{q}» es ambiguo. Opciones:\n  ' + '\n  '.join(opciones[:20]))

    def pruebas(self, i):
        n = i.split(':')[-1].rsplit('/', 1)[-1]
        return sorted(p.relative_to(self.raiz).as_posix() for p in (self.raiz / 'test').rglob('*.dart')
                      if re.search(r'(?<![\w-])' + re.escape(n) + r'(?![\w-])', leer(p)))


# --- Salida -------------------------------------------------------------------

def lista(titulo, filas, tope):
    print(f'\n{titulo} ({len(filas)})')
    for f in filas[:tope]:
        print('  ' + f)
    if len(filas) > tope:
        print(f'  … y {len(filas) - tope} más (--todo)')


def conexiones(m):
    fila = lambda i, v: i + (f'  [{", ".join(sorted(v)[:3])}{"…" if len(v) > 3 else ""}]' if v else '')
    return [fila(i, v) for i, v in sorted(m.items())]


def html(m):
    ids = list(m.nodos)
    pos = {i: k for k, i in enumerate(ids)}
    datos = {'n': [[i.split(':')[-1].rsplit('/', 1)[-1], m.nodos[i]['area'], m.nodos[i]['lineas'],
                    i[4:] if i.startswith('lib/') else ''] for i in ids],
             'e': [[pos[a], pos[b], sorted(v)] for a, d in m.usa.items() for b, v in d.items()]}
    LOCAL.mkdir(exist_ok=True)
    salida = LOCAL / 'mapa.html'
    texto = json.dumps(datos, ensure_ascii=False, separators=(',', ':')).replace('</', '<\\/')
    salida.write_text(leer(AQUI / 'plantilla.html').replace('@@DATA@@', texto), encoding='utf-8')
    print(salida)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('orden', choices=['buscar', 'ver', 'impacto', 'actualizar', 'html'])
    ap.add_argument('que', nargs='?')
    ap.add_argument('--todo', action='store_true', help='no recortar las listas')
    a = ap.parse_args()
    if a.orden == 'actualizar':
        if not graphify():
            sys.exit('Falta Graphify. Ejecuta: CLAUDE_CODE_REMOTE=true .claude/hooks/session-start.sh')
        d = extraer_bd(RAIZ, graphify())
        GUARDADO.write_text(json.dumps(d, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
        print(f'{len(d["funciones_sql"])} funciones SQL guardadas.')
        return
    m = Mapa()
    if a.orden == 'html':
        return html(m)
    if not a.que:
        ap.error('falta qué consultar')
    tope = 10 ** 6 if a.todo else 25
    if a.orden == 'buscar':
        nodos, rpc = m.buscar(a.que)
        lista('Archivos, servicios y tablas', [
            f'{i}  ({AREAS[m.nodos[i]["area"]]}, lo usan {len(m.usado.get(i, {}))})' for i in nodos], tope)
        lista('Funciones SQL', [f'{f}  ← {", ".join(sorted(m.rpc[f]))}' for f in rpc], tope)
        return
    i = m.resolver(a.que)
    n = m.nodos[i]
    print(f'{i}\n{AREAS[n["area"]]}' + (f', {n["lineas"]} líneas' if n['lineas'] else ''))
    if a.orden == 'ver':
        lista('Lo usan', conexiones(m.usado.get(i, {})), tope)
        lista('Usa', conexiones(m.usa.get(i, {})), tope)
        faltan = sorted(f for f in m.sin_tablas if i in m.rpc[f])
        if faltan:
            lista('Funciones SQL sin tablas conocidas: revisarlas a mano', faltan, tope)
    else:
        al = m.alcance(i)
        lista('Lo usan directamente', sorted(m.usado.get(i, {})), tope)
        por = collections.Counter(AREAS[m.nodos[x]['area']] for x in al)
        lista('Alcance total por zona', [f'{k}: {v}' for k, v in por.most_common()], tope)
        print(f'  Total: {len(al)}')
        lista('Pruebas que lo nombran', m.pruebas(i), tope)
    print('\nEs una guía: confirma en el código antes de cambiar.')


if __name__ == '__main__':
    main()
