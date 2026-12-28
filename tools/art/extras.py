"""Шумовая текстура и звук моря, синтезированный с нуля."""
import os, subprocess, wave
import numpy as np
from PIL import Image
A = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets')


def fft_noise(n, lo, hi, seed, axis=0):
    r = np.random.default_rng(seed); f = np.fft.fft2(r.normal(size=(n, n)))
    q = np.hypot(*np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n))
    v = np.fft.ifft2(f * ((q >= lo) & (q <= hi)) / np.maximum(q, 1) ** 1.3).real
    return np.argsort(np.argsort(v.ravel())).reshape(n, n) / n ** 2 * .5 + .25 + np.clip((v / v.std()) * .06, -.25, .25)


n = 256
Image.fromarray(np.uint8(np.clip(np.stack([fft_noise(n, 1, 9, 1), fft_noise(n, 2, 14, 2), fft_noise(n, 4, 40, 3)], -1), 0, 1) * 255)).save(f'{A}/maps/noise.png')

sr, T = 32000, 24; N = sr * T; t = np.arange(N) / sr; r = np.random.default_rng(4)
fr = np.fft.rfftfreq(N, 1 / sr)


def band(lo, hi, p, seed):
    s = np.fft.rfft(np.random.default_rng(seed).normal(size=N)); g = 1 / (1 + (lo / np.maximum(fr, 1)) ** 4) / (1 + (fr / hi) ** 4) / np.maximum(fr, 20) ** p
    v = np.fft.irfft(s * g, N); return v / v.std()


out = []
for ch in (0, 1):                      # все огибающие имеют период, кратный T, - петля без шва
    env = lambda k, ph: (.5 + .5 * np.sin(2 * np.pi * k * t / T + ph)) ** 2.4
    x = .30 * band(60, 420, .5, 10 + ch) * (.35 + env(3, ch * .5)) + .16 * band(500, 3800, .5, 20 + ch) * env(3, -.7 + ch * .5) \
        + .10 * band(900, 6000, .4, 30 + ch) * env(4, 1.5 + ch) + .10 * band(180, 700, .6, 40 + ch) * (.6 + .4 * np.sin(2 * np.pi * t / T * 2 + ch))
    out.append(x)
out = np.array(out)


def gull(t0, f0, amp, pan):            # крик чайки: нисходящие слоги
    for k in range(4):
        L = .22; m = int(L * sr); u = np.arange(m) / m; f = f0 * (1 + .35 * np.sin(np.pi * u ** .6)) * (1 - .06 * k)
        ph = 2 * np.pi * np.cumsum(f) / sr; s = (np.sin(ph) + .45 * np.sin(2 * ph) + .2 * np.sin(3 * ph)) * np.sin(np.pi * u) ** 1.5 * amp * (1 - .15 * k)
        i = int((t0 + k * .33) * sr); out[0, i:i + m] += s * (1 - pan); out[1, i:i + m] += s * pan


gull(5.2, 1150, .10, .3); gull(14.6, 1300, .07, .75); gull(16.1, 1080, .05, .6)
out *= .7 / np.abs(out).max()
with wave.open('/tmp/sea.wav', 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(sr); w.writeframes(np.int16(out.T * 32767).tobytes())
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', '/tmp/sea.wav', '-c:a', 'libvorbis', '-q:a', '3', f'{A}/audio/sea.ogg'], check=True)
