#!/usr/bin/env python3
"""Mapa del código de Express: dónde está algo, quién lo usa y qué puede afectar un cambio.

  python3 scripts/mapa_codigo/mapa.py buscar billetera
  python3 scripts/mapa_codigo/mapa.py ver lib/services/express_service.dart
  python3 scripts/mapa_codigo/mapa.py impacto marketplace_orders
  python3 scripts/mapa_codigo/mapa.py revisar        dice si las tablas guardadas están al día
  python3 scripts/mapa_codigo/mapa.py actualizar     guarda la parte de base de datos
  python3 scripts/mapa_codigo/mapa.py html           página interactiva en .mapa-codigo/

Con --todos se unen Express, el panel y Express Aliados, que comparten base de datos.

Este archivo es igual en los tres repositorios: se cambia en Expressdelivery y se copia.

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
import signal
import subprocess
import sys
import tempfile
import time
import unicodedata
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
AQUI = Path(__file__).resolve().parent
GUARDADO = AQUI / 'base_datos.json'
LOCAL = RAIZ / '.mapa-codigo'
MIGRACIONES = 'supabase/migrations'

CUENTA = 'https://github.com/jorge2610g/'
PROYECTOS = {  # nombre en pubspec.yaml → repositorio y título
    'expressdelivery': ('Expressdelivery', 'Express'),
    'adminexpress': ('Adminexpress', 'Panel de administración'),
    'express_restaurante': ('Express_Restaurante', 'Express Aliados'),
}
# clave: (título, descripción, tipo, archivos). Se usa la primera regla que coincide.
COMUNES = {
    'sistema': ('Base común', 'Arranque, diseño y piezas compartidas', 'base', None),
    'servidor': ('Servicios del servidor', 'Pagos, verificación y avisos en Supabase', 'srv', None),
    'datos': ('Base de datos', 'Tablas que se usan desde el código', 'db', None),
}
AREAS = {
    'expressdelivery': {
        'restaurante': ('Restaurantes', 'Portal del local, menú y pedidos', 'app',
                        r'^(restaurant_|merchant_|marketplace_merchant|marketplace_settle)'),
        'envios': ('Envíos', 'Paquetes de punto a punto', 'app', r'^(shipping|parcel)|shipment'),
        'conductor': ('Conductor', 'Registro, documentos, billetera y suscripción', 'app',
                      r'^(driver|extra_moto|document_|face_|sales_)'),
        'mapas': ('Mapas', 'Rutas, ubicación y calles', 'base', r'map|location|street|coverage|rain|geo|compass|route'),
        'comunica': ('Llamadas y avisos', 'Llamadas por internet y notificaciones', 'base',
                     r'call|push|voice|stream|meeting|notif|avisos|zego|ringtone|sound|audio'),
        'market': ('Market', 'Locales, carrito, pago y seguimiento', 'app',
                   r'^(market|local_store_(page|link)|tracked_market|express_delivery|express_marketplace|delivery_)'),
        'cuenta': ('Cuenta y acceso', 'Ingreso, perfil, WhatsApp y cupones', 'app',
                   r'auth|account|profile|whatsapp|saved_addr|phone|startup_perm|benefit|coupon|session|login|password'),
        'viajes': ('Viajes y pasajero', 'Inicio, pedir viaje, ofertas y viaje activo', 'app',
                   r'passenger|trip|ride|video_style|connected|fare|offer|fixed_dispatch|mode_chooser|journey|boarding|schedule|service'),
    },
    'adminexpress': {
        'equipo': ('Equipo y reportes', 'Operadores, socios, auditoría y reportes', 'app',
                   r'operator|partner|report|audit|ranking|dispatch_history'),
        'dinero': ('Dinero', 'Saldos, retiros, deudas y pagos', 'app', r'money|wallet|debt|payout|withdraw|qr_code'),
        'conductor': ('Conductores', 'Documentos, verificación, niveles y solicitudes', 'app',
                      r'driver|document|face_|kyc|identity|auto_approval'),
        'locales': ('Restaurantes y Market', 'Locales, pedidos y cortes', 'app',
                    r'market|store[s_]|restaurant|delivery|order_accounts|cut_controls|business_hours'),
        'precios': ('Servicios y precios', 'Tarifas, servicios, adicionales y lluvia', 'app',
                    r'pricing|fare|rain|extras|cancellation_fee|service'),
        'ciudades': ('Ciudades y zonas', 'Cobertura, países y mapas de zonas', 'app',
                     r'cities|zone|coverage|polygon|country'),
        'promos': ('Promociones y avisos', 'Beneficios, cupones, banners y notificaciones', 'app',
                   r'benefit|promo|coupon|banner|noti|push|landing|sales|free_trip|avisos'),
        'personas': ('Clientes y soporte', 'Personas, alertas y atención', 'app',
                     r'people|customer|person|passenger|support|alerts'),
    },
    'express_restaurante': {
        'envios': ('Envíos', 'Empresas de envíos', 'app', r'^shipping'),
        'repartidor': ('Repartidor', 'Solicitar repartidor y seguirlo', 'app', r'courier'),
        'dinero': ('Dinero', 'Balance, pagos y cortes', 'app', r'settlement|payout|payments'),
        'pedidos': ('Pedidos e impresión', 'Alarma, chat, boleta e impresora', 'app',
                    r'order|alarm|receipt|print|merchant_page|push|chat'),
        'local': ('Local y productos', 'Portal, menú, perfil y registro', 'app',
                  r'restaurant|merchant|business_hours|local_store'),
    },
}
JUNTOS = {
    'expressdelivery': ('Express', 'App y web de pasajeros y conductores', 'app', None),
    'adminexpress': ('Panel de administración', 'Web y app del administrador', 'app', None),
    'express_restaurante': ('Express Aliados', 'App de los comercios', 'app', None),
}
ALIAS = {
    'billetera': 'wallet', 'pedido': 'order', 'conductor': 'driver', 'pasajero': 'passenger',
    'viaje': 'trip', 'restaurante': 'restaurant', 'comercio': 'merchant', 'mapa': 'map',
    'llamada': 'call', 'cupon': 'coupon', 'envio': 'shipping', 'cuenta': 'account',
    'perfil': 'profile', 'pago': 'pay', 'aviso': 'push', 'documento': 'document', 'foto': 'photo',
    'ubicacion': 'location', 'recibo': 'receipt', 'usuario': 'user', 'retiro': 'withdraw',
    'oferta': 'offer', 'suscripcion': 'subscription', 'tarifa': 'fare', 'direccion': 'address',
    'horario': 'hours', 'producto': 'product', 'tienda': 'store', 'devolucion': 'refund', 'corte': 'settlement',
    'repartidor': 'courier', 'zona': 'zone', 'lluvia': 'rain', 'soporte': 'support', 'cancelacion': 'cancel',
}


def leer(p):
    return Path(p).read_text(encoding='utf-8', errors='replace')


# --- Base de datos (Graphify) -------------------------------------------------

def nombre(raiz):
    return re.search(r'^name:\s*(\S+)', leer(raiz / 'pubspec.yaml'), re.M)[1]


def descargar(clave, local=LOCAL):
    """Copia de solo lectura de otro repositorio de Express, renovada cada hora."""
    repo = PROYECTOS[clave][0]
    destino, marca = local / 'repos' / repo, local / 'repos' / (repo + '.hora')
    if destino.exists() and marca.exists() and time.time() - marca.stat().st_mtime < 3600:
        return destino
    nuevo = destino.with_name(repo + '.nuevo')
    shutil.rmtree(nuevo, ignore_errors=True)
    nuevo.parent.mkdir(parents=True, exist_ok=True)
    try:
        for orden in (['clone', '-q', '--depth', '1', '--filter=blob:none', '--sparse', CUENTA + repo, str(nuevo)],
                      ['-C', str(nuevo), 'sparse-checkout', 'set', 'lib', 'supabase/functions', MIGRACIONES]):
            subprocess.run(['git', *orden], check=True, capture_output=True, text=True, timeout=120,
                           env={**os.environ, 'GIT_TERMINAL_PROMPT': '0'})
    except (subprocess.SubprocessError, OSError) as e:
        shutil.rmtree(nuevo, ignore_errors=True)
        motivo = (getattr(e, 'stderr', '') or str(e)).strip()[-200:]
        if not destino.exists():
            sys.exit(f'No se pudo leer {repo}: {motivo}')
        print(f'AVISO: {repo} puede estar atrasado: {motivo}', file=sys.stderr)
        return destino
    shutil.rmtree(destino, ignore_errors=True)
    nuevo.rename(destino)
    marca.touch()
    return destino


def migraciones(raices):
    return [f for r in raices for f in sorted((r / MIGRACIONES).glob('*.sql'))]


def huella_bd(raices):
    h = hashlib.sha256()
    for f in migraciones(raices):
        h.update(f.name.encode() + b'\0' + f.read_bytes() + b'\0')
    return h.hexdigest()


def graphify():
    return shutil.which('graphify') or next(
        (str(p) for p in [Path.home() / '.local/bin/graphify'] if p.exists()), None)


def nombre_sql(s):
    return re.sub(r'\(.*', '', s).replace('public.', '').replace('"', '').strip().lower()


def extraer_bd(raices, programa):
    """Función SQL → tablas, según la última migración que la define."""
    with tempfile.TemporaryDirectory() as d:
        (Path(d) / MIGRACIONES).mkdir(parents=True)
        for f in migraciones(raices):
            destino = Path(d) / MIGRACIONES / f.name
            if destino.exists():  # mismo nombre en dos repositorios
                destino = destino.with_name(f'{f.stem}_{f.parents[2].name}.sql')
            shutil.copy(f, destino)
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
    conocidas = {t.lower() for p in migraciones(raices) for t in re.findall(
        r'(?:create|alter)\s+table\s+(?:if\s+(?:not\s+)?exists\s+)?(?:only\s+)?(?:public\.)?"?([a-z0-9_]+)\b(?!\.)', leer(p), re.I)}
    if not sql:
        raise RuntimeError('Graphify no devolvió ninguna función SQL')
    ultima = {k: v[max(v)] & conocidas for k, v in sorted(sql.items())}
    return {'huella': huella_bd(raices), 'funciones_sql': {k: sorted(v) for k, v in ultima.items() if v}}


def al_dia(raices, guardado=GUARDADO):
    return guardado.exists() and json.loads(leer(guardado))['huella'] == huella_bd(raices)


def base_datos(raices=(RAIZ,), guardado=GUARDADO, local=LOCAL):
    h = huella_bd(raices)
    cache = local / f'base_datos_{len(raices)}.json'
    leidos = [json.loads(leer(p)) for p in (guardado, cache) if p.exists()]
    for d in leidos:
        if d['huella'] == h:
            return d
    base = leidos[0] if leidos else {'funciones_sql': {}}
    motivo = 'falta Graphify (ver .claude/hooks/session-start.sh)'
    if graphify():
        try:
            d = extraer_bd(raices, graphify())
            if len(raices) == 1 and nombre(raices[0]) != 'expressdelivery':
                # La mayoría de las funciones vienen de Expressdelivery: se conservan.
                d = {**base, **d, 'funciones_sql': {**base['funciones_sql'], **d['funciones_sql']}}
            local.mkdir(exist_ok=True)
            cache.write_text(json.dumps(d), encoding='utf-8')
            return d
        except (RuntimeError, subprocess.SubprocessError, OSError) as e:
            motivo = str(e)
    print(f'AVISO: las tablas pueden estar atrasadas: {motivo}', file=sys.stderr)
    return base


# --- App (se lee directo) -----------------------------------------------------

def area(ruta, reglas):
    if re.match(r'lib/(core|design|widgets)/', ruta):
        return 'sistema'
    n = ruta.rsplit('/', 1)[-1]
    return next((a for a, x in reglas.items() if re.search(x[3], n)), 'sistema')


class Mapa:
    """nodos: id → {area, lineas}. usa/usado: id → {id: {por qué función}}."""

    def __init__(self, raices=(RAIZ,), bd=None):
        bd = bd if bd is not None else base_datos(raices)
        self.raices, self.nodos, texto = raices, {}, {}
        self.usa = collections.defaultdict(lambda: collections.defaultdict(set))
        self.usado = collections.defaultdict(lambda: collections.defaultdict(set))
        self.rpc = collections.defaultdict(set)
        self.sin_tablas = set()
        nombres = [nombre(r) for r in raices]
        reglas = AREAS.get(nombres[0], AREAS['expressdelivery'])
        self.areas = {**(reglas if len(raices) == 1 else JUNTOS), **COMUNES}
        prefijos = {}
        for raiz, n in zip(raices, nombres):
            pre = '' if len(raices) == 1 else PROYECTOS[n][0] + '/'
            prefijos[pre] = n
            for p in sorted((raiz / 'lib').rglob('*.dart')):
                ruta = p.relative_to(raiz).as_posix()
                t = texto[pre + ruta] = leer(p)
                self.nodos[pre + ruta] = {'area': n if pre else area(ruta, reglas), 'lineas': t.count('\n')}
            for d in sorted((raiz / 'supabase/functions').glob('*/')):
                if d.name != '_shared':
                    t = '\n'.join(leer(f) for f in sorted(d.rglob('*.ts')) if 'test' not in f.name)
                    texto['edge:' + d.name] = t
                    self.nodos['edge:' + d.name] = {'area': 'servidor', 'lineas': t.count('\n')}
        ajenos = bd.get('edge_functions', {})  # servicios que viven en Expressdelivery
        for p, t in texto.items():
            for m in re.finditer(r"^\s*(?:import|export|part)\s+(?!of\b)[^;]*;", '' if p.startswith('edge:') else t, re.M):
                for u in re.findall(r"'([^']+)'", m[0]):
                    pre = p[:p.index('lib/')]
                    q = pre + 'lib/' + u.split('/', 1)[1] if u.startswith(f'package:{prefijos[pre]}/') else \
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
                if 'edge:' + f not in self.nodos and f in ajenos:
                    self.nodos['edge:' + f] = {'area': 'servidor', 'lineas': 0}
                    for x in ajenos[f]:
                        self._une('edge:' + f, 'tabla:' + x)
                if 'edge:' + f in self.nodos and 'edge:' + f != p:
                    self._une(p, 'edge:' + f)

    def _une(self, a, b, via=None):
        if b.startswith('tabla:'):
            self.nodos.setdefault(b, {'area': 'datos', 'lineas': 0})
        for m, x, y in ((self.usa, a, b), (self.usado, b, a)):
            m[x][y].update([via] if via else [])

    def titulo(self, i):
        return self.areas[self.nodos[i]['area']][0]

    def servicios(self):
        return {i[5:]: sorted(x[6:] for x in self.usa.get(i, {}) if x.startswith('tabla:'))
                for i in sorted(self.nodos) if i.startswith('edge:')}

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
        return sorted(p.relative_to(self.raices[0]).as_posix() for p in (self.raices[0] / 'test').rglob('*.dart')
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


def datos_html(m, titulo):
    ids = list(m.nodos)
    pos = {i: k for k, i in enumerate(ids)}
    hay = {n['area'] for n in m.nodos.values()}
    return {'t': titulo, 'z': {k: v[:3] for k, v in m.areas.items() if k in hay},
            'n': [[i.split(':')[-1].rsplit('/', 1)[-1], m.nodos[i]['area'], m.nodos[i]['lineas'],
                   i if '.dart' in i else ''] for i in ids],
            'e': [[pos[a], pos[b], sorted(v)] for a, d in m.usa.items() for b, v in d.items()]}


def html(m):
    mapas = [datos_html(m, 'Los tres juntos' if len(m.raices) > 1 else PROYECTOS[nombre(m.raices[0])][1])]
    if len(m.raices) > 1:
        bd = {**base_datos(m.raices), 'edge_functions': m.servicios()}
        por = {nombre(r): r for r in m.raices}
        mapas += [datos_html(Mapa((por[n],), bd), PROYECTOS[n][1]) for n in PROYECTOS]
    LOCAL.mkdir(exist_ok=True)
    salida = LOCAL / 'mapa.html'
    texto = json.dumps(mapas, ensure_ascii=False, separators=(',', ':')).replace('</', '<\\/')
    salida.write_text(leer(AQUI / 'plantilla.html').replace('@@DATA@@', texto), encoding='utf-8')
    print(salida)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('orden', choices=['buscar', 'ver', 'impacto', 'revisar', 'actualizar', 'html'])
    ap.add_argument('que', nargs='?')
    ap.add_argument('--todo', action='store_true', help='no recortar las listas')
    ap.add_argument('--todos', action='store_true', help='unir Express, el panel y Express Aliados')
    a = ap.parse_args()
    propio = nombre(RAIZ)
    if a.orden == 'actualizar':
        if not graphify():
            sys.exit('Falta Graphify. Ejecuta: CLAUDE_CODE_REMOTE=true .claude/hooks/session-start.sh')
        d = extraer_bd((RAIZ,), graphify()) if propio == 'expressdelivery' else None
        if d is None:
            express = descargar('expressdelivery')
            d = extraer_bd((express, RAIZ), graphify())
            d['edge_functions'] = Mapa((express,), d).servicios()
            d['huella'] = huella_bd((RAIZ,))
        GUARDADO.write_text(json.dumps(d, ensure_ascii=False, indent=1) + '\n', encoding='utf-8')
        print(f'{len(d["funciones_sql"])} funciones SQL guardadas.')
        return
    if a.orden == 'revisar':
        if not al_dia((RAIZ,)):
            sys.exit('El mapa está atrasado: hay migraciones sin guardar. Ejecuta: mapa.py actualizar')
        print('Las tablas guardadas están al día con las migraciones de este repositorio.')
        return
    m = Mapa((RAIZ, *(descargar(n) for n in PROYECTOS if n != propio)) if a.todos else (RAIZ,))
    if a.orden == 'html':
        return html(m)
    if not a.que:
        ap.error('falta qué consultar')
    tope = 10 ** 6 if a.todo else 25
    if a.orden == 'buscar':
        nodos, rpc = m.buscar(a.que)
        lista('Archivos, servicios y tablas', [
            f'{i}  ({m.titulo(i)}, lo usan {len(m.usado.get(i, {}))})' for i in nodos], tope)
        lista('Funciones SQL', [f'{f}  ← {", ".join(sorted(m.rpc[f]))}' for f in rpc], tope)
        if not nodos and not rpc:
            print('\nQue no salga no prueba que no exista: prueba en inglés, con --todos o con grep.')
        return
    i = m.resolver(a.que)
    n = m.nodos[i]
    print(f'{i}\n{m.titulo(i)}' + (f', {n["lineas"]} líneas' if n['lineas'] else ''))
    if a.orden == 'ver':
        lista('Lo usan', conexiones(m.usado.get(i, {})), tope)
        lista('Usa', conexiones(m.usa.get(i, {})), tope)
        faltan = sorted(f for f in m.sin_tablas if i in m.rpc[f])
        if faltan:
            lista('Funciones SQL sin tablas conocidas: revisarlas a mano', faltan, tope)
    else:
        al = m.alcance(i)
        lista('Lo usan directamente', sorted(m.usado.get(i, {})), tope)
        por = collections.Counter(m.titulo(x) for x in al)
        lista('Alcance total por zona', [f'{k}: {v}' for k, v in por.most_common()], tope)
        print(f'  Total: {len(al)}')
        lista('Pruebas que lo nombran', m.pruebas(i), tope)
    if not a.todos and i.split(':')[0] in ('tabla', 'edge'):
        print('\nLos otros repositorios también pueden usarlo: repite con --todos.')
    print('\nEs una guía: confirma en el código antes de cambiar.')


if __name__ == '__main__':
    if hasattr(signal, 'SIGPIPE'):
        signal.signal(signal.SIGPIPE, signal.SIG_DFL)  # permite `| head`
    main()
