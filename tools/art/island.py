"""Построение острова по плану: рельеф, карта высот, маски земли, расстановка объектов.

План задан сеткой уровней (одна клетка = 2 игровых единицы - место одного отряда).
Скрипт превращает план в органичный рельеф и пишет:
  assets/models/<id>.glb               рельеф
  assets/maps/<id>_ground.png     R контактная тень, G тропа, B песок, A тон травы
  assets/maps/<id>_shore.png      16-битное расстояние до берега (R старший байт, G младший)
  assets/maps/<id>.json           клетки, высоты, проходы, расстановка
"""
import json, math, os, sys
import numpy as np
from scipy import ndimage as ndi
from skimage import measure
from PIL import Image
from common import Mesh, hexc, save, rock, box
from mathutils.geometry import delaunay_2d_cdt
from mathutils import Vector
import shapely
from shapely.geometry import Polygon, Point
from shapely.ops import unary_union
import torn, flow
from torn import jagged, cliff, chunk, cobbles, overhang, debris, keel

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, '../..')
CELL = 2.0
# Без аргумента строится остров, расставленный вручную; с аргументом - конфигурация из islandgen.py
if len(sys.argv) > 1:
    CFG = json.load(open(sys.argv[1]))
else:
    from island_01 import CFG
PLAN, ID = CFG['plan'], CFG['id']
H = {0: -1.4, 1: .5, 2: 1.65, 3: 3.45, 4: 5.45}
ROWS, COLS = len(PLAN), len(PLAN[0])
grid = np.array([[0 if c == '.' else int(c) for c in row] for row in PLAN])
SEED = CFG.get('seed', 7)
OX, OZ = -COLS * CELL / 2, -ROWS * CELL / 2
UP = 12          # точек на клетку в рабочей сетке
PAD = 6          # клеток моря вокруг
S = CELL / UP
rng = np.random.default_rng(SEED)

g = np.pad(grid, PAD)
big = np.kron(g, np.ones((UP, UP), int))
X0, Z0 = OX - PAD * CELL, OZ - PAD * CELL
NZ, NX = big.shape


def noise(shape, scale, seed):
    n = ndi.gaussian_filter(np.random.default_rng(seed + SEED * 100 - 700).normal(size=shape), scale, mode='wrap')
    return n / n.std()


warp = noise(big.shape, 9, 3) * .05 + noise(big.shape, 4, 4) * .025


def w2p(x, z):
    return (np.asarray(x) - X0) / S - .5, (np.asarray(z) - Z0) / S - .5


def sample(a, x, z, order=1):
    px, pz = w2p(x, z)
    return ndi.map_coordinates(a, [np.atleast_1d(pz), np.atleast_1d(px)], order=order, mode='nearest')


def cell_center(c, r):
    return OX + (c + .5) * CELL, OZ + (r + .5) * CELL


# --- проходы: верхняя клетка b, направление подъёма d, вид. Склон лежит на клетке b-d, начинается у b-2d ---
LINKS = [(tuple(l['b']), tuple(l['d']), l['kind']) for l in CFG['links']]
BRIDGES = [(tuple(a), tuple(b)) for a, b in CFG['bridges']]
BIOMES = {
    'meadow': dict(grass=['#b9c987', '#a6c07c', '#9ab877', '#b4c48a'], sand='#ecdcb6', rock=['#c3b5ac', '#a4979c', '#7f7689'],
                   forest=['pine_a', 'pine_b', 'pine_c'], trees=['tree_a', 'tree_b', 'tree_a', 'birch', 'tree_pink'], bush=['bush_a', 'bush_b'], tuft='grass', tall='grass_tall', flowers=260),
    'autumn': dict(grass=['#d6c27c', '#c9b56c', '#bfa964', '#cdb878'], sand='#e6d2ac', rock=['#bfae9f', '#a08f8d', '#7d7079'],
                   forest=['tree_gold', 'tree_red', 'pine_b'], trees=['tree_gold', 'tree_red', 'birch', 'tree_bare'], bush=['bush_gold', 'bush_b'], tuft='grass_dry', tall='tall_dry', flowers=60),
    'snow': dict(grass=['#dfe6ea', '#e8edf0', '#eef2f4', '#f5f7f8'], sand='#cfc9bf', rock=['#aeb4c2', '#8f95a8', '#6f748c'],
                 forest=['pine_snow', 'pine_snow', 'pine_c'], trees=['pine_snow', 'tree_bare'], bush=['bush_snow'], tuft='grass_snow', tall='grass_snow', flowers=0),
    'heath': dict(grass=['#b9b58a', '#b39fae', '#a78fa8', '#b8a6a8'], sand='#e3d4bd', rock=['#aba3a6', '#8c8591', '#6c667c'],
                  forest=['pine_c', 'tree_bare', 'pine_a'], trees=['tree_bare', 'birch', 'pine_b'], bush=['bush_heath', 'bush_heath', 'bush_a'], tuft='grass_heath', tall='tall_dry', flowers=120),
}
BIOMES['shore'] = dict(grass=['#b3b78c', '#a5ad82', '#98a47c', '#b4c48a'], sand='#d9cdb4', rock=['#a9a3a6', '#8a8590', '#65637a'],
                      forest=['pine_c', 'tree_bare', 'pine_a'], trees=['tree_bare', 'tree_bare', 'pine_c'], bush=['bush_b', 'bush_heath'], tuft='grass_dry', tall='tall_dry', flowers=60)
