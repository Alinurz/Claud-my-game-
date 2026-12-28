"""Модели окружения: деревья, камни, постройки, мелочи. Запуск: см. tools/art/README.md"""
import math, os, sys
from multiprocessing import Pool
import numpy as np
from common import Mesh, box, beam, lathe, blob, rock, rot, hexc, save

OUT = os.path.join(os.path.dirname(__file__), '../../assets/models')
WOOD, WOOD_D, WOOD_L = '#8d6b55', '#6d5348', '#b08d6c'
STONE, STONE_D, STONE_T = '#a79ca0', '#857c88', '#c4bcb6'
PLASTER, THATCH, TERRA, SLATE = '#f1e6d1', '#d9ba80', '#c77d68', '#7d8fa6'


def mix(a, b, k):
    a = hexc(a) if isinstance(a, str) else a; b = hexc(b) if isinstance(b, str) else b
    return a * (1 - k) + b * k


# ---------------- растительность ----------------
def pine(seed, h=2.7, lo='#4f7a68', hi='#8fb283'):
    r = np.random.default_rng(seed); m = Mesh()
    lean = r.normal(0, .05, 2)
    V, F = lathe([(-.15, .13), (.2, .085), (h * .5, .05)], 6); m.add(V, F, WOOD_D)
    n = 5
    for i in range(n):
        t = i / (n - 1); y = h * (.2 + .6 * t); R = h * .30 * (1 - t * .74) * r.uniform(.93, 1.07); k = 11
        zig = np.where(np.arange(k) % 2 == 0, 1.0, .76) * r.uniform(.9, 1.08, k)
        ph = r.uniform(0, 6); off = lean * y; H = h * .27 * (1 - t * .25)
        rim = y - R * .16 * np.where(np.arange(k) % 2 == 0, 1.3, .4)
        V, F = lathe([(y + .06, .03, off), (rim, R * zig, off), (y + H * .42, R * .5 * r.uniform(.92, 1.08, k), off),
                      (y + H, .015, off + lean * H)], k, ph)
        g = np.clip((V[:, 1] - y) / H, 0, 1); base = mix(lo, hi, .12 + .55 * t)
        C = base[None] * (1 - g[:, None] * .42) + hexc(hi)[None] * g[:, None] * .42
        C[k:2 * k] = mix(base, hi, .38)
        m.add(V, F, C, wind=np.clip(V[:, 1] / h, 0, 1) ** 1.5, jitter=.03, rng=r)
    return m


def leafy(seed, h=2.1, lo='#6f9a62', hi='#b9cd84', spread=.62, trunk=WOOD, tall=1.0):
    r = np.random.default_rng(seed); m = Mesh()
    b = r.normal(0, .07, 2)
    V, F = lathe([(-.15, .17), (.12, .1), (h * .3, .075, b), (h * .56, .05, b * 1.8)], 6, .3)
    m.add(V, F, trunk, jitter=.04, rng=r)
    for a in r.uniform(0, 6.28) + np.array([0, 2.3, 4.2]):
        V, F = beam((b[0], h * .3, b[1]), (math.cos(a) * spread * .6, h * .56, math.sin(a) * spread * .6), .06); m.add(V, F, trunk)
    parts = [((0, h * .76, 0), spread * .8)]
    a0 = r.uniform(0, 6.28)
    for i in range(5):
        a = a0 + i * 1.257 + r.normal(0, .15)
        parts.append(((math.cos(a) * spread * .62, h * r.uniform(.52, .68), math.sin(a) * spread * .62), spread * r.uniform(.5, .64)))
    parts.append(((r.normal(0, .12), h * (.98 if tall == 1 else 1.0), r.normal(0, .08)), spread * .56))
    for p, R in parts:
        V, F = blob(R, 2, (1, .84 * tall, 1), .045, r, p)
        g = np.clip((V[:, 1] - h * .42) / (h * .72 * tall), 0, 1)[:, None] ** 1.1
        m.add(V, F, hexc(lo)[None] * (1 - g) + hexc(hi)[None] * g, wind=np.clip(V[:, 1] / h, 0, 1) ** 1.4, jitter=.035, rng=r)
    return m


def bare(seed, h=1.9):
    """Голое дерево: ветвится трижды."""
    r = np.random.default_rng(seed); m = Mesh()

    def grow(p, d, L, t, k):
        q = p + d * L; V, F = beam(p, q, t, t); m.add(V, F, mix(WOOD_D, WOOD, .3 * k), wind=min(1, q[1] / h) * .5, jitter=.04, rng=r)
        if k < 3:
            for _ in range(3 if k else 4):
                e = d + r.normal(0, .55, 3); e[1] = abs(e[1]) * .8 + .25; grow(q - d * .02, e / np.linalg.norm(e), L * r.uniform(.55, .75), t * .62, k + 1)
    grow(np.array([0, -.1, 0]), np.array([.05, 1, .02]), h * .42, .13, 0)
    return m


def bush(seed, lo='#6d9460', hi='#aec47e', berries=None):
    r = np.random.default_rng(seed); m = Mesh()
    for i in range(4):
        a = i * 1.7 + r.uniform(0, 1); d = .2 if i else 0; R = r.uniform(.17, .27)
        V, F = blob(R, 2, (1, .8, 1), .06, r, (math.cos(a) * d, R * .55, math.sin(a) * d))
        g = np.clip(V[:, 1] / .45, 0, 1)[:, None]
        m.add(V, F, hexc(lo)[None] * (1 - g) + hexc(hi)[None] * g, wind=np.clip(V[:, 1], 0, 1) * .5, jitter=.04, rng=r)
    if berries:
        for _ in range(14):
            a, e = r.uniform(0, 6.28), r.uniform(.3, 1.2)
            p = np.array([math.cos(a) * math.cos(e) * .36, .12 + math.sin(e) * .28, math.sin(a) * math.cos(e) * .36])
            V, F = blob(.035, 1, (1, 1, 1), 0, r, p); m.add(V, F, berries, wind=.2)
    return m


