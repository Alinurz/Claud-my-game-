"""Обломки последнего дня: разбитый корабль, развалины, палатки, костёр. Запуск: python ruins.py [имя ...]"""
import math, os, sys
import numpy as np
from common import Mesh, box, beam, lathe, blob, rock, rot, hexc, save
from props import OUT, WOOD, WOOD_D, WOOD_L, STONE, STONE_D, STONE_T, PLASTER, mix, stonework

CHAR = '#4a4048'


def wreck(seed=1):
    """Нос корабля, выброшенный на песок: борта, голые шпангоуты, сломанная мачта с парусом."""
    r = np.random.default_rng(seed); m = Mesh(); L = 4.6
    def sect(t):          # t 0 корма (обломана) .. 1 нос
        w = 1.02 * (1 - max(0, t - .35) ** 1.9 * 2.15); return max(w, .02), .25 + .55 * t ** 2.2, 1.15 + .75 * t ** 2
    def pt(t, k, s):      # k 0 киль .. 1 борт
        w, lo, hi = sect(t); a = k * 1.5; return np.array([(t - .5) * L, lo - .25 + (hi - lo + .25) * (1 - math.cos(a)), s * w * math.sin(a) ** .8 if k > 0 else 0.])
    cols = ['#7d5d4b', '#8d6b55', '#6d5146', '#936f57']
    for s in (-1, 1):
        for q in range(6):
            t0 = r.uniform(.12, .3) + (.0 if s > 0 else .12) + .05 * q * (s < 0)
            ts = np.linspace(t0, 1, 9)
            for i, (a, b) in enumerate(zip(ts, ts[1:])):
                if r.random() < (.16 if .3 < a < .8 else .02): continue
                k0, k1 = q / 6 + .01, (q + 1) / 6 - .012; V = np.array([pt(a, k0, s), pt(b, k0, s), pt(b, k1, s), pt(a, k1, s)]); n = np.cross(V[1] - V[0], V[3] - V[0]); n /= np.linalg.norm(n) + 1e-9
                W = np.concatenate([V - n * .03, V + n * .03]); F = [(0, 1, 2), (0, 2, 3), (4, 6, 5), (4, 7, 6), (0, 5, 1), (0, 4, 5), (2, 7, 3), (2, 6, 7), (1, 6, 2), (1, 5, 6), (0, 3, 7), (0, 7, 4)]
                m.add(W, F if s < 0 else F, cols[(q + (s > 0)) % 4], jitter=.07, rng=r)
        for t in np.linspace(.02, .92, 9):   # шпангоуты
            p = [pt(t, k, s) * [1, 1, .95] for k in np.linspace(0, 1.12 if r.random() < .6 else .8, 6)]
            for a, b in zip(p, p[1:]):
                V, F = beam(a, b, .085, .07); m.add(V, F, WOOD_D, jitter=.05, rng=r)
        a = [pt(t, 1.02, s) for t in np.linspace(.42, 1, 7)]
        for p, q in zip(a, a[1:]):
            V, F = beam(p, q, .1, .12); m.add(V, F, '#a65f4e', jitter=.04, rng=r)
    V, F = beam((-L / 2, .06, 0), (L * .34, .2, 0), .15); m.add(V, F, WOOD_D)
    pr = [np.array(q) for q in ((L * .34, .2, 0), (L * .48, .85, 0), (L * .53, 1.75, 0), (L * .5, 2.35, 0), (L * .44, 2.6, 0))]
    for a, b in zip(pr, pr[1:]):
        V, F = beam(a, b, .15, .17); m.add(V, F, '#8a4f43', jitter=.03, rng=r)
    V, F = blob(.17, 1, (1.2, .9, .8), .05, r, pr[-1]); m.add(V, F, '#8a4f43')
    for i in range(6):    # доски палубы
        x = .1 + i * .24; V, F = box(.2, .04, 1.35 - .15 * i, (x, .86 + .05 * i, 0), .01, R=rot(rz=.06 + r.normal(0, .03))); m.add(V, F, WOOD_L, jitter=.08, rng=r)
    b, e = np.array([.1, .3, .1]), np.array([-1.55, 3.0, .85]); V, F = beam(b, e, .15, .15); m.add(V, F, WOOD, jitter=.05, rng=r)
    d = e - b; c = b + d * .8; ya, yb = c + [.25, .1, -1.15], c + [-.2, -.25, 1.05]; V, F = beam(ya, yb, .08); m.add(V, F, WOOD_D)
    n, h = 9, 7; V = []      # рваный парус
    for i in range(h):
        for j in range(n):
            u, v = j / (n - 1), i / (h - 1); tear = 1 - .4 * abs(math.sin(j * 1.9 + 1)) * (v > .7); p = ya * (1 - u) + yb * u
            V.append(p + np.array([-.1 - .34 * math.sin(v * 2.6), -1.75 * v * tear, .08 * math.sin(j + v * 3)]))
    V = np.array(V); F = [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1) for i in range(h - 1) for j in range(n - 1)] + [(i * n + j, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(h - 1) for j in range(n - 1)]
    F = np.array([f for f in F if not (2 < V[list(f)].mean(0)[1] < 2.25 and r.random() < .3)]); C = np.array([hexc('#e9dcc0') if (j // 2) % 2 else hexc('#b8604f') for i in range(h) for j in range(n)])
    m.add(V, F, C, jitter=.03, rng=r); m.add(V, F[:, ::-1], C * .85, jitter=.03, rng=r)
    for i in range(9):    # обломки вокруг
        a = r.uniform(0, 6.28); q = np.array([math.cos(a) * r.uniform(1.6, 2.7), .03, math.sin(a) * r.uniform(.9, 1.5)]); V, F = box(r.uniform(.4, .9), .05, .13, R=rot(ry=r.uniform(0, 3), rz=r.normal(0, .12))); m.add(V + q, F, cols[i % 4], jitter=.05, rng=r)
    return m


def ruin(seed, w=2.1, d=1.7, fire=False):
    """Дом без крыши: стены разной высоты, обгоревшие стропила, кирпич внутри."""
    r = np.random.default_rng(seed); m = Mesh(); wood = CHAR if fire else WOOD_D
    V, F = box(w + .16, .3, d + .16, (0, -.2, 0), .05, wob=.012, rng=r); m.add(V, F, STONE, jitter=.05, rng=r, top='#8d8074')
    def wall(L, R, prof, door=False):
        n = len(prof) - 1
        for i in range(n):
            x0, x1 = -L / 2 + L * i / n, -L / 2 + L * (i + 1) / n; a, b = prof[i], prof[i + 1]
            if door and i == n // 2: a = b = .06
            if door and i in (n // 2 - 1, n // 2 + 1): a = b = max(a, .8)
            for y0, y1, c, t in ((0, min(a, b, .34) if min(a, b) > .3 else min(a, b), STONE, .17), (.34, None, PLASTER if not fire else '#d5c7b6', .13)):
                if y1 is None and max(a, b) < .36: continue
                ya, yb = (y1, y1) if y1 is not None else (max(a, .35), max(b, .35)); V = np.array([(x0, y0, -t / 2), (x1, y0, -t / 2), (x1, yb, -t / 2), (x0, ya, -t / 2), (x0, y0, t / 2), (x1, y0, t / 2), (x1, yb, t / 2), (x0, ya, t / 2)])
                F = [(0, 2, 1), (0, 3, 2), (4, 5, 6), (4, 6, 7), (3, 7, 6), (3, 6, 2), (0, 4, 7), (0, 7, 3), (1, 2, 6), (1, 6, 5)]; m.add(V @ R[0].T + R[1], F, c, jitter=.05, rng=r, top='#a8937e')
    hi = lambda n, a, b: np.clip(np.linspace(a, b, n) + r.normal(0, .13, n), .1, 1.45)
    wall(w, (rot(), np.array([0, .1, -d / 2])), hi(9, 1.4, .5)); wall(d, (rot(ry=math.pi / 2), np.array([-w / 2, .1, 0])), hi(7, .7, 1.4)); wall(w, (rot(), np.array([0, .1, d / 2])), hi(9, 1.05, .25), True); wall(d, (rot(ry=math.pi / 2), np.array([w / 2, .1, 0])), hi(7, .2, .55))
    for x, z, h in ((-w / 2, -d / 2, 1.7), (w / 2, -d / 2, 1.15), (-w / 2, d / 2, 1.45), (w / 2, d / 2, .6)):
        V, F = box(.13, h, .13, (x, .05, z), .015, taper=.85); m.add(V, F, wood)
    V, F = beam((-w / 2, 1.62, -d / 2), (w * .12, 1.3, -d / 2 + .1), .09); m.add(V, F, wood); V, F = beam((-w / 2, 1.42, -d / 2), (-w / 2 + .03, 1.4, d / 2), .09); m.add(V, F, wood)
    for i in range(3):
        V, F = beam((-w * .42 + i * .45, 1.4 - .2 * i, -d * .45), (-w * .1 + i * .4, .16, d * (.1 + .1 * i)), .075); m.add(V, F, wood, jitter=.06, rng=r)
    for i in range(16):
        V, F = box(r.uniform(.1, .24), r.uniform(.08, .16), r.uniform(.1, .2), (r.uniform(-w * .42, w * .5), .1, r.uniform(-d * .42, d * .55)), .02, R=rot(ry=r.uniform(0, 3), rx=r.normal(0, .2))); m.add(V, F, STONE if i % 3 else '#c08a70', jitter=.08, rng=r)
    return m


def broken_tower(seed=5):
    """Береговая вышка: каменное кольцо, обломанное наискось, колокол на балке."""
    r = np.random.default_rng(seed); m = Mesh(); n = 14; V0 = Mesh(); stonework(V0, 1.12, .98, -.3, .35, n, r); stonework(V0, .98, .84, .35, 2.9, n, r)
    for t, c, w, g, nn in zip(V0.tri, V0.col, V0.wind, V0.glow, V0.nrm):
        k = t.mean(1).mean(0); a = math.atan2(k[2], k[0])
        if k[1] < 1.5 + 1.25 * math.cos(a - 3.6) + r.normal(0, .12):
            m.tri.append(t); m.col.append(c); m.wind.append(w); m.glow.append(g); m.nrm.append(nn)
    V, F = lathe([(-.3, .8), (.32, .78)], n); m.add(V, F, '#7f7680')
    q = np.array([-.5, 0, -.25]); V, F = box(.12, 1.9, .12, tuple(q + [0, .8, .55]), .01); m.add(V, F, WOOD_D); V, F = box(.12, 1.9, .12, tuple(q + [0, .8, -.5]), .01); m.add(V, F, WOOD_D)
    V, F = beam(q + [0, 2.62, .8], q + [0, 2.7, -.75], .13); m.add(V, F, WOOD); V, F = lathe([(0, .27), (.05, .25), (.2, .17), (.33, .14), (.4, .05)], 10, pos=tuple(q + [0, 2.18, 0])); m.add(V, F, '#c99a45', jitter=.03, rng=r)
    for i in range(16):
        a = r.uniform(-1.4, 1.6); R = r.uniform(1.05, 1.9); V, F = box(r.uniform(.2, .36), r.uniform(.16, .26), r.uniform(.18, .28), (math.cos(a) * R, -.03, math.sin(a) * R), .03, R=rot(ry=r.uniform(0, 3), rx=r.normal(0, .15))); m.add(V, F, STONE, jitter=.08, rng=r, top=STONE_T)
    return m


def tent(seed, col='#d9c7a4', stripe='#b8604f', fallen=False):
    r = np.random.default_rng(seed); m = Mesh(); L, W, h = 1.5, 1.2, .55 if fallen else 1.0; n = 7
    for s in (-1, 1):
        V = []
        for j in range(n):
            u = j / (n - 1); sag = .1 * math.sin(math.pi * u)
            for i in range(4):
                v = i / 3; V.append(((u - .5) * L, (h - sag * (2.2 if fallen else 1)) * (1 - v) + .02 - .05 * math.sin(v * 3.1), s * W / 2 * v * (1.15 if fallen else 1)))
        V = np.array(V); F = [(j * 4 + i, j * 4 + i + 1, j * 4 + 5 + i) for j in range(n - 1) for i in range(3)] + [(j * 4 + i, j * 4 + 5 + i, j * 4 + 4 + i) for j in range(n - 1) for i in range(3)]
        F = np.array(F) if s < 0 else np.array(F)[:, ::-1]
        for k in range(n - 1):
            f = [q for q in F if k <= q.min() // 4 < k + 1]; c = stripe if k % 2 else col; m.add(V, f, c, jitter=.03, rng=r); m.add(V, np.array(f)[:, ::-1], mix(c, '#4a4048', .45))
    V = np.array([(-L / 2, h, 0), (-L / 2, .02, -W / 2), (-L / 2, .02, W / 2)]); m.add(V, [(0, 1, 2), (0, 2, 1)], mix(col, '#7a6a5c', .3))
    for x in (-1, 1):
        V, F = beam((x * L / 2, 0, 0), (x * L / 2 * 1.02, h + .12, 0), .06); m.add(V, F, WOOD_D)
        for s in (-1, 1):
            V, F = beam((x * L / 2, h, 0), (x * L * .72, 0, s * W * .45), .018); m.add(V, F, '#e6dac0')
    return m


def campfire(seed=2):
    r = np.random.default_rng(seed); m = Mesh()
    V, F = lathe([(.0, .42), (.03, .36)], 10); m.add(V, F, '#5d5358', jitter=.08, rng=r)
    for i in range(10):
        a = i / 10 * 6.28; V, F = blob(.1, 1, (1, .75, 1), .12, r, (math.cos(a) * .4, .03, math.sin(a) * .4)); m.add(V, F, STONE, jitter=.07, rng=r)
    for i in range(5):
        a = i / 5 * 6.28 + .3; V, F = beam((math.cos(a) * .32, .03, math.sin(a) * .32), (math.cos(a + 2.8) * .06, .28, math.sin(a + 2.8) * .06), .075); m.add(V, F, CHAR if i % 2 else WOOD_D, jitter=.05, rng=r)
    for s in (-1, 1):
        V, F = beam((s * .55, 0, 0), (s * .5, .78, 0), .05); m.add(V, F, WOOD_D)
    V, F = beam((-.56, .72, 0), (.56, .74, 0), .04); m.add(V, F, WOOD); V, F = lathe([(.3, .11), (.36, .17), (.5, .17), (.52, .19)], 9); m.add(V, F, '#4a4d57')
    for k, (x, z, ry) in enumerate(((.0, .95, 0), (-.95, .1, 1.5))):
        V, F = lathe([(-.45, .13), (.45, .12)], 7); m.add(V @ rot(rz=math.pi / 2).T @ rot(ry=ry).T + [x, .11, z], F, WOOD, jitter=.05, rng=r)
    return m


def crates(seed=3):
    r = np.random.default_rng(seed); m = Mesh()
    for x, y, z, s, ry in ((0, 0, 0, .46, .2), (.5, 0, .1, .4, -.35), (.12, .46, .02, .36, .6), (-.35, 0, .42, .32, 1.1)):
        t = Mesh(); V, F = box(s, s, s, (0, 0, 0), .012); t.add(V, F, WOOD_L, jitter=.05, rng=r)
        for a in range(4):
            for q in (.03, s - .09):
                V, F = box(s + .03, .06, .03, (0, q, s / 2), .005); t.add(V @ rot(ry=a * math.pi / 2).T, F, WOOD)
            V, F = beam((-s * .42, .08, s / 2 + .005), (s * .42, s - .08, s / 2 + .005), .05, .02); t.add(V @ rot(ry=a * math.pi / 2).T, F, WOOD)
        m.merge(t, (x, y, z), ry)
    V, F = blob(.2, 2, (1, .85, 1), .06, r, (.42, .13, .55)); m.add(V, F, '#d9c7a4', jitter=.03, rng=r); V, F = lathe([(.27, .05), (.34, .09)], 7, pos=(.42, 0, .55)); m.add(V, F, '#c7b48e')
    return m


def overturned(seed=4):
    """Перевёрнутая лодка с проломом."""
    r = np.random.default_rng(seed); m = Mesh(); n = 9; V = []
    for i in range(n):
        t = i / (n - 1) * 2 - 1; k = 1 - abs(t) ** 2.4
        for j in range(7):
            a = (j / 6 - .5) * math.pi; V.append((t * 1.15, .04 + .5 * math.cos(a) * (k * .85 + .15), math.sin(a) * .5 * k))
    V = np.array(V); C = np.array([hexc('#7f9695') if (i % 7) in (0, 1, 5, 6) else hexc('#a97f60') for i in range(len(V))]); F = []
    for i in range(n - 1):
        for j in range(6):
            if (i, j) in ((3, 3), (3, 4), (4, 4)): continue
            a = i * 7 + j; F += [(a, a + 1, a + 8), (a, a + 8, a + 7)]
    F = np.array(F); m.add(V, F, C, jitter=.06, rng=r); m.add(V, F[:, ::-1], CHAR); V, F = beam((-1.12, .2, 0), (1.12, .2, 0), .05); m.add(V, F, WOOD_D)
    pts = [np.array([math.cos(q) * 1.17, .56 - .4 * abs(math.cos(q)) ** 6, 0]) for q in np.linspace(math.pi, 0, 9)]
    for a, b in zip(pts, pts[1:]):
        V, F = beam(a, b, .06); m.add(V, F, WOOD_D)
    V, F = beam((.5, .02, .7), (-.7, .06, .95), .05); m.add(V, F, WOOD); V, F = box(.3, .03, .12, (-.8, .05, .97), .01, R=rot(ry=.2)); m.add(V, F, WOOD)
    return m


def ruin_wall(seed=6):
    r = np.random.default_rng(seed); m = Mesh()
    for row in range(4):
        n = 6 - row
        for i in range(n + (row % 2)):
            if r.random() < .12 * row: continue
            x = -1.0 + (i + .5 * (row % 2)) * .36 + r.normal(0, .015)
            if x > 1.05 - row * .42: continue
            V, F = box(.34, .22, .34, (x, row * .22 - .04, r.normal(0, .02)), .03, wob=.01, rng=r); m.add(V, F, mix(STONE_D, STONE, .4 + .2 * row), jitter=.06, rng=r, top=STONE_T)
    for i in range(6):
        V, F = box(.24, .17, .22, (r.uniform(.2, 1.4), -.02, r.uniform(-.45, .6)), .03, R=rot(ry=r.uniform(0, 3))); m.add(V, F, STONE, jitter=.07, rng=r, top=STONE_T)
    return m


MODELS = {'wreck': wreck, 'ruin_a': lambda: ruin(11), 'ruin_b': lambda: ruin(12, 1.9, 1.5, True), 'broken_tower': broken_tower, 'tent_a': lambda: tent(1), 'tent_b': lambda: tent(2, '#c9bfae', '#6f8a93'), 'tent_c': lambda: tent(3, '#cbbb9c', '#8f7a5a', True),
          'campfire': campfire, 'crates': crates, 'overturned': overturned, 'ruin_wall': ruin_wall}

if __name__ == '__main__':
    for n in sys.argv[1:] or MODELS:
        print(n, save(f'{OUT}/{n}.glb', {n: MODELS[n]()}, .9, True, 24))
