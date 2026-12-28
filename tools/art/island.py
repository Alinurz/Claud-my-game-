"""Остров №1 «Тихая гавань»: рельеф, карта высот, маски земли, расстановка объектов.

План острова задан вручную сеткой уровней (одна клетка = 2 игровых единицы - место одного отряда).
Скрипт превращает план в органичный рельеф и пишет:
  assets/models/island_01.glb          рельеф
  assets/maps/island_01_ground.png     R контактная тень, G тропа, B песок, A тон травы
  assets/maps/island_01_shore.png      16-битное расстояние до берега (R старший байт, G младший)
  assets/maps/island_01.json           клетки, высоты, проходы, расстановка
"""
import json, math, os
import numpy as np
from scipy import ndimage as ndi
from skimage import measure
from PIL import Image
from common import Mesh, hexc, save, rock
from mathutils.geometry import delaunay_2d_cdt
from mathutils import Vector
from shapely.geometry import Polygon, Point

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, '../..')
CELL = 2.0
PLAN = [
    '........................',
    '.....222222.............',
    '....223333222...222.....',
    '...2233443322.2222222...',
    '...2334444332.2233332...',
    '..22344444333113333332..',
    '..22334443332111333332..',
    '..22333433322111233332..',
    '..122233322221112233221.',
    '.1122222222222111222221.',
    '.11122222222222111222111',
    '.11122222222222111111111',
    '..1112222222222211111111',
    '...11122222222221111111.',
    '....11112222222111111...',
    '.....1111222211111111...',
    '.......1111111111.......',
    '.........111111.........',
    '........................',
]
H = {0: -1.4, 1: .5, 2: 1.65, 3: 3.45, 4: 5.45}
ROWS, COLS = len(PLAN), len(PLAN[0])
grid = np.array([[0 if c == '.' else int(c) for c in row] for row in PLAN])
OX, OZ = -COLS * CELL / 2, -ROWS * CELL / 2
UP = 12          # точек на клетку в рабочей сетке
PAD = 6          # клеток моря вокруг
S = CELL / UP
rng = np.random.default_rng(7)

g = np.pad(grid, PAD)
big = np.kron(g, np.ones((UP, UP), int))
X0, Z0 = OX - PAD * CELL, OZ - PAD * CELL
NZ, NX = big.shape


def noise(shape, scale, seed):
    n = ndi.gaussian_filter(np.random.default_rng(seed).normal(size=shape), scale, mode='wrap')
    return n / n.std()


warp = noise(big.shape, 9, 3) * .05 + noise(big.shape, 4, 4) * .025


def w2p(x, z):
    return (np.asarray(x) - X0) / S - .5, (np.asarray(z) - Z0) / S - .5


def sample(a, x, z, order=1):
    px, pz = w2p(x, z)
    return ndi.map_coordinates(a, [np.atleast_1d(pz), np.atleast_1d(px)], order=order, mode='nearest')


def cell_center(c, r):
    return OX + (c + .5) * CELL, OZ + (r + .5) * CELL


# --- проходы между уровнями: (клетка снизу, клетка сверху, вид) ---
LINKS = [
    ((2, 11), (4, 11), 'ramp'), ((10, 16), (10, 14), 'ramp'), ((15, 10), (13, 10), 'ramp'), ((15, 8), (17, 8), 'ramp'), ((14, 5), (14, 4), 'ramp'),
    ((8, 9), (8, 8), 'stairs'), ((19, 9), (19, 7), 'stairs'),
    ((7, 8), (7, 7), 'stairs_tall'),
]
BRIDGE = ((12, 5), (15, 5))

region = {}
for L in (1, 2, 3, 4):
    f = ndi.gaussian_filter((big >= L).astype(float), UP * .36)
    region[L] = f + warp * (1 if L < 3 else .8)
mask = {L: region[L] > .5 for L in region}
for L in (3, 2, 1):
    mask[L] |= mask[L + 1]
    region[L] = np.maximum(region[L], region[L + 1] * .98)
sdf = {L: (ndi.distance_transform_edt(~mask[L]) - ndi.distance_transform_edt(mask[L])) * S for L in mask}
near_cliff = sdf[2]                                 # расстояние до массива второго уровня

