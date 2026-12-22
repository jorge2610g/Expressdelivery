"""Pinta el mapa de calor de ejemplo (img/calor.webp y calor_suave.webp). Solo hace falta correrlo si cambia el dibujo.

Cada viaje o solicitud reciente suma una mancha difusa; donde se juntan muchas, el color sube de verde a amarillo, naranja y rojo.
Coordenadas en px del mapa de modelos.py (0.36 px por metro), con el conductor en el centro.
"""
import os, random
from PIL import Image
W, H = 640, 1000
Q = 4            # se calcula a un cuarto y se agranda suave
RAMP = [(0, (52, 199, 89), 0), (.14, (52, 199, 89), 70), (.34, (250, 214, 30), 135), (.6, (251, 133, 22), 175), (.85, (229, 40, 35), 205), (1, (200, 20, 30), 220)]
def color(t):
    t = min(1, t)
    for (a, ca, aa), (b, cb, ab) in zip(RAMP, RAMP[1:]):
        if t <= b:
            f = (t - a) / (b - a); return tuple(round(x + (y - x) * f) for x, y in zip(ca, cb)) + (round(aa + (ab - aa) * f),)
# (x, y, ancho, alto, viajes): barrios con más o menos movimiento, alargados como las avenidas
BARRIOS = [(96, -196, 26, 54, 30), (70, -120, 20, 26, 9), (-104, -62, 40, 20, 14), (-150, -10, 16, 22, 5), (10, 112, 52, 14, 8), (-60, 190, 18, 18, 4), (150, 40, 14, 26, 4), (-120, -270, 24, 20, 5), (120, 250, 30, 20, 6)]
def paint(name, k, peak):
    rnd = random.Random(7); w, h = W // Q, H // Q; g = [[0.0] * w for _ in range(h)]
    pts = [(rnd.gauss(x, sx), rnd.gauss(y, sy)) for x, y, sx, sy, n in BARRIOS for _ in range(max(1, round(n * k)))]
    s = 25 / Q
    for px, py in pts:
        cx, cy = (px + W / 2) / Q, (py + H / 2) / Q; r = int(s * 3.2)
        for y in range(max(0, int(cy) - r), min(h, int(cy) + r + 1)):
            for x in range(max(0, int(cx) - r), min(w, int(cx) + r + 1)):
                g[y][x] += 2.718281828 ** (-((x - cx) ** 2 + (y - cy) ** 2) / (2 * s * s))
    m = max(map(max, g)); im = Image.new('RGBA', (w, h)); im.putdata([color(v / m * peak) for row in g for v in row])
    im = im.resize((W, H), Image.BICUBIC); im.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'img', name + '.webp'), quality=82, method=6); print(name, m)
paint('calor', 1, 1.15)
paint('calor_suave', .35, .42)
