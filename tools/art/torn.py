"""Рваный край: остров как вырванный кусок материка.

Меняется только вид: обрыв со слоями земли, корни, обломки в море. Клетки, высоты и проходы
остаются прежними, поэтому здесь свой генератор случая, а основной конвейер сбивать нельзя.
"""
import math
import numpy as np
from shapely.geometry import Polygon, Point
from shapely.ops import unary_union
from common import hexc, box, beam, rock

SOIL, CLAY, CLAY2 = hexc('#5a4034'), hexc('#a2805f'), hexc('#7d5b4a')
STONE, STONE2, DEEP = hexc('#98918f'), hexc('#77717a'), hexc('#454152')
ROOT_C, ROOT_D = hexc('#5b4235'), hexc('#7a5a43')
ROAD, COBBLE = hexc('#b8ab96'), hexc('#a9a19a')

# слои сверху вниз: глубина нижней границы, цвет, вынос наружу у этой границы
BANDS = [(.34, SOIL, .07), (.57, CLAY, -.05), (.78, CLAY2, .2), (1.6, STONE, -.1)]


def jagged(poly, rng, calm=None, keep=0.0):
    """Рваный контур: выступы только наружу, чтобы вся прежняя суша осталась под ногами."""
    P = Polygon(poly)
    L = P.exterior.length; n = max(12, int(L / .5))
    pts = np.array([P.exterior.interpolate(i / n * L).coords[0] for i in range(n)])
    t = np.roll(pts, -4, 0) - np.roll(pts, 4, 0)     # нормаль по широкому окну: зубцы не пересекаются
    out = np.stack([t[:, 1], -t[:, 0]], 1); out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-9
    off = np.zeros(n); i = 0; prev = .2
    while i < n:                                     # прямые сколы от точки к точке и изредка длинные острые клинья
        w = int(rng.integers(2, 7)); big = rng.random() < .22
        tip = rng.uniform(1.3, 2.5) if big else rng.uniform(0, .75)
        for k in range(w):
            if i + k < n:
                off[i + k] = prev + (tip - prev) * (k + 1) / w
        prev = rng.uniform(0, .2) if big or rng.random() < .3 else tip      # после клина обрыв ступенькой
        i += w
    off += rng.uniform(-.09, .14, n)
    off = np.maximum(off, .02)
    if calm is not None:                             # у причала берег ровный
        d = np.linalg.norm(pts - calm, axis=1)
        off *= np.clip((d - 1.6) / 2.0, keep, 1)
    q = pts + out * off[:, None]
    Q = Polygon(q)
    if not Q.is_valid:
        Q = unary_union([Q.buffer(0), P])
        if Q.geom_type != 'Polygon':
            Q = max(Q.geoms, key=lambda g: g.area)
        q = np.array(Q.exterior.coords)[:-1]
        if not Polygon(q).exterior.is_ccw:
            q = q[::-1]
    return q


def _outward(poly):
    t = np.roll(poly, -1, 0) - np.roll(poly, 1, 0)
    out = np.stack([t[:, 1], -t[:, 0]], 1)
    return out / (np.linalg.norm(out, axis=1, keepdims=True) + 1e-9)


def _strip(mesh, a, b, ca, cb, out, rng, jit=.05):
    n = len(a)
    q = np.concatenate([a, b]); i = np.arange(n); j = (i + 1) % n
    F = np.concatenate([np.stack([i, j, i + n], 1), np.stack([j, j + n, i + n], 1)])
    nn = np.cross(q[F[:, 1]] - q[F[:, 0]], q[F[:, 2]] - q[F[:, 0]])
    o = np.concatenate([out, out])
    if (nn[:, 0] * o[:, 0] + nn[:, 2] * o[:, 1]).sum() < 0:
        F = F[:, ::-1]
    mesh.add(q, F, np.concatenate([ca, cb]), jitter=jit, rng=rng)


