"""Предметы шести земель: кристаллы, лёд, базальт, древо, городские обломки, места для заданий.

Запуск: python landprops.py [имя ...]. Предметы с хвостом _rim висят на обрыве: ось Z смотрит наружу, ноль - кромка земли.
"""
import math, os, sys
from multiprocessing import Pool
import numpy as np
from common import Mesh, box, beam, lathe, blob, rock, rot, hexc, save

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/models')
BARK, BARK2, LEAF = '#7a5a45', '#8d6a50', ('#8fb26a', '#a7c57a', '#739a62')
STONE, STONE2, BRICK, BRICK2 = '#b9aca0', '#9d9189', '#b39a86', '#9c8577'
GEMS = {'a': '#a77bf0', 'b': '#6fb8ee', 'c': '#d98bf0'}
WARM, RUNE, HOT, HOT2 = '#ffcf7a', '#8fe0e6', '#ff7a2a', '#ffb545'


def prism(m, p, d, L, r, col, rng, glow=False):
    """Гранёный столб с остриём; грани разной яркости, поэтому форма читается и без света."""
    d = np.asarray(d, float); d /= np.linalg.norm(d); V, F = lathe([(-.2 * L, r * .8), (L * .68, r), (L, .01)], 6, rng.uniform(0, 1))
    up = np.array([0, 0, 1.]) if abs(d[1]) > .9 else np.array([0, 1., 0]); x = np.cross(d, up); x /= np.linalg.norm(x); z = np.cross(x, d)
    V = V @ np.stack([x, d, z]) + np.asarray(p, float); n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
    c = hexc(col)
    for f, l in zip(F, .72 + .32 * n[:, 1] + .22 * n[:, 0]):
        m.add(V[f], [[0, 1, 2]], np.clip(c * (.55 + .6 * l) + max(0, l - .8) * .5, 0, 1), glow=glow)


def limb(m, pts, r0, r1, col, rng, seg=6, wind=0.):
    """Ветка или корень по ломаной."""
    pts = np.array(pts, float); n = len(pts)
    for i in range(n - 1):
        a, b = pts[i], pts[i + 1]; ra, rb = r0 + (r1 - r0) * i / (n - 1), r0 + (r1 - r0) * (i + 1) / (n - 1); d = b - a; L = np.linalg.norm(d); d /= L
        up = np.array([0, 0, 1.]) if abs(d[1]) > .9 else np.array([0, 1., 0]); x = np.cross(d, up); x /= np.linalg.norm(x); z = np.cross(x, d)
        V, F = lathe([(-ra * .25, ra), (L + rb * .25, rb)], seg, .3); m.add(V @ np.stack([x, d, z]) + a, F, col, wind=wind, jitter=.07, rng=rng)


def bricks(m, w, h, rng, d=.5, y0=0., top=None, z=0., x0=0.):
    """Кладка из крупных камней. top(x) - высота верха, если стена обломана."""
    for i, y in enumerate(np.arange(0, h, .36)):
        for x in np.arange(-w / 2 + (i % 2) * .22, w / 2 - .1, .46):
            if top and y > top(x):
                continue
            V, F = box(.44, .35, d, wob=.018, rng=rng); m.add(V + [x + .22 + x0, y0 + y, z], F, STONE if rng.random() < .65 else STONE2, jitter=.06, rng=rng)


# ---------------- кристаллы ----------------
def crystal(seed, col, n=7, s=1.):
    r = np.random.default_rng(seed); m = Mesh()
    for k in range(n):
        q = r.normal(0, .3 * s, 2) if k else np.zeros(2); prism(m, (q[0], 0, q[1]), (q[0] * .9, 1, q[1] * .9), s * (r.uniform(.6, 1.3) if k else 1.9), s * (r.uniform(.1, .2) if k else .27), col, r, True)
    for k in range(4):
        a = r.uniform(0, 6.28); V, F = rock(s * r.uniform(.14, .26), r, pos=(math.cos(a) * .5 * s, 0, math.sin(a) * .5 * s), sub=1); m.add(V, F, '#7d7094', jitter=.06, rng=r)
    return m