BIO = CFG.get('paint') or BIOMES[CFG['biome']]     # у шести земель (lands.py) краски приходят вместе с планом
if CFG.get('cut'):
    torn.recolor(CFG['cut'])
# парящий осколок: рваный край, каменный низ клином, моря нет (только вид)
TORN = CFG.get('torn')
trng = np.random.default_rng(SEED * 31 + 5)
coast = []                                           # рваные контуры берега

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
GRASS = {i + 1: hexc(c) for i, c in enumerate(BIO['grass'])}
SAND = hexc(BIO['sand'])
ROCK_T, ROCK_M, ROCK_B = map(hexc, BIO['rock'])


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


land_mesh = terrain
coast_polys = []
for L in (1, 2, 3, 4):
    # у рваного острова прежний берег считается впустую (чтобы случай остальных частей не сбился) и заменяется обрывом ниже
    terrain = Mesh() if TORN and L == 1 else land_mesh
    for poly in ring_polys(L):
        if L == 1:
            coast_polys.append(poly)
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

terrain = land_mesh
if TORN:
    calm = None
    if CFG.get('dock'):                             # у причала край ровный: тут сходят к лодке
        p_ = np.array(cell_center(*CFG['dock'][:2])); d_ = np.array(CFG['dock'][2:], float); d_ /= np.linalg.norm(d_)
        while sample(sdf[1], *p_)[0] < 0:
            p_ = p_ + d_ * .05
        calm = p_
    keep_rng, rng = rng, trng
    for poly in coast_polys:
        q = jagged(poly, trng, calm)
        coast.append(q)
        V2, F = cap(q, 1)
        y = height_top(V2[:, 0], V2[:, 1], 1)
        V = np.stack([V2[:, 0], y, V2[:, 1]], 1)
        k = np.clip(sample(tone, V2[:, 0], V2[:, 1]) * .16, -.3, .3)[:, None]
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); N = np.zeros_like(V)
        for i in range(3):
            np.add.at(N, F[:, i], fn)
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        terrain.add(V, F, GRASS[1][None] * (1 + k * np.array([[.55, .28, .1]])), jitter=.012, rng=trng, nrm=N)
        low = cliff(terrain, q, height_top(q[:, 0], q[:, 1], 1), GRASS[1], TORN['wall'], trng)
        wide = math.sqrt(Polygon(q).area / 900) if 'size' in CFG else 1      # у большого острова низ крупнее и положе, иначе он длиннее бездны
        keel(terrain, q, low, trng, slope=1.2 / max(1, wide) ** .5, step=1.5 * max(1, wide))
    rng = keep_rng

# --- дороги и проходы ---
heights = np.full(big.shape, H[0])
xs = X0 + (np.arange(NX) + .5) * S; zs = Z0 + (np.arange(NZ) + .5) * S
GX, GZ = np.meshgrid(xs, zs)
for L in (1, 2, 3, 4):
    hh = height_top(GX.ravel(), GZ.ravel(), L).reshape(GX.shape); heights = np.where(mask[L], hh, heights)
if TORN:                                             # суша кончается там, где нарисован рваный край, а не где был пляж
    on = shapely.contains_xy(unary_union([Polygon(q) for q in coast]).buffer(CELL / 4), GX.ravel(), GZ.ravel()).reshape(GX.shape)
    heights = np.where(on & ~mask[1], height_top(GX.ravel(), GZ.ravel(), 1).reshape(GX.shape), heights)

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


def mix_c(c, k):
    return c * (1 - k) + hexc('#fbf3e2') * k