terrain = Mesh()
GRASS = {1: hexc('#b9c987'), 2: hexc('#a6c07c'), 3: hexc('#9ab877'), 4: hexc('#b4c48a')}
SAND, WET = hexc('#ecdcb6'), hexc('#cdbd9b')
ROCK_T, ROCK_M, ROCK_B = hexc('#c3b5ac'), hexc('#a4979c'), hexc('#7f7689')


def ring_polys(L):
    """Сглаженные контуры уровня, упрощённые до крупных граней."""
    out = []
    for c in measure.find_contours(np.pad(region[L], 1), .5):
        c = c - 1
        p = np.stack([X0 + (c[:, 1] + .5) * S, Z0 + (c[:, 0] + .5) * S], 1)
        poly = Polygon(p)
        if poly.area < 2.5:
            continue
        poly = poly if poly.exterior.is_ccw else Polygon(p[::-1])
        q = np.array(poly.exterior.coords)
        L0 = poly.exterior.length; n = max(8, int(L0 / .62))
        out.append(np.array([poly.exterior.interpolate((i + rng.uniform(-.22, .22)) / n * L0).coords[0] for i in range(n)]))
    return out


def undulate(x, z, L):
    amp = {1: .07, 2: .09, 3: .08, 4: .07}[L]
    return sample(und, x, z) * amp


und = noise(big.shape, 13, 9)
tone = noise(big.shape, 7, 12)


def cap(poly, L):
    """Верх яруса: точки контура + внутренние точки, триангуляция Делоне."""
    P = Polygon(poly); x0, z0, x1, z1 = P.bounds; pts = []
    st = .95
    for i, zz in enumerate(np.arange(z0, z1, st * .87)):
        for xx in np.arange(x0 + (i % 2) * st / 2, x1, st):
            q = (xx + rng.uniform(-.24, .24), zz + rng.uniform(-.24, .24))
            if P.contains(Point(q)) and P.exterior.distance(Point(q)) > .42:
                pts.append(q)
    n = len(poly); allp = [Vector(p) for p in list(poly) + pts]
    v, _, f, *_ = delaunay_2d_cdt(allp, [(i, (i + 1) % n) for i in range(n)], [], 1, 1e-5)
    V2 = np.array([p[:] for p in v]); F = np.array(f)
    a = V2[F[:, 1]] - V2[F[:, 0]]; b = V2[F[:, 2]] - V2[F[:, 0]]
    s = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]
    F[s > 0] = F[s > 0][:, ::-1]
    return V2, F


def height_top(x, z, L):
    h = H[L] + undulate(x, z, L)
    if L == 1:                                      # пляж плавно уходит под воду
        d = -sample(sdf[1], x, z); cl = np.clip((sample(near_cliff, x, z) - .5) / 1.6, 0, 1)
        t = np.clip(d / 2.6, 0, 1); t = t * t * (3 - 2 * t)
        h = h * (1 - cl) + (H[1] * t + .05 * (1 - t) + undulate(x, z, 1) * t) * cl
    return h