def crystal_heart():
    r = np.random.default_rng(12); m = Mesh(); prism(m, (0, 0, 0), (.06, 1, .03), 8.6, 1.15, '#8a7bf5', r, True)
    for k in range(13):
        a = k * 2.4; d = r.uniform(.9, 1.9); L = r.uniform(1.6, 5.2) * (1.25 - d * .3); prism(m, (math.cos(a) * d, 0, math.sin(a) * d), (math.cos(a) * .45, 1, math.sin(a) * .45), L, .16 + L * .08, list(GEMS.values())[k % 3], r, True)
    for k in range(9):
        a = k * .7 + r.uniform(0, .4); V, F = rock(r.uniform(.35, .7), r, pos=(math.cos(a) * 2.2, 0, math.sin(a) * 2.2)); m.add(V, F, '#6f6388', jitter=.06, rng=r)
    return m


def crystal_rim(seed, col):
    r = np.random.default_rng(seed); m = Mesh()
    for k in range(6):
        prism(m, (r.normal(0, .35), -1.5 + r.normal(0, .3), -.15), (r.normal(0, .5), r.uniform(-.7, .5), 1), r.uniform(.9, 2.3), r.uniform(.13, .32), col, r, True)
    return m


# ---------------- лёд ----------------
def icicles(seed, big=False):
    r = np.random.default_rng(seed); m = Mesh()
    for x in np.linspace(-.75, .75, 5):
        L = r.uniform(1.4, 3.4) if big and r.random() < .5 else r.uniform(.4, 1.3); V, F = lathe([(-L, .01), (-L * .5, L * .045 + .03), (.05, L * .07 + .07)], 5, r.uniform(0, 1), pos=(x + r.normal(0, .06), .02, r.uniform(.05, .24)))
        m.add(V, F, '#c4e4f2' if r.random() < .6 else '#93c6e2', jitter=.05, rng=r)
    return m


def ice_rim():
    r = np.random.default_rng(3); m = Mesh()
    for k in range(4):
        prism(m, (r.uniform(-.8, .8), -1.9, r.uniform(-.7, .1)), (r.normal(0, .2), -1, .4), r.uniform(1.5, 3.2), r.uniform(.28, .55), '#8fc6e4', r)
    return m


def ice_spike(seed, s=1.):
    r = np.random.default_rng(seed); m = Mesh()
    for k in range(7):
        q = r.normal(0, .36 * s, 2) if k else np.zeros(2); prism(m, (q[0], 0, q[1]), (q[0] * .5, 1, q[1] * .5), s * (r.uniform(.7, 1.6) if k else 2.3), s * (r.uniform(.13, .24) if k else .34), '#a5d6ee', r)
    V, F = blob(.62 * s, 1, (1.25, .3, 1.25), .08, r); m.add(V, F, '#eef4f7', jitter=.02, rng=r)
    return m


def glacier():
    """Ледяная стена: заслоняет дальний край большого острова."""
    r = np.random.default_rng(8); m = Mesh()
    for k in range(15):
        a = k / 14 * 2 - 1; prism(m, (a * 3.4, 0, r.normal(0, .5)), (a * .25 + r.normal(0, .08), 1, r.normal(0, .1)), (6.4 - abs(a) * 3.2) * r.uniform(.75, 1.1), r.uniform(.55, .95), '#9fd0ea' if k % 3 else '#c5e6f4', r)
    for k in range(9):
        V, F = blob(r.uniform(.5, 1.), 1, (1.3, .45, 1.2), .08, r, (r.uniform(-3.6, 3.6), 0, r.uniform(.3, 1.3))); m.add(V, F, '#f2f6f8', jitter=.02, rng=r)
    return m


# ---------------- огонь ----------------
def basalt(seed, s=1.):
    r = np.random.default_rng(seed); m = Mesh()
    for x, z in [(0, 0), (.52, 0), (-.52, 0), (.26, .45), (-.26, .45), (.26, -.45), (-.26, -.45), (.78, .45), (-.78, -.45)]:
        L = s * r.uniform(.4, 1.8) * (1.2 - .5 * math.hypot(x, z)); V, F = lathe([(-.3, .3 * s), (L, .285 * s)], 6, math.pi / 6, pos=(x * s, 0, z * s)); m.add(V, F, '#4b444f', jitter=.08, rng=r, top='#746a74')
    return m