def cliff(mesh, poly, ytop, grass, sea, rng, roots=True):
    """Обрыв от кромки травы до воды: дёрн, земля, глина, камень, рваный низ с подмывом."""
    n = len(poly); out = _outward(poly)

    def ring(off, y):
        return np.stack([poly[:, 0] + out[:, 0] * off, y, poly[:, 1] + out[:, 1] * off], 1)

    one = np.ones((n, 1))
    lipd = rng.uniform(.14, .36, n); lipo = rng.uniform(.06, .17, n)
    lip = [ring(0, ytop), ring(lipo, ytop - .05), ring(lipo * .6, ytop - lipd), ring(-.05, ytop - lipd + .03)]
    for k, (ca, cb) in enumerate(((1.02, 1.0), (.92, .72), (.55, .45))):
        _strip(mesh, lip[k], lip[k + 1], one * grass * ca, one * grass * cb, out, rng, .03)
    wave = np.convolve(np.tile(rng.normal(0, .3, n), 3), np.ones(5) / 5, 'same')[n:2 * n]
    face = np.convolve(np.tile(rng.uniform(-.2, .34, n), 3), np.ones(2) / 2, 'same')[n:2 * n]   # столбы и расщелины
    ybot = sea - .35 - rng.uniform(0, .3, n)
    total = ytop - ybot
    prev = ring(np.full(n, -.04), ytop - .06)
    steps = [(d, c, o) for d, c, o in BANDS] + [(None, STONE2, -.28), (None, DEEP, -.55)]
    for k, (d, col, ledge) in enumerate(steps):
        if d is None:
            y = ytop - total * (1 if k == len(steps) - 1 else .83)
            o = face * .4 + ledge + rng.normal(0, .07, n)
        else:
            y = np.maximum(ytop - d - wave - .06, ytop - total * (.5 + .07 * k))
            o = face * min(1, .25 + d) + ledge + rng.normal(0, .035, n) - .04
        cur = ring(o, y)
        c = np.clip(one * col * (1 + rng.normal(0, .045, n))[:, None], 0, 1)
        _strip(mesh, prev, cur, c, c, out, rng)
        prev = cur
    if not roots:
        return
    # плиты, торчащие из слоёв
    for i in range(0, n, 3):
        if rng.random() < .35:
            d = rng.uniform(.35, max(.4, total[i] - .5)); p = poly[i] + out[i] * (face[i] * .7 + .02)
            V, F = rock(rng.uniform(.14, .34), rng, (1, .55, 1), pos=(p[0], ytop[i] - d, p[1]), sub=1)
            mesh.add(V, F, CLAY2 if d < .9 else STONE, jitter=.06, rng=rng)
    for i in range(0, n, 2):                          # корни свисают из дёрна
        if rng.random() > .42:
            continue
        for _ in range(int(rng.integers(1, 4))):
            side = np.array([-out[i, 1], out[i, 0]])
            p = np.array([poly[i, 0], ytop[i] - lipd[i] * .7, poly[i, 1]])
            p[[0, 2]] += out[i] * .06 + side * rng.uniform(-.25, .25)
            L = rng.uniform(.35, 1.1); seg = 3; thick = rng.uniform(.045, .08); c = ROOT_C if rng.random() < .6 else ROOT_D
            for s in range(seg):
                q = p.copy(); q[1] -= L / seg * rng.uniform(.7, 1.3)
                q[[0, 2]] += out[i] * (.1 if s == 0 else rng.uniform(-.06, .08)) + side * rng.uniform(-.13, .13)
                V, F = beam(p, q, thick * (1 - s / (seg + .5))); mesh.add(V, F, c, jitter=.08, rng=rng)
                p = q