for L in (1, 2, 3, 4):
    for poly in ring_polys(L):
        V2, F = cap(poly, L)
        y = height_top(V2[:, 0], V2[:, 1], L)
        V = np.stack([V2[:, 0], y, V2[:, 1]], 1)
        k = np.clip(sample(tone, V2[:, 0], V2[:, 1]) * .16, -.3, .3)[:, None]
        C = GRASS[L][None] * (1 + k * np.array([[.55, .28, .1]]))
        # сглаженные нормали: луг мягкий, скалы гранёные
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); N = np.zeros_like(V)
        for i in range(3):
            np.add.at(N, F[:, i], fn)
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        terrain.add(V, F, C, jitter=.012, rng=rng, nrm=N)

        # --- стены ---
        n = len(poly); nx = np.roll(poly, -1, 0) - np.roll(poly, 1, 0)
        out = np.stack([nx[:, 1], -nx[:, 0]], 1); out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-9
        ytop = height_top(poly[:, 0], poly[:, 1], L)
        if L == 1:
            beach = np.clip((sample(near_cliff, poly[:, 0], poly[:, 1]) - .5) / 1.4, 0, 1)
            lv = [(0, 0), (.9, -.35), (2.0, -.95), (3.0, -1.7)]
            rings = [np.stack([poly[:, 0] + out[:, 0] * (o * beach + .22 * (1 - beach) * k), ytop + (dy * (1 + (1 - beach) * .5)) , poly[:, 1] + out[:, 1] * (o * beach + .22 * (1 - beach) * k)], 1) for k, (o, dy) in enumerate(lv)]
            cols = [SAND * (.97 if k == 0 else .9) for k in range(4)]
            for k in range(3):
                q = np.concatenate([rings[k], rings[k + 1]]); i = np.arange(n); j = (i + 1) % n
                Fw = np.concatenate([np.stack([i, i + n, j], 1), np.stack([j, i + n, j + n], 1)])
                Fw = Fw[:, ::-1] if np.cross(q[Fw[0, 1]] - q[Fw[0, 0]], q[Fw[0, 2]] - q[Fw[0, 0]])[1] < 0 else Fw
                bb = np.concatenate([beach, beach])[:, None]
                Cw = np.concatenate([np.repeat(cols[k][None], n, 0), np.repeat(cols[k + 1][None], n, 0)]) * bb + ROCK_M * (1 - bb)
                terrain.add(q, Fw, Cw, jitter=.02, rng=rng)
            continue
        below = np.array([max([l for l in (0, 1, 2, 3) if l < L and (l == 0 or sample(sdf[l], *(p + o * .55))[0] < 0)]) for p, o in zip(poly, out)])
        ybot = np.array([H[b] for b in below]) - .45
        ybot = np.minimum(ybot, np.minimum(np.roll(ybot, 1), np.roll(ybot, -1)))
        # травяная кромка, нависающая над скалой
        lipd = rng.uniform(.13, .34, n); lipo = rng.uniform(.05, .13, n)
        lip = [np.stack([poly[:, 0], ytop, poly[:, 1]], 1),
               np.stack([poly[:, 0] + out[:, 0] * lipo, ytop - .06, poly[:, 1] + out[:, 1] * lipo], 1),
               np.stack([poly[:, 0] + out[:, 0] * lipo * .7, ytop - lipd, poly[:, 1] + out[:, 1] * lipo * .7], 1),
               np.stack([poly[:, 0] - out[:, 0] * .06, ytop - lipd + .02, poly[:, 1] - out[:, 1] * .06], 1)]
        # скала: вертикальные контрфорсы и слоистость
        NR = max(4, int((H[L] - ybot.min()) / .55)); col_off = np.zeros(n)
        i = 0
        while i < n:                                # группы по 1-3 ребра образуют столбы
            w = rng.integers(1, 4); col_off[i:i + w] = rng.uniform(-.04, .3); i += w
        lay = rng.uniform(-.07, .1, NR + 1); wall = []
        for k in range(NR + 1):
            t = k / NR; yy = (ytop - .1) * (1 - t) + ybot * t + (rng.normal(0, .09, n) if 0 < k < NR else 0)
            o = col_off * (.35 + .65 * min(1, t * 2.2)) + lay[k] + .2 * t ** 1.4 + rng.normal(0, .045, n) - .04
            if k == 0:
                o = o * .3 - .05
            wall.append(np.stack([poly[:, 0] + out[:, 0] * o, yy, poly[:, 1] + out[:, 1] * o], 1))

        def strip(a, b, Ca, Cb, jit, alt=False):
            q = np.concatenate([a, b]); i = np.arange(n); j = (i + 1) % n
            A = np.concatenate([np.stack([i, j, i + n], 1), np.stack([j, j + n, i + n], 1)])
            c0 = q[A[0]].mean(0); nn = np.cross(q[A[0, 1]] - q[A[0, 0]], q[A[0, 2]] - q[A[0, 0]])
            # проверяем ориентацию по внешней нормали контура
            if nn[0] * out[0, 0] + nn[2] * out[0, 1] + nn[1] * (.3 if not alt else -.3) < 0:
                A = A[:, ::-1]
            terrain.add(q, A, np.concatenate([Ca, Cb]), jitter=jit, rng=rng)

        one = np.ones((n, 1)); gl = GRASS[L]
        strip(lip[0], lip[1], one * gl * 1.02, one * gl * 1.0, .02)
        strip(lip[1], lip[2], one * gl * .93, one * gl * .78, .035)
        strip(lip[2], lip[3], one * gl * .6, one * gl * .5, .02, True)
        band = rng.normal(0, .035, NR + 1)

        def rc(P, k):
            t = np.clip((ytop - P[:, 1]) / 3.2, 0, 1)[:, None]
            c = ROCK_T * (1 - t) + ROCK_M * t
            low = np.clip((.55 - P[:, 1]) / .9, 0, 1)[:, None]
            return (c * (1 - low) + ROCK_B * low) * (1 + band[k])
        for k in range(NR):
            strip(wall[k], wall[k + 1], rc(wall[k], k), rc(wall[k + 1], k + 1), .045)