def basalt_rim(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for x in (-.6, -.05, .5):
        for z in (-.15, .3):
            y = r.uniform(-.9, -.15) - (z > 0) * .5; V, F = lathe([(y - r.uniform(1.6, 3.6), .27), (y, .32)], 6, r.uniform(0, 1), pos=(x + r.normal(0, .07), 0, z)); m.add(V, F, '#413a45', jitter=.1, rng=r, top='#665c67')
    return m


def crack_rim(seed):
    r = np.random.default_rng(seed); m = Mesh(); a = np.array([0, -.1, .34])
    for k in range(5):
        b = a + [r.uniform(-.45, .45), -r.uniform(.4, .75), .03]; V, F = beam(a, b, .15 - k * .018); m.add(V, F, HOT2 if k % 2 else HOT, glow=True)
        if k in (1, 3):
            V, F = beam(b, b + [r.uniform(-.7, .7), -.35, .03], .07); m.add(V, F, HOT, glow=True)
        a = b
    return m


def vent(s=1.):
    """Малая жаровая воронка."""
    r = np.random.default_rng(6); m = Mesh(); k = 11; w = r.uniform(.85, 1.15, k)
    V, F = lathe([(-.1, 1.15 * w), (.35, .85 * w), (.75 * r.uniform(.85, 1.15, k), .55 * w), (.35, .4)], k, cap=False); m.add(V * s, F, '#4f464f', jitter=.08, rng=r)
    V, F = lathe([(.4, .46), (.42, .01)], k); m.add(V * s, F, HOT2, glow=True)
    return m


def volcano():
    r = np.random.default_rng(9); m = Mesh(); k = 17; w = lambda: r.uniform(.9, 1.1, k)
    a = [(-.4, 5.2 * w()), (.9, 4.2 * w()), (2.4, 3.1 * w()), (4.1, 2.2 * w()), (5.6 + r.normal(0, .3, k), 1.55 * w()), (4.9, 1.15)]
    V, F = lathe(a, k, cap=False); t = np.clip(V[:, 1:2] / 5.6, 0, 1); m.add(V, F, hexc('#5f555d') * (1 - t) + hexc('#3f3742') * t, jitter=.09, rng=r)
    V, F = lathe([(5.0, 1.25), (5.05, .01)], k); m.add(V, F, HOT2, glow=True)
    for q in (.7, 1.9, 3.3, 5.2):                      # огненные жилы по склонам
        p = np.array([math.cos(q) * 1.5, 5.6, math.sin(q) * 1.5])
        for i in range(5):
            y = p[1] - 1.05; R = 1.5 + (5.6 - y) * .66; q += r.normal(0, .07); e = np.array([math.cos(q) * R, y, math.sin(q) * R]); V, F = beam(p, e, .3 - i * .04, .2); m.add(V, F, HOT if i % 2 else HOT2, glow=True); p = e
    return m


# ---------------- древо ----------------
def crown(m, at, R, r, n=7, fruit=True):
    at = np.asarray(at, float)
    for a in np.arange(n) / n * math.tau:
        d = R * r.uniform(.85, 1.2); e = at + [math.cos(a) * d, r.uniform(-.5, .5) * R * .5, math.sin(a) * d]; limb(m, [at - [0, R * .75, 0], (at + e) / 2 - [0, R * .3, 0], e], R * .16, R * .06, BARK, r, 6)
        V, F = blob(R * r.uniform(.55, .74), 2, (1.15, .75, 1.15), .07, r, e + [0, R * .2, 0]); m.add(V, F, LEAF[int(r.integers(3))], wind=.25, jitter=.05, rng=r, top='#b9d48a')
        if fruit:
            q = e + [r.normal(0, .3) * R, -R * r.uniform(.35, .62), r.normal(0, .3) * R]; limb(m, [q + [0, R * .5, 0], q], .03, .03, BARK, r, 4); V, F = blob(R * .055, 1, rng=r, pos=q); m.add(V, F, '#ffe08a', glow=True)
    V, F = blob(R * .95, 2, (1.2, .75, 1.2), .06, r, at + [0, R * .65, 0]); m.add(V, F, LEAF[1], wind=.25, jitter=.05, rng=r, top='#c6dd95')


def elder(H, R, w):
    r = np.random.default_rng(4); m = Mesh(); limb(m, [(0, -.5, 0), (.12, H * .25, 0), (-.1, H * .55, .1), (.15, H * .85, 0)], w, w * .55, BARK, r, 9)
    for a in np.arange(8) / 8 * math.tau + .2:         # лапы корней у подножия
        d = np.array([math.cos(a), 0, math.sin(a)]); s = np.array([-d[2], 0, d[0]]) * r.normal(0, .5); limb(m, [d * w * .5 + [0, w * 1.1, 0], d * w * 1.3 + [0, w * .4, 0] + s * .3, d * w * 2.3 + [0, .08, 0] + s, d * w * 3.4 + [0, -.15, 0] + s * 2], w * .38, w * .1, BARK2, r)
    crown(m, (.1, H, 0), R, r); return m


def root_rim(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for x in (-.45, .05, .5):
        q = np.array([x, .1, -.2]); pts = [q, q + [0, .06, .42]]; q = pts[-1]
        for k in range(int(r.integers(4, 8))):
            q = q + [r.normal(0, .22), -r.uniform(.4, .8), r.normal(.02, .07)]; pts.append(q)
        limb(m, pts, r.uniform(.12, .24), .04, BARK if x else BARK2, r, 5)
    return m


def root_arch():
    r = np.random.default_rng(2); m = Mesh(); t = np.linspace(0, math.pi, 9); limb(m, [(-math.cos(a) * 1.75, math.sin(a) * 1.9 - .15, math.sin(a * 2) * .18) for a in t], .34, .24, BARK2, r, 7); limb(m, [(-math.cos(a) * 1.6, math.sin(a) * 1.55 - .15, .3 - math.sin(a) * .5) for a in t], .16, .12, BARK, r, 6)
    for k in range(5):
        a = r.uniform(.5, 2.6); V, F = blob(r.uniform(.16, .28), 1, (1.3, .6, 1), .1, r, (-math.cos(a) * 1.75, math.sin(a) * 1.9 + .12, 0)); m.add(V, F, LEAF[k % 3], wind=.1, jitter=.05, rng=r)
    return m


def mushrooms():
    r = np.random.default_rng(5); m = Mesh()
    for x, z, h in [(0, 0, .62), (.34, .14, .4), (-.28, .2, .34), (.1, -.32, .28), (-.2, -.2, .5)]:
        V, F = lathe([(-.05, .07), (h, .05)], 6, pos=(x, 0, z)); m.add(V, F, '#efe2cb', jitter=.03, rng=r); V, F = lathe([(h - .06, h * .42), (h + h * .12, h * .34), (h + h * .3, .01)], 8, r.uniform(0, 1), pos=(x, 0, z)); m.add(V, F, '#c8705c' if h > .35 else '#d99a5e', jitter=.05, rng=r)
    return m


# ---------------- город ----------------
def paving(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for i, z in enumerate((-.66, -.22, .22, .66)):
        for x in (-.68, -.2, .28, .76):
            if r.random() < .86:
                V, F = box(.44, .07, .4, wob=.012, rng=r); F = [f for f in F if V[list(f), 1].min() > .035]; m.add(V + [x - (i % 2) * .16, -.02 + r.uniform(0, .015), z], F, '#c9bdae' if r.random() < .7 else '#b1a59b', jitter=.05, rng=r)
    return m


def masonry_rim(seed):
    r = np.random.default_rng(seed); m = Mesh()
    for k in range(3):
        for x in (-.44, 0, .44):
            if r.random() < (.95, .8, .5)[k]:
                V, F = box(.43, .31, .55, wob=.02, rng=r); m.add(V + [x, -.27 - k * .32, r.uniform(-.05, .14)], F, BRICK if r.random() < .6 else BRICK2, jitter=.08, rng=r)
    return m


def cellar_rim(lit):
    r = np.random.default_rng(3 + lit); m = Mesh(); a = np.linspace(0, math.pi, 8); V = np.array([(-.6, 0, 0), (.6, 0, 0)] + [(math.cos(t) * .6, .75 + math.sin(t) * .5, 0) for t in a]) + [0, -2.05, .34]
    m.add(V, [(0, 1, 2)] + [(0, j, j + 1) for j in range(2, 9)], WARM if lit else '#3d3440', glow=bool(lit))
    for t in a:
        V, F = box(.25, .26, .5, wob=.01, rng=r, R=rot(rz=t - math.pi / 2)); m.add(V + [math.cos(t) * .66, -1.3 + math.sin(t) * .56, .2], F, BRICK, jitter=.07, rng=r)
    for x in (-.72, .72):
        for y in (-2.1, -1.68):
            V, F = box(.28, .42, .52, wob=.012, rng=r); m.add(V + [x, y, .2], F, BRICK2, jitter=.07, rng=r)
    V, F = box(1.75, .16, .6, wob=.01, rng=r); m.add(V + [0, -2.24, .24], F, STONE2, jitter=.05, rng=r)
    return m


def wall(broken):
    r = np.random.default_rng(7 + broken); m = Mesh(); top = (lambda x: 1.9 * (1 - (x + 1) / 2.1) + r.uniform(-.2, .2)) if broken else None; bricks(m, 2.05, 1.9, r, .62, -.12, top)
    if not broken:
        for x in (-.75, 0, .75):
            V, F = box(.42, .4, .55, wob=.015, rng=r); m.add(V + [x, 1.95, 0], F, '#c7bbae', jitter=.05, rng=r)
    else:
        for k in range(6):
            V, F = box(.4, .3, .4, wob=.03, rng=r, R=rot(*r.uniform(-.5, .5, 3))); m.add(V + [r.uniform(.3, 1.3), -.05, r.uniform(-.8, .8)], F, STONE2, jitter=.06, rng=r)
    return m


def gate():
    r = np.random.default_rng(1); m = Mesh()
    for x in (-1.5, 1.5):
        bricks(m, 1.0, 2.9, r, 1.0, -.12, x0=x)
        V, F = lathe([(2.75, .82), (3.0, .82), (4.0, .02)], 6, pos=(x, 0, 0)); m.add(V, F, '#7d8fa6', jitter=.05, rng=r)
    for t in np.linspace(0, math.pi, 9):
        V, F = box(.42, .42, .8, wob=.015, rng=r, R=rot(rz=t - math.pi / 2)); m.add(V + [math.cos(t) * 1.0, 1.55 + math.sin(t) * .8, 0], F, '#c7bbae', jitter=.05, rng=r)
    return m


def fountain():
    r = np.random.default_rng(1); m = Mesh(); V, F = lathe([(-.1, 1.15), (.42, 1.1), (.46, .92), (.26, .9)], 10, cap=False); m.add(V, F, STONE, jitter=.05, rng=r); V, F = lathe([(.3, .92), (.32, .01)], 10); m.add(V, F, '#7fc9d3', jitter=.03, rng=r)
    V, F = lathe([(.2, .24), (1.0, .15), (1.06, .5), (1.18, .52), (1.12, .1), (1.5, .1), (1.62, .01)], 8); m.add(V, F, '#c7bbae', jitter=.05, rng=r)
    for a in np.arange(5) * 1.257:
        d = np.array([math.cos(a), 0, math.sin(a)]); V, F = beam(d * .5 + [0, 1.12, 0], d * .72 + [0, .34, 0], .07); m.add(V, F, '#d8f2f3')
    return m


def lamp():
    r = np.random.default_rng(1); m = Mesh(); V, F = lathe([(-.1, .1), (.12, .1), (.16, .045), (1.45, .035)], 6); m.add(V, F, '#4e4a55'); V, F = lathe([(1.42, .08), (1.7, .13)], 5); m.add(V, F, WARM, glow=True); V, F = lathe([(1.7, .19), (1.88, .01)], 5); m.add(V, F, '#4e4a55')
    return m


def columns():
    r = np.random.default_rng(8); m = Mesh()
    for x, z, h in [(-1, -.6, 2.3), (0, -.6, 2.3), (1, -.6, 1.2), (-1, .6, 1.7), (1, .6, .6)]:
        V, F = box(.52, .16, .52, pos=(x, -.03, z), wob=.01, rng=r); m.add(V, F, STONE2, jitter=.05, rng=r); V, F = lathe([(.12, .2), (h, .165)], 8, pos=(x, 0, z)); m.add(V, F, '#d3c8ba', jitter=.04, rng=r)
    V, F = box(1.5, .24, .46, pos=(-.5, 2.3, -.6), wob=.015, rng=r); m.add(V, F, '#c7bbae', jitter=.05, rng=r); V, F = lathe([(0, .17), (1.1, .17)], 8); m.add(V @ rot(rz=1.5, ry=.5).T + [.9, .16, .15], F, '#d3c8ba', jitter=.05, rng=r)
    return m


# ---------------- места для заданий ----------------
def shrine():
    r = np.random.default_rng(1); m = Mesh()
    for k, (w, h) in enumerate(((1.7, .18), (1.25, .18))):
        V, F = box(w, h, w * .8, pos=(0, k * .18 - .04, 0), bevel=.03, wob=.012, rng=r); m.add(V, F, STONE2 if k else STONE, jitter=.04, rng=r)
    V, F = box(.62, 1.35, .3, pos=(0, .3, -.12), bevel=.04, taper=.72, wob=.012, rng=r); m.add(V, F, '#c3b9b0', jitter=.04, rng=r)
    for a, b in [((0, .65), (0, 1.35)), ((-.13, 1.15), (0, .95)), ((.13, 1.15), (0, .95)), ((-.1, .72), (.1, .72))]:
        V, F = beam((a[0], a[1], .045), (b[0], b[1], .035), .05); m.add(V, F, RUNE, glow=True)
    return m


def obelisk():
    r = np.random.default_rng(2); m = Mesh(); V, F = box(.95, .22, .95, pos=(0, -.04, 0), bevel=.03, wob=.01, rng=r); m.add(V, F, STONE2); V, F = lathe([(.1, .38), (2.5, .22), (2.9, .01)], 4, math.pi / 4); m.add(V, F, '#8b8494', jitter=.05, rng=r)
    for y in (.8, 1.3, 1.8):
        V, F = box(.2, .07, .56 - y * .08, pos=(0, y, 0)); m.add(V, F, RUNE, glow=True)
    return m


def statue():
    r = np.random.default_rng(3); m = Mesh(); V, F = box(.9, .6, .9, pos=(0, -.06, 0), bevel=.04, wob=.01, rng=r); m.add(V, F, STONE2, jitter=.04, rng=r); c = '#c3bbb4'
    V, F = lathe([(.5, .34), (1.3, .24), (1.62, .3), (1.78, .12)], 7); m.add(V, F, c, jitter=.05, rng=r); V, F = blob(.19, 1, (1, 1.15, 1), .04, r, (0, 1.95, 0)); m.add(V, F, c); V, F = beam((-.26, 1.55, 0), (-.42, 1.05, .3), .13); m.add(V, F, c)
    V, F = beam((.3, 1.56, 0), (.44, 1.85, .22), .13); m.add(V, F, c); V, F = beam((.44, .5, .26), (.46, 2.6, .24), .06); m.add(V, F, '#a79c95')
    return m


def cave():
    """Вход в пещеру: ставится у подножия скалы, проём смотрит по оси Z."""
    r = np.random.default_rng(4); m = Mesh(); a = np.linspace(0, math.pi, 8); V = [(-.72, -.1, 0), (.72, -.1, 0)] + [(math.cos(t) * .72, .55 + math.sin(t) * .8, 0) for t in a]; m.add(np.array(V) + [0, 0, .12], [(0, 1, 2)] + [(0, j, j + 1) for j in range(2, 9)], '#2e2836')
    for t in np.linspace(-.25, math.pi + .25, 9):
        V, F = rock(r.uniform(.34, .5), r, (1, .9, 1), pos=(math.cos(t) * 1.02, .5 + math.sin(t) * 1.0, .02)); m.add(V, F, '#9a9094', jitter=.05, rng=r)
    for x in (-.62, .62):
        V, F = beam((x, -.1, .36), (x * .94, 1.25, .36), .13); m.add(V, F, '#6d5348')
    V, F = beam((-.8, 1.25, .36), (.8, 1.3, .36), .15); m.add(V, F, '#7d6250'); V, F = blob(.09, 1, rng=r, pos=(.62, 1.05, .48)); m.add(V, F, WARM, glow=True)
    return m


def signpost():
    r = np.random.default_rng(5); m = Mesh(); V, F = beam((0, -.1, 0), (.03, 1.25, 0), .09); m.add(V, F, '#6d5348')
    for y, k in ((.98, 1), (.7, -1)):
        V, F = box(.62, .19, .05, pos=(k * .2, y, .06), wob=.01, rng=r); m.add(V, F, '#b08d6c', jitter=.05, rng=r)
    return m


def bones():
    """Остов древнего зверя."""
    r = np.random.default_rng(6); m = Mesh(); c = '#e6dcc8'
    for i in range(6):
        x = i * .52 - 1.4; h = 1.25 - abs(i - 2) * .16; V, F = lathe([(0, .1), (.3, .1)], 5); m.add(V @ rot(rz=1.57).T + [x + .15, h * .92, 0], F, c, jitter=.04, rng=r)
        for k in (-1, 1):
            limb(m, [(x, h * .95, 0), (x + .05, h * .9, k * .55), (x + .08, h * .4, k * .78), (x + .02, -.08, k * .6)], .07, .035, c, r, 5)
    V, F = blob(.42, 1, (1.35, .8, .85), .08, r, (2.0, .3, .1)); m.add(V, F, c, jitter=.05, rng=r)
    for k in (-1, 1):
        limb(m, [(2.0, .5, k * .2), (1.8, .95, k * .5), (2.2, 1.25, k * .62)], .09, .02, c, r, 5)
    return m


ALL = dict(
    crystal_a=lambda: crystal(1, GEMS['a']), crystal_b=lambda: crystal(2, GEMS['b']), crystal_c=lambda: crystal(3, GEMS['c']), crystal_heart=crystal_heart,
    crystal_a_rim=lambda: crystal_rim(4, GEMS['a']), crystal_b_rim=lambda: crystal_rim(5, GEMS['b']), crystal_c_rim=lambda: crystal_rim(6, GEMS['c']),
    icicle_a_rim=lambda: icicles(1), icicle_b_rim=lambda: icicles(2, True), ice_rim=ice_rim, ice_spike=lambda: ice_spike(1), glacier=glacier,
    basalt=lambda: basalt(1), basalt_a_rim=lambda: basalt_rim(1), basalt_b_rim=lambda: basalt_rim(2), crack_a_rim=lambda: crack_rim(1), crack_b_rim=lambda: crack_rim(5), vent=vent, volcano=volcano,
    elder=lambda: elder(6.2, 3.1, 1.25), elder_young=lambda: elder(3.6, 1.55, .5), root_a_rim=lambda: root_rim(1), root_b_rim=lambda: root_rim(2), root_arch=root_arch, mushrooms=mushrooms,
    paving_a=lambda: paving(1), paving_b=lambda: paving(2), masonry_a_rim=lambda: masonry_rim(1), masonry_b_rim=lambda: masonry_rim(2), cellar_rim=lambda: cellar_rim(0), cellar_lit_rim=lambda: cellar_rim(1),
    wall=lambda: wall(0), wall_broken=lambda: wall(1), gate=gate, fountain=fountain, lamp=lamp, columns=columns,
    shrine=shrine, obelisk=obelisk, statue=statue, cave=cave, signpost=signpost, bones=bones)


def make(n):
    return n, save(f'{OUT}/{n}.glb', {n: ALL[n]()}, .8, not n.endswith('_rim'))


if __name__ == '__main__':
    with Pool(4) as p:
        for n, k in p.imap(make, sys.argv[1:] or ALL):
            print(f'{n} {k}', end='; ')
    print()
