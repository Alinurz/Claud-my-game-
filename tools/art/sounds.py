"""Звуки боя, синтезированные с нуля. Пишет assets/audio/*.wav (32 кГц, моно).

Ни один частый звук не должен иметь чистого тона: он быстро надоедает («пинг»). Металл собирается из десятков
несозвучных коротких призвуков, дерево и тела - из глухих ударов, голоса - из формант.
"""
import os, wave
import numpy as np
A = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/audio'); SR = 32000


def t(d): return np.arange(int(SR * d)) / SR
def noise(d, lo, hi, s):
    n = int(SR * d); f = np.fft.rfftfreq(n, 1 / SR); x = np.fft.rfft(np.random.default_rng(s).normal(size=n))
    v = np.fft.irfft(x / (1 + (lo / np.maximum(f, 1)) ** 6) / (1 + (f / hi) ** 6), n); return v / np.abs(v).max()
def env(d, a, k): x = t(d); return np.minimum(1, x / a) * np.exp(-x * k)
def mix(d, *parts):
    """Складывает куски: (сдвиг в секундах, громкость, звук)."""
    out = np.zeros(int(SR * d))
    for at, g, x in parts:
        i = int(at * SR); x = x[:max(0, len(out) - i)]; out[i:i + len(x)] += x * g
    return out