# --- дороги и проходы ---
heights = np.full(big.shape, H[0])
xs = X0 + (np.arange(NX) + .5) * S; zs = Z0 + (np.arange(NZ) + .5) * S
GX, GZ = np.meshgrid(xs, zs)
for L in (1, 2, 3, 4):
    hh = height_top(GX.ravel(), GZ.ravel(), L).reshape(GX.shape); heights = np.where(mask[L], hh, heights)

props = {}


def put(name, x, z, ry=0., s=1., y=None):
    y = float(sample(heights, x, z, 0)[0]) if y is None else y
    props.setdefault(name, []).append([round(float(v), 3) for v in (x, y, z, ry, s)])


def edge_between(a, b, La):
    """Точка на прямой a-b, где начинается верхний ярус."""
    for t in np.linspace(0, 1, 400):
        p = a + (b - a) * t
        if sample(sdf[La], *p)[0] < 0:
            return p
    raise ValueError('нет кромки')


links_out = []
for (c0, r0), (c1, r1), kind in LINKS:
    a, b = np.array(cell_center(c0, r0)), np.array(cell_center(c1, r1)); Lu = grid[r1, c1]
    e = edge_between(a, b, Lu); d = (b - a) / np.linalg.norm(b - a); e = e + d * .22
    y1 = float(sample(heights, *(e + d * .35), 0)[0]); run = {'ramp': 3.3, 'stairs': 2.5, 'stairs_tall': 2.6}[kind]
    low = e - d * run; y0 = float(sample(heights, *(low - d * .1), 0)[0])
    yaw = math.atan2(-d[0], -d[1])
    links_out.append(dict(kind=kind, top=[*e.tolist(), y1], bottom=[*low.tolist(), y0]))
    if kind == 'ramp':                               # травяной откос с тропой
        m, wn, ln = 7, 9, 8; side = np.array([d[1], -d[0]]); V, C, F = [], [], []
        for i in range(ln + 1):
            t = i / ln; ease = t * .75 + .25 * t * t * (3 - 2 * t)
            for j in range(wn):
                s = j / (wn - 1) * 2 - 1; ww = 1.05 + .3 * (1 - t); q = low + d * run * t
                sk = max(0, abs(s) - .62) / .38; o = s * ww * (1 + sk * (.35 + .4 * t)) + (rng.normal(0, .05) if sk else 0)
                yy = y0 - .04 + (y1 + .015 - y0) * ease; yy = yy - sk ** 1.25 * (yy - y0 + .3)
                p = q + side * o; V.append((p[0], yy, p[1])); C.append(GRASS[max(1, Lu - 1)] * (1 - t) + GRASS[Lu] * t if sk < .9 else ROCK_T)
        for i in range(ln):
            for j in range(wn - 1):
                p = i * wn + j; F += [(p, p + wn, p + 1), (p + 1, p + wn, p + wn + 1)]
        V = np.array(V); F = np.array(F); nn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        if nn[:, 1].sum() < 0:
            F = F[:, ::-1]; nn = -nn
        N = np.zeros_like(V)
        for i in range(3):
            np.add.at(N, F[:, i], nn)
        N /= np.linalg.norm(N, axis=1, keepdims=True); terrain.add(V, F, np.array(C), jitter=.015, rng=rng, nrm=N)
        for s in (-1, 1):
            for t in (.2, .55, .85):
                q = low + d * run * t + side * s * (1.45 + .2 * t); R = rng.uniform(.16, .3)
                W, Fr = rock(R, rng, (1, .9, 1), pos=(q[0], y0 + (y1 - y0) * t * .35, q[1])); terrain.add(W, Fr, ROCK_T, jitter=.04, rng=rng)
    else:
        put(kind, e[0], e[1], yaw, 1., y1 - {'stairs': 1.8, 'stairs_tall': 2.0}[kind])
    # высота на проходе
    rel = np.stack([GX - low[0], GZ - low[1]], -1); al = rel @ d; ac = np.abs(rel @ np.array([d[1], -d[0]]))
    on = (al > -.05) & (al < run + .3) & (ac < (1.0 if kind == 'ramp' else .6))
    heights = np.where(on, np.maximum(heights, y0 + (y1 - y0) * np.clip(al / run, 0, 1)), heights)