links_out = []
for (c1, r1), (dc, dr), kind in LINKS:
    a, b = np.array(cell_center(c1 - dc, r1 - dr)), np.array(cell_center(c1, r1)); Lu = grid[r1, c1]
    d = (b - a) / np.linalg.norm(b - a); sd_ = np.array([d[1], -d[0]]); wide = .9 if kind == 'ramp' else .55
    # край обрыва кривой: берём самую выступающую точку по ширине прохода
    outs = []
    for o in np.linspace(-wide, wide, 7):
        try:
            outs.append(float((edge_between(a + sd_ * o, b + sd_ * o, Lu) - a) @ d))
        except ValueError:                           # угол плато скруглён, с этого бока кромки нет
            pass
    e = a + d * (min(outs) * .75 + float(np.mean(outs)) * .25 + .2)
    # высота верха: кромка кривая, поэтому ищем саму площадку, а не низ у её края
    y1 = max(float(sample(heights, *(e + d * q + sd_ * o), 0)[0]) for q in (.35, .7, 1.05) for o in (-.4, 0, .4)); run = {'ramp': 3.3, 'stairs': 2.5, 'stairs_tall': 2.6}[kind]
    low = e - d * run; y0 = float(sample(heights, *(low - d * .1), 0)[0])
    yaw = math.atan2(-d[0], -d[1])
    links_out.append(dict(kind=kind, top=[*e.tolist(), y1], bottom=[*low.tolist(), y0]))
    if kind == 'ramp':                               # травяной откос с тропой
        m, wn, ln = 7, 9, 8; side = np.array([d[1], -d[0]]); V, C, F = [], [], []
        for i in range(ln + 3):                      # два последних ряда: ровная площадка до плато
            u = i / ln; t = min(u, 1.); ease = t * .75 + .25 * t * t * (3 - 2 * t)
            for j in range(wn):
                s = j / (wn - 1) * 2 - 1; ww = 1.05 + .3 * (1 - t); q = low + d * run * u
                sk = max(0, abs(s) - .62) / .38; o = s * ww * (1 + sk * (.35 + .4 * t)) + (rng.normal(0, .05) if sk else 0)
                yy = y0 - .04 + (y1 + .015 - y0) * ease; yy = yy - sk ** 1.25 * (yy - y0 + .3)
                p = q + side * o; V.append((p[0], yy, p[1])); C.append(GRASS[max(1, Lu - 1)] * (1 - t) + GRASS[Lu] * t if sk < .9 else ROCK_T)
        for i in range(ln + 2):
            for j in range(wn - 1):
                p = i * wn + j; F += [(p, p + wn, p + 1), (p + 1, p + wn, p + wn + 1)]
        V = np.array(V); F = np.array(F); nn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        if nn[:, 1].sum() < 0:
            F = F[:, ::-1]; nn = -nn
        N = np.zeros_like(V)
        for i in range(3):
            np.add.at(N, F[:, i], nn)
        N /= np.linalg.norm(N, axis=1, keepdims=True); terrain.add(V, F, np.array(C), jitter=.015, rng=rng, nrm=N)
        # плоские камни поперёк откоса: сразу видно, что здесь поднимаются
        for i in range(9):
            t = (i + .5) / 9; ease = t * .75 + .25 * t * t * (3 - 2 * t); q = low + d * run * t; o = -.62
            for wd in rng.dirichlet([7, 7, 7]) * 1.24:
                k = q + side * (o + wd / 2) + d * rng.normal(0, .02); o += wd
                V, F = box(wd * .93, .16, .27, bevel=.03, wob=.012, rng=rng, R=None); cy, sy = d[1], d[0]
                V = np.stack([V[:, 0] * cy + V[:, 2] * sy, V[:, 1], -V[:, 0] * sy + V[:, 2] * cy], 1)
                terrain.add(V + [k[0], y0 + (y1 - y0) * ease - .085 + rng.uniform(0, .02), k[1]], F, mix_c(ROCK_T, .35), jitter=.04, rng=rng)
        for s in (-1, 1):
            for t in (.2, .55, .85):
                q = low + d * run * t + side * s * (1.45 + .2 * t); R = rng.uniform(.16, .3)
                W, Fr = rock(R, rng, (1, .9, 1), pos=(q[0], y0 + (y1 - y0) * t * .35, q[1])); terrain.add(W, Fr, ROCK_T, jitter=.04, rng=rng)
    else:
        put(kind, e[0], e[1], yaw, 1., y1 - {'stairs': 1.8, 'stairs_tall': 2.0}[kind])
    # высота на проходе
    rel = np.stack([GX - low[0], GZ - low[1]], -1); al = rel @ d; ac = np.abs(rel @ np.array([d[1], -d[0]]))
    on = (al > -.05) & (al < run + .8) & (ac < (1.0 if kind == 'ramp' else .72))
    slope = y0 + (y1 - y0) * np.clip(al / run, 0, 1)
    heights = np.where(on, np.where(al < run - .15, slope, np.maximum(heights, slope)), heights)

bridges_out = []
for ba, bb in BRIDGES:
    pa, pb = np.array(cell_center(*ba)), np.array(cell_center(*bb)); mid = (pa + pb) / 2; LB = grid[ba[1], ba[0]]
    if sample(sdf[LB], *mid)[0] < 0:                 # мост через поток на том же ярусе: кромок нет, концы по берегам
        ud = (pb - pa) / np.linalg.norm(pb - pa); ea, eb = mid - ud * 1.3, mid + ud * 1.3
    else:
        ea, eb = edge_between(mid, pa, LB), edge_between(mid, pb, LB); ud = (eb - ea) / np.linalg.norm(eb - ea)
    blen = np.linalg.norm(eb - ea) + .9; bmid = (ea + eb) / 2; byaw = -math.atan2(ud[1], ud[0])
    by = (float(sample(heights, *(ea - ud * .6), 0)[0]) + float(sample(heights, *(eb + ud * .6), 0)[0])) / 2 + .05
    put('bridge', bmid[0], bmid[1], byaw, blen / 5.0, by)
    bridges_out.append(dict(a=(bmid - ud * blen / 2).tolist(), b=(bmid + ud * blen / 2).tolist(), y=by))

