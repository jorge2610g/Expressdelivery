#!/usr/bin/env python3
"""Crea los seis sonidos fuertes de pedido nuevo (hechos aquí, sin licencias de terceros). Pide numpy y ffmpeg.
Uso: python3 sonidos.py   →  sonidos/*.mp3 (los usa la maqueta) y, con una carpeta como argumento, los .wav para la app."""
import pathlib, subprocess, sys, wave
import numpy as np
G = pathlib.Path(__file__).resolve().parent / 'sonidos'; R = 44100
W = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else None
t = lambda s: np.arange(int(R * s)) / R
sil = lambda s: np.zeros(int(R * s))
def borde(x, ms=6):
    n = int(R * ms / 1000); e = np.ones(len(x)); e[:n] = np.linspace(0, 1, n); e[-n:] = np.linspace(1, 0, n); return x * e
def cuad(f, s, arm=9):  # cuadrada sin armónicos por encima de 10 kHz
    x = t(s); return borde(sum(np.sin(2 * np.pi * f * k * x) / k for k in range(1, arm + 1, 2) if f * k < 10000))
def golpe(f, s, caida=9):  # campana metálica
    x = t(s); return sum(a * np.sin(2 * np.pi * f * m * x) * np.exp(-x * caida * d) for m, a, d in ((1, 1, .6), (2.01, .7, .8), (2.76, .8, 1), (4.1, .45, 1.4), (5.4, .3, 2)))
def barrido(a, b, s):
    x = t(s); f = a + (b - a) * (.5 - .5 * np.cos(2 * np.pi * x / s)); p = 2 * np.pi * np.cumsum(f) / R; return sum(np.sin(k * p) / k for k in (1, 3, 5))
j = np.concatenate
def timbre():
    return j([golpe(1650, .17) for _ in range(9)] + [golpe(1650, .8, 5), sil(.25)])
def telefono():
    x = t(1.1); r = borde(np.sin(2 * np.pi * 1400 * x) + .8 * np.sin(2 * np.pi * 1780 * x) + .5 * np.sin(2 * np.pi * 2800 * x)) * (.35 + .65 * (np.sin(2 * np.pi * 22 * x) > 0)); return j([r, sil(.25), r, sil(.45)])
def bocina():
    b = lambda s: borde(sum(np.sin(2 * np.pi * f * k * t(s)) / k ** .8 for f in (440, 554, 659) for k in range(1, 9)), 12); return j([b(.28), sil(.08), b(.28), sil(.08), b(.95), sil(.45)])
SON = {'alarma': lambda: j([cuad(f, .2) for _ in range(6) for f in (1050, 1500)] + [sil(.3)]), 'sirena': lambda: j([borde(barrido(650, 1750, .62)) for _ in range(4)] + [sil(.2)]),
       'urgente': lambda: j([x for _ in range(3) for x in [cuad(2350, .09), sil(.05)] * 4 + [sil(.22)]] + [sil(.1)]), 'timbre': timbre, 'telefono': telefono, 'bocina': bocina}
G.mkdir(exist_ok=True)
for n, f in SON.items():
    x = f(); x = np.tanh(2.6 * x / np.abs(x).max()); x = x / np.abs(x).max() * .97  # comprimido: lo más fuerte posible sin romperse
    p = (W or G) / f'pedido_{n}.wav'
    with wave.open(str(p), 'wb') as w: w.setparams((1, 2, R, 0, 'NONE', '')); w.writeframes((x * 32767).astype('<i2').tobytes())
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', str(p), '-b:a', '64k', str(G / f'{n}.mp3')], check=True)
    if not W: p.unlink()
    print(n, round(len(x) / R, 2), 's')