(bc0, br0), (bc1, br1) = BRIDGE
pa, pb = np.array(cell_center(bc0, br0)), np.array(cell_center(bc1, br1)); mid = (pa + pb) / 2
ea, eb = edge_between(mid, pa, 3), edge_between(mid, pb, 3)
blen = np.linalg.norm(eb - ea) + .9; bmid = (ea + eb) / 2; byaw = -math.atan2(eb[1] - ea[1], eb[0] - ea[0])
by = (float(sample(heights, *(ea + [-.6, 0]), 0)[0]) + float(sample(heights, *(eb + [.6, 0]), 0)[0])) / 2 + .05
put('bridge', bmid[0], bmid[1], byaw, blen / 5.0, by)

# --- тропы: ломаные через проходы, сглаженные ---
P = cell_center


def link(i, rev=False):
    a = links_out[i]; l = [a['bottom'][:2], a['top'][:2]]; return l[::-1] if rev else l


VIL = P(9.6, 11.3)                                   # деревенская площадь
paths = [
    [P(.9, 11.2), *link(0), P(5.5, 11.2), VIL], [P(10.4, 16.7), *link(1), P(10.2, 13), VIL],
    [VIL, P(12, 10.4), *link(2, True), P(16.4, 10.6), P(19.5, 12), P(21.5, 11.5)], [P(14.6, 8.6), *link(3), P(19, 9.2)],
    [VIL, P(8.6, 10.2), *link(5)], [P(19, 9.2), *link(6), P(19, 6.4)], [links_out[5]['top'][:2], P(7.3, 8.1), *link(7), P(7, 5.6)],
    [links_out[5]['top'][:2], P(9.4, 7), P(11, 6), ea.tolist()], [eb.tolist(), P(16.5, 5.4), P(19, 6.4)],
    [P(15.2, 9.2), P(14.4, 7), P(14.2, 5.8), *link(4), P(15.5, 3.4), P(17.5, 2.9)],
]
pathd = np.full(big.shape, 9.)
for pts in paths:
    pts = np.array(pts, float); t = np.linspace(0, len(pts) - 1, len(pts) * 40)
    q = np.stack([np.interp(t, range(len(pts)), pts[:, i]) for i in (0, 1)], 1); q = ndi.gaussian_filter1d(q, 11, axis=0, mode='nearest')
    px, pz = w2p(q[:, 0], q[:, 1]); m = np.ones(big.shape, bool)
    ok = (px > 0) & (pz > 0) & (px < NX - 1) & (pz < NZ - 1); m[pz[ok].astype(int), px[ok].astype(int)] = False
    pathd = np.minimum(pathd, ndi.distance_transform_edt(m) * S)
sq = np.hypot(GX - VIL[0], GZ - VIL[1]) - .95
pathd = np.minimum(pathd, np.maximum(sq + .4, 0))
pathd += warp * 1.6

# --- постройки ---
solid = np.full(big.shape, 9.)                       # расстояние до занятых мест


def block(x, z, r):
    global solid
    solid = np.minimum(solid, np.hypot(GX - x, GZ - z) - r)


shadow = np.zeros(big.shape)


def contact(x, z, r, k=.5, box=None, ry=0):
    """Мягкая тень-подложка под объектом."""
    global shadow
    if box:
        c, s = math.cos(ry), math.sin(ry); u = (GX - x) * c - (GZ - z) * s; v = (GX - x) * s + (GZ - z) * c
        dd = np.hypot(np.maximum(np.abs(u) - box[0], 0), np.maximum(np.abs(v) - box[1], 0))
    else:
        dd = np.maximum(np.hypot(GX - x, GZ - z) - r * .55, 0)
    shadow = 1 - (1 - shadow) * (1 - k * np.clip(1 - dd / (r * .8), 0, 1) ** 1.6)


