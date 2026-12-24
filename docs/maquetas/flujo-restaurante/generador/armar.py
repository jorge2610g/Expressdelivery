#!/usr/bin/env python3
"""Arma proyecto/index.html con estilos, datos, pantallas, letra e iconos dentro.
Uso: python3 -I docs/maquetas/flujo-restaurante/generador/armar.py"""
import base64, json, pathlib
G = pathlib.Path(__file__).resolve().parent
b = lambda n: base64.b64encode((G / 'fuentes' / n).read_bytes()).decode()
caras = ''.join(f"@font-face{{font-family:RobotoE;font-weight:{w};src:url(data:font/woff2;base64,{b(f'roboto-{w}.woff2')}) format('woff2')}}" for w in (400, 500, 700, 900))
caras += f"@font-face{{font-family:IconosE;src:url(data:font/woff2;base64,{b('iconos.woff2')}) format('woff2')}}"
son = json.dumps({p.stem: base64.b64encode(p.read_bytes()).decode() for p in sorted((G / 'sonidos').glob('*.mp3'))})
js = '\n'.join((G / n).read_text() for n in ('piezas.js', 'datos.js', 'pantallas_a.js', 'pantallas_b.js', 'pantallas_c.js', 'ventanas.js', 'envios.js', 'marco.js'))
assert '</script' not in js
html = f'''<!DOCTYPE html>
<html lang="es"><head><meta charset="utf-8"><title>Express · Maqueta de restaurante</title>
<meta name="claude:search" content="Maqueta completa del panel de comercios de Express, con la vista web y la del teléfono en una sola. Se recorre todo: acceso, inicio, pedidos, productos, categorías, horarios, balance, pagos, reportes, reseñas, perfil, soporte y solicitud de repartidor, con sus ventanas y botones. Lo que se toca en una vista cambia en la otra.">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
{caras}
{(G / 'estilos.css').read_text()}</style></head><body>
<div id="marco"></div>
<script>
{{
const IC={(G / 'fuentes' / 'iconos.json').read_text().strip()};
const SON={son};
{js}
}}
</script></body></html>
'''
(G.parent / 'proyecto' / 'index.html').write_text(html)
print('proyecto/index.html', len(html) // 1024, 'KB')
