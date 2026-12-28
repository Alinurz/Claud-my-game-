"""Общие инструменты конвейера моделей ПРИЛИВ.

Геометрию считает Blender (модуль bpy), GLB пишется напрямую, чтобы полностью
контролировать нормали, цвет вершин и служебные каналы.

Координаты сразу игровые (Godot): X вправо, Y вверх, Z к зрителю.
Каналы вершин: COLOR.rgb - цвет (линейный), COLOR.a - 0 у светящихся окон,
UV.x - запечённое затенение (AO), UV.y - податливость ветру.
"""
import json, math, struct
import numpy as np
import bpy, bmesh  # noqa: F401  (bpy должен загрузиться раньше mathutils)
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


def hexc(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def lin(c):
    c = np.clip(np.asarray(c, float), 0, 1)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def rot(rx=0, ry=0, rz=0):
    m = Matrix.Rotation(ry, 3, 'Y') @ Matrix.Rotation(rx, 3, 'X') @ Matrix.Rotation(rz, 3, 'Z')
    return np.array(m)


class Mesh:
    """Набор треугольников: tri (n,3,3), col (n,3,3), wind (n,3), glow (n,), smooth-нормали nrm|nan."""

    def __init__(self):
        self.tri, self.col, self.wind, self.glow, self.nrm = [], [], [], [], []

    def add(self, V, F, color, wind=0.0, jitter=0.0, glow=False, rng=None, nrm=None, top=None):
        """color: hex | (3,) | (nV,3). top: второй цвет для граней, смотрящих вверх."""
        V = np.asarray(V, float)
        F = np.asarray(F, int)
        if len(F) == 0:
            return self
        c = hexc(color) if isinstance(color, str) else np.asarray(color, float)
        C = np.repeat(c[None], len(V), 0) if c.ndim == 1 else c
        w = np.full(len(V), float(wind)) if np.isscalar(wind) else np.asarray(wind, float)
        t, tc = V[F], C[F].copy()
        if top is not None:
            n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
            n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
            k = np.clip((n[:, 1] - .35) / .4, 0, 1)[:, None, None]
            tc = tc * (1 - k) + hexc(top)[None, None] * k
        if jitter:
            r = (rng or np.random.default_rng(1)).normal(0, jitter, (len(F), 1, 1))
            tc = np.clip(tc * (1 + r), 0, 1)
        self.tri.append(t); self.col.append(tc); self.wind.append(w[F])
        self.glow.append(np.full(len(F), bool(glow)))
        self.nrm.append(np.full((len(F), 3, 3), np.nan) if nrm is None else np.asarray(nrm, float)[F])
        return self

    def merge(self, o, pos=(0, 0, 0), ry=0.0, s=1.0, R=None):
        R = rot(ry=ry) if R is None else R
        T, C, W, G, N = o.arrays()
        self.tri.append((T * s) @ R.T + np.asarray(pos, float))
        self.col.append(C); self.wind.append(W); self.glow.append(G); self.nrm.append(N @ R.T)
        return self

    def arrays(self):
        return tuple(np.concatenate(a) for a in (self.tri, self.col, self.wind, self.glow, self.nrm))

    def count(self):
        return sum(len(t) for t in self.tri)


# ---------- примитивы (возвращают V, F) ----------
def _bm(bm):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table(); bm.verts.index_update()
    V = np.array([v.co[:] for v in bm.verts]); F = np.array([[v.index for v in f.verts] for f in bm.faces])
    bm.free()
    return V, F


def box(w, h, d, pos=(0, 0, 0), bevel=0.0, taper=1.0, R=None, wob=0.0, rng=None):
    """Брусок: pos - центр основания. taper - сужение верха, wob - кривизна ручной работы."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co.y += .5
        k = taper if v.co.y > .5 else 1
        v.co = Vector((v.co.x * w * k, v.co.y * h, v.co.z * d * k))
        if wob:
            v.co += Vector(rng.normal(0, wob, 3))
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect='EDGES')
    V, F = _bm(bm)
    if R is not None:
        V = V @ R.T
    return V + np.asarray(pos, float), F


def beam(a, b, t=.06, t2=None):
    """Балка между точками a и b."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a; L = np.linalg.norm(d); d /= L
    up = np.array([0, 0, 1.]) if abs(d[1]) > .9 else np.array([0, 1., 0])
    x = np.cross(d, up); x /= np.linalg.norm(x); z = np.cross(x, d)
    V, F = box(t, L, t2 or t)
    return V @ np.stack([x, d, z]) + a, F


def lathe(rings, n=8, phase=0.0, cap=True, pos=(0, 0, 0)):
    """rings: список (y, r) или (y, r[n]) или (y, r, (dx,dz)) снизу вверх."""
    V, F = [], []
    a = np.arange(n) / n * math.tau + phase
    for ring in rings:
        y, r = ring[0], np.broadcast_to(ring[1], n)
        off = ring[2] if len(ring) > 2 else (0, 0)
        yy = np.broadcast_to(y, n)
        V += [(math.cos(t) * q + off[0], u, math.sin(t) * q + off[1]) for t, q, u in zip(a, r, yy)]
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            p, q, s, t = k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i
            F += [(p, s, q), (p, t, s)]
    if cap:
        for k, flip in ((0, False), (len(rings) - 1, True)):
            idx = [k * n + i for i in range(n)]
            V.append(tuple(np.mean([V[i] for i in idx], axis=0))); c = len(V) - 1
            for i in range(n):
                j = (i + 1) % n
                F.append((c, idx[j], idx[i]) if flip else (c, idx[i], idx[j]))
    return np.array(V, float) + np.asarray(pos, float), np.array(F)


def blob(r, sub=1, squash=(1, 1, 1), noise=.12, rng=None, pos=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    V, F = _bm(bm)
    V = V @ rot(*rng.uniform(0, 6, 3)).T
    V = V * (1 + rng.normal(0, noise, (len(V), 1))) * r * np.asarray(squash)
    return V + np.asarray(pos, float), F


def rock(r, rng, squash=(1, .75, 1), cuts=9, pos=(0, 0, 0), sub=2):
    """Камень: сфера, обрубленная случайными плоскостями - крупные чистые грани."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    for _ in range(cuts):
        n = Vector(rng.normal(0, 1, 3)).normalized(); n.y = abs(n.y) * .9
        n.normalize()
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=n * rng.uniform(.62, .86), plane_no=n, clear_outer=True)
        e = [x for x in res['geom_cut'] if isinstance(x, bmesh.types.BMEdge)]
        if e:
            bmesh.ops.contextual_create(bm, geom=e)
    bmesh.ops.dissolve_limit(bm, angle_limit=.12, verts=bm.verts[:], edges=bm.edges[:])
    V, F = _bm(bm)
    return V * r * np.asarray(squash) + np.asarray(pos, float), F


# ---------- запекание и запись ----------
def _hemi(n):
    i = np.arange(n) + .5
    ph = np.arccos(1 - i / n) * .96; th = math.pi * (1 + 5 ** .5) * i
    return np.stack([np.cos(th) * np.sin(ph), np.cos(ph), np.sin(th) * np.sin(ph)], 1)


def bake_ao(T, N, dist, ground=True, rays=28, extra=None):
    """AO на вершину: доля лучей полусферы, не упёршихся в геометрию."""
    V = T.reshape(-1, 3); occ = V.tolist(); idx = np.arange(len(V)).reshape(-1, 3).tolist()
    if extra is not None:
        b = len(occ); E = extra.reshape(-1, 3)
        occ += E.tolist(); idx += (np.arange(len(E)).reshape(-1, 3) + b).tolist()
    if ground:
        b = len(occ); g = 50
        occ += [(-g, 0, -g), (g, 0, -g), (g, 0, g), (-g, 0, g)]; idx += [(b, b + 2, b + 1), (b, b + 3, b + 2)]
    tree = BVHTree.FromPolygons(occ, idx)
    cen = T.mean(1, keepdims=True)
    P = (T * .93 + cen * .07).reshape(-1, 3); Nn = N.reshape(-1, 3); H = _hemi(rays)
    key = np.round(np.concatenate([P * 40, Nn * 8], 1)).astype(int)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    out = np.empty(len(first))
    for k, i in enumerate(first):
        n = Nn[i]; a = np.array([1., 0, 0]) if abs(n[0]) < .8 else np.array([0, 0, 1.])
        x = np.cross(n, a); x /= np.linalg.norm(x); z = np.cross(x, n)
        D = H[:, :1] * x + H[:, 1:2] * n + H[:, 2:] * z
        o = Vector(P[i] + n * .012); hit = 0.
        for d in D:
            h = tree.ray_cast(o, Vector(d), dist)[3]
            if h is not None:
                hit += 1 - .55 * h / dist
        out[k] = 1 - hit / rays
    return out[inv.ravel()].reshape(-1, 3)


def normals(T, N):
    f = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    f /= np.linalg.norm(f, axis=1, keepdims=True) + 1e-12
    f = np.repeat(f[:, None], 3, 1)
    return np.where(np.isnan(N), f, N)


def save(path, meshes, ao_dist=1.0, ground=True, rays=28, extra=None):
    """meshes: {имя узла: Mesh}. Пишет GLB, возвращает число треугольников."""
    buf, views, accs, gm, nodes, total = b'', [], [], [], [], 0

    def push(arr, typ, target=34962, mm=False):
        nonlocal buf
        arr = np.ascontiguousarray(arr)
        ct = {'f': 5126, 'H': 5123, 'I': 5125}[arr.dtype.char if arr.dtype.char != 'L' else 'I']
        while len(buf) % 4:
            buf += b'\0'
        views.append(dict(buffer=0, byteOffset=len(buf), byteLength=arr.nbytes, target=target))
        buf += arr.tobytes()
        a = dict(bufferView=len(views) - 1, componentType=ct, count=len(arr), type=typ)
        if ct == 5123:
            a['normalized'] = True
        if mm:
            a['min'], a['max'] = arr.min(0).tolist(), arr.max(0).tolist()
        accs.append(a)
        return len(accs) - 1

    for name, m in meshes.items():
        T, C, W, G, N = m.arrays()
        area = np.linalg.norm(np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]), axis=1)
        k = area > 1e-9
        T, C, W, G, N = T[k], C[k], W[k], G[k], N[k]
        N = normals(T, N)
        ao = bake_ao(T, N, ao_dist, ground, rays, extra) if ao_dist else np.ones(T.shape[:2])
        rgba = np.concatenate([lin(C), np.repeat(np.where(G, 0., 1.)[:, None, None], 3, 1)], 2).reshape(-1, 4)
        P, NN = T.reshape(-1, 3).astype('f'), N.reshape(-1, 3).astype('f')
        UV = np.stack([ao.ravel(), W.ravel()], 1).astype('f')
        CC = np.round(rgba * 65535).astype(np.uint16)
        key = np.concatenate([np.round(P, 4), np.round(NN, 3), np.round(UV, 3), CC / 256], 1)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        # glTF: лицевая сторона против часовой
        prim = dict(attributes=dict(POSITION=push(P[first], 'VEC3', mm=True), NORMAL=push(NN[first], 'VEC3'),
                                    TEXCOORD_0=push(UV[first], 'VEC2'), COLOR_0=push(CC[first], 'VEC4')),
                    indices=push(inv.ravel().astype(np.uint32), 'SCALAR', 34963), material=0)
        gm.append(dict(name=name, primitives=[prim])); nodes.append(dict(name=name, mesh=len(gm) - 1))
        total += len(T)
    while len(buf) % 4:
        buf += b'\0'
    js = json.dumps(dict(asset=dict(version='2.0', generator='TIDE art pipeline (Blender bpy)'), scene=0,
                         scenes=[dict(nodes=list(range(len(nodes))))], nodes=nodes, meshes=gm,
                         materials=[dict(name='tide')], accessors=accs, bufferViews=views,
                         buffers=[dict(byteLength=len(buf))])).encode()
    js += b' ' * (-len(js) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(js) + len(buf)))
        f.write(struct.pack('<I4s', len(js), b'JSON') + js + struct.pack('<I4s', len(buf), b'BIN\0') + buf)
    return total
