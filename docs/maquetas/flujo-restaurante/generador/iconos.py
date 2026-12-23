#!/usr/bin/env python3
"""Rehace fuentes/ (solo si se usa un icono nuevo). Pide fonttools y brotli, y la carpeta de Flutter.
Uso: python3 iconos.py /ruta/flutter"""
import json, pathlib, re, subprocess, sys
G = pathlib.Path(__file__).resolve().parent; F = pathlib.Path(sys.argv[1])
M = F / 'bin/cache/artifacts/material_fonts'
todos = dict(re.findall(r'static const IconData (\w+) =\s*IconData\(\s*0x([0-9a-f]+)', (F / 'packages/flutter/lib/src/material/icons.dart').read_text()))
js = ''.join(p.read_text() for p in G.glob('*.js'))
usa = {n: int(todos[n], 16) for n in sorted(set(re.findall(r"'([a-z0-9_]+)'", js))) if n in todos}
falta = [n for n in re.findall(r"ic\('([a-z0-9_]+)'", js) if n not in todos]
assert not falta, falta
(G / 'fuentes/iconos.json').write_text(json.dumps(usa, separators=(',', ':')) + '\n')
sub = lambda src, out, u: subprocess.run([sys.executable, '-m', 'fontTools.subset', str(src), f'--unicodes={u}', '--flavor=woff2', f'--output-file={G / "fuentes" / out}'], check=True)
sub(M / 'MaterialIcons-Regular.otf', 'iconos.woff2', ','.join(f'{c:x}' for c in usa.values()))
for w, n in ((400, 'Regular'), (500, 'Medium'), (700, 'Bold'), (900, 'Black')):
    sub(M / f'Roboto-{n}.ttf', f'roboto-{w}.woff2', '20-7e,a0-ff,2013,2014,2018-201d,2022,2026,203a,2192,2605,2713,d7')
print(len(usa), 'iconos')