# --- тропы: ломаные через проходы, сглаженные ---
P = cell_center


def link(i, rev=False):
    a = links_out[i]; l = [a['bottom'][:2], a['top'][:2]]; return l[::-1] if rev else l


VIL = P(*CFG['village'])                             # деревенская площадь
paths = []
for line in CFG['paths']:                            # [c, r] - точка в клетках, ['l', i, rev] - проход, ['b', i, rev] - мост
    pts = []
    for q in line:
        if q[0] == 'l':
            pts += link(q[1], q[2])
        elif q[0] == 'b':
            e = [bridges_out[q[1]]['a'], bridges_out[q[1]]['b']]; pts += e[::-1] if q[2] else e
        else:
            pts.append(P(*q))
    paths.append(pts)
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


# половины сторон основания: по ним проверяется, не входит ли постройка в скалу (таблица общая с игрой: props.json)
T = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../assets/content/props.json')))
FOOT, CORNER, GOODS = {k: tuple(v) for k, v in T['foot'].items()}, T['corner'], T['goods']


seated = []      # уже стоящие: x, z, поворот, половины сторон


def misfit(name, x, z, y, ry, s):
    """Насколько основание входит в скалу, свисает с обрыва или лежит на насыпи подъёма."""
    w, d = FOOT[name]; bad = 0.
    for u in range(-3, 4):
        for v in range(-3, 4):
            a, b = u / 3 * (w * s + .12), v / 3 * (d * s + .12); px = x + a * math.cos(ry) + b * math.sin(ry); pz = z - a * math.sin(ry) + b * math.cos(ry)
            h = float(sample(heights, px, pz, 0)[0]); bad += max(0., h - y - .3) + max(0., y - h - .45)
            for ox, oz, o, ow, od in seated:
                ex, ez = px - ox, pz - oz
                if abs(ex * math.cos(o) - ez * math.sin(o)) < ow and abs(ex * math.sin(o) + ez * math.cos(o)) < od:
                    bad += .3
            for g in bridges_out:
                e = np.array([px, pz]) - g['a']; w_ = np.array(g['b']) - g['a']; t = np.clip(e @ w_ / (w_ @ w_), 0, 1)
                if np.linalg.norm(e - w_ * t) < .6:
                    bad += .2
            for l in links_out:
                lo = np.array(l['bottom'][:2]); q = np.array(l['top'][:2]) - lo; run = np.linalg.norm(q); q = q / run; e = np.array([px, pz]) - lo
                if -.2 < e @ q < run + .3 and abs(e[0] * q[1] - e[1] * q[0]) < (1.9 if l['kind'] == 'ramp' else 1.35):
                    bad += .4
    return bad


def seat(name, x, z, ry, s):
    """Лучшее место в той же клетке: x, z, поворот, размер. None: утварь никуда не помещается."""
    if name not in FOOT:
        return x, z, ry, s
    cx, cz = cell_center(math.floor((x - OX) / CELL), math.floor((z - OZ) / CELL)); y0 = float(sample(heights, cx, cz, 0)[0]); y = float(sample(heights, x, z, 0)[0])
    best = (misfit(name, x, z, y, ry, s) if abs(y - y0) < .45 else 99., x, z, ry, s)
    for turn, k, fee in ((0, 1, 0), (math.pi / 2, 1, .3), (0, .88, .6), (math.pi / 2, .88, .9), (0, .76, 1.4), (math.pi / 2, .76, 1.7)):
        if best[0] <= fee:
            break
        for i in range(-5, 6):
            for j in range(-5, 6):
                if min(abs(i), abs(j)) < 2 if name in CORNER else max(abs(i), abs(j)) > 2:
                    continue  # утварь только в углах клетки, дом почти на месте: между ними проходит строй
                qx, qz = cx + i * .16, cz + j * .16; y = float(sample(heights, qx, qz, 0)[0])
                if abs(y - y0) < .45:
                    best = min(best, (misfit(name, qx, qz, y, ry + turn, s * k) + fee + .15 * math.hypot(qx - x, qz - z), qx, qz, ry + turn, s * k))
    return None if name in GOODS and best[0] > .7 else best[1:]


def building(name, c, r, ry=0., s=1., rad=1.15, bx=(.85, .65)):
    q = seat(name, *P(c, r), ry, s)
    if q is None:
        return
    x, z, ry, s = q; seated.append((x, z, ry, FOOT[name][0] * s, FOOT[name][1] * s)) if name in FOOT else None; y = float(sample(heights, x, z, 0)[0]); put(name, x, z, ry, s, y - .02)
    block(x, z, rad * s); contact(x, z, .9, .6, (bx[0] * s, bx[1] * s), ry)


