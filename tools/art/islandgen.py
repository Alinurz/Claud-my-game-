"""Генератор планов островов.

  python islandgen.py check 1000        проверить 1000 планов подряд
  python islandgen.py build 28 [--jobs 4]  построить набор островов для игры

План считается годным, если с берега доступна вся суша, есть высадки с разных сторон, дома и простор для боя.
"""
import json, math, os, subprocess, sys, time
from collections import deque
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from scipy import ndimage as ndi

DIRS = [(1, 0), (-1, 0), (0, 1), (0, -1)]
CUT = {1: (18, 10), 7: (15, 2)}   # лестницы, чьё подножие оказалось под водой
SWAP = {21: 900, 6: 940}
NAMES = {
    'meadow': ['Зелёный мыс', 'Овечий луг', 'Долгая коса', 'Старый брод', 'Белая отмель', 'Медовый холм', 'Чаячий берег'],
    'autumn': ['Рыжий утёс', 'Листопад', 'Кленовая бухта', 'Янтарный склон', 'Тихий омут', 'Костровая гряда', 'Последняя жатва'],
    'snow': ['Белый клык', 'Стылый залив', 'Метельный гребень', 'Ледяная пристань', 'Снежный приют', 'Полуночный мыс', 'Серебряный камень'],
    'heath': ['Вересковая пустошь', 'Лиловая гряда', 'Ветреный дол', 'Каменный вереск', 'Сумеречный берег', 'Вдовий холм', 'Край прилива'],
}


class Map:
    def __init__(s, g):
        s.g = g; s.rows, s.cols = g.shape; s.blocked = set(); s.links = []; s.bridges = []; s.feet = set()

    def lv(s, c, r):
        return int(s.g[r, c]) if 0 <= c < s.cols and 0 <= r < s.rows else 0

    def free(s, k):
        return s.lv(*k) > 0 and k not in s.blocked and k not in s.feet

    def cells(s):
        return [(c, r) for r in range(s.rows) for c in range(s.cols) if s.free((c, r))]

    def near(s, k):
        for d in DIRS:
            q = (k[0] + d[0], k[1] + d[1])
            if s.free(q) and s.lv(*q) == s.lv(*k):
                yield q
        for b, d, _ in s.links:
            a = (b[0] - 2 * d[0], b[1] - 2 * d[1])
            if a == k:
                yield b
            elif b == k:
                yield a
        for a, b in s.bridges:
            if a == k:
                yield b
            elif b == k:
                yield a

    def reach(s, k):
        dist = {k: 0}; q = deque([k])
        while q:
            u = q.popleft()
            for v in s.near(u):
                if v not in dist:
                    dist[v] = dist[u] + 1; q.append(v)
        return dist

    def route(s, a, b):
        prev = {a: None}; q = deque([a])
        while q:
            u = q.popleft()
            if u == b:
                out = []
                while u:
                    out.append(u); u = prev[u]
                return out[::-1]
            for v in s.near(u):
                if v not in prev:
                    prev[v] = u; q.append(v)
        return []

    def connected(s):
        c = s.cells()
        return bool(c) and len(s.reach(c[0])) == len(c)

    def shore(s):
        return [(c, r) for c, r in s.cells() if s.lv(c, r) == 1 and any(s.lv(c + d[0], r + d[1]) == 0 for d in DIRS)]


def clean(m, size):
    lab, n = ndi.label(m)
    for i in range(1, n + 1):
        if (lab == i).sum() < size:
            m = m & (lab != i)
    return m


def fat(m):
    """Убирает выступы шириной в одну клетку: отряду там не встать."""
    return ndi.binary_opening(np.pad(m, 2), np.ones((2, 2)))[2:-2, 2:-2] & m


