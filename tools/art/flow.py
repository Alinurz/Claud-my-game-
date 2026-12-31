"""Текучее на острове: реки, озёра, лава. Отдельная сетка water в модели острова, течение рисует shaders/flow.gdshader.

Каналы: COLOR.r поперёк (0 и 1 берега), COLOR.g 1 у падающей воды, COLOR.b 1 у стоячей, UV.y метры вдоль течения.
"""
import math
import numpy as np
from scipy import ndimage as ndi
from shapely.geometry import Polygon, Point
from common import rock


def raw(x):
    """Цвет вершины записывается линейным, поэтому служебные числа переводятся заранее."""
    return x * 12.92 if x <= .0031308 else 1.055 * x ** (1 / 2.4) - .055


def smooth(pts):
    pts = np.array(pts, float); n = max(40, len(pts) * 9); t = np.linspace(0, len(pts) - 1, n)
    q = np.stack([np.interp(t, range(len(pts)), pts[:, i]) for i in (0, 1)], 1)
    return ndi.gaussian_filter1d(q, 5.5, axis=0, mode='nearest')


def _up(V, F):
    V, F = np.array(V), np.array(F); n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); F[n[:, 1] < 0] = F[n[:, 1] < 0][:, ::-1]
    return V, F


def fall(water, p, d, w, L, rng, push=.6, along=0.):
    """Струя: сначала дугой наружу, потом отвесно. Две полосы внахлёст дают толщину."""
    d = np.asarray(d, float); s = np.array([d[1], -d[0]]); seg = max(4, int(L / .7))
    for k, (o0, wk) in enumerate(((0, 1.), (.14, .62))):
        V, F, C, W = [], [], [], []
        for i in range(seg + 1):
            t = i / seg * L; o = push * (1 - math.exp(-1.6 * t)) + o0 * min(1, t * 3); ww = w * wk * (1 + .018 * t)
            for e in (0, 1):
                a = (e - .5) * ww + (rng.uniform(-.1, .1) * w if k else 0); V.append((p[0] + d[0] * o + s[0] * a, p[1] - t, p[2] + d[1] * o + s[1] * a)); C.append((float(e), 1., 0.)); W.append(along + t + k * 3.7)
            if i:
                F += [(2 * i - 2, 2 * i - 1, 2 * i), (2 * i - 1, 2 * i + 1, 2 * i)]
        water.add(V, F, np.array(C), wind=np.array(W))


def river(water, terrain, pts, w, coasts, height, bank, stone, rng, drop):
    """Лента по земле: на ярусах падает порогом, за краем острова уходит в бездну. Возвращает место, где срывается."""
    P = max((Polygon(c) for c in coasts), key=lambda g: g.contains(Point(pts[0])) * 1e6 + g.area); keep, H = [], []
    for p in pts:
        if not P.contains(Point(p)):
            break
        keep.append(p); H.append(max(.03, height(*p)))
    d = keep[-1] - keep[-5]; d /= np.linalg.norm(d); p = keep[-1].copy()
    while P.contains(Point(p)):
        p = p + d * .05
    keep.append(p + d * .16); H.append(H[-1]); q = np.array(keep); H = np.array(H); n = len(q)
    t = np.gradient(q, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True); s = np.stack([t[:, 1], -t[:, 0]], 1); i = np.arange(n)
    ww = w * (1 + .13 * np.sin(i * .37) + .08 * np.sin(i * .91)); run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    for mesh, k, up in ((terrain, .66, .05), (water, .5, .09)):
        V, F = [], []
        for j in range(n):
            V += [(q[j, 0] + s[j, 0] * e * ww[j], H[j] + up, q[j, 1] + s[j, 1] * e * ww[j]) for e in (-k, k)]
            if j and H[j - 1] - H[j] < .4:
                F += [(2 * j - 2, 2 * j - 1, 2 * j), (2 * j - 1, 2 * j + 1, 2 * j)]
        V, F = _up(V, F)
        if mesh is terrain:
            mesh.add(V, F, bank, jitter=.03, rng=rng)
        else:
            mesh.add(V, F, np.array([(float(j % 2), 0., 0.) for j in range(2 * n)]), wind=np.repeat(run, 2))
    for j in range(1, n):
        if H[j - 1] - H[j] >= .4:
            fall(water, (q[j - 1, 0], H[j - 1] + .1, q[j - 1, 1]), t[j], ww[j], H[j - 1] - H[j] + .05, rng, .45, run[j])
    fall(water, (q[-1, 0], H[-1] + .1, q[-1, 1]), t[-1], ww[-1], drop, rng, .8, run[-1])
    for j in range(2, n - 2, 3):                      # камни по берегам
        for k in (-1, 1):
            if rng.random() < .42:
                c = q[j] + s[j] * k * ww[j] * rng.uniform(.58, .74); V, F = rock(rng.uniform(.1, .24), rng, pos=(c[0], H[j], c[1]), sub=1); terrain.add(V, F, stone, jitter=.06, rng=rng)
    return q[-1]


def lake(water, terrain, x, z, rx, rz, y, bank, stone, rng):
    n = 22; a = np.arange(n) / n * math.tau; r = 1 + ndi.gaussian_filter1d(rng.normal(0, .22, n), 1.3, mode='wrap')
    for mesh, k, up in ((terrain, 1.13, .05), (water, 1., .09)):
        V = [(x + math.cos(t) * rx * k * q, y + up, z + math.sin(t) * rz * k * q) for t, q in zip(a, r)] + [(x, y + up, z)]
        V, F = _up(V, [(i, (i + 1) % n, n) for i in range(n)])
        if mesh is terrain:
            mesh.add(V, F, bank, jitter=.03, rng=rng)
        else:
            mesh.add(V, F, np.array([(0., 0., 1.)] * n + [(raw(.5), 0., 1.)]))
    for t, q in zip(a, r):
        if rng.random() < .5:
            V, F = rock(rng.uniform(.14, .34), rng, pos=(x + math.cos(t) * rx * q * 1.12, y, z + math.sin(t) * rz * q * 1.12), sub=1); terrain.add(V, F, stone, jitter=.06, rng=rng)