def building(name, c, r, ry=0., s=1., rad=1.15, bx=(.85, .65)):
    x, z = P(c, r); y = float(sample(heights, x, z, 0)[0]); put(name, x, z, ry, s, y - .02)
    block(x, z, rad * s); contact(x, z, .9, .6, (bx[0] * s, bx[1] * s), ry)


building('chapel', 6.4, 12.7, .55, 1.15, 1.75, (1.5, .75))
building('house_b', 11.6, 12.2, -.75, 1.15); building('house_a', 7.4, 9.9, .15, 1.12); building('house_c', 11.3, 9.2, -.12, 1.1, 1.3)
building('house_d', 8.1, 13.6, 2.6, 1.12); building('house_a', 12.2, 14.1, -2.2, 1.0); building('house_d', 5.1, 9.3, .5, 1.05)
building('house_b', 18, 12.6, -.35, 1.0); building('house_d', 20.4, 13.1, -1.1, 1.0)
building('tower', 6.2, 4.3, .5, 1.12, 1.35, (.9, .9)); put('pennant', *P(6.2, 4.3), 0, 1.12, float(sample(heights, *P(6.2, 4.3), 0)[0]) - .02)
building('windmill', 18.6, 4.9, .35, 1.2, 1.2, (.85, .85))
building('well', 9.2, 11.6, .3, 1.1, .5, (.3, .3))
building('stall', 10.6, 11.9, -.9, 1., .75, (.5, .4)); building('stall_b', 8.6, 12.5, 2.2, 1., .75, (.5, .4))
building('crops', 14, 12.3, .1, 1.1, 1.5, (0, 0)); building('crops', 14, 13.4, .1, 1.1, 1.5, (0, 0)); building('crops', 17.5, 7.0, .05, 1., 1.4, (0, 0))
for c, r, ry in ((12.9, 11.5, .1), (13.45, 11.5, .1), (14.0, 11.45, .1), (14.5, 11.45, .1)):
    building('fence', c, r, ry, 1.08, .4, (.4, .05))
building('hay', 15.1, 12.6, 0, 1.2, .6, (.2, .2)); building('hay', 19.7, 6.3, 1, 1.1, .6, (.2, .2)); building('hay', 5.9, 9.9, 2, 1., .5, (.2, .2))
building('cart', 12.7, 10.6, 1.9, 1., .6, (.3, .5)); building('barrels', 10.5, 9.7, .3, 1.1, .5, (.2, .2)); building('barrels', 12.4, 12.7, 1.3, 1.1, .5, (.2, .2)); building('log', 4.8, 7.2, .7, 1.2, .5, (.4, .1))
for c, r, ry in ((5, 5.6, .2), (8.2, 4.4, 0), (12.4, 4.45, 0), (15, 5.75, 0), (10.9, 14.2, 0), (1.9, 10.4, 0)):
    building('banner', c, r, ry, 1., .3, (.05, .05))

# причал на южном берегу-востоке: от кромки в море
def shore_from(c, r, dx, dz):
    p = np.array(P(c, r)); d = np.array([dx, dz], float); d /= np.linalg.norm(d)
    while sample(sdf[1], *p)[0] < 0:
        p = p + d * .05
    return p, d


p, d = shore_from(18.5, 13, .45, 1)
yaw = math.atan2(d[0], d[1]); dk = p - d * .9
put('dock', dk[0], dk[1], yaw, 1.35, -.06); block(*dk, 1.2)
s_ = np.array([d[1], -d[0]]); q = p + d * 1.9 + s_ * 1.2; put('boat', q[0], q[1], yaw + 1.45, 1.25, 0.); q = p + d * 1.2 - s_ * 1.15; put('rowboat', q[0], q[1], yaw + 1.7, 1.2, 0.)
p, d = shore_from(4, 13, -.7, 1); q = p - d * .75; put('rowboat', q[0], q[1], .9, 1.2, .16); block(*q, .9)