SPEC = {'chapel': (1.75, (1.5, .75)), 'house_a': (1.15, (.85, .65)), 'house_b': (1.15, (.85, .65)), 'house_c': (1.3, (.85, .65)), 'house_d': (1.15, (.85, .65)), 'tower': (1.35, (.9, .9)),
        'ruin_a': (1.3, (1.05, .85)), 'ruin_b': (1.25, (.95, .75)), 'broken_tower': (1.4, (.95, .95)), 'wreck': (2.0, (2.2, .8)), 'campfire': (.6, (.2, .2)), 'tent_a': (.9, (.7, .5)), 'tent_b': (.9, (.7, .5)), 'tent_c': (.9, (.7, .5)),
        'crates': (.7, (.4, .3)), 'overturned': (1.0, (1.0, .4)), 'ruin_wall': (.8, (.9, .2)),
        'windmill': (1.2, (.85, .85)), 'well': (.5, (.3, .3)), 'stall': (.75, (.5, .4)), 'stall_b': (.75, (.5, .4)), 'crops': (1.5, (0, 0)), 'fence': (.4, (.4, .05)),
        'hay': (.6, (.2, .2)), 'cart': (.6, (.3, .5)), 'barrels': (.5, (.2, .2)), 'log': (.5, (.4, .1)), 'banner': (.3, (.05, .05))}
for n, c, r, ry, k in CFG['buildings']:
    building(n, c, r, ry, k, *SPEC.get(n, (T['room'].get(n, .7), (.4, .4))))
    if n == 'tower':
        t = props['tower'][-1]; put('pennant', t[0], t[2], 0, t[4], t[1])


def shore_from(c, r, dx, dz):
    p = np.array(P(c, r)); d = np.array([dx, dz], float); d /= np.linalg.norm(d)
    while sample(sdf[1], *p)[0] < 0:
        p = p + d * .05
    return p, d


if CFG.get('dock'):
    p, d = shore_from(*CFG['dock']); yaw = math.atan2(d[0], d[1]); dk = p - d * .9
    put('dock', dk[0], dk[1], yaw, 1.35, -.06); block(*dk, 1.2)
    s_ = np.array([d[1], -d[0]]); w_ = .75 if TORN else 0; q = p + d * 1.9 + s_ * (1.2 + w_); put('boat', q[0], q[1], yaw + 1.45, 1.25, TORN['sea'] if TORN else 0.); q = p + d * 1.2 - s_ * (1.15 + w_); put('rowboat', q[0], q[1], yaw + 1.7, 1.2, TORN['sea'] if TORN else 0.)
if CFG.get('beached'):
    p, d = shore_from(*CFG['beached']); q = p - d * .75; put('rowboat', q[0], q[1], .9, 1.2, .16); block(*q, .9)

stacks = CFG['stacks']                               # морские скалы: [модель, x, z, размер]
for n, x, z, s in stacks:
    put(n, x, z, rng.uniform(0, 6.28), s, 0.)
if TORN:                                            # вместо морских скал вокруг висят отколовшиеся куски земли
    for n in list(props):
        if n.startswith('stack_'):
            del props[n]

# --- маски поверхности ---
top = np.zeros(big.shape, int)
for L in mask:
    top[mask[L]] = L
edge = np.minimum.reduce([np.abs(sdf[L]) for L in sdf])   # до ближайшей кромки
sand_w = np.clip((sample(near_cliff, GX.ravel(), GZ.ravel()).reshape(GX.shape) - .3) / 1.4, 0, 1)
inl = -sdf[1] - 2.0 * sand_w - warp * 6
sand = np.where(top == 1, np.clip(.5 - inl / .9, 0, 1), 0)
foot = np.zeros(big.shape)                               # затенение у подножия скал
for L in (2, 3, 4):
    foot = np.maximum(foot, np.where(~mask[L], np.clip(1 - sdf[L] / .9, 0, 1) ** 1.5 * .55, 0))

# --- текучее: место занимается до посадки деревьев, сама вода кладётся в конце ---
pits, streams = [], []                               # pits: круги, куда нельзя ступить
for f in CFG.get('rivers', []):
    q = flow.smooth([P(*c) for c in f['pts']]); streams.append(q)
    for p in q[::2]:
        block(*p, f['w'] * .7)
        if f.get('deep'):
            pits.append([*p, f['w'] * .55])
for c, r, rx, rz in CFG.get('lakes', []):
    x, z = P(c, r); n_ = max(1, int(round(max(rx, rz) / min(rx, rz) * 2))); lo = min(rx, rz)
    for u in np.linspace(-1, 1, n_ * 2 + 1):
        e = np.array([x + (rx - lo) * u, z]) if rx > rz else np.array([x, z + (rz - lo) * u]); block(*e, lo * 1.15)
        if not CFG.get('shallow'):
            pits.append([*e, lo * .97])
for c, r, rad in CFG.get('pits', []):                # огромные предметы: вулкан, древо, ледяная стена
    x, z = P(c, r); pits.append([x, z, rad]); block(x, z, rad + .6)
for c, r, rad in CFG.get('clear', []):               # поляны под будущие события: здесь ничего не растёт выше травы
    block(*P(c, r), rad - .9)

# --- растительность ---
lawns = [(*P(c, r), rad) for c, r, rad in CFG.get('lawn', [])]   # двор лагеря: трава есть, деревьев, кустов и камней нет