def layout(r):
    cols, rows = int(r.integers(20, 27)), int(r.integers(17, 21)); z, x = np.mgrid[0:rows, 0:cols]
    u, v = (x - (cols - 1) / 2) / (cols / 2 - .8), (z - (rows - 1) / 2) / (rows / 2 - .8); n = lambda k: (lambda q: q / (np.abs(q).max() + 1e-9))(ndi.gaussian_filter(r.normal(size=(rows, cols)), k))
    base = 1 - np.hypot(u, v) + n(2.2) * .38
    if r.random() < .4:                      # бухта
        a = r.uniform(0, math.tau); base -= .75 * np.exp(-(((u - math.cos(a) * .85) / .28) ** 2 + ((v - math.sin(a) * .85) / .28) ** 2))
    land = clean(fat(base > .16), 40); land[[0, -1], :] = False; land[:, [0, -1]] = False
    tilt = u * r.uniform(-.35, .35) + v * r.uniform(-.45, -.05)      # высоты чаще сзади, чтобы не закрывать обзор
    hh = base * .55 + n(2.4) * .5 + tilt
    lvl = land.astype(int); q = np.quantile(hh[land], [r.uniform(.36, .5), r.uniform(.7, .8), r.uniform(.9, .95)]) if land.any() else [9, 9, 9]
    for i, (t, size) in enumerate(zip(q, (14, 9, 6))):
        up = clean(fat((lvl == i + 1) & (hh > t)), size)
        if i:                                # ярусы выше второго не выходят прямо к нижнему
            up &= ndi.binary_erosion(np.pad(lvl >= i + 1, 1), np.ones((3, 3)))[1:-1, 1:-1] | (r.random() < .35)
            up = clean(fat(up), size)
        lvl[up] = i + 2
    # дырки в одну-две клетки заполняем
    for L in (2, 3, 4):
        hole = ndi.binary_fill_holes(lvl >= L) & (lvl < L); lab, k = ndi.label(hole)
        for i in range(1, k + 1):
            if (lab == i).sum() < 4:
                lvl[lab == i] = L
    return lvl


def connect(m, r):
    """Ставит подъёмы: каждому плато от одного до трёх, подальше друг от друга."""
    for L in (2, 3, 4):
        lab, n = ndi.label(m.g == L)
        for i in range(1, n + 1):
            cells = [(int(c), int(z)) for z, c in zip(*np.where(lab == i))]; cand = []
            for b in cells:
                for d in DIRS:
                    a, a2 = (b[0] - d[0], b[1] - d[1]), (b[0] - 2 * d[0], b[1] - 2 * d[1]); s = (d[1], -d[0])
                    if m.lv(*a) == L - 1 and m.lv(*a2) == L - 1 and a not in m.feet and a2 not in m.feet:
                        if all(m.lv(a[0] + k * s[0], a[1] + k * s[1]) <= L for k in (-1, 1)):
                            cand.append((b, d, a, a2))
            want = 1 if len(cells) < 12 else 2 if len(cells) < 40 else 3; got = []; r.shuffle(cand)
            for _ in range(want):
                best, bs = None, -1
                for b, d, a, a2 in cand:
                    b, d, a, a2 = map(lambda t: (int(t[0]), int(t[1])), (b, d, a, a2))
                    used = {x for q in m.links for x in (q[0], (q[0][0] - q[1][0], q[0][1] - q[1][1]), (q[0][0] - 2 * q[1][0], q[0][1] - 2 * q[1][1]))}
                    if {a, a2, b} & used:
                        continue
                    sc = min([math.dist(a, g) for g in got], default=5) + (1.2 if d[1] < 0 else 0) + r.random()   # склоны, обращённые к камере, красивее
                    if got and sc < 5:
                        continue
                    if sc > bs:
                        best, bs = (b, d, a), sc
                if best is None:
                    break
                b, d, a = best; m.links.append((b, d, 'ramp' if L == 2 else 'stairs' if L == 3 else 'stairs_tall')); m.feet.add(a); got.append(a)


def bridge(m, r):
    opt = []
    for c, z in m.cells():
        L = m.lv(c, z)
        if L < 2:
            continue
        for d in ((1, 0), (0, 1)):
            for gap in (2, 3):
                e = (c + d[0] * (gap + 1), z + d[1] * (gap + 1))
                if m.free(e) and m.lv(*e) == L and all(m.lv(c + d[0] * k, z + d[1] * k) < L for k in range(1, gap + 1)):
                    back, fwd = (c - d[0], z - d[1]), (e[0] + d[0], e[1] + d[1])
                    if m.free(back) and m.lv(*back) == L and m.free(fwd) and m.lv(*fwd) == L:
                        w = m.reach((c, z)).get(e, 99)
                        if w > 7:
                            opt.append((min(w, 20) + r.random() + (3 if d == (1, 0) else 0), (c, z), e))
    if opt:
        _, a, b = max(opt); m.bridges.append((a, b))