# морские скалы
stacks = [('stack_a', -20.8, -13.5, 1.15), ('stack_b', -22.2, -10.8, 1.1), ('stack_c', -19.6, -16.2, 1.2), ('stack_a', 23.2, -13.2, .95), ('stack_c', 24.8, -11, 1.1),
          ('stack_b', 4.6, -18.8, 1.0), ('stack_c', 7.2, -18.2, .9), ('stack_b', -18.6, 13.6, .95), ('stack_c', -16.6, 15.4, 1.2), ('stack_c', 21.6, 17.4, 1.0), ('stack_b', 26.5, 5.8, .8), ('stack_c', 27.2, 8, .9)]
for n, x, z, s in stacks:
    put(n, x, z, rng.uniform(0, 6.28), s, 0.)

# --- маски поверхности ---
top = np.zeros(big.shape, int)
for L in mask:
    top[mask[L]] = L
edge = np.minimum.reduce([np.abs(sdf[L]) for L in sdf])   # до ближайшей кромки
sand_w = np.clip((sample(near_cliff, GX.ravel(), GZ.ravel()).reshape(GX.shape) - .3) / 1.4, 0, 1)
inl = -sdf[1] - 2.0 * sand_w - warp * 6
sand = np.where(top == 1, np.clip(.5 - inl / .9, 0, 1), 0)
gully = (GX > P(12.4, 0)[0]) & (GX < P(16.2, 0)[0]) & (GZ < P(0, 5)[1]) & (top == 1)
sand = np.where(gully, np.maximum(sand, .7), sand)
foot = np.zeros(big.shape)                               # затенение у подножия скал
for L in (2, 3, 4):
    foot = np.maximum(foot, np.where(~mask[L], np.clip(1 - sdf[L] / .9, 0, 1) ** 1.5 * .55, 0))

# --- растительность ---
def free(x, z, pad, pathpad=.5, lipd=.45):
    return (sample(solid, x, z)[0] > pad and sample(pathd, x, z)[0] > pathpad and sample(edge, x, z)[0] > lipd and sample(top, x, z, 0)[0] > 0)


placed = []


def scatter(names, n, test, sep, smin, smax, pad=.3, pathpad=.55, lipd=.45, sh=0., blk=0.):
    k = tries = 0
    while k < n and tries < n * 60:
        tries += 1
        x, z = rng.uniform(OX, -OX), rng.uniform(OZ, -OZ)
        if not free(x, z, pad, pathpad, lipd):
            continue
        L = int(sample(top, x, z, 0)[0])
        if not test(x, z, L):
            continue
        if any((x - a) ** 2 + (z - b) ** 2 < (sep + c) ** 2 for a, b, c in placed):
            continue
        nm = names[rng.integers(len(names))]; s = rng.uniform(smin, smax); put(nm, x, z, rng.uniform(0, 6.28), s)
        if sep:
            placed.append((x, z, blk))
        if sh:
            contact(x, z, sh * s, .42)
        k += 1
    return k


