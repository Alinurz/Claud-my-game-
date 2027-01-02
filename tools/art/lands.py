"""Шесть земель расколотого материка, у каждой малый, средний и большой остров.

  python lands.py plan [имя ...]    придумать план заново: tools/art/plans/<имя>.json
  python lands.py build [имя ...]   построить острова по планам

План - обычная таблица: дома, предметы, тропы, реки и отмеченные места (spots). Передвинуть дом, убрать лес или
добавить пещеру под задание можно прямо в плане и построить остров заново, ничего больше не меняя.
Названия, небо и цвет воды: assets/content/lands.json.
"""
import heapq, json, math, os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
import numpy as np
from scipy import ndimage as ndi
from islandgen import Map, clean, fat, connect, DIRS

HERE = os.path.dirname(os.path.abspath(__file__)); PLANS = f'{HERE}/plans'
NAMES = json.load(open(f'{HERE}/../../assets/content/lands.json'))['isles']
SIZES = dict(s=dict(grid=(20, 16), cells=165, summit=1.6, places=3, chunks=7), m=dict(grid=(31, 25), cells=390, summit=2.4, places=6, chunks=10), l=dict(grid=(46, 36), cells=900, summit=3.4, places=12, chunks=14))
TREES = dict(forest=['pine_a', 'pine_b', 'pine_c'], trees=['tree_a', 'tree_b', 'tree_a', 'birch', 'tree_pink'], bush=['bush_a', 'bush_b'], tuft='grass', tall='grass_tall', flowers=260)