def blades(seed, n, h, lo, hi, spread=.13, flowers=None, width=.035):
    r = np.random.default_rng(seed); m = Mesh()
    for i in range(n):
        a = r.uniform(0, 6.28); d = r.uniform(0, spread); p = np.array([math.cos(a) * d, -.02, math.sin(a) * d])
        out = np.array([math.cos(a), 0, math.sin(a)]) * r.uniform(.15, .5) * h; H = h * r.uniform(.65, 1.1)
        s = np.array([-math.sin(a), 0, math.cos(a)]) * width
        V = np.array([p - s, p + s, p + out * .35 + [0, H * .55, 0] + s * .7, p + out * .35 + [0, H * .55, 0] - s * .7, p + out + [0, H, 0]])
        C = np.array([hexc(lo), hexc(lo), mix(lo, hi, .6), mix(lo, hi, .6), hexc(hi)])
        up = np.repeat([[0, 1., 0]], 5, 0)
        m.add(V, [(0, 1, 2), (0, 2, 3), (3, 2, 4)], C, wind=[0, 0, .35, .35, .8], nrm=up)
        if flowers and i % 2 == 0:
            q = V[4]; k = .05
            P = np.array([q + [k * math.cos(t), .015 * (j % 2), k * math.sin(t)] for j, t in enumerate(np.arange(5) * 1.257)] + [q + [0, .035, 0]])
            m.add(P, [(5, (j + 1) % 5, j) for j in range(5)], flowers[i // 2 % len(flowers)], wind=.8, nrm=np.repeat([[0, 1., 0]], 6, 0))
    return m


def stone(seed, r0, squash, n=1, col=STONE, top='#c9c3b4'):
    r = np.random.default_rng(seed); m = Mesh()
    for i in range(n):
        k = 1 if i == 0 else r.uniform(.35, .6); a = r.uniform(0, 6.28); d = 0 if i == 0 else r0 * r.uniform(.8, 1.1)
        V, F = rock(r0 * k, r, squash, pos=(math.cos(a) * d, r0 * k * squash[1] * .25, math.sin(a) * d))
        g = np.clip(V[:, 1] / (r0 * squash[1]), 0, 1)[:, None]
        m.add(V, F, hexc(STONE_D)[None] * (1 - g) + hexc(col)[None] * g, jitter=.035, rng=r, top=top)
    return m


def seastack(seed, h, R):
    """Морская скала: ярусный столб с травяной шапкой."""
    r = np.random.default_rng(seed); m = Mesh(); n = 9
    prof = [(-1.6, 1.25), (0, 1.08), (h * .32, .98), (h * .36, .88), (h * .7, .86), (h * .74, .95), (h, .84)]
    base = r.uniform(.78, 1.18, n); off = [r.normal(0, R * .06, 2) for _ in prof]
    rings = [(y + r.normal(0, .05, n), R * k * base * r.uniform(.94, 1.06, n), o) for (y, k), o in zip(prof, off)]
    V, F = lathe(rings, n)
    g = np.clip((V[:, 1] + .2) / h, 0, 1)[:, None]
    m.add(V, F, hexc('#7d7685')[None] * (1 - g) + hexc('#b9aca6')[None] * g, jitter=.045, rng=r)
    if h > 1.2:
        cap = [(h - .16 + r.normal(0, .05, n), R * .9 * base, off[-1]), (h + .05, R * .92 * base, off[-1]), (h + .14, R * .7 * base, off[-1])]
        V, F = lathe(cap, n); m.add(V, F, '#93ab6c', jitter=.03, rng=r, top='#a9bd7b')
    return m


# ---------------- постройки ----------------
def slab_roof(m, w, d, y0, rise, over=.16, cols=(THATCH, '#c2a067'), courses=5, r=None, thick=.09, at=(0, 0, 0), ry=0, sag=.04):
    """Двускатная крыша из внахлёст уложенных рядов; конёк вдоль X."""
    t = Mesh(); hw = d / 2 + over; L = w / 2 + over; seg = max(5, int(w / .22))
    for s in (1, -1):
        for c in range(courses):
            a, b = c / courses, min(1, (c + 1.35) / courses)
            for i in range(seg):
                x0, x1 = -L + 2 * L * i / seg, -L + 2 * L * (i + 1) / seg
                j = r.normal(0, .012); lo = max(0, a - .03 + r.normal(0, .018)) if c else a + r.normal(0, .02)
                bend = lambda x: -sag * (1 - (x / L) ** 2)
                pts = []
                for x in (x0, x1):
                    for q, lift in ((lo, thick * .75), (b, .012)):
                        z = hw * (1 - q); y = y0 - over * rise / (d / 2) + (rise + over * rise / (d / 2)) * q + bend(x)
                        pts += [(x, y + lift + j, s * z), (x, y - .03, s * z)]
                V = np.array(pts)  # 0,1 низ x0; 2,3 верх x0; 4,5 низ x1; 6,7 верх x1
                F = [(0, 4, 6), (0, 6, 2), (1, 5, 4), (1, 4, 0), (0, 2, 3), (0, 3, 1), (4, 5, 7), (4, 7, 6), (1, 3, 7), (1, 7, 5)]
                if s < 0:
                    F = [(p, u, q) for p, q, u in F]
                k = c / (courses - 1)
                t.add(V, F, mix(cols[1], cols[0], .35 + .65 * k) * r.normal(1, .045))
    yr = y0 + rise
    for i in range(seg):
        x0, x1 = -L - .02 + (2 * L + .04) * i / seg, -L - .02 + (2 * L + .04) * (i + 1) / seg; xm = (x0 + x1) / 2
        V, F = box((x1 - x0) * .97, .1, .17, (xm, yr - .02 - sag * (1 - (xm / L) ** 2), 0), .025); t.add(V, F, mix(cols[1], WOOD, .25), jitter=.05, rng=r)
    m.merge(t, at, ry)


def gable(w, d, y0, rise):
    a, b = w / 2, d / 2; rise -= .1   # фронтон чуть ниже кровли, чтобы не просвечивал
    V = [(-a, y0, -b), (-a, y0, b), (-a, y0 + rise, 0), (a, y0, -b), (a, y0, b), (a, y0 + rise, 0)]
    return V, [(0, 1, 2), (3, 5, 4), (0, 2, 5), (0, 5, 3), (1, 4, 5), (1, 5, 2)]


def window(m, p, R, w=.2, h=.26, shutters='#7f9a94'):
    t = Mesh()
    V, F = box(w + .08, h + .08, .05, (0, -.04, 0), .012); t.add(V, F, WOOD_D)
    V, F = box(w, h, .03, (0, 0, .02)); t.add(V, F, '#f2c777', glow=True)
    V, F = box(.022, h, .02, (0, 0, .035)); t.add(V, F, WOOD_D)
    V, F = box(w, .022, .02, (0, h * .5, .035)); t.add(V, F, WOOD_D)
    if shutters:
        for s in (-1, 1):
            V, F = box(w * .52, h + .04, .025, (s * (w * .82), -.02, .035), .008, R=rot(ry=s * -.12)); t.add(V, F, shutters)
    m.merge(t, p, R=R)


def door(m, p, R, w=.32, h=.52, col='#8a5f4a'):
    t = Mesh()
    V, F = box(w + .1, h + .06, .07, (0, 0, 0), .015); t.add(V, F, STONE_T)
    for i in range(4):
        V, F = box(w / 4 * .93, h, .04, ((i - 1.5) * w / 4, 0, .03), .006); t.add(V, F, col, jitter=.0).add(V[:0], [], col)
    V, F = box(w * .9, .03, .02, (0, h * .7, .055)); t.add(V, F, '#5d5560')
    V, F = box(w + .16, .07, .18, (0, -.05, .1), .02); t.add(V, F, STONE_T)
    m.merge(t, p, R=R)


def chimney(m, x, z, y, h, r):
    k = 0; yy = y
    while yy < y + h:
        V, F = box(.25 * r.uniform(.94, 1.05), .13, .25 * r.uniform(.94, 1.05), (x, yy, z), .025, R=rot(ry=r.normal(0, .06)))
        V, F = V, F; m.add(V + [x - x, 0, 0], F, STONE, jitter=.06, rng=r); yy += .12; k += 1
    V, F = box(.33, .07, .33, (x, yy, z), .02); m.add(V, F, STONE_D)


def house(seed, w=1.7, d=1.25, wall=.85, rise=.85, roof=(THATCH, '#bf9c63'), plaster=PLASTER, wing=False, floors=1, sh='#7f9a94'):
    r = np.random.default_rng(seed); m = Mesh()
    V, F = box(w + .14, .46, d + .14, (0, -.28, 0), .05, wob=.012, rng=r); m.add(V, F, STONE, jitter=.05, rng=r, top=STONE_T)
    y = .16
    for f in range(floors):
        gw, gd = w + .16 * f, d + .16 * f
        V, F = box(gw, wall, gd, (0, y, 0)); m.add(V, F, plaster)
        b = .075
        for sx in (-1, 1):
            for sz in (-1, 1):
                V, F = box(b * 1.3, wall, b * 1.3, (sx * gw / 2, y, sz * gd / 2), .01); m.add(V, F, WOOD)
        for yy in (y, y + wall - b):
            for sz in (-1, 1):
                V, F = box(gw + .1, b, b, (0, yy, sz * gd / 2), .01); m.add(V, F, WOOD, jitter=.04, rng=r)
            for sx in (-1, 1):
                V, F = box(b, b, gd + .1, (sx * gw / 2, yy, 0), .01); m.add(V, F, WOOD, jitter=.04, rng=r)
        for sz in (-1, 1):
            for fx in (-.5, .5):
                x = fx * gw * .36
                V, F = box(.055, wall, .05, (x, y, sz * gd / 2)); m.add(V, F, WOOD)
            for s in (-1, 1):
                V, F = beam((s * gw * .47, y + .06, sz * (gd / 2 + .005)), (s * gw * .2, y + wall - .07, sz * (gd / 2 + .005)), .05, .035); m.add(V, F, WOOD)
        for sx in (-1, 1):
            V, F = beam((sx * (gw / 2 + .005), y + .06, -gd * .44), (sx * (gw / 2 + .005), y + wall - .07, -gd * .12), .035, .05); m.add(V, F, WOOD)
        y += wall
    W, D = w + .16 * (floors - 1), d + .16 * (floors - 1)
    V, F = gable(W - .02, D, y, rise); m.add(V, F, plaster)
    for sx in (-1, 1):
        x = sx * (W / 2 + .01)
        for s in (-1, 1):
            V, F = beam((x, y, s * D * .48), (x, y + rise * .97, 0), .06); m.add(V, F, WOOD)
        V, F = beam((x, y, 0), (x, y + rise * .9, 0), .055); m.add(V, F, WOOD)
    slab_roof(m, W, D, y, rise, cols=roof, r=r)
    door(m, (w * .02, .1, d / 2 + .03), rot(), h=min(.56, wall * .66))
    for f in range(floors):
        yy = .16 + wall * f + wall * .36; e = .08 * f
        if f or w > 1.5:
            window(m, (w * .33 + e, yy, d / 2 + .02 + e), rot(), shutters=sh if f else None)
            window(m, (-w * .33 - e, yy, d / 2 + .02 + e), rot(), shutters=sh if f else None)
        window(m, (w / 2 + .02 + e, yy, d * .16), rot(ry=math.pi / 2), shutters=sh)
        window(m, (-w / 2 - .02 - e, yy, d * .16), rot(ry=-math.pi / 2), shutters=sh)
        window(m, (0, yy, -d / 2 - .02 - e), rot(ry=math.pi), shutters=sh)
    chimney(m, -W * .28, -D * .2, y + rise * .3, rise * 1.0, r)
    if wing:
        ww, wd = .95, .95
        t = Mesh()
        V, F = box(wd + .1, .4, ww + .1, (0, -.28, 0), .04); t.add(V, F, STONE, top=STONE_T)
        V, F = box(wd, wall * .8, ww, (0, .1, 0)); t.add(V, F, plaster)
        V, F = gable(wd, ww, .1 + wall * .8, .55); t.add(V, F, plaster)
        for sx in (-1, 1):
            V, F = beam((sx * (wd / 2 + .01), .12, ww * .47), (sx * (wd / 2 + .01), .1 + wall * .8, ww * .47), .07); t.add(V, F, WOOD)
        slab_roof(t, wd, ww, .1 + wall * .8, .55, cols=roof, courses=4, r=r, over=.12, sag=.02)
        window(t, (wd / 2 + .02, .4, 0), rot(ry=math.pi / 2), shutters=sh)
        m.merge(t, (-w * .22, 0, d / 2 + wd / 2 - .12), -math.pi / 2)
    for i in range(3):  # поленница у стены
        for j in range(4 - i):
            V, F = lathe([(0, .05), (.3, .05)], 6); V = V @ rot(rx=math.pi / 2).T + [w / 2 + .12 + .0, .05 + i * .085, 0]
            V[:, 2] += -d * .42 + .0; V[:, 0] += j * .1 + i * .05; m.add(V, F, WOOD_L if (i + j) % 2 else WOOD, jitter=.03, rng=r)
    return m


def stonework(m, R0, R1, y0, y1, n, r, rows=None, seg=2, col=STONE):
    """Кладка башни: ряды блоков со смещением."""
    rows = rows or int((y1 - y0) / .24)
    for k in range(rows):
        t0, t1 = k / rows, (k + 1) / rows; a0 = (k % 2) * math.pi / n
        for i in range(n):
            a = a0 + i * math.tau / n; b = a + math.tau / n; dr = r.normal(0, .014)
            pts = []
            for t in (t0, t1 - .012):
                R = R0 + (R1 - R0) * t + dr
                for ang in (a + .012, b - .012):
                    pts += [(math.cos(ang) * R, y0 + (y1 - y0) * t, math.sin(ang) * R), (math.cos(ang) * (R - .2), y0 + (y1 - y0) * t, math.sin(ang) * (R - .2))]
            V = np.array(pts)
            F = [(0, 6, 2), (0, 4, 6), (4, 5, 7), (4, 7, 6), (0, 2, 3), (0, 3, 1), (0, 5, 4), (0, 1, 5), (2, 6, 7), (2, 7, 3)]
            m.add(V, F, mix(STONE_D, col, .45 + .55 * t0) * r.normal(1, .05))


def tower(seed):
    r = np.random.default_rng(seed); m = Mesh()
    stonework(m, 1.02, .92, -.3, .35, 14, r)
    stonework(m, .88, .74, .35, 2.75, 14, r)
    V, F = lathe([(-.3, .8), (2.75, .62)], 14); m.add(V, F, STONE_D)
    V, F = lathe([(2.62, .74), (2.82, .98), (2.95, .98)], 14); m.add(V, F, STONE_T, jitter=.04, rng=r)
    for i in range(14):
        a = i * math.tau / 14
        if i % 2 == 0:
            V, F = box(.26, .3, .15, (0, 2.93, .9), .025); m.add(V @ rot(ry=a).T, F, STONE, jitter=.05, rng=r, top=STONE_T)
        V, F = beam((math.cos(a) * .74, 2.45, math.sin(a) * .74), (math.cos(a) * .94, 2.72, math.sin(a) * .94), .08); m.add(V, F, WOOD_D)
    for i in range(4):
        a = i * math.pi / 2 + .785
        V, F = box(.08, .72, .08, (math.cos(a) * .66, 2.93, math.sin(a) * .66)); m.add(V, F, WOOD)
    n = 12
    for c in range(5):  # шатровая крыша рядами
        t0, t1 = c / 5, min(1, (c + 1.2) / 5); f = lambda t: (3.5 + 1.35 * t ** .92, 1.08 * (1 - t) ** 1.12 + .02)
        y0, R0 = f(t0); y1, R1 = f(t1)
        V, F = lathe([(y0 - .05, R0 * .9), (y0 + r.normal(0, .018, n), R0 * 1.03), (y1 + .02, R1)], n, c * .26, cap=False)
        m.add(V, F, mix('#a8604f', '#cf8a72', .3 + .14 * c), jitter=.055, rng=r)
    V, F = lathe([(3.46, .02), (3.46, .97)], n, cap=False); m.add(V, F[:, ::-1], WOOD_D)
    V, F = lathe([(4.8, .05), (5.7, .022)], 6); m.add(V, F, WOOD_D)
    door(m, (0, .02, .97), rot(), .4, .7)
    for a, y in ((0, 1.7), (1.9, 1.25), (3.6, 1.8), (4.9, 1.1)):
        q = np.array([math.sin(a), 0, math.cos(a)]) * (.86 - y * .05); window(m, (q[0], y, q[2]), rot(ry=a), .13, .3, None)
    return m


def windmill(seed):
    r = np.random.default_rng(seed); m = Mesh()
    stonework(m, .9, .82, -.3, .75, 12, r)
    V, F = lathe([(-.3, .8), (.75, .7)], 12); m.add(V, F, STONE_D)
    n = 8
    V, F = lathe([(.7, .84), (.8, .84), (2.35, .55), (2.42, .62), (2.5, .62)], n, .39); m.add(V, F, PLASTER, jitter=.015, rng=r)
    for i in range(n):
        a = i * math.tau / n + .39
        V, F = beam((math.cos(a) * .845, .78, math.sin(a) * .845), (math.cos(a) * .56, 2.36, math.sin(a) * .56), .07); m.add(V, F, WOOD)
        b = a + math.tau / n
        V, F = beam((math.cos(a) * .7, 1.58, math.sin(a) * .7), (math.cos(b) * .7, 1.58, math.sin(b) * .7), .06); m.add(V, F, WOOD)
    for c in range(4):
        t0, t1 = c / 4, min(1, (c + 1.2) / 4)
        V, F = lathe([(2.45 + .95 * t0 - .03, .74 * (1 - t0) * .9 + .02), (2.45 + .95 * t0 + r.normal(0, .015, 10), .76 * (1 - t0) + .03), (2.47 + .95 * t1, .74 * (1 - t1) + .02)], 10, c * .3, cap=False)
        m.add(V, F, mix('#a9843f', THATCH, .4 + .2 * c), jitter=.05, rng=r)
    V, F = lathe([(2.43, .02), (2.43, .7)], 10, cap=False); m.add(V, F[:, ::-1], WOOD_D)
    door(m, (0, .02, .86), rot(), .36, .6)
    window(m, (0, 1.72, .69), rot(rx=-.18), .17, .24, None)
    for a in (1.57, 3.14, 4.71):
        q = np.array([math.sin(a), 0, math.cos(a)]) * .75; window(m, (q[0], 1.2, q[2]), rot(ry=a), .17, .24, None)
    V, F = beam((0, 2.72, .2), (0, 2.78, 1.0), .11); m.add(V, F, WOOD_D)
    bl = Mesh()
    V, F = lathe([(-.08, .1), (.1, .1), (.18, .04)], 8); bl.add(V @ rot(rx=math.pi / 2).T, F, WOOD_D)
    for i in range(4):
        t = Mesh(); L = 1.62
        V, F = box(.055, L, .05); t.add(V, F, WOOD)
        for k in range(7):
            V, F = box(.4, .025, .025, (.17, .38 + k * .2, 0)); t.add(V, F, WOOD_L)
        V, F = box(.03, 1.24, .03, (.36, .36, 0)); t.add(V, F, WOOD_L)
        for k in range(3):
            V, F = box(.31, .39, .012, (.185, .37 + k * .41, .02), wob=.004, rng=r); t.add(V, F, '#f3e9d4', jitter=.02, rng=r)
        bl.merge(t, R=rot(rz=i * math.pi / 2))
    return {'body': m, 'blades': bl}


def chapel(seed):
    m = house(seed, 2.5, 1.35, 1.0, 1.05, (SLATE, '#64748c'), '#ece3d4', sh=None)
    r = np.random.default_rng(seed)
    V, F = box(.82, 2.5, .82, (1.45, -.25, 0), .03, wob=.008, rng=r); m.add(V, F, STONE_T, jitter=.02, rng=r)
    for y in (.5, 1.2, 1.9):
        V, F = box(.88, .06, .88, (1.45, y, 0), .015); m.add(V, F, STONE)
    V, F = box(.94, .1, .94, (1.45, 2.22, 0), .02); m.add(V, F, STONE_D)
    for c in range(4):
        q = 1 - c / 4
        V, F = lathe([(2.3 + c * .32, .72 * q), (2.34 + c * .32, .74 * q + .02), (2.7 + c * .32, .74 * (q - .27) + .02)], 4, math.pi / 4, cap=False, pos=(1.45, 0, 0))
        m.add(V, F, mix('#64748c', '#93a3b8', c / 3), jitter=.04, rng=r)
    for a in range(4):
        q = rot(ry=a * math.pi / 2) @ np.array([0, 0, .42]); window(m, (1.45 + q[0], 1.45, q[2]), rot(ry=a * math.pi / 2), .17, .3, None)
    return m


def well(seed):
    r = np.random.default_rng(seed); m = Mesh()
    stonework(m, .3, .3, -.1, .3, 9, r, rows=3); V, F = lathe([(.12, .2)] * 1 + [(.121, .001)], 9, cap=False); m.add(V, F, '#5c7f8c')
    for s in (-1, 1):
        V, F = box(.05, .75, .05, (s * .27, 0, 0)); m.add(V, F, WOOD)
    V, F = beam((-.27, .6, 0), (.27, .6, 0), .05); m.add(V, F, WOOD_D)
    slab_roof(m, .5, .4, .72, .24, .08, (TERRA, '#a8604f'), 3, r, .05, sag=0)
    return m


def fence(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for x in (-.5, 0, .5):
        V, F = box(.06, .4, .06, (x, -.06, 0), .012, R=rot(rz=r.normal(0, .06))); m.add(V, F, WOOD, jitter=.05, rng=r)
    for y in (.14, .27):
        V, F = beam((-.54, y + r.normal(0, .015), .02), (.54, y + r.normal(0, .015), .02), .045, .03); m.add(V, F, WOOD_L)
    return m


def hay(seed):
    r = np.random.default_rng(seed); m = Mesh(); n = 9
    V, F = lathe([(0, .36 * r.uniform(.93, 1.07, n)), (.2, .4 * r.uniform(.93, 1.07, n)), (.42, .27 * r.uniform(.93, 1.07, n)), (.62, .05)], n)
    m.add(V, F, '#dcbf7c', jitter=.06, rng=r); V, F = beam((0, .5, 0), (.02, .82, 0), .03); m.add(V, F, WOOD)
    return m


def cart(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for i in range(4):
        V, F = box(.16, .035, .8, ((i - 1.5) * .165, .26, 0), .006); m.add(V, F, WOOD_L, jitter=.05, rng=r)
    for s in (-1, 1):
        V, F = box(.03, .16, .8, (s * .33, .29, 0), .006); m.add(V, F, WOOD)
        V, F = lathe([(-.025, .23), (.025, .23)], 10); V = V @ rot(rz=math.pi / 2).T + [s * .4, .23, .05]; m.add(V, F, WOOD_D)
        V, F = beam((s * .2, .27, .4), (s * .16, .06, .95), .04); m.add(V, F, WOOD)
    for p in ((-.12, .3, -.15), (.14, .3, .1), (0, .42, -.05)):
        V, F = blob(.17, 1, (1, .8, 1.2), .06, r, p); m.add(V, F, '#dcbf7c', jitter=.05, rng=r)
    return m


def barrels(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for x, z in ((0, 0), (.27, .08)):
        V, F = lathe([(0, .1), (.13, .13), (.28, .1)], 8, pos=(x, 0, z)); m.add(V, F, WOOD_L, jitter=.04, rng=r)
        for y in (.06, .2):
            V, F = lathe([(y, .127), (y + .03, .13)], 8, pos=(x, 0, z), cap=False); m.add(V, F, '#6f6872')
    V, F = box(.26, .24, .26, (.1, 0, .3), .02, R=rot(ry=.3)); m.add(V, F, WOOD, jitter=.06, rng=r)
    return m


def stall(seed, a='#d98c76', b='#f3e8d3'):
    r = np.random.default_rng(seed); m = Mesh()
    for x in (-.5, .5):
        for z, h in ((-.3, .95), (.3, .75)):
            V, F = box(.05, h, .05, (x, 0, z)); m.add(V, F, WOOD)
    V, F = box(1.02, .06, .4, (0, .36, .16), .01); m.add(V, F, WOOD_L)
    V, F = box(.96, .34, .05, (0, .02, .3)); m.add(V, F, WOOD)
    for i in range(6):
        x0, x1 = -.6 + i * .2, -.4 + i * .2
        V = np.array([(x0, .98, -.38), (x1, .98, -.38), (x1, .86, .05), (x0, .86, .05), (x1, .74, .44), (x0, .74, .44), (x1, .64, .47), (x0, .64, .47), ((x0 + x1) / 2, .6, .47)])
        F = [(0, 2, 1), (0, 3, 2), (3, 4, 2), (3, 5, 4), (5, 6, 4), (5, 7, 6), (7, 8, 6)]
        m.add(V, F + [(p, q, s) for p, s, q in F], a if i % 2 else b, wind=[0, 0, .05, .05, .1, .1, .2, .2, .22])
    for i in range(7):
        V, F = blob(.055, 1, (1, 1, 1), .02, r, (-.4 + i * .13, .46, .18 + r.uniform(-.06, .06))); m.add(V, F, ['#d9785f', '#e0b45e', '#93ad63'][i % 3])
    return m


def banner(seed, h=2.0, col='#cf6f5e', w=.95, fh=.5, base=True):
    """Древко (узел pole) и полотнище (cloth): UV.y хранит удаление от древка."""
    m, c = Mesh(), Mesh()
    if base:
        V, F = lathe([(-.1, .045), (h, .025)], 6); m.add(V, F, WOOD_D)
        V, F = blob(.055, 1, (1, 1.2, 1), 0, np.random.default_rng(1), (0, h, 0)); m.add(V, F, '#d8b25c')
    nx, ny = 12, 5; V, W, C = [], [], []
    for i in range(nx + 1):
        for j in range(ny + 1):
            u, v = i / nx, j / ny; tail = .22 * max(0, (u - .7) / .3) * (1 - abs(v - .5) * 2)
            V.append((u * w - tail * w * .9 * (u > .7), h - .1 - fh * v * (1 - .12 * u), 0)); W.append(u)
            C.append(hexc('#f3e6cc') if .36 < v < .64 else hexc(col))
    F = []
    for i in range(nx):
        for j in range(ny):
            a, b, d, e = i * (ny + 1) + j, (i + 1) * (ny + 1) + j, (i + 1) * (ny + 1) + j + 1, i * (ny + 1) + j + 1
            F += [(a, d, b), (a, e, d)]
    c.add(V, F, np.array(C), wind=W)
    return {'pole': m, 'cloth': c} if base else {'cloth': c}


def boat(seed, L=1.7, W=.6, sail=True, col='#a97f60'):
    r = np.random.default_rng(seed); m = Mesh(); n = 9
    prof = [(-.12, .12), (.05, .7), (.22, .95), (.36, 1.0)]
    P = []
    for i in range(n):
        t = i / (n - 1) * 2 - 1; k = (1 - abs(t) ** 2.4); up = .3 * abs(t) ** 3
        P.append([(t * L / 2 * (1 + .1 * y), y + up, s * W / 2 * q * k) for s in (1, -1) for y, q in (prof if s > 0 else prof)])
    V = np.array(P).reshape(-1, 3); F = []
    for i in range(n - 1):
        for s in (0, 1):
            for j in range(3):
                a, b = i * 8 + s * 4 + j, (i + 1) * 8 + s * 4 + j
                q = [(a, b, b + 1), (a, b + 1, a + 1)]
                F += q if s == 0 else [(x, z, y) for x, y, z in q]
        a, b = i * 8, (i + 1) * 8
        F += [(a, a + 4, b + 4), (a, b + 4, b)]
    F = np.array(F); lvl = V[:, 1:2]
    C = np.where(np.arange(len(V))[:, None] % 4 == 3, mix(col, '#f0dcb8', .45)[None], hexc(col)[None])
    m.add(V, F, C, jitter=.03, rng=r); m.add(V * [.95, 1, .88], F[:, ::-1], mix(col, WOOD_D, .55))
    for x in (-.4, .05, .42):
        V, F = box(.13, .035, W * .86, (x, .22, 0)); m.add(V, F, WOOD_L)
    if sail:
        V, F = beam((.1, .02, 0), (.1, 1.5, 0), .05); m.add(V, F, WOOD_D)
        V, F = beam((.1, 1.35, -.42), (.1, 1.35, .42), .04); m.add(V, F, WOOD_D)
        for k in range(3):
            V, F = lathe([(0, .055), (.8, .055)], 6); V = V @ rot(rx=math.pi / 2).T + [.13 + .04 * (k % 2), 1.31 - k * .03, -.4]; m.add(V, F, '#efe3cb' if k % 2 else '#d98c76')
    return m


def dock(seed, L=3.0):
    r = np.random.default_rng(seed); m = Mesh(); n = int(L / .2)
    for i in range(n):
        V, F = box(.9 + r.normal(0, .03), .05, .175, (r.normal(0, .015), .42, .1 + i * .2), .01, R=rot(ry=0)); m.add(V, F, WOOD_L, jitter=.07, rng=r)
    for s in (-1, 1):
        V, F = beam((s * .32, .39, 0), (s * .32, .39, L), .07); m.add(V, F, WOOD_D)
        for i in range(4):
            V, F = lathe([(-1.4, .07), (.66 if i % 2 else .5, .06)], 6, pos=(s * .46, 0, .3 + i * (L - .5) / 3)); m.add(V, F, WOOD, jitter=.04, rng=r)
    return m


def bridge(seed, L=5.0):
    """Подвесной горбатый мост вдоль X, верх настила на y=0 у концов."""
    r = np.random.default_rng(seed); m = Mesh(); n = int(L / .19); f = lambda x: .34 * (1 - (2 * x / L) ** 2)
    for i in range(n):
        x = -L / 2 + (i + .5) * L / n; sl = math.atan(-.34 * 8 * x / L ** 2)
        V, F = box(L / n * .9, .06, 1.12 + r.normal(0, .03), (0, 0, 0), .012, R=rot(rz=sl)); m.add(V + [x, f(x) - .05, 0], F, WOOD_L, jitter=.07, rng=r)
    N = 10
    for s in (-1, 1):
        for i in range(N):
            a, b = -L / 2 + i * L / N, -L / 2 + (i + 1) * L / N; z = s * .52
            V, F = beam((a, f(a) - .13, z), (b, f(b) - .13, z), .12); m.add(V, F, WOOD_D)
            V, F = beam((a, f(a) + .42, z), (b, f(b) + .42, z), .055); m.add(V, F, WOOD)
        for i in range(N // 2 + 1):
            a = -L / 2 + i * 2 * L / N
            V, F = box(.08, .56, .08, (a, f(a) - .08, s * .52), .012); m.add(V, F, WOOD, jitter=.04, rng=r)
        for e in (-1, 1):
            V, F = beam((e * L * .47, -1.15, s * .44), (e * L * .2, f(L * .2) - .16, s * .48), .1); m.add(V, F, WOOD_D)
    return m


def stairs(seed, rise=1.8, run=2.3, w=1.5):
    """Каменная лестница: верх у z=0 (y=rise), спуск в сторону +Z."""
    r = np.random.default_rng(seed); m = Mesh(); n = max(6, round(rise / .17))
    for i in range(n):
        h = rise * (1 - i / n); z = run * (i + .5) / n
        x = -w / 2
        for q in r.dirichlet([9, 9]) * w:
            V, F = box(q * .985, h + .5, run / n * 1.12, (x + q / 2, -.5, z + r.normal(0, .012)), .025); m.add(V, F, '#b1a7a6', jitter=.045, rng=r, top='#e6dfd0'); x += q
    for s in (-1, 1):
        for i in range(5):
            t = (i + .5) / 5; R = r.uniform(.24, .33)
            V, F = rock(R, r, (1, 1.15, 1.1), pos=(s * (w / 2 + .22), rise * (1 - t) - .02, run * t)); m.add(V, F, STONE, jitter=.05, rng=r, top='#a5b577' if i % 2 else STONE_T)
            V, F = rock(R * 1.3, r, (1, 1.5, 1.1), pos=(s * (w / 2 + .3), rise * (1 - t) * .4 - .2, run * t)); m.add(V, F, STONE_D, jitter=.05, rng=r)
    return m


def barricade(seed):
    """Рогатка инженеров: брёвна с кольями вдоль X, длина около 1,7."""
    r = np.random.default_rng(seed); m = Mesh()
    V, F = beam((-.85, .24, 0), (.85, .27, 0), .1); m.add(V, F, WOOD_D, jitter=.05, rng=r)
    for i in range(9):
        x = -.76 + i * .19; q = 1 if i % 2 else -1; a = np.array([x, .02, -.24 * q]); b = np.array([x + r.normal(0, .03), .5 + r.uniform(-.04, .06), .27 * q])
        V, F = beam(a, b, .055); m.add(V, F, WOOD, jitter=.05, rng=r); d = (b - a) / np.linalg.norm(b - a)
        V, F = beam(b, b + d * .12, .05, .006); m.add(V, F, '#efe0bd')
    for x in (-.4, .42):
        V, F = beam((x - .05, .25, 0), (x + .05, .27, 0), .14); m.add(V, F, '#d8c49a')
    return m


def crops(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for k in range(6):
        z = -.75 + k * .3
        V, F = box(2.3, .09, .2, (0, -.03, z), .04, .8, wob=.008, rng=r); m.add(V, F, '#a58468', jitter=.04, rng=r)
        for i in range(11):
            x = -1.05 + i * .21 + r.normal(0, .02); h = r.uniform(.24, .34)
            for a in (0, 1.05, 2.1):
                d = np.array([math.cos(a), 0, math.sin(a)]) * .055
                V = np.array([[x, .03, z] - d, [x, .03, z] + d, [x + r.normal(0, .03), h, z + r.normal(0, .03)]])
                m.add(V, [(0, 1, 2)], np.array([hexc('#a9a45c'), hexc('#a9a45c'), hexc('#ecd48a')]), wind=[0, 0, .6], nrm=np.repeat([[0, 1., 0]], 3, 0))
    return m


def sheep(seed):
    r = np.random.default_rng(seed); m = Mesh()
    V, F = blob(.17, 2, (1.3, .95, .95), .07, r, (0, .25, 0)); m.add(V, F, '#f5efe4', jitter=.02, rng=r)
    V, F = blob(.08, 1, (1.15, .95, .8), .03, r, (.24, .3, 0)); m.add(V, F, '#5b5058')
    V, F = blob(.07, 1, (1, .7, 1), .05, r, (.18, .37, 0)); m.add(V, F, '#f5efe4')
    for s in (-1, 1):
        V, F = box(.02, .03, .07, (.22, .33, s * .07)); m.add(V, F, '#5b5058')
        for x in (-.12, .12):
            V, F = box(.035, .16, .035, (x, 0, s * .07)); m.add(V, F, '#5b5058')
    return m


def gull(seed):
    """Чайка: UV.y = расстояние по крылу, машет шейдер."""
    m = Mesh(); r = np.random.default_rng(seed)
    V, F = blob(.07, 1, (2.1, .8, .8), 0, r); V = V @ rot().T; m.add(V, F, '#fbf8f1')
    V, F = lathe([(0, .018), (.08, .002)], 4); m.add(V @ rot(rz=-math.pi / 2).T + [.13, 0, 0], F, '#e6a552')
    for s in (-1, 1):
        V = np.array([(.07, .02, s * .03), (-.07, .02, s * .03), (.06, .02, s * .24), (-.05, .02, s * .24), (-.06, .02, s * .5)])
        F = [(0, 1, 2), (1, 3, 2), (2, 3, 4)]
        C = np.array([hexc('#fbf8f1')] * 2 + [hexc('#dfe3e6')] * 2 + [hexc('#6c7480')])
        m.add(V, F + [(a, c, b) for a, b, c in F], C, wind=[0, 0, .45, .45, 1], nrm=np.repeat([[0, 1., 0]], 5, 0))
    return m


def log(seed):
    r = np.random.default_rng(seed); m = Mesh()
    V, F = lathe([(0, .1), (.8, .085)], 7); m.add(V @ rot(rz=math.pi / 2).T + [.4, .08, 0], F, WOOD, jitter=.04, rng=r, top='#9aa66c')
    V, F = lathe([(-.05, .15), (.2, .11)], 7, pos=(.62, 0, .3)); m.add(V, F, WOOD, jitter=.04, rng=r, top='#dcc09a')
    return m


MODELS = {
    'pine_a': lambda: pine(1), 'pine_b': lambda: pine(2, 2.1, '#5a8469', '#a0be85'), 'pine_c': lambda: pine(3, 3.2, '#48716a', '#7fa583'),
    'tree_a': lambda: leafy(11), 'tree_b': lambda: leafy(12, 1.8, '#7da065', '#cdd58d', .56),
    'tree_gold': lambda: leafy(13, 1.9, '#c98a55', '#edc378', .55), 'tree_pink': lambda: leafy(14, 1.8, '#cf8f98', '#f4cfcd', .58),
    'birch': lambda: leafy(15, 2.5, '#93ac62', '#d9dc94', .44, '#e6dfd6', 1.12),
    'bush_a': lambda: bush(21), 'bush_b': lambda: bush(22, '#7b9a5c', '#c4cc83', '#d9715f'),
    'grass': lambda: blades(31, 7, .24, '#8aa663', '#c3d08a'), 'grass_tall': lambda: blades(32, 9, .42, '#93a765', '#dcd898', .16),
    'flowers': lambda: blades(33, 8, .24, '#8aa663', '#a9bf77', .2, ['#f6efe0', '#eab7bd', '#f0cd78']),
    'tree_red': lambda: leafy(16, 2.0, '#b5604c', '#e59a6c', .58), 'tree_bare': lambda: bare(17), 'pine_snow': lambda: pine(4, 2.6, '#5d8489', '#f4f8fa'),
    'bush_gold': lambda: bush(23, '#b98a4e', '#e3c077'), 'bush_snow': lambda: bush(24, '#9db1b8', '#f3f7f9'), 'bush_heath': lambda: bush(25, '#8d6a94', '#cba3c6'),
    'grass_dry': lambda: blades(35, 7, .24, '#b39a55', '#e2cf8d'), 'tall_dry': lambda: blades(36, 9, .42, '#b09452', '#e6d59a', .16),
    'grass_snow': lambda: blades(37, 5, .2, '#b9c4c6', '#e9eef0'), 'grass_heath': lambda: blades(38, 8, .22, '#8f7a8c', '#cfa5c4'),
    'reeds': lambda: blades(34, 10, .7, '#8f9c62', '#d9cd93', .18, width=.026),
    'rock_a': lambda: stone(41, .42, (1, .8, 1.1), 3), 'rock_b': lambda: stone(42, .26, (1.2, .7, 1), 2), 'rock_c': lambda: stone(43, .7, (1, 1.05, .9), 3),
    'pebbles': lambda: stone(44, .11, (1.2, .6, 1), 4, '#c9bdb0', '#ddd3c3'),
    'stack_a': lambda: seastack(51, 2.7, .95), 'stack_b': lambda: seastack(52, 1.5, .8), 'stack_c': lambda: seastack(53, .55, .7),
    'house_a': lambda: house(61), 'house_b': lambda: house(62, 1.65, 1.3, .8, .9, (TERRA, '#a8604f'), floors=2, sh='#8aa08a'),
    'house_c': lambda: house(63, 1.9, 1.25, .85, .85, (SLATE, '#62738b'), '#efe0c8', wing=True, sh='#c08a70'),
    'house_d': lambda: house(64, 1.4, 1.15, .8, .8, (TERRA, '#b06a58'), '#f3e2cd'),
    'tower': lambda: tower(71), 'windmill': lambda: windmill(72), 'chapel': lambda: chapel(73), 'well': lambda: well(74),
    'fence': lambda: fence(75), 'hay': lambda: hay(76), 'cart': lambda: cart(77), 'barrels': lambda: barrels(78),
    'stall': lambda: stall(79), 'stall_b': lambda: stall(80, '#7f9fae'), 'banner': lambda: banner(81), 'pennant': lambda: banner(82, 5.75, '#cf6f5e', 1.15, .55, False),
    'boat': lambda: boat(83), 'rowboat': lambda: boat(84, 1.2, .48, False, '#8fa3a0'), 'dock': lambda: dock(85), 'bridge': lambda: bridge(86),
    'stairs': lambda: stairs(87, 1.8, 2.5), 'stairs_tall': lambda: stairs(88, 2.0, 2.6), 'crops': lambda: crops(89), 'barricade': lambda: barricade(95), 'sheep': lambda: sheep(90), 'gull': lambda: gull(91), 'log': lambda: log(92),
}
NOGROUND = {'gull', 'bridge', 'dock', 'boat', 'rowboat', 'stack_a', 'stack_b', 'stack_c', 'pennant'}
NOAO = {'grass_dry', 'tall_dry', 'grass_snow', 'grass_heath', 'grass', 'grass_tall', 'flowers', 'reeds', 'gull', 'pennant'}


def build(name):
    m = MODELS[name]()
    n = save(f'{OUT}/{name}.glb', m if isinstance(m, dict) else {name: m}, 0 if name in NOAO else 1.1, name not in NOGROUND)
    return name, n


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    names = sys.argv[1:] or list(MODELS)
    with Pool(4) as p:
        for name, n in p.imap_unordered(build, names):
            print(f'{name:12s} {n:6d} tris')