forest = noise(big.shape, 16, 21); fz = lambda x, z: sample(forest, x, z)[0]
issand = lambda x, z: sample(sand, x, z)[0] > .4
far = lambda x, z, c, r, d: math.hypot(x - P(c, r)[0], z - P(c, r)[1]) > d
W_ = lambda x: x < P(12, 0)[0]
# хвойный лес на западных террасах, лиственный внизу, цветущие деревья у деревни
scatter(['pine_a', 'pine_b', 'pine_c'], 62, lambda x, z, L: L in (2, 3) and z < P(0, 8.7)[1] and W_(x) and fz(x, z) > -.5, .62, .8, 1.15, .5, .6, .5, .75, .2)
scatter(['pine_a', 'pine_b'], 13, lambda x, z, L: L == 4 and far(x, z, 6.2, 4.3, 2.8), .75, .75, 1.0, .5, .6, .5, .7, .2)
scatter(['pine_a', 'pine_b', 'birch'], 24, lambda x, z, L: not W_(x) and L in (2, 3) and far(x, z, 18.6, 4.9, 3.6), .8, .75, 1.05, .4, .6, .5, .7, .2)
scatter(['tree_a', 'tree_b', 'tree_a', 'tree_gold', 'birch'], 36, lambda x, z, L: L in (1, 2) and z > P(0, 8)[1] and not issand(x, z) and far(x, z, 9.6, 11.3, 2.6), .95, .8, 1.2, .4, .65, .6, .8, .25)
scatter(['tree_pink'], 7, lambda x, z, L: L == 2 and z > P(0, 9)[1] and not far(x, z, 9.6, 11.6, 7), .85, .85, 1.1, .3, .55, .6, .8, .25)
scatter(['bush_a', 'bush_b'], 70, lambda x, z, L: not issand(x, z), .4, .7, 1.25, .1, .5, .3, .42)
scatter(['rock_a', 'rock_b', 'rock_c'], 44, lambda x, z, L: True, .5, .5, 1.05, .25, .75, .15, .5)
scatter(['pebbles'], 60, lambda x, z, L: issand(x, z), .5, .6, 1.3, .1, .3, .3)
scatter(['log'], 4, lambda x, z, L: issand(x, z), .8, .9, 1.2, .3, .5, .6, .4)
scatter(['grass'], 2300, lambda x, z, L: not issand(x, z) and tone[int(w2p(0, z)[1]), int(w2p(x, 0)[0])] > -.9, 0, .7, 1.25, -.05, .36, .1)
scatter(['grass_tall'], 380, lambda x, z, L: not issand(x, z) and fz(x, z) > .1, 0, .7, 1.2, .05, .5, .15)
scatter(['flowers'], 260, lambda x, z, L: not issand(x, z) and tone[int(w2p(0, z)[1]), int(w2p(x, 0)[0])] > .5, 0, .8, 1.2, .05, .4, .2)
scatter(['reeds'], 90, lambda x, z, L: L == 1 and .3 < sample(sand, x, z)[0] < .95, 0, .7, 1.15, .1, .5, .3)

sheep = []
while len(sheep) < 9:
    x, z = P(rng.uniform(16.2, 20.6), rng.uniform(5.6, 7.4))
    if free(x, z, .5, .3, .9) and sample(top, x, z, 0)[0] == 3:
        sheep.append([round(float(x), 2), round(float(z), 2)])

# --- запись ---
occ = np.clip(1 - (1 - shadow) * (1 - foot), 0, 1)
rgba = np.stack([occ, np.clip(.5 - (pathd - .42) / .8, 0, 1), sand, np.clip(tone * .17 + .5, 0, 1)], -1)
img = Image.fromarray(np.uint8(np.round(rgba * 255)), 'RGBA')
os.makedirs(f'{ROOT}/assets/maps', exist_ok=True)
img.resize((NX * 2, NZ * 2), Image.BICUBIC).save(f'{ROOT}/assets/maps/island_01_ground.png')
land = mask[1].copy()
for n, x, z, s in stacks:
    land |= np.hypot(GX - x, GZ - z) < {'stack_a': .95, 'stack_b': .8, 'stack_c': .66}[n] * s
sd = (ndi.distance_transform_edt(~land) - ndi.distance_transform_edt(land)) * S
u = np.uint8(np.clip(ndi.gaussian_filter(sd, 1.2) / 14 * 255 + 32, 0, 255))
Image.fromarray(u, 'L').save(f'{ROOT}/assets/maps/island_01_shore.png')

cells = []
step = 4                                             # сетка высот: 6 точек на клетку
hm = heights[step // 2::step, step // 2::step]
json.dump(dict(
    name='Тихая гавань', cell=CELL, cols=COLS, rows=ROWS, origin=[OX, OZ], levels=grid.tolist(),
    level_heights=[H[i] for i in range(5)], links=links_out, bridge=dict(a=ea.tolist(), b=eb.tolist(), y=by),
    links_cells=[dict(low=list(a), high=list(b)) for a, b, _ in LINKS] + [dict(low=list(BRIDGE[0]), high=list(BRIDGE[1]))],
    map_origin=[X0, Z0], map_size=[NX * S, NZ * S],
    height_cols=hm.shape[1], height_rows=hm.shape[0], height_step=S * step, height=[round(float(v), 2) for v in hm.ravel()],
    props=props, sheep=sheep), open(f'{ROOT}/assets/maps/island_01.json', 'w'), ensure_ascii=False, separators=(',', ':'))
n = save(f'{ROOT}/assets/models/island_01.glb', {'terrain': terrain}, 1.6, False, 24)
print('рельеф', n, 'треугольников;', {k: len(v) for k, v in props.items()})