# paint: краски и растения, cut: разрез земли, rim: что торчит из обрыва [модели, шаг, доля], accents: приметы [модель, сколько на 100 клеток, размер от и до, радиус]
LANDS = {
    'falls': dict(biome='falls', paint=dict(TREES, grass=['#b2cb84', '#9fc67a', '#93bd76', '#b0cd8a'], sand='#ecdcb6', rock=['#b9b5b2', '#969aa2', '#727a8a']), cut=dict(bands=['#5a4034', '#a2805f', '#7d5b4a', '#9aa09a'], stone='#728088', deep='#3d4a5c'),
                  rim=[[['spring'], 7.5, .75]], accents=[], places=['mill', 'farm', 'shrine', 'camp', 'cave', 'ruins', 'farm', 'lookout', 'columns', 'graves', 'village'], houses=4),
    'elder': dict(biome='elder', paint=dict(TREES, grass=['#a9bf7a', '#93b56d', '#83a866', '#9dbd74'], sand='#d9c9a0', rock=['#a89c90', '#887d78', '#665f64'], forest=['pine_a', 'tree_a', 'pine_c'], trees=['tree_a', 'tree_b', 'birch'], tufts=2100, talls=620, flowers=320), cut=dict(bands=['#5a4034', '#8f6d4f', '#6f5140', '#8f887c'], stone='#746c66', deep='#433d46', root='#6e5140'),
                  rim=[[['root_a_rim', 'root_b_rim'], 1.9, .8]], accents=[['mushrooms', 7, .8, 1.5, .3], ['elder_young', 1.1, .7, 1.05, 1.1]], places=['grove', 'shrine', 'camp', 'arch', 'cave', 'farm', 'bones', 'grove', 'graves', 'lookout', 'arch'], houses=3),
    'town': dict(biome='town', paint=dict(TREES, grass=['#b5b58e', '#a4b27c', '#98ab76', '#a8b884'], sand='#d9cdb4', rock=['#b9aca0', '#988d8a', '#716a75'], forest=['tree_a', 'tree_b'], trees=['tree_a', 'tree_b', 'birch', 'tree_pink'], tufts=1300, talls=160, flowers=120), cut=dict(bands=['#8c8078', '#b29c83', '#8a7361', '#a09a98'], stone='#7a747c', deep='#484454', root='#6a5a50'),
                 rim=[[['masonry_a_rim', 'masonry_b_rim'], 1.25, .94], [['cellar_rim', 'cellar_lit_rim'], 6.2, .8], [['spring'], 16., .6]], accents=[['lamp', 3.4, .95, 1.05, .2]], places=['market', 'gate', 'ruins', 'houses', 'statue', 'houses', 'graves', 'lookout', 'columns', 'houses', 'camp', 'houses'], houses=6),
    'gems': dict(biome='gems', paint=dict(TREES, grass=['#a99fbd', '#ac97b8', '#9c84ac', '#b39fc0'], sand='#cdbcd2', rock=['#9d93a8', '#7b7190', '#585273'], forest=['pine_violet', 'pine_violet', 'tree_violet'], trees=['tree_bare', 'tree_violet', 'tree_pink'], bush=['bush_heath', 'bush_heath', 'bush_b'], tuft='grass_heath', tall='tall_dry', tufts=1700, talls=260, flowers=90), cut=dict(bands=['#5a4a5e', '#8d7a94', '#6d5c7c', '#8a83a0'], stone='#6a6386', deep='#3a3560', root='#4d3f56'),
                 rim=[[['crystal_a_rim', 'crystal_b_rim', 'crystal_c_rim'], 3.4, .72]], accents=[['crystal_a', 1.6, .6, 1.25, .7], ['crystal_b', 1.4, .6, 1.2, .7], ['crystal_c', 1.4, .5, 1.1, .7]], places=['crystals', 'camp', 'obelisk', 'cave', 'ruins', 'shrine', 'crystals', 'bones', 'columns', 'lookout', 'crystals'], houses=2, bank='#a08fae'),
    'frost': dict(biome='frost', paint=dict(TREES, grass=['#e2eaee', '#e8eef1', '#eef3f5', '#f5f8f9'], sand='#d5dbe0', rock=['#b0bac9', '#8f9cb2', '#6b7893'], forest=['pine_snow', 'pine_snow', 'pine_c'], trees=['pine_snow', 'tree_bare'], bush=['bush_snow'], tuft='grass_snow', tall='grass_snow', tufts=800, talls=0, flowers=0), cut=dict(bands=['#dfe9ef', '#9fc3d8', '#7fabc9', '#8fc4dc'], stone='#6fa9cc', deep='#33608f', root='#cfe8f2'),
                  rim=[[['icicle_a_rim', 'icicle_b_rim'], 1.5, .85], [['ice_rim'], 3.0, .75]], accents=[['ice_spike', 2.6, .5, 1.15, .7]], places=['camp', 'spikes', 'cave', 'graves', 'bones', 'shrine', 'lookout', 'ruins', 'houses', 'spikes', 'obelisk'], houses=3, bank='#dbe6ec', shallow=True),
    'ember': dict(biome='ember', paint=dict(TREES, grass=['#75615f', '#7a6766', '#83706f', '#93807c'], sand='#4a434b', rock=['#655b64', '#4c444f', '#342f3a'], forest=['tree_bare'], trees=['tree_bare'], bush=['bush_gold'], tuft='grass_dry', tall='tall_dry', tufts=260, talls=70, flowers=0, bushes=20), cut=dict(bands=['#3b3338', '#5a4a4c', '#4a3d44', '#4b444d'], stone='#3d3740', deep='#241f2b', root='#2b2529'),
                  rim=[[['basalt_a_rim', 'basalt_b_rim'], 2.1, .8], [['crack_a_rim', 'crack_b_rim'], 2.7, .7]], accents=[['basalt', 4.2, .5, 1.1, .9], ['vent', .9, .45, .8, .9]], places=['vents', 'ruins', 'camp', 'bones', 'cave', 'obelisk', 'vents', 'graves', 'shrine', 'columns', 'ruins'], houses=1, bank='#3a3138', deep=True, thick=.12),
}
# лагерь и куски, которые к нему прирастают: планы только ручные, в «Прогулке» их нет
LANDS['home'] = dict(biome='home', paint=dict(TREES, grass=['#b6c67f', '#a3bf74', '#97b56c', '#b4c784'], sand='#e6d6b0', rock=['#cbc0b2', '#aaa09a', '#837a82'], forest=['pine_a', 'tree_a', 'tree_pink'], trees=['tree_pink', 'tree_a', 'birch', 'tree_gold']), cut=dict(bands=['#63483a', '#b08f68', '#8a6650', '#b1a79c'], stone='#8d8488', deep='#4b4656', root='#765640'),
                     rim=[[['root_a_rim', 'root_b_rim'], 2.7, .7], [['masonry_a_rim', 'masonry_b_rim'], 6.5, .6]])