def free(x, z, pad, pathpad=.5, lipd=.45):
    return (sample(solid, x, z)[0] > pad and sample(pathd, x, z)[0] > pathpad and sample(edge, x, z)[0] > lipd and sample(top, x, z, 0)[0] > 0)


placed = []


def scatter(names, n, test, sep, smin, smax, pad=.3, pathpad=.55, lipd=.45, sh=0., blk=0.):
    k = tries = 0; tall_ = names[0] not in (BIO['tuft'], BIO['tall'], 'flowers')
    while k < n and tries < n * 400:
        tries += 1
        x, z = rng.uniform(OX, -OX), rng.uniform(OZ, -OZ)
        if not free(x, z, pad, pathpad, lipd):
            continue
        L = int(sample(top, x, z, 0)[0])
        if not test(x, z, L) or tall_ and any(math.hypot(x - a, z - b) < d for a, b, d in lawns):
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
FOREST = {tuple(c) for c in CFG['forest']}


def cell_of(x, z):
    return int((x - OX) // CELL), int((z - OZ) // CELL)


def corner(x, z, d=.86):
    """Деревья и валуны стоят по углам клеток, чтобы середина оставалась отрядам."""
    c, r = cell_of(x, z); a, b = P(c + .5, r + .5); return math.hypot(x - a, z - b) > d


def off_links(x, z, d=1.5):
    """Подъёмы видно целиком: рядом нет деревьев и валунов."""
    for l in links_out:
        a, b = np.array(l['bottom'][:2]), np.array(l['top'][:2]); v = b - a; q = np.array([x, z]); t = np.clip((q - a) @ v / (v @ v), -.25, 1.25)
        if np.linalg.norm(q - a - v * t) < d:
            return False
    return True


def tight(x, z, d=.2):
    """Валуны только в самых углах клеток: между ними проходит строй."""
    u, v = ((x - OX) / CELL + .5) % 1 - .5, ((z - OZ) / CELL + .5) % 1 - .5; return max(abs(u), abs(v)) * CELL < d and off_links(x, z)


def deep(x, z):
    """Камни в лесной клетке не вылезают на соседние."""
    c, r = cell_of(x, z); a, b = P(c, r); return (c, r) in FOREST and max(abs(x - a), abs(z - b)) < .3


def infor(x, z):
    return cell_of(x, z) in FOREST


K = float((grid > 0).sum()) / 280                    # густота зависит от площади острова
scatter(BIO['forest'], len(FOREST) * 5, lambda x, z, L: infor(x, z), .52, .8, 1.15, .35, .6, .45, .75, .16)
scatter(['rock_a', 'rock_c', 'rock_b'], len(FOREST) // 2, lambda x, z, L: deep(x, z), .5, .6, .85, .25, .75, .15, .5)
scatter(BIO['trees'], int(CFG.get('trees', 52) * K), lambda x, z, L: not infor(x, z) and not issand(x, z) and tight(x, z, .42) and math.hypot(x - VIL[0], z - VIL[1]) > 2.4, .9, .75, 1.1, .4, .6, .5, .8, .25)
scatter(BIO['bush'], int(BIO.get('bushes', 70) * K), lambda x, z, L: not issand(x, z) and corner(x, z, .8) and off_links(x, z, 1.2), .4, .7, 1.25, .1, .5, .3, .42)
scatter(['rock_a', 'rock_b', 'rock_b'], int(34 * K), lambda x, z, L: tight(x, z), .5, .45, .72, .25, .75, .15, .5)
scatter(['pebbles'], int(60 * K), lambda x, z, L: issand(x, z), .5, .6, 1.3, .1, .3, .3)
scatter(['log'], 4, lambda x, z, L: issand(x, z) and tight(x, z, .3), .8, .9, 1.2, .3, .5, .6, .4)
tn = lambda x, z: tone[int(w2p(0, z)[1]), int(w2p(x, 0)[0])]
scatter([BIO['tuft']], int(BIO.get('tufts', 1100 if CFG['biome'] == 'snow' else 2300) * K), lambda x, z, L: not issand(x, z) and tn(x, z) > -.9, 0, .7, 1.25, -.05, .36, .1)
for name, k_, lo_, hi_, rad_ in CFG.get('accents', []):       # приметы земли: кристаллы, базальт, сугробы
    scatter([name], k_, lambda x, z, L: tight(x, z, .3) and not infor(x, z), 1.3, lo_, hi_, rad_, .8, .7, .8, rad_)
scatter([BIO['tall']], int(BIO.get('talls', 380) * K), lambda x, z, L: not issand(x, z) and fz(x, z) > .1, 0, .7, 1.2, .05, .5, .15)
if BIO['flowers']:
    scatter(['flowers'], int(BIO['flowers'] * K), lambda x, z, L: not issand(x, z) and tn(x, z) > .5, 0, .8, 1.2, .05, .4, .2)
scatter(['reeds'], int(90 * K), lambda x, z, L: L == 1 and .3 < sample(sand, x, z)[0] < .95, 0, .7, 1.15, .1, .5, .3)

sheep, tries = [], 0
while CFG.get('meadow') and len(sheep) < 9 and tries < 3000:
    tries += 1; c, r = CFG['meadow'][rng.integers(len(CFG['meadow']))]
    x, z = P(c + rng.uniform(.1, .9), r + rng.uniform(.1, .9))
    if free(x, z, .5, .3, .9):
        sheep.append([round(float(x), 2), round(float(z), 2)])

if TORN:
    water = Mesh()
    sand = np.zeros(big.shape)                       # пляжа нет: трава доходит до самого обрыва
    for n in ('reeds', 'pebbles'):
        props.pop(n, None)

    def ground_y(x, z):
        return float(sample(heights, x, z, 0)[0]) if sample(sdf[1], x, z)[0] < .25 else None

    shards = []
    main = max(coast, key=lambda q: Polygon(q).area)
    debris(terrain, main, GRASS[1], trng, TORN['debris'], calm)
    if calm is not None:                             # каменный выступ держит сваи причала
        side = calm + d_ * 1.35
        chunk(terrain, side[0], side[1], .95, 2.0, -1.85, GRASS[1], trng, roots=False, smooth=True, yaw=math.atan2(d_[0], d_[1]))
    for c in TORN['chunks']:                         # [x, z, rx, rz, верх, наклон_x, наклон_z]
        shards.append(chunk(terrain, c[0], c[1], c[2], c[3], c[4], GRASS[1], trng, (c[5], c[6])))
    for road in TORN['roads']:                       # дорога идёт до края и обрывается; продолжение на отколотом куске
        a, b = np.array(P(*road['from'])), np.array(P(*road['to'])); d = (b - a) / np.linalg.norm(b - a)
        end = a.copy(); U = unary_union([Polygon(q) for q in coast])
        while U.contains(Point(*(end + d * .1))) and np.linalg.norm(end - a) < 14:
            end = end + d * .1
        start = end - d * np.linalg.norm(b - a)
        cobbles(terrain, start, end - d * .1, ground_y, trng, fade=True)
        overhang(terrain, end, d, ground_y(*(end - d * .5)) or .05, trng)
        m = np.ones(big.shape, bool)
        for t in np.linspace(0, 1, 300):
            px, pz = w2p(*(start + (end - start) * t))
            if 0 <= px < NX - 1 and 0 <= pz < NZ - 1:
                m[int(pz), int(px)] = False
        pathd = np.minimum(pathd, ndi.distance_transform_edt(m) * S + warp * 1.6)
    for x, z, ry, L_, y in TORN['paving']:            # дорога на отколотых кусках
        d = np.array([math.cos(ry), math.sin(ry)])
        cobbles(terrain, np.array([x, z]) - d * L_ / 2, np.array([x, z]) + d * L_ / 2, lambda px, pz, y=y: y + .05 if any(g.buffer(-.25).contains(Point(px, pz)) for g in shards) else None, trng)
    for name, x, z, ry, s, y in TORN['props']:
        put(name, x, z, ry, s, y)
    bank, wet = hexc(CFG.get('bank', '#cdbf9c')), torn.STONE; hy = lambda x, z: float(height_top(np.array([x]), np.array([z]), max((L for L in (1, 2, 3, 4) if L == 1 or sample(sdf[L], x, z)[0] < 0)))[0])
    mouths = [flow.river(water, terrain, q, f['w'], coast, hy, bank, wet, trng, f.get('drop', 17.)) for q, f in zip(streams, CFG.get('rivers', []))]
    for c, r, rx, rz in CFG.get('lakes', []):
        x, z = P(c, r); flow.lake(water, terrain, x, z, rx, rz, hy(x, z), bank, wet, trng)
    for q in coast:                                  # то, что торчит из обрыва и свисает с него
        ring = Polygon(q).exterior
        for kinds, step, odds in TORN.get('rim', []):
            for a in np.arange(trng.uniform(0, step), ring.length, step):
                p = np.array(ring.interpolate(a).coords[0]); e = np.array(ring.interpolate((a + .6) % ring.length).coords[0]) - np.array(ring.interpolate((a - .6) % ring.length).coords[0]); e /= np.linalg.norm(e) + 1e-9; o = np.array([e[1], -e[0]])
                if trng.random() > odds or calm is not None and np.linalg.norm(p - calm) < 2.6 or any(np.linalg.norm(p - m_) < 1.5 for m_ in mouths):
                    continue
                k = kinds[int(trng.integers(len(kinds)))]; y = float(height_top(np.array([p[0]]), np.array([p[1]]), 1)[0])
                if k == 'spring':                    # родник бьёт прямо из разорванной земли
                    y -= trng.uniform(.9, 1.7); f_ = p + o * .3; flow.fall(water, (f_[0], y, f_[1]), o, trng.uniform(.4, .9), trng.uniform(7, 15), trng)
                    for _ in range(4):
                        V, F = rock(trng.uniform(.2, .34), trng, pos=(f_[0] + trng.normal(0, .35), y - .05 + trng.normal(0, .12), f_[1] + trng.normal(0, .35)), sub=1); terrain.add(V, F, wet, jitter=.06, rng=trng)
                else:
                    put(k, p[0] - o[0] * .06, p[1] - o[1] * .06, math.atan2(o[0], o[1]), trng.uniform(.9, 1.15), y)
    for c, r in CFG.get('pave', []):                 # мостовая: плиты лежат поверх земли, их можно снять, не трогая рельеф
        for u, v in ((-.25, -.22), (.25, -.22), (-.25, .24), (.25, .24)):
            x, z = P(c + u, r + v)
            if trng.random() < .86 and sample(solid, x, z)[0] > -.35 and sample(sdf[2], x, z)[0] * (1 if grid[r, c] == 1 else -1) > .35 and off_links(x, z, 1.2):
                put(('paving_a', 'paving_b')[int(trng.integers(2))], x, z, int(trng.integers(2)) * math.pi, .62, hy(x, z) + .02)
    main_p = Polygon(main)
    # трава там, где раньше был пляж: только мелкая, она никому не мешает
    k = 0
    while k < 420 * (CFG['thick'] if 'thick' in CFG else 1):
        x, z = trng.uniform(OX - 1, 1 - OX), trng.uniform(OZ - 1, 1 - OZ)
        if not main_p.contains(Point(x, z)) or main_p.exterior.distance(Point(x, z)) < .25 or sample(sdf[1], x, z)[0] < -3 or sample(sdf[2], x, z)[0] < .3 or sample(pathd, x, z)[0] < .4 or sample(solid, x, z)[0] < 0:
            k += .02; continue
        y = float(height_top(np.array([x]), np.array([z]), 1)[0])
        put(BIO['tuft'] if trng.random() < .85 else BIO['tall'], x, z, trng.uniform(0, 6.28), trng.uniform(.7, 1.2), y); k += 1

# --- запись ---
occ = np.clip(1 - (1 - shadow) * (1 - foot), 0, 1)
rgba = np.stack([occ, np.clip(.5 - (pathd - .42) / .8, 0, 1), sand, np.clip(tone * .17 + .5, 0, 1)], -1)
img = Image.fromarray(np.uint8(np.round(rgba * 255)), 'RGBA')
os.makedirs(f'{ROOT}/assets/maps', exist_ok=True)
img.resize((NX * 2, NZ * 2), Image.BICUBIC).save(f'{ROOT}/assets/maps/{ID}_ground.png')
if not TORN:                                         # карта пены нужна только там, где есть море
    land = mask[1].copy()
    for n, x, z, s in stacks:
        land |= np.hypot(GX - x, GZ - z) < {'stack_a': .95, 'stack_b': .8, 'stack_c': .66}[n] * s
    sd = (ndi.distance_transform_edt(~land) - ndi.distance_transform_edt(land)) * S
    u = np.uint8(np.clip(ndi.gaussian_filter(sd, 1.2) / 14 * 255 + 32, 0, 255))
    Image.fromarray(u, 'L').save(f'{ROOT}/assets/maps/{ID}_shore.png')

cells = []
step = 4                                             # сетка высот: 6 точек на клетку
hm = heights[step // 2::step, step // 2::step]
json.dump(dict(
    id=ID, name=CFG['name'], biome=CFG['biome'], seed=SEED, cell=CELL, cols=COLS, rows=ROWS, origin=[OX, OZ], levels=grid.tolist(),
    level_heights=[H[i] for i in range(5)], links=links_out, bridges=bridges_out, forest=[list(c) for c in FOREST],
    links_cells=[dict(low=[b[0] - 2 * d[0], b[1] - 2 * d[1]], high=list(b), foot=[b[0] - d[0], b[1] - d[1]]) for b, d, _ in LINKS] + [dict(low=list(a), high=list(b)) for a, b in BRIDGES],
    map_origin=[X0, Z0], map_size=[NX * S, NZ * S],
    height_cols=hm.shape[1], height_rows=hm.shape[0], height_step=S * step, height=[round(float(v), 2) for v in hm.ravel()],
    props=props, sheep=sheep, **({'pits': np.round(pits, 2).tolist()} if pits else {}),
    **({'land': CFG['land'], 'size': CFG['size'], 'spots': [dict(kind=k, at=np.round(P(c, r), 2).tolist(), room=rad) for k, c, r, rad in CFG['spots']]} if 'land' in CFG else {}),
    **({'sea': TORN['sea'], 'abyss': True, 'coast': [np.round(q, 2).tolist() for q in sorted(coast, key=lambda q: -Polygon(q).area)]} if TORN else {})), open(f'{ROOT}/assets/maps/{ID}.json', 'w'), ensure_ascii=False, separators=(',', ':'))
path = f'{ROOT}/assets/models/{ID}.glb'
n = save(path, {'terrain': terrain}, 1.6, False, 24)
if TORN and water.tri:
    save(path.replace('.glb', '_water.glb'), {'water': water}, 0)
print('рельеф', n, 'треугольников;', {k: len(v) for k, v in props.items()})