def save(n, x, g=.8):
    x = x / np.abs(x).max() * g; x[-300:] *= np.linspace(1, 0, 300)
    with wave.open(f'{A}/{n}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(np.int16(x * 32767).tobytes())


def modes(d, lo, hi, n, k0, k1, s):
    """Пучок несозвучных призвуков, каждый гаснет по-своему."""
    r = np.random.default_rng(s); x = t(d); out = np.zeros(len(x))
    for f in np.exp(r.uniform(np.log(lo), np.log(hi), n)):
        out += r.uniform(.3, 1) * (lo / f) ** .35 * np.sin(2 * np.pi * f * x + r.uniform(0, 6.28)) * np.exp(-x * r.uniform(k0, k1))
    return out / np.abs(out).max()
def steel(s, d=.3): return mix(d, (0, 1, modes(d, 1150, 8500, 52, 24, 95, s)), (0, 1.0, noise(d, 1800, 9000, s + 1) * env(d, .0008, 70)), (0, .35, thud(150, d, s + 2)))
def thud(f, d, s): x = t(d); return np.sin(2 * np.pi * np.cumsum(f * (1 + 1.4 * np.exp(-x * 60))) / SR) * np.exp(-x * 32) + noise(d, 60, 700, s) * env(d, .001, 40) * .8
def wood(s, d=.22): return mix(d, (0, 1, modes(d, 130, 900, 14, 40, 85, s)), (0, .7, thud(95, d, s + 1)), (0, .35, noise(d, 700, 3200, s + 2) * env(d, .0006, 110)))
def swish(s, d=.24, lo=500, hi=3000): x = t(d); return noise(d, lo, hi, s) * np.sin(np.pi * x / d) ** 3
def scrape(s, d=.22): return noise(d, 2200, 7500, s) * env(d, .03, 18) * (1 + .5 * np.sin(2 * np.pi * 75 * t(d)))
def voice(f0, f1, d, s, form=((640, 1), (1150, .6), (2500, .25)), rough=.5):
    """Короткий выкрик: хриплый голосовой источник через три форманты."""
    r = np.random.default_rng(s); x = t(d); f = f0 + (f1 - f0) * (x / d) ** .8; jit = np.interp(x, np.linspace(0, d, 40), r.normal(0, .035, 40)); p = np.cumsum(f * (1 + jit)) / SR
    src = 2 * (p % 1) - 1 + rough * noise(d, 200, 5000, s + 3); F = np.fft.rfft(src); q = np.fft.rfftfreq(len(x), 1 / SR)
    v = np.fft.irfft(F * sum(g / (1 + ((q - c) / (90 + c * .06)) ** 2) for c, g in form), len(x))
    return v / np.abs(v).max() * np.clip(x / .025, 0, 1) * np.clip((d - x) / (d * .55), 0, 1)


if __name__ == '__main__':
    for i in range(6): save(f'clash_{i}', mix(.34, (.02, 1, steel(100 + i * 9)), (0, .25, swish(i, .12)), (.05 + .02 * (i % 3), .4 if i % 2 else 0, scrape(200 + i))), .5)
    for i in range(4): save(f'block_{i}', mix(.24, (0, 1, wood(300 + i * 5)), (0, .18 * (i % 2), steel(340 + i, .2))), .55)
    for i in range(4): save(f'hit_{i}', mix(.24, (0, .5, swish(400 + i, .1)), (.05, 1, thud(82 + 9 * i, .18, 410 + i)), (.05, .9, noise(.12, 450, 2300, 420 + i) * env(.12, .002, 45))), .6)
    for i in range(4): save(f'arrow_{i}', mix(.3, (0, 1, swish(500 + i, .26, 1100 + 200 * i, 5200)), (0, .5, thud(170 + 20 * i, .1, 510 + i))), .34)
    for i in range(3): save(f'stuck_{i}', mix(.16, (0, 1, wood(530 + i, .14)), (0, .4, noise(.05, 900, 4000, 540 + i) * env(.05, .001, 90))), .4)
    for i, (a, b) in enumerate(((168, 104), (142, 92), (190, 120), (128, 86))): save(f'fall_{i}', mix(.52, (0, 1, voice(a, b, .3, 600 + i)), (.26, .7, thud(70, .22, 620 + i)), (.27, .25, noise(.2, 300, 2500, 630 + i) * env(.2, .004, 26))), .42)
    # глухой удар по телу: низкий толчок, плотный шлепок, без верхов; укол копьём короче и мягче; крик раненого; строй валится
    for i in range(6): save(f'thump_{i}', mix(.3, (.0, 1, thud(58 + 6 * i, .28, 1200 + i)), (.0, .8, noise(.1, 160, 900, 1210 + i) * env(.1, .001, 42)), (.02, .3, noise(.14, 500, 1700, 1220 + i) * env(.14, .006, 34))), .75)
    for i in range(4): save(f'stab_{i}', mix(.26, (0, .35, swish(1230 + i, .08, 300, 1600)), (.05, 1, thud(74 + 8 * i, .16, 1240 + i)), (.055, .7, noise(.12, 250, 1300, 1250 + i) * env(.12, .012, 30))), .65)
    for i, (a, b) in enumerate(((205, 120), (176, 98), (228, 150), (150, 84), (190, 88))): save(f'cry_{i}', mix(.62, (0, 1, voice(a, b, .42 + .03 * i, 1260 + i, ((760, 1), (1220, .55), (2300, .12)), .7))), .38)
    for i in range(3): save(f'crash_{i}', mix(.7, (0, 1, thud(48 + 5 * i, .4, 1280 + i)), *[(.05 + .07 * k, .6 - .06 * k, wood(1290 + i * 9 + k)) for k in range(6)], (.02, .5, noise(.5, 120, 1100, 1330 + i) * env(.5, .004, 9)), (.08, .3, voice(150 + 20 * i, 105, .35, 1340 + i))), .8)
    crowd = [(np.random.default_rng(700 + i).uniform(0, .09), .8, voice(120 + 13 * (i % 6), 170 + 11 * (i % 5), .62 + .04 * (i % 4), 710 + i, ((720, 1), (1180, .7), (2600, .3)))) for i in range(11)]
    save('shout_0', mix(.95, *crowd), .5)
    save('charge_0', mix(1.1, *crowd, *[(.12 * k, .55, thud(66 + k % 2 * 8, .16, 740 + k)) for k in range(8)]), .6)
    d = 1.9; x = t(d); f = 146 * (1 + .012 * np.sin(2 * np.pi * 5 * x)) * (1 - .06 * np.exp(-x * 9)); p = 2 * np.pi * np.cumsum(f) / SR
    save('horn_0', sum(np.sin(p * m) / m ** 1.1 for m in range(1, 9)) * np.minimum(1, x / .12) * np.clip((d - x) / .5, 0, 1), .55)
    d = 2.6; x = t(d); f = 73 * (1 + .015 * np.sin(2 * np.pi * 4 * x)) * (1 - .1 * np.exp(-x * 5)); p = 2 * np.pi * np.cumsum(f) / SR
    save('boss_0', sum(np.sin(p * m + m) / m ** .8 for m in range(1, 14)) * np.minimum(1, x / .2) * np.clip((d - x) / .9, 0, 1) + noise(d, 40, 300, 760) * env(d, .1, 1.5) * .6, .65)
    r = np.random.default_rng(6); c = noise(2.2, 100, 700, 60) * .35
    for _ in range(60): i = r.integers(0, len(c) - 500); c[i:i + 400] += noise(.02, 800, 6000, int(i))[:400] * np.exp(-np.arange(400) / 70) * r.uniform(.3, 1)
    save('fire_0', c * np.clip(t(2.2) * 4, 0, 1) * np.clip((2.2 - t(2.2)) * 1.5, 0, 1), .5)
    save('slam_0', mix(.8, (0, 1, thud(46, .7, 70)), (0, .8, noise(.8, 40, 500, 71) * env(.8, .002, 8)), (.03, .3, noise(.6, 500, 2500, 72) * env(.6, .02, 9))), .85)
    save('splash_0', noise(.7, 400, 5000, 80) * env(.7, .05, 6), .45); save('trap_0', mix(.4, (0, .8, steel(810, .25)), (.02, 1, wood(820)), (.06, .7, thud(80, .2, 830))), .6)
    save('build_0', mix(.75, (0, 1, wood(840)), (.24, .8, wood(850)), (.46, 1, wood(860))), .5); save('coin_0', mix(.5, *[(.055 * i + .01 * (i % 2), .9 - .13 * i, modes(.16, 2300, 8200, 12, 40, 90, 870 + i)) for i in range(5)]), .32)
    save('tap_0', mix(.07, (0, 1, modes(.07, 240, 900, 7, 90, 150, 880)), (0, .3, noise(.03, 800, 2500, 881) * env(.03, .0005, 160))), .22)
    save('order_0', mix(.3, (0, .8, thud(105, .14, 890)), (.1, 1, thud(88, .18, 891)), (0, .12, noise(.2, 900, 3000, 892) * env(.2, .001, 60))), .5)
    def tone(d, f, k, part=((1, 1),)): x = t(d); return sum(a * np.sin(2 * np.pi * f * m * x) * np.exp(-x * k * m ** .5) for m, a in part)
    def chord(seq, d): return np.concatenate([sum(tone(d, f, 2.6, ((1, 1), (2, .45), (3, .2), (4, .1))) for f in fs) for fs in seq])
    save('win_0', np.concatenate([chord([(293.7,), (370,), (440,)], .2), chord([(587.3, 440, 370, 293.7)], 1.6)]), .55)
    save('lose_0', np.concatenate([chord([(293.7, 233), (261.6, 220)], .5), chord([(220, 174.6, 146.8)], 1.8)]), .5)
    # общий гул схватки: петля, громкость которой зависит от числа дерущихся; отдельные удары звучат поверх и реже
    d = 7.0; r = np.random.default_rng(9); n = int(SR * d); bed = noise(d, 90, 900, 900) * .05
    def put(x, g):
        i = (np.arange(len(x)) + r.integers(0, n)) % n; bed[i] += x * g     # через край петли: стык не слышен
    for i in range(46): put(steel(910 + i, .24), r.uniform(.08, .3))
    for i in range(38): put(wood(960 + i), r.uniform(.15, .45))
    for i in range(40): put(thud(r.uniform(70, 110), .18, 1000 + i), r.uniform(.15, .4))
    for i in range(20): put(voice(r.uniform(105, 185), r.uniform(90, 170), r.uniform(.2, .45), 1050 + i), r.uniform(.08, .25))
    k = np.fft.rfftfreq(n, 1 / SR); bed = np.fft.irfft(np.fft.rfft(bed) / (1 + (k / 3800) ** 2), n)
    bed = bed / np.abs(bed).max() * .6
    with wave.open(f'{A}/melee.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(np.int16(bed * 32767).tobytes())