LANDS['shore'] = dict(biome='shore', paint=dict(TREES, grass=['#b3b78c', '#a5ad82', '#98a47c', '#b4c48a'], sand='#d9cdb4', rock=['#a9a3a6', '#8a8590', '#65637a'], forest=['pine_c'], trees=['tree_bare', 'tree_bare', 'pine_c'], bush=['bush_b', 'bush_heath'], tuft='grass_dry', tall='tall_dry', flowers=60), cut=dict(bands=['#5a4034', '#a2805f', '#7d5b4a', '#98918f'], stone='#77717a', deep='#454152'), rim=[])
HOME = ['home', 'home_mill', 'home_spring', 'home_shore']
# у каждого острова свой облик: summit - что на вершине, rivers - сколько потоков, split - остров расколот надвое
LOOKS = {
    'falls_s': dict(summit='lake', rivers=1), 'falls_m': dict(summit='lake', rivers=2), 'falls_l': dict(summit='lake', rivers=4, tarn=1),
    'elder_s': dict(summit='elder_young', rivers=0), 'elder_m': dict(summit='elder', rivers=0), 'elder_l': dict(summit='elder', rivers=2, big=1.45),
    'town_s': dict(summit=None, rivers=0), 'town_m': dict(summit='chapel', rivers=0), 'town_l': dict(summit='castle', rivers=1, tarn=1),
    'gems_s': dict(summit='crystals', rivers=0), 'gems_m': dict(summit='crystals', rivers=0, split=True), 'gems_l': dict(summit='crystal_heart', rivers=1),
    'frost_s': dict(summit=None, rivers=1), 'frost_m': dict(summit=None, rivers=1, tarn=1), 'frost_l': dict(summit='glacier', rivers=2, tarn=1),
    'ember_s': dict(summit='lake', rivers=1), 'ember_m': dict(summit='lake', rivers=2), 'ember_l': dict(summit='volcano', rivers=3, tarn=1),
}
HUGE = {'elder': 1.5, 'crystal_heart': 2.5, 'glacier': 0., 'volcano': 4.9}


def shape(r, size, look):
    """Очертания и ярусы. Площадь суши задана точно, вершина с ровной площадкой стоит в дальней половине и не заслоняет вид."""
    cols, rows = size['grid']; k = math.sqrt(size['cells'] / 200); z, x = np.mgrid[0:rows, 0:cols]; u, v = (x - (cols - 1) / 2) / (cols / 2 - 1), (z - (rows - 1) / 2) / (rows / 2 - 1)
    n = lambda q: (lambda a: a / (np.abs(a).max() + 1e-9))(ndi.gaussian_filter(r.normal(size=(rows, cols)), q)); base = 1 - np.hypot(u, v) + n(2.1 * k) * .42 + n(1.3) * .14
    for _ in range(int(k * 1.5)):                    # бухты
        a = r.uniform(0, math.tau); base -= .6 * np.exp(-(((u - math.cos(a) * .85) / .2) ** 2 + ((v - math.sin(a) * .85) / .2) ** 2))
    base[[0, -1], :] = -9; base[:, [0, -1]] = -9
    land = base > np.sort(base.ravel())[-size['cells']]
    if look.get('split'):                            # разлом наискосок через весь остров
        a = r.uniform(-.5, .5); w = (x - cols / 2 - r.uniform(-1, 3)) + (z - rows / 2) * a + n(3.) * 1.1; land &= np.abs(w) > 1.7
    land = ndi.binary_fill_holes(clean(fat(land), 45)); sx, sz = cols / 2 + r.uniform(-.16, .16) * cols, rows * r.uniform(.3, .38); R = size['summit']; far = np.hypot(x - sx, z - sz)
    hh = base * .5 + n(2.4 * k) * .5 - v * r.uniform(.1, .4); hh += np.clip(1.2 - far / (R * 2.6), 0, 1) * 1.6
    q = np.quantile(hh[land], [r.uniform(.4, .5), r.uniform(.74, .8), .93]); lvl = land.astype(int)
    for i, (t, least) in enumerate(zip(q, (14, 9, 7))):
        if i == 2 and size['grid'][0] < 25:
            break
        up = (lvl == i + 1) & (hh > t) & ((i < 2) | (far > R + 2.5))   # на вершине место под озеро или вулкан, оно ровное
        if i < 2:
            up |= (lvl == i + 1) & (far < R + 1.3 - i * 1.3 + .3)
        up = clean(fat(up), least)
        if i:
            up = clean(fat(up & ndi.binary_erosion(np.pad(lvl >= i + 1, 1), np.ones((3, 3)))[1:-1, 1:-1]), least)
        lvl[up] = i + 2
    for L in (2, 3, 4):
        lvl[ndi.binary_fill_holes(lvl >= L) & (lvl < L)] = L
    return lvl, (int(round(sx)), int(round(sz)))


def parts(m):
    left, out = set(m.cells()), []
    while left:
        p = set(m.reach(next(iter(left)))); out.append(p); left -= p
    return sorted(out, key=len, reverse=True)