def plan(seed, biome=None, cut=None):
    r = np.random.default_rng(seed); m = Map(layout(r))
    if not (m.g > 0).any():
        return None
    connect(m, r); c = m.cells()
    if not c:
        return None
    # недоступные площадки опускаются на ярус ниже нельзя - просто отбраковываем план
    if r.random() < .75:
        bridge(m, r)
    if not m.connected():
        return None
    free = m.cells(); used = set(); keep = {x for b, d, _ in m.links for x in (b, (b[0] - 2 * d[0], b[1] - 2 * d[1]))} | {x for e in m.bridges for x in e}
    keep |= {(round(a[0] + (b[0] - a[0]) * t / 8), round(a[1] + (b[1] - a[1]) * t / 8)) for a, b in m.bridges for t in range(9)}  # под мостом не строят
    mid = np.array([m.cols / 2, m.rows / 2]); B = []

    def put(name, k, size=1.05, block=True):
        ry = float(r.uniform(-.7, .7)); B.append([name, k[0] + .5 + float(r.uniform(-.06, .06)), k[1] + .5 + float(r.uniform(-.06, .06)), ry, size]); used.add(k)
        if block:
            m.blocked.add(k)

    def fits(k):
        if k in keep or k in used or k in m.feet:
            return False
        m.blocked.add(k); ok = m.connected(); m.blocked.discard(k); return ok
    # деревня: плоское место поближе к середине
    flat = [k for k in free if m.lv(*k) in (1, 2) and k not in keep and sum((k[0] + x, k[1] + y) in free and m.lv(k[0] + x, k[1] + y) == m.lv(*k) for x in (-1, 0, 1) for y in (-1, 0, 1)) >= 8]
    if not flat:
        return None
    vil = min(flat, key=lambda k: math.dist(k, mid) + r.uniform(0, 4)); used.add(vil)
    want = int(r.integers(4, 8)); kinds = ['house_a', 'house_b', 'house_c', 'house_d']; houses = []
    ring = sorted([k for k in free if 1 <= max(abs(k[0] - vil[0]), abs(k[1] - vil[1])) <= 4 and m.lv(*k) <= 2 and k not in m.shore()], key=lambda k: math.dist(k, vil) + r.uniform(0, 2.2))
    for k in ring:
        if len(houses) >= want:
            break
        if any(max(abs(k[0] - h[0]), abs(k[1] - h[1])) < 2 for h in houses) or not fits(k):
            continue
        name = 'chapel' if len(houses) == 1 and want >= 5 and m.lv(k[0] + 1, k[1]) == m.lv(*k) == m.lv(k[0] - 1, k[1]) else kinds[int(r.integers(4))]
        put(name, k); houses.append(k)
    # хутор в стороне: второе направление обороны
    for k in sorted(free, key=lambda k: -math.dist(k, vil) + r.uniform(0, 5)):
        if m.lv(*k) in (1, 2) and k not in m.shore() and 5 < math.dist(k, vil) < 11 and fits(k):
            put(kinds[int(r.integers(4))], k); houses.append(k); break
    if len(houses) < 3:
        return None
    high = sorted([k for k in free if m.lv(*k) >= 3], key=lambda k: -m.lv(*k) + r.uniform(0, .8))
    for name in (['tower', 'windmill'] if r.random() < .6 else ['windmill', 'tower'])[:1 + (r.random() < .6)]:
        for k in high:
            if fits(k) and all(max(abs(k[0] - b[1] + .5), abs(k[1] - b[2] + .5)) > 2 for b in B):
                put(name, k, 1.12); break
    if not m.connected():
        return None
    # лес: пятна непроходимых клеток
    f = ndi.gaussian_filter(r.normal(size=m.g.shape), 1.3); forest = []; goal = int(len(free) * r.uniform(.07, .13))
    for k in sorted(m.cells(), key=lambda k: -f[k[1], k[0]]):
        if len(forest) >= goal:
            break
        if m.lv(*k) >= (1 if f[k[1], k[0]] > .3 else 2) and math.dist(k, vil) > 2.5 and k not in m.shore() and all(max(abs(k[0] - h[0]), abs(k[1] - h[1])) > 1 for h in houses) and fits(k):
            forest.append(k); m.blocked.add(k)
    # мелочи не занимают клеток
    near = [k for k in m.cells() if math.dist(k, vil) < 5 and k not in keep and k != vil and m.lv(*k) <= 2]; r.shuffle(near); near = [tuple(map(int, k)) for k in near]
    B.append(['well', vil[0] + .12, vil[1] + .15, .3, 1.05])
    for name, k in zip(['stall', 'crops', 'cart', 'hay', 'crops', 'barrels', 'stall_b', 'hay', 'banner', 'banner'], near):
        o = (.5, .5) if name == 'crops' else (.1, .1); B.append([name, k[0] + o[0], k[1] + o[1], float(r.uniform(-1, 1)) if name != 'crops' else .1, 1.0])
    # тропы: от площади к каждому берегу и на вершины
    shore = m.shore(); ends = []
    for a in np.arange(4) * math.pi / 2 + r.uniform(0, 1.5):
        ends.append(max(shore, key=lambda k: (k[0] - mid[0]) * math.cos(a) + (k[1] - mid[1]) * math.sin(a), default=None))
    ends += [b for b, _, _ in m.links] + [e[1] for e in m.bridges]; paths = []; hub = min(m.cells(), key=lambda k: math.dist(k, vil))
    for e in ends:
        if e is None:
            continue
        way = m.route(hub, e); line = []
        for i, k in enumerate(way):
            if i:
                for j, (b, d, _) in enumerate(m.links):
                    a = (b[0] - 2 * d[0], b[1] - 2 * d[1])
                    if (way[i - 1], k) in ((a, b), (b, a)):
                        line.append(['l', j, k == a])
                for j, (a, b) in enumerate(m.bridges):
                    if (way[i - 1], k) in ((a, b), (b, a)):
                        line.append(['b', j, k == a])
            line.append([k[0] + .5, k[1] + .5])
        if len(line) > 1:
            paths.append(line)
    # спуск в воду, где от подножия некуда идти: убираем вместе с клеткой
    for j in reversed(range(len(m.links))):
        b, d, _ = m.links[j]; low = (b[0] - 2 * d[0], b[1] - 2 * d[1]); foot = (b[0] - d[0], b[1] - d[1])
        if low == cut or m.lv(*low) == 1 and set(m.near(low)) == {b}:
            m.links.pop(j); m.feet.discard(foot); m.g[low[1], low[0]] = 0; m.g[foot[1], foot[0]] = 0
            paths = [[[q[0], q[1] - (q[1] > j), q[2]] if q[0] == 'l' else q for q in line] for line in paths if not any(q[0] == 'l' and q[1] == j for q in line)]
    # морские скалы в стороне от берегов
    st = []; ox, oz = -m.cols, -m.rows
    for _ in range(9):
        a = r.uniform(0, math.tau); q = 1
        while any(m.lv(int((math.cos(a) * t - ox) // 2), int((math.sin(a) * t * .85 - oz) // 2)) for t in (q, q + 1, q + 2, q + 3)) or q < 12:
            q += .5
            if q > 32:
                break
        q += r.uniform(1.5, 3.5); st.append([['stack_a', 'stack_b', 'stack_c', 'stack_c'][int(r.integers(4))], math.cos(a) * q, math.sin(a) * q * .85, float(r.uniform(.8, 1.2))])
    if len(m.cells()) < 95 or len(m.shore()) < 14:
        return None
    ang = sorted(math.atan2(k[1] - mid[1], k[0] - mid[0]) for k in m.shore()); gaps = np.diff(ang + [ang[0] + math.tau])
    if max(gaps) > 3.4:                     # берега только с одной стороны - скучно
        return None
    mead = [list(k) for k in m.cells() if m.lv(*k) >= 2 and k not in keep and math.dist(k, vil) > 4]
    biome = biome or list(NAMES)[int(r.integers(4))]
    # island.py считает серединой клетки целое число, а план - половину
    for b in B:
        b[1] -= .5; b[2] -= .5
    paths = [[q if q[0] in ('l', 'b') else [q[0] - .5, q[1] - .5] for q in line] for line in paths]
    return dict(seed=int(seed) + 11, biome=biome, plan=[''.join('.' if v == 0 else str(v) for v in row) for row in m.g], links=[dict(b=list(b), d=list(d), kind=k) for b, d, k in m.links],
                bridges=[[list(a), list(b)] for a, b in m.bridges], village=list(vil), buildings=B, paths=paths, forest=[list(k) for k in forest], stacks=st, meadow=mead[:8] if biome != 'snow' else [],
                stats=dict(cells=len(m.cells()), houses=len(houses), shore=len(m.shore()), levels=int(m.g.max())))


def prune(cfg):
    """Для ручного плана: убирает клетки леса, которые отрезают часть острова."""
    m = Map(np.array([[0 if c == '.' else int(c) for c in row] for row in cfg['plan']]))
    m.links = [(tuple(l['b']), tuple(l['d']), l['kind']) for l in cfg['links']]; m.bridges = [(tuple(a), tuple(b)) for a, b in cfg['bridges']]
    m.feet = {(b[0] - d[0], b[1] - d[1]) for b, d, _ in m.links}
    m.blocked = {(math.floor(b[1] + .5), math.floor(b[2] + .5)) for b in cfg['buildings'] if b[0] in ('chapel', 'house_a', 'house_b', 'house_c', 'house_d', 'tower', 'windmill')}
    c = m.cells(); lost = set(c) - set(m.reach((10, 17)))
    if lost:
        raise SystemExit(f'недоступно без леса: {sorted(lost)}')
    keep = []
    for f in map(tuple, cfg['forest']):
        if m.free(f):
            m.blocked.add(f)
            if m.connected() and not any(f in (b, (b[0] - 2 * d[0], b[1] - 2 * d[1])) for b, d, _ in m.links):
                keep.append(list(f))
            else:
                m.blocked.discard(f)
    return keep


def unbridge(way):
    """Тропа без моста: до него и после него."""
    k = next((i for i, q in enumerate(way) if q[0] == 'b'), None)
    return [way] if k is None else [way[:k], way[k + 1:]]


if __name__ == '__main__':
    cmd, n = sys.argv[1], int(sys.argv[2]); t = time.time()
    if cmd == 'check':
        ok = [p for p in (plan(s) for s in range(n)) if p]
        print(f'годных {len(ok)} из {n}, {(time.time() - t) / n * 1000:.0f} мс на план')
        for k in ('cells', 'houses', 'shore', 'levels'):
            v = [p['stats'][k] for p in ok]; print(f'  {k}: от {min(v)} до {max(v)}, в среднем {np.mean(v):.1f}')
        print('  с мостом:', sum(bool(p['bridges']) for p in ok), ' лестниц и подъёмов в среднем', np.mean([len(p['links']) for p in ok]).round(1))
        bad = [p for p in ok if not p['paths']]; print('  без троп:', len(bad))
    else:
        out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../build/plans'); os.makedirs(out, exist_ok=True); here = os.path.dirname(os.path.abspath(__file__)); jobs = []; s = 500
        for i in range(n):
            b = list(NAMES)[i % 4]
            while not (p := plan(s, b, cut=CUT.get(i + 1))):
                s += 1
            s += 1; q = SWAP.get(i + 1)
            while q:                                 # у прежнего плана берег упирался в откос
                p = plan(q, b); q = 0 if p else q + 1
            if i + 1 == 23:                          # мост лежал прямо на подъёме, и отряды там кружили
                p['bridges'] = []; p['paths'] = [q for w in p['paths'] for q in unbridge(w) if len(q) > 1]
            p['id'] = f'isle_{i + 1:02d}'; p['name'] = NAMES[b][i // 4 % 7]; f = f'{out}/{p["id"]}.json'; json.dump(p, open(f, 'w'), ensure_ascii=False); jobs.append((p, f))

        def go(j):
            q = subprocess.run([sys.executable, f'{here}/island.py', j[1]], capture_output=True, text=True, cwd=here)
            return j[0], q.stdout.strip()[:40] if q.returncode == 0 else 'ОШИБКА ' + q.stderr[-400:]
        with ThreadPoolExecutor(int(sys.argv[sys.argv.index('--jobs') + 1]) if '--jobs' in sys.argv else 4) as ex:
            for p, msg in ex.map(go, jobs):
                print(p['id'], p['biome'], p['name'], p['stats'], msg, flush=True)
        maps = f'{here}/../../assets/maps'; index = {}   # краткий список для карты похода
        for f in sorted(os.listdir(maps)):
            if f.endswith('.json') and f != 'index.json':
                j = json.load(open(f'{maps}/{f}')); index[j['id']] = dict(name=j['name'], biome=j['biome'], houses=sum(len(j['props'].get(k, [])) for k in ('house_a', 'house_b', 'house_c', 'house_d', 'chapel')))
        json.dump(index, open(f'{maps}/index.json', 'w'), ensure_ascii=False, indent=0)
