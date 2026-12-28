"""Звуки боя, синтезированные с нуля. Пишет assets/audio/*.wav (22 кГц, моно)."""
import os, wave
import numpy as np
A = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/audio'); SR = 22050


def t(d): return np.arange(int(SR * d)) / SR
def noise(d, lo, hi, s):
    n = int(SR * d); f = np.fft.rfftfreq(n, 1 / SR); x = np.fft.rfft(np.random.default_rng(s).normal(size=n))
    v = np.fft.irfft(x / (1 + (lo / np.maximum(f, 1)) ** 6) / (1 + (f / hi) ** 6), n); return v / np.abs(v).max()
def env(d, a, k): x = t(d); return np.minimum(1, x / a) * np.exp(-x * k)
def tone(d, f, k, part=((1, 1),)): x = t(d); return sum(a * np.sin(2 * np.pi * f * m * x) * np.exp(-x * k * m ** .5) for m, a in part)
def save(n, x, g=.8):
    x = x / np.abs(x).max() * g; x[-200:] *= np.linspace(1, 0, 200)
    with wave.open(f'{A}/{n}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(np.int16(x * 32767).tobytes())


for i, f in enumerate((1250, 1510, 1780)): save(f'clash_{i}', tone(.35, f, 13, ((1, 1), (1.51, .7), (2.32, .6), (3.17, .4), (4.4, .25))) + noise(.35, 2500, 9000, i) * env(.35, .001, 60) * 1.4, .5)
for i in range(2): save(f'arrow_{i}', noise(.28, 900 + 500 * i, 4200, 10 + i) * env(.28, .03, 16) + tone(.28, 190 + 30 * i, 30) * .8, .35)
for i in range(2): save(f'hit_{i}', noise(.2, 90, 900, 20 + i) * env(.2, .001, 28) + tone(.2, 120 - 20 * i, 25), .6)
for i in range(2): save(f'block_{i}', noise(.18, 250, 1700, 30 + i) * env(.18, .001, 34) + tone(.18, 330 + 70 * i, 30, ((1, 1), (2.7, .5))), .55)
for i in range(2):
    d = .38; x = t(d); f = (210 - 40 * i) * (1 - .35 * x / d); save(f'fall_{i}', (np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * .3 + noise(d, 150, 1100, 40 + i)) * env(d, .02, 11) + np.pad(noise(.2, 50, 400, 50) * env(.2, .001, 25), (int(SR * .16), 999))[:len(x)], .45)
d = 1.9; x = t(d); f = 146 * (1 + .012 * np.sin(2 * np.pi * 5 * x)) * (1 - .06 * np.exp(-x * 9)); p = 2 * np.pi * np.cumsum(f) / SR
save('horn_0', sum(np.sin(p * m) / m ** 1.1 for m in range(1, 9)) * np.minimum(1, x / .12) * np.clip((d - x) / .5, 0, 1), .55)
r = np.random.default_rng(6); c = noise(2.2, 100, 700, 60) * .35
for _ in range(60): i = r.integers(0, len(c) - 400); c[i:i + 300] += noise(300 / SR + 1e-6, 800, 6000, int(i))[:300] * np.exp(-np.arange(300) / 50) * r.uniform(.3, 1)
save('fire_0', c * np.clip(t(2.2) * 4, 0, 1) * np.clip((2.2 - t(2.2)) * 1.5, 0, 1), .5)
save('slam_0', tone(.8, 52, 6, ((1, 1), (1.6, .5))) + noise(.8, 40, 500, 70) * env(.8, .002, 8), .85)
save('tap_0', tone(.09, 640, 55, ((1, 1), (2, .3))), .3); save('order_0', np.concatenate([tone(.09, 520, 30), tone(.16, 780, 22)]), .3)
save('splash_0', noise(.7, 400, 5000, 80) * env(.7, .05, 6), .45)
def chord(seq, d): return np.concatenate([sum(tone(d, f, 2.6, ((1, 1), (2, .45), (3, .2), (4, .1))) for f in fs) for fs in seq])
save('win_0', chord([(293.7,), (370, 293.7), (440, 293.7), (587.3, 440, 293.7)], .3) if False else np.concatenate([chord([(293.7,), (370,), (440,)], .2), chord([(587.3, 440, 370, 293.7)], 1.6)]), .55)
save('lose_0', np.concatenate([chord([(293.7, 233), (261.6, 220)], .5), chord([(220, 174.6, 146.8)], 1.8)]), .5)