def span(m, most=5):
    """Мосты через потоки и разломы, пока остров не станет целым."""
    for _ in range(most + 1):
        p = parts(m)
        if len(p) < 2:
            return True
        side = {k: i for i, q in enumerate(p) for k in q}; best = None; feet = {x for b, d, _ in m.links for x in (b, (b[0] - 2 * d[0], b[1] - 2 * d[1]))}
        for a in side:
            for d in ((1, 0), (0, 1)):
                for gap in (1, 2, 3):
                    b = (a[0] + d[0] * (gap + 1), a[1] + d[1] * (gap + 1)); mid = [(a[0] + d[0] * i, a[1] + d[1] * i) for i in range(1, gap + 1)]
                    if side.get(b, side[a]) == side[a] or m.lv(*a) != m.lv(*b) or any(q in side or q in m.feet or m.lv(*q) > m.lv(*a) for q in mid) or {a, b} & feet:
                        continue
                    ends = [(a[0] - d[0], a[1] - d[1]), (b[0] + d[0], b[1] + d[1])]
                    if any(m.lv(*e) != m.lv(*a) or not m.free(e) for e in ends):
                        continue
                    w = gap + 6 * (min(side[a], side[b]) > 0) - .02 * min(len(p[side[a]]), len(p[side[b]]))
                    if best is None or w < best[0]:
                        best = (w, a, b)
        if best is None or len(m.bridges) >= most:
            return False
        m.bridges.append(best[1:])


def stream(m, r, src, aim, taken):
    """Русло от вершины к краю: только вниз, в обход подъёмов, немного петляет."""
    noise = ndi.gaussian_filter(r.normal(size=m.g.shape), 1.2) * 9; shut = {x for b, d, _ in m.links for i in (0, 1, 2) for x in [(b[0] - i * d[0], b[1] - i * d[1])]} | taken
    cost, prev, q = {src: 0.}, {src: None}, [(0., src)]; end = None; mid = np.array([m.cols / 2, m.rows / 2]); size = np.hypot(m.cols, m.rows) / 2
    while q:
        w, u = heapq.heappop(q)
        if w > cost[u]:
            continue
        if m.lv(*u) == 0:
            end = u; break
        for d in DIRS:
            v = (u[0] + d[0], u[1] + d[1])
            if m.lv(*v) > m.lv(*u) or v in shut:
                continue
            if m.lv(*v) == 0:                        # к краю подходит прямо и с нужной стороны
                e = (np.array(v) - mid) / size; step = 9 * abs(math.remainder(math.atan2(e[1], e[0]) - aim, math.tau))
            else:
                step = 1 + abs(noise[v[1], v[0]]) * .7 + (2.5 if m.lv(*v) < m.lv(*u) else 0)
            if w + step < cost.get(v, 1e9):
                cost[v] = w + step; prev[v] = u; heapq.heappush(q, (cost[v], v))
    if end is None:
        return None
    out = []
    while end:
        out.append(end); end = prev[end]
    return out[::-1]