def chunk(mesh, x, z, rx, rz, top, grass, sea, rng, tilt=(0., 0.), roots=True):
    """Отколовшийся кусок в море: тот же разрез земли, что и у большого острова."""
    n = 13; a = (np.arange(n) + rng.uniform(-.3, .3, n)) / n * math.tau
    r = 1 + .28 * np.cos(2 * (a - rng.uniform(0, 6.28))) + rng.uniform(-.14, .14, n)     # вытянутый ломоть
    for i in rng.choice(n, 3, replace=False):        # один-два острых угла и скол
        r[i] *= rng.choice([.68, 1.3, 1.38])
    poly = np.stack([x + np.cos(a) * rx * r, z + np.sin(a) * rz * r], 1)
    y = top + (poly[:, 0] - x) * tilt[0] + (poly[:, 1] - z) * tilt[1]
    V = np.concatenate([np.stack([poly[:, 0], y, poly[:, 1]], 1), [[x, top + .06, z]]])
    i = np.arange(n); F = np.stack([i, np.full(n, n), (i + 1) % n], 1)
    nn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    if nn[:, 1].sum() < 0:
        F = F[:, ::-1]
    mesh.add(V, F, grass, jitter=.04, rng=rng)
    cliff(mesh, poly, y, grass, sea, rng, roots)
    return Polygon(poly)


def cobbles(mesh, a, b, y, rng, wide=.95, fade=False):
    """Обломанная мостовая: плиты вдоль дороги, к краю всё реже. y(x, z) - высота земли."""
    a, b = np.array(a, float), np.array(b, float); d = b - a; L = np.linalg.norm(d); d /= L
    side = np.array([d[1], -d[0]]); yaw = math.atan2(d[0], d[1])
    for t in np.arange(0, L, .34):
        for s in np.arange(-wide / 2, wide / 2, .32):
            if rng.random() < (.18 + .5 * t / L if fade else .12):
                continue
            p = a + d * (t + rng.normal(0, .04)) + side * (s + .16 + rng.normal(0, .03))
            h = y(*p)
            if h is None:
                continue
            V, F = box(.27, .07, .29, wob=.014, rng=rng)
            c, sn = math.cos(yaw), math.sin(yaw)
            V = np.stack([V[:, 0] * c + V[:, 2] * sn, V[:, 1], -V[:, 0] * sn + V[:, 2] * c], 1)
            mesh.add(V + [p[0], h - .035 + rng.uniform(0, .015), p[1]], F, COBBLE, jitter=.07, rng=rng)


def overhang(mesh, edge, d, y, rng, wide=1.0):
    """Плиты, съехавшие с обрыва там, где дорога обрывается."""
    d = np.array(d, float); d /= np.linalg.norm(d); side = np.array([d[1], -d[0]])
    for i in range(9):
        t = rng.uniform(-.1, .75); p = np.array(edge) + d * t + side * rng.uniform(-wide / 2, wide / 2)
        R = _tilt(rng, .25 + t * .8)
        V, F = box(rng.uniform(.2, .4), .09, rng.uniform(.2, .4), wob=.014, rng=rng)
        mesh.add(V @ R.T + [p[0], y - .05 - max(0, t) ** 1.4 * 1.5, p[1]], F, COBBLE, jitter=.07, rng=rng)


def _tilt(rng, k):
    ax, az = rng.uniform(-k, k, 2)
    cx, sx, cz, sz = math.cos(ax), math.sin(ax), math.cos(az), math.sin(az)
    return np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]) @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])


def slab(mesh, poly_pts, grass, sea, rng, k=12, calm=None):
    """Ломти, отколовшиеся от края и осевшие в воду под самым берегом."""
    P = Polygon(poly_pts); L = P.exterior.length
    out = []
    for i in range(k):
        t = (i + rng.uniform(.2, .8)) / k
        a = np.array(P.exterior.interpolate(t * L).coords[0]); b = np.array(P.exterior.interpolate((t * L + .4) % L).coords[0])
        d = b - a; d /= np.linalg.norm(d) + 1e-9; nrm = np.array([d[1], -d[0]])
        c = a + nrm * rng.uniform(.9, 1.7)
        if P.distance(Point(c)) < .5 or calm is not None and np.linalg.norm(c - calm) < 4:
            continue
        r = rng.uniform(.3, .75); top = sea + rng.uniform(.2, .85)
        out.append(chunk(mesh, c[0], c[1], r, r * rng.uniform(.55, .85), top, grass, sea, rng, (rng.uniform(-.45, .45), rng.uniform(-.45, .45)), roots=False))
    return out
