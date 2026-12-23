#!/usr/bin/env python3
"""Crea los seis sonidos de llegada de pedido: largos, musicales y fuertes (hechos aquí, sin licencias de terceros).
Pide numpy y ffmpeg. Uso: python3 sonidos.py → sonidos/*.mp3 (los usan la maqueta, el portal y la app Android)."""
import pathlib, subprocess, wave
import numpy as np
G = pathlib.Path(__file__).resolve().parent / 'sonidos'; R = 44100
azar = np.random.default_rng(7)
hz = lambda n: 440 * 2 ** ((n - 69) / 12)  # nota MIDI


def nota(f, dur, parciales, ataque=.003):
    """Suma de parciales (razón, volumen, segundos hasta apagarse)."""
    x = np.arange(int(R * dur)) / R
    y = sum(a * np.sin(2 * np.pi * f * r * x) * np.exp(-3 * x / d) for r, a, d in parciales if f * r < 15000)
    n = int(R * ataque); y[:n] *= np.linspace(0, 1, n); m = int(R * .03); y[-m:] *= np.linspace(1, 0, m)
    return y


campana = lambda f, d=2.6: nota(f, d, ((.5, .25, 2.2), (1, 1, 2.2), (2, .65, 1.5), (3, .35, 1), (4.2, .28, .7), (5.4, .18, .45)))
marimba = lambda f, d=.9: nota(f, d, ((1, 1, .75), (2, .4, .5), (3.93, .45, .22), (9.2, .22, .07)), .0015)
recepcion = lambda f, d=1.9: nota(f, d, ((1, 1, 1.7), (1.004, .6, 1.7), (2.71, .5, .8), (5.15, .3, .35), (8.2, .15, .12)), .001)
cuerda = lambda f, d=1.1: nota(f, d, tuple((k, 1 / k ** 1.15, 1.1 / k ** .45) for k in range(1, 9)), .004)


def ruido(d, corte):
    y = azar.standard_normal(int(R * d)); y = np.diff(y, prepend=0)
    return y / np.abs(y).max() * np.exp(-3 * np.arange(len(y)) / R / corte)


def pista(total, golpes):
    y = np.zeros(int(R * total))
    for t, x, v in golpes:
        i = int(R * t); x = x[:len(y) - i]; y[i:i + len(x)] += v * x
    return y


def acabado(y, sala=.16):
    # Un poco de sala, y compresión: que suene parejo y lo más fuerte posible sin romperse.
    n = int(R * .7); ir = azar.standard_normal(n) * np.exp(-6 * np.arange(n) / n); ir /= np.sqrt((ir ** 2).sum())
    N = 2 ** int(np.ceil(np.log2(len(y) + n)))
    y = y + sala * np.fft.irfft(np.fft.rfft(y, N) * np.fft.rfft(ir, N), N)[:len(y)]
    y /= np.abs(y).max()
    v = int(R * .02); e = np.sqrt(np.convolve(y ** 2, np.ones(v) / v, 'same')) + 1e-6
    y = y * (np.maximum(e, .06) ** -.42); y /= np.abs(y).max()
    y = np.tanh(1.5 * y); m = int(R * .12); y[-m:] *= np.linspace(1, 0, m)
    return y / np.abs(y).max() * .84


def campanas():  # cuatro campanas que suben y responden, dos veces
    fr = [(0, 84), (.28, 88), (.56, 91), (.84, 96), (1.75, 91), (2.03, 96), (2.31, 100)]
    return pista(9, [(b + t, campana(hz(n)), 1) for b in (0, 4.3) for t, n in fr] + [(b + 2.31, campana(hz(84)), .7) for b in (0, 4.3)])


def marimbas():  # frase alegre y con ritmo
    c = .145; a = [(0, 79), (1, 84), (2, 88), (4, 91), (6, 88), (7, 91), (8, 96), (11, 91), (12, 96)]; b = [(0, 81), (1, 84), (2, 89), (4, 93), (6, 89), (7, 93), (8, 96), (11, 98), (12, 96)]
    g = [(16 * k + t, n) for k, fr in enumerate((a, b, a, b)) for t, n in fr]
    return pista(9.4, [(t * c, marimba(hz(n)), 1) for t, n in g] + [(t * c, marimba(hz(n - 12)), .7) for t, n in g])


def tienda():  # «din-don» de puerta, tres veces
    return pista(8.4, [(b + t, campana(hz(n), 2.4), v) for b in (0, 2.7, 5.4) for t, n, v in ((0, 88, 1), (.62, 84, 1))])


def mostrador():  # campanilla de recepción: cuatro toques y un remate
    return pista(8, [(b + t, recepcion(hz(98)), 1) for b in (0, 3.9) for t in (0, .42, .84, 1.7, 2.12)])


def caja():  # caja registradora y campana de venta
    un = lambda b: [(b, ruido(.09, .05), .5), (b + .11, ruido(.12, .07), .7), (b + .2, recepcion(hz(100), 1.6), 1), (b + .29, recepcion(hz(105), 2), 1)] + [(b + .5 + .055 * k, recepcion(hz(108 + (k * 5) % 7), .25), .28) for k in range(9)] + [(b + 1.35 + .2 * k, campana(hz(n), 1.6), .8) for k, n in enumerate((84, 88, 91))]
    return pista(8.6, un(0) + un(2.8) + un(5.6))


def melodia():  # frase de llegada con acorde final
    fr = [(0, 84), (.18, 88), (.36, 91), (.54, 95), (.9, 93), (1.08, 91), (1.44, 96)]; ac = (72, 79, 84, 88)
    return pista(9.2, [(b + t, cuerda(hz(n)) + .4 * campana(hz(n), 1.1), 1) for b in (0, 3, 6) for t, n in fr] + [(b + 1.44, cuerda(hz(n), 1.5), .45) for b in (0, 3, 6) for n in ac])


SON = {'campanas': campanas, 'marimba': marimbas, 'tienda': tienda, 'mostrador': mostrador, 'caja': caja, 'melodia': melodia}
if __name__ == '__main__':
    G.mkdir(exist_ok=True)
    for n, f in SON.items():
        x = acabado(f()); p = G / f'{n}.wav'
        with wave.open(str(p), 'wb') as w: w.setparams((1, 2, R, 0, 'NONE', '')); w.writeframes((x * 32767).astype('<i2').tobytes())
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', str(p), '-b:a', '80k', str(G / f'{n}.mp3')], check=True)
        p.unlink(); print(n, round(len(x) / R, 2), 's')