def plan(name, seed):
    land, z = name.split('_'); T, S, look = LANDS[land], SIZES[z], LOOKS[name]; r = np.random.default_rng(seed); g, top = shape(r, S, look); m = Map(g); connect(m, r)
    if m.lv(*top) < (2 if z == 's' else 3) or not m.links:
        return None
    B, pits, lakes, rivers, spots, clear, used = [], [], [], [], [], [], set(); keep = {x for b, d, _ in m.links for i in (-1, 0, 1, 2, 3) for x in [(b[0] - i * d[0], b[1] - i * d[1])]}; R = S['summit']

    def near(k, d, same=True):
        return [(k[0] + a, k[1] + b) for a in range(-d, d + 1) for b in range(-d, d + 1) if not same or m.lv(k[0] + a, k[1] + b) == m.lv(*k)]

    def flat(k, d=1):
        return len(near(k, d)) == (2 * d + 1) ** 2 and all(m.free(q) and q not in used and q not in keep for q in near(k, d))

    def put(n, k, ry=0., s=1., dx=0., dz=0., solid=False):
        B.append([n, round(k[0] + dx, 2), round(k[1] + dz, 2), round(float(ry), 2), round(float(s), 2)]); used.add(k)
        if solid:
            m.blocked.add(k)

    def fits(k):
        if not m.free(k) or k in keep or k in used:
            return False
        m.blocked.add(k); ok = m.connected(); m.blocked.discard(k); return ok
    # --- вершина ---
    what = look['summit']
    if what == 'lake':
        lakes.append([*top, R * 1.05, R * .8])
    elif what in HUGE:
        b = look.get('big', 1.); put(what, top, .35 if what != 'glacier' else 0, b); rad = HUGE[what] * b
        for q in ([(top[0] + i, top[1]) for i in (-1, 0, 1)] if what == 'glacier' else [top]):
            pits.append([*q, rad or 1.35])
        for q in near(top, 3, False):
            if math.dist(q, top) * 2 < rad + .9 or what == 'glacier' and q[1] == top[1] and abs(q[0] - top[0]) < 2:
                used.add(q); m.blocked.add(q)
    if what == 'lake':
        for q in near(top, 3, False):
            if ((q[0] - top[0]) / (R * .5 + .4)) ** 2 + ((q[1] - top[1]) / (R * .4 + .4)) ** 2 < 1:
                used.add(q)
                if not T.get('shallow'):
                    m.blocked.add(q)
    tarns = []
    if look.get('tarn'):                             # озеро внизу
        c = [k for k in m.cells() if m.lv(*k) == 1 and flat(k, 2) and k[1] > m.rows * .45]
        if not c:
            return None
        k = c[int(r.integers(len(c)))]; e = R * r.uniform(.8, 1.05); lakes.append([*k, e * 1.25, e * .8]); tarns.append(k)
        for q in near(k, 3, False):
            if ((q[0] - k[0]) / (e * .62 + .4)) ** 2 + ((q[1] - k[1]) / (e * .4 + .4)) ** 2 < 1:
                used.add(q)
                if not T.get('shallow'):
                    m.blocked.add(q)
    # --- потоки ---
    aims = r.permutation([1.1, 2.3, .1, 3.2][:max(2, look['rivers'])]); wet = set()
    for i in range(look['rivers']):
        src = tarns[0] if tarns and i == 0 else top; a = stream(m, r, src, float(aims[i % len(aims)]), wet - {src})
        if not a or len(a) < 4:
            return None
        e, f = np.array(a[-1]), np.array(a[-2]); line = [list(map(float, q)) for q in a] + [(e + (e - f) * 1.5).tolist()]
        for q in line[1:-2]:
            q[0] += r.uniform(-.2, .2); q[1] += r.uniform(-.2, .2)
        rivers.append(dict(pts=[[round(x, 2) for x in q] for q in line], w=round(float(r.uniform(.95, 1.25) * (1.25 if z == 'l' and i == 0 else 1)), 2), deep=bool(T.get('deep')))); wet |= set(a)
        for q in a:
            if T.get('deep') and m.lv(*q):
                m.blocked.add(q)
    used |= wet
    if not span(m):
        return None
    keep |= {x for e in m.bridges for x in e} | {(round(a[0] + (b[0] - a[0]) * t / 8), round(a[1] + (b[1] - a[1]) * t / 8)) for a, b in m.bridges for t in range(9)}
    mid = np.array([m.cols / 2, m.rows / 2]); shore = m.shore()
    # --- причал: ровный берег внизу экрана ---
    pier = [k for k in shore if all(m.lv(k[0] + i, k[1] + j) == 0 for i in (-1, 0, 1) for j in (1, 2, 3)) and all(m.free((k[0] + i, k[1])) for i in (-1, 0, 1)) and not any(math.dist(k, w) < 3 for w in wet)]
    if not pier:
        return None
    dock = max(pier, key=lambda k: k[1] - .35 * abs(k[0] - mid[0])); used |= set(near(dock, 1, False)); spots.append(['landing', *dock, 1.5])
    # --- место жилья и остальные места: подальше друг от друга ---
    room = [k for k in m.cells() if flat(k)]
    if len(room) < S['places']:
        return None
    hub = min(room, key=lambda k: math.dist(k, mid + [0, m.rows * .12]) + r.uniform(0, 2)); got = [hub, dock]

    def farthest(c):
        reach = [m.reach(k) for k in got]; return max(c, key=lambda k: min(d.get(k, 0) for d in reach) + r.uniform(0, 1.5))

    def house(k, n=None):
        if fits(k):
            put(n or f'house_{"abcd"[int(r.integers(4))]}', k, r.uniform(-.5, .5), r.uniform(1.02, 1.12), solid=True); return True

    def village(k, n):
        ring = sorted([q for q in m.cells() if 1 < max(abs(q[0] - k[0]), abs(q[1] - k[1])) < 5 and m.lv(*q) == m.lv(*k)], key=lambda q: math.dist(q, k) + r.uniform(0, 1.6)); done = []
        for q in ring:
            if len(done) < n and all(max(abs(q[0] - h[0]), abs(q[1] - h[1])) > 1 for h in done) and house(q):
                done.append(q)
        return len(done)

    def goods(k, names, d=1):
        c = [q for q in near(k, d) if m.free(q) and q not in used and q not in keep]; r.shuffle(c)
        for n, q in zip(names, c):
            q = tuple(map(int, q)); put(n, q, r.uniform(-.8, .8) if n != 'crops' else .1, r.uniform(.95, 1.1))

    def compose(kind, k):
        """Маленькая сцена вокруг клетки k."""
        a = r.uniform(-.4, .4)
        if kind == 'village': put('well', k, .3, 1.1, .05, .05); village(k, 4); goods(k, ['stall', 'hay', 'cart', 'barrels'])
        elif kind == 'houses': put('lamp', k); village(k, 3); goods(k, ['barrels', 'crates', 'hay'])
        elif kind == 'farm': goods(k, ['crops', 'crops', 'hay', 'cart', 'fence']); village(k, 1)
        elif kind == 'mill': put('windmill', k, a, 1.15, solid=True); goods(k, ['hay', 'hay', 'cart', 'crops'])
        elif kind == 'market': put('fountain', k); goods(k, ['stall', 'stall_b', 'barrels', 'crates', 'cart', 'stall'], 1)
        elif kind == 'gate': put('gate', k, a * .4); put('wall', (k[0] - 1, k[1]), a * .3, 1, -.35, 0); put('wall_broken', (k[0] + 1, k[1]), a * .3, 1, .35, 0)
        elif kind == 'camp': put('campfire', k, 0, 1.1); goods(k, [['tent_a', 'tent_b', 'tent_c'][int(r.integers(3))], 'tent_b', 'crates', 'log'])
        elif kind == 'ruins': put(['ruin_a', 'ruin_b', 'broken_tower'][int(r.integers(3))], k, a, 1.1, solid=True); goods(k, ['ruin_wall', 'ruin_wall', 'overturned'])
        elif kind == 'shrine': put('shrine', k, 0, 1.1, 0, -.2); goods(k, ['obelisk'] if z == 'l' else [])
        elif kind == 'obelisk': put('obelisk', k, a, 1.2); goods(k, ['ruin_wall', 'ruin_wall'])
        elif kind == 'statue': put('statue', k, 0, 1.25); goods(k, ['lamp', 'lamp', 'cart'])
        elif kind == 'lookout': put('tower', k, a, 1.1, solid=True); goods(k, ['banner', 'barrels'])
        elif kind == 'graves':
            for i in range(6): put('grave', k, r.uniform(-.2, .2), 1.1, -.7 + .7 * (i % 3), -.3 + .75 * (i // 3))
            goods(k, ['tree_bare', 'ruin_wall'])
        elif kind == 'columns': put('columns', k, a, 1.1)
        elif kind == 'bones': put('bones', k, r.uniform(-.6, .6), 1.15)
        elif kind == 'grove': put('elder_young', k, 0, 1.05); goods(k, ['mushrooms'] * 5)
        elif kind == 'arch': put('root_arch', k, r.uniform(-.5, .5), 1.2); goods(k, ['mushrooms'] * 2)
        elif kind == 'crystals': goods(k, ['crystal_a', 'crystal_b', 'crystal_c', 'crystal_a']); put('crystal_b', k, 0, 1.5)
        elif kind == 'spikes': goods(k, ['ice_spike'] * 3); put('ice_spike', k, 0, 1.4)
        elif kind == 'vents': put('vent', k); goods(k, ['basalt', 'basalt', 'vent'])
    if what in ('chapel', 'castle'):
        if not flat(top):
            return None
        put('chapel', top, 0, 1.35, solid=True); goods(top, ['lamp', 'banner', 'lamp', 'banner'])
        if what == 'castle':
            for q in ((-3, 0), (3, 0)):
                q = (top[0] + q[0], top[1] + q[1]); fits(q) and m.lv(*q) == m.lv(*top) and put('tower', q, .2, 1.15, solid=True)
    elif what in ('crystals', 'elder_young'):
        put(*(('crystal_b', top, 0, 2.1) if what == 'crystals' else ('elder_young', top, 0, 1.5)), solid=True); goods(top, ['crystal_a', 'crystal_c'] if what == 'crystals' else ['mushrooms'] * 4)
    if what:
        spots.append(['summit', *top, max(R, HUGE.get(what, 0) * look.get('big', 1.))])
    used.add(hub); clear.append([*hub, 2.]); homes = village(hub, T['houses'] + (2 if z == 'l' else 0)) if T['houses'] > 1 else 0; put('campfire' if T['houses'] < 3 else 'well', hub, .3, 1.1); goods(hub, ['barrels', 'cart', 'stall', 'hay'] if T['houses'] > 2 else ['tent_a', 'crates'])
    spots.append(['home', *hub, 2.]); r_ = 0
    for kind in T['places']:
        if len(got) - 2 >= S['places']:
            break
        if kind == 'cave':                           # вход в скалу: клетка у подножия стены, обращённой к зрителю
            c = [k for k in m.cells() if m.lv(k[0], k[1] - 1) == m.lv(*k) + 1 and m.lv(k[0] - 1, k[1] - 1) == m.lv(k[0] + 1, k[1] - 1) == m.lv(*k) + 1 and all(q not in keep and q not in used and m.free(q) for q in (k, (k[0] - 1, k[1]), (k[0] + 1, k[1]), (k[0], k[1] + 1)))]
            if c:
                k = farthest(c); put('cave', k, 0, 1.15, 0, -.36); got.append(k); spots.append(['cave', *k, 1.])
            continue
        c = [k for k in m.cells() if flat(k) and min(math.dist(k, g_) for g_ in got) > 3.2]
        if c:
            k = farthest(c); compose(kind, k); used |= set(near(k, 1)); got.append(k); spots.append([kind, *k, 1.8])
    for _ in range(dict(s=1, m=2, l=5)[z]):          # пустые поляны: место для засады, боя, нового здания
        c = [k for k in m.cells() if flat(k) and min(math.dist(k, g_) for g_ in got) > 3]
        if c:
            k = farthest(c); clear.append([*k, 2.6]); used |= set(near(k, 1)); got.append(k); spots.append(['clearing', *k, 2.6])
    if len(got) - 2 < S['places'] - (z != 's') or not m.connected():
        return None
    # --- лес ---
    f = ndi.gaussian_filter(r.normal(size=m.g.shape), 1.4); forest = []; cells = m.cells()
    if land != 'ember':
        for k in sorted(cells, key=lambda k: -f[k[1], k[0]] - (m.lv(*k) - 1) * .12):
            if len(forest) >= len(cells) * (.13 if land != 'town' else .05):
                break
            if k not in shore and all(math.dist(k, c_[:2]) > 1.8 for c_ in clear) and fits(k):
                forest.append(list(k)); m.blocked.add(k)
        for k in forest:
            m.blocked.discard(tuple(k))
    # --- тропы ---
    paths, seen = [], set()
    ends = got[1:] + [b for b, _, _ in m.links] + [e[1] for e in m.bridges]; sides = [min(shore, key=lambda k: k[0] + abs(k[1] - mid[1]) * .4), max(shore, key=lambda k: k[0] - abs(k[1] - mid[1]) * .4)]
    for e in ends + sides:
        e = e if m.free(e) else min(m.cells(), key=lambda k: math.dist(k, e)); way = m.route(hub if m.free(hub) else min(m.cells(), key=lambda k: math.dist(k, hub)), e); line = []
        for i, k in enumerate(way):
            if i:
                for j, (b, d, _) in enumerate(m.links):
                    a = (b[0] - 2 * d[0], b[1] - 2 * d[1])
                    if (way[i - 1], k) in ((a, b), (b, a)): line.append(['l', j, k == a])
                for j, (a, b) in enumerate(m.bridges):
                    if (way[i - 1], k) in ((a, b), (b, a)): line.append(['b', j, k == a])
            line.append([int(k[0]), int(k[1])])
        if len(line) > 1:
            paths.append(line)
    for a in np.arange(dict(s=4, m=6, l=9)[z]) * math.tau / dict(s=4, m=6, l=9)[z] + .4:   # откуда могут вылезти враги
        k = max(shore, key=lambda k: (k[0] - mid[0]) * math.cos(a) + (k[1] - mid[1]) * math.sin(a))
        if m.free(k) and math.dist(k, dock) > 3 and ['edge', *k, 1.] not in spots:
            spots.append(['edge', *k, 1.])
    # --- отколотые куски вокруг ---
    chunks, props, P = [], [], lambda c, q: ((c + .5 - m.cols / 2) * 2, (q + .5 - m.rows / 2) * 2); land_xy = np.array([P(c, q) for q in range(m.rows) for c in range(m.cols) if g[q, c]])
    for i in range(S['chunks']):
        a = (i + r.uniform(.15, .85)) / S['chunks'] * math.tau; rx = r.uniform(1.1, 2.9) * (1.3 if z == 'l' else 1); rz = rx * r.uniform(.68, .9); d = 4.
        while np.min(np.hypot(*(land_xy - [math.cos(a) * d, math.sin(a) * d]).T)) < rx + 4.2 or d < 8:
            d += .5
        d += r.uniform(0, 3); x, y, h = math.cos(a) * d, math.sin(a) * d, r.uniform(-3.2, 1.6) if rx < 1.8 else r.uniform(-1.4, 1.9)
        if abs(x - P(*dock)[0]) < 6 and y > 0:
            continue
        chunks.append([round(float(v), 2) for v in (x, y, rx, rz, h, r.uniform(-.09, .09), r.uniform(-.09, .09))])
        if rx > 1.7:
            pool = T['paint']['forest'] + T['paint']['trees'] + [q[0] for q in T['accents'] if q[0] != 'elder_young'] + (['ruin_wall', 'columns'] if land == 'town' else [])
            for _ in range(1 + (r.random() < .6)):
                props.append([pool[int(r.integers(len(pool)))], *[round(float(v), 2) for v in (x + r.uniform(-.5, .5) * rx, y + r.uniform(-.4, .4) * rz, r.uniform(0, 6), r.uniform(.8, 1.05), h)]])
    rows = [''.join('.' if v == 0 else str(v) for v in row) for row in m.g]; pave = []
    if land == 'town':
        near_home = [k for k in m.cells() + [tuple(q) for q in m.blocked] if m.lv(*k) and min(math.dist(k, s_[1:3]) for s_ in spots if s_[0] in ('home', 'market', 'houses', 'gate', 'statue', 'summit')) < (4.4 if z != 's' else 6)]; pave = sorted({(int(a), int(b)) for a, b in near_home})
    n = len(cells) / 100
    return dict(id=name, name=NAMES[name]['name'], land=land, size=z, biome=T['biome'], seed=int(seed), trees={'ember': 16, 'town': 22}.get(land, 40), plan=rows, links=[dict(b=[int(v) for v in b], d=[int(v) for v in d], kind=k) for b, d, k in m.links], bridges=[[[int(v) for v in a], [int(v) for v in b]] for a, b in m.bridges],
                village=list(map(int, hub)), dock=[int(dock[0]), int(dock[1]), 0, 1], beached=None, meadow=None, buildings=B, paths=paths, forest=[[int(a), int(b)] for a, b in forest], stacks=[],
                rivers=rivers, lakes=[[round(float(v), 2) for v in q] for q in lakes], pits=[[round(float(v), 2) for v in q] for q in pits], clear=[[round(float(v), 2) for v in q] for q in clear], pave=pave,
                spots=[[s_[0], int(s_[1]), int(s_[2]), round(float(s_[3]), 1)] for s_ in spots], accents=[[a, max(1, round(k * n)), lo, hi, rad] for a, k, lo, hi, rad in T['accents']],
                torn=dict(sea=-2.1, wall=2.7, debris=dict(s=16, m=28, l=46)[z], chunks=chunks, roads=[], paving=[], props=props))


def first(name):
    """Первое годное зерно, начиная с постоянного для острова места."""
    s = 1000 + list(LOOKS).index(name) * 1000
    for i in range(600):
        p = plan(name, s + i)
        if p:
            return p
    print(name, 'годного плана нет', flush=True)


def dump(p):
    """План в строках: каждый предмет, тропа и место на своей строке, чтобы править руками."""
    out = []
    for k, v in p.items():
        if isinstance(v, list) and v and isinstance(v[0], (list, dict, str)):
            out.append(f' "{k}": [\n' + ',\n'.join('  ' + json.dumps(q, ensure_ascii=False) for q in v) + '\n ]')
        else:
            out.append(f' "{k}": {json.dumps(v, ensure_ascii=False)}')
    open(f'{PLANS}/{p["id"]}.json', 'w').write('{\n' + ',\n'.join(out) + '\n}\n')


def build(name):
    p = json.load(open(f'{PLANS}/{name}.json')); T = LANDS[p['land']]; p.update(paint=T['paint'], cut=T['cut'], **{k: T[k] for k in ('bank', 'shallow', 'thick') if k in T}); p['torn']['rim'] = T['rim']
    f = f'/tmp/land_{name}.json'; json.dump(p, open(f, 'w')); q = subprocess.run([sys.executable, f'{HERE}/island.py', f], capture_output=True, text=True, cwd=HERE)
    return name, q.stdout.strip()[:36] if q.returncode == 0 else 'ОШИБКА ' + q.stderr[-700:]


if __name__ == '__main__':
    names = sys.argv[2:] or list(LOOKS) + (HOME if sys.argv[1] == 'build' else []); os.makedirs(PLANS, exist_ok=True)
    if sys.argv[1] == 'plan':
        for p in ProcessPoolExecutor(4).map(first, names):
            p and dump(p); p and print(p['id'], p['name'], 'зерно', p['seed'], 'клеток', sum(c != '.' for row in p['plan'] for c in row), 'мест', len(p['spots']), 'мостов', len(p['bridges']), flush=True)
    else:
        with ThreadPoolExecutor(4) as ex:
            for n, msg in ex.map(build, names):
                print(n, msg, flush=True)
