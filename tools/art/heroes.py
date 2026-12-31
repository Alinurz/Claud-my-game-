"""Герои с именами: детальные модели из деталей. Собираются в игре (scripts/hero/view/hero_look.gd).

Герой смотрит в +Z, рост около 0,64, руки опущены, оружие в кулаке смотрит вперёд.
UV.y = номер кости + 16 * краска. Кости: 0 грудь, 1 таз, 2 левое бедро, 3 левая голень, 4 правое бедро, 5 правая голень,
6 левое плечо, 7 левое предплечье, 8 правое плечо, 9 правое предплечье, 10 голова, 11 плащ, 12 правая кисть с оружием, 13 левая кисть,
14 середина тетивы (за неё тянет правая рука), 15 стрела на тетиве.
Краска: 0 как есть, 1 кожа, 2 волосы, 3 ткань, 4 вторая ткань. Крашеные детали здесь серые, цвет даёт игра.
Левая сторона +X, правая -X.
"""
import math, os, sys
import numpy as np
from common import Mesh, box, beam, lathe, blob, rot, hexc, save
from props import OUT

CHEST, PELV, THL, SHL, THR, SHR, UAL, FAL, UAR, FAR, HEAD, CAPE, WR, WL, STRING, ARROW = range(16)
SKIN, HAIR, CLOTH, TRIM = 1, 2, 3, 4
STEEL, STEEL_D, IRON, LEATHER, LEATHER_D, WOOD, WOOD_D, GOLD = '#cbd3dc', '#8f9bab', '#6d7686', '#8f6547', '#5f4437', '#9a6e4c', '#6b4b3a', '#e3b84f'
HAND_R, HAND_L = np.array([-.135, .19, .02]), np.array([.135, .19, .02])
G = lambda v: (v, v, v)


def rng(s=1):
    return np.random.default_rng(s)


class H(Mesh):
    """Mesh с короткой записью: p(форма, цвет, кость, краска)."""

    def p(self, vf, col, bone, dye=0, j=.02, seed=1, **k):
        return self.add(vf[0], vf[1], col if isinstance(col, str) else np.array(col, float), bone + 16 * dye, j, rng=rng(seed), **k)


def sq(vf, z=.78):
    V = vf[0].copy(); V[:, 2] *= z
    return V, vf[1]


def tube(a, b, r0, r1, n=7, sub=3):
    """Округлая конечность: от a к b, посередине чуть толще."""
    a, b = np.array(a, float), np.array(b, float); L = np.linalg.norm(b - a); d = (b - a) / L
    x = np.cross(d, [0, 0, 1.] if abs(d[2]) < .9 else [1., 0, 0]); x /= np.linalg.norm(x); z = np.cross(x, d)
    rings = [(L * k, r0 + (r1 - r0) * k + .006 * math.sin(math.pi * k)) for k in np.linspace(0, 1, sub + 1)]
    V, F = lathe([(-r0 * .55, r0 * .6)] + rings + [(L + r1 * .55, r1 * .6)], n)
    return V @ np.stack([x, d, z]) + a, F


def legs(m, pants, dye, boots=LEATHER_D, high=False, w=1.):
    for s, th, sh in ((1, THL, SHL), (-1, THR, SHR)):
        m.p(tube((s * .047, .245, 0), (s * .052, .135, .002), .046 * w, .036 * w), pants, th, dye)
        m.p(tube((s * .052, .135, .002), (s * .052, .045, -.004), .036 * w, .029 * w), pants, sh, dye)
        m.p(box(.062, .05, .115, (s * .054, 0, .018), .016, .86), boots, sh)
        m.p(lathe([(.035, .036), (.1 if high else .066, .044 if high else .039), (.112 if high else .078, .041)], 7, pos=(s * .052, 0, -.004), cap=False), boots, sh)


def torso(m, col, dye, fem=False, w=1.):
    r = [(.225, .086), (.26, .083), (.3, .098), (.35, .112), (.392, .1), (.415, .055), (.43, .034)]
    if fem:
        r = [(.225, .092), (.262, .074), (.3, .086), (.342, .102), (.388, .088), (.412, .05), (.43, .031)]
    m.p(sq(lathe([(y, q * w) for y, q in r], 10, .314)), col, CHEST, dye)
    m.p(sq(lathe([(.195, .072 * w), (.215, (.1 if fem else .092) * w), (.25, .087 * w)], 10, .314), .8), col, PELV, dye)
    m.p(lathe([(.405, .032), (.46, .031)], 7), G(.95), CHEST, SKIN)


def skirt(m, col, dye, y=.12, r=.13, fem=False):
    """Подол: спереди и сзади разрез, чтобы не мешал шагать. Половины идут за бёдрами."""
    n = 12
    V, F = lathe([(y, r), ((y + .24) / 2, (r + .092) / 2), (.245, .092)], n, .262, cap=False); V[:, 2] *= .85
    for s, th in ((1, THL), (-1, THR)):
        f = [q for q in F if s * V[q].mean(0)[0] > 0]
        m.p((V, f), col, th, dye); m.p((V, [(a, c, b) for a, b, c in f]), G(.55) if dye else col, th, dye)


def belt(m, col=LEATHER_D, buckle=GOLD, w=1., y=.232):
    m.p(sq(lathe([(y, .094 * w), (y + .03, .092 * w)], 10, .314), .82), col, PELV)
    m.p(box(.034, .032, .012, (0, y - .001, .077 * w), .004), buckle, PELV)


def arms(m, col, dye, sleeve=1., w=1., glove=None):
    """sleeve: 1 длинный рукав, 0,5 закатан до локтя, 0 без рукавов."""
    for s, ua, fa, wr in ((1, UAL, FAL, WL), (-1, UAR, FAR, WR)):
        up = (col, dye) if sleeve > 0 else (G(.97), SKIN)
        lo = (col, dye) if sleeve >= 1 else (G(.97), SKIN)
        m.p(tube((s * .114, .392, 0), (s * .13, .295, -.004), .039 * w, .031 * w), up[0], ua, up[1])
        m.p(tube((s * .13, .295, -.004), (s * .135, .212, .014), .031 * w, .024 * w), lo[0], fa, lo[1])
        if sleeve == .5:
            m.p(lathe([(.283, .036 * w), (.306, .038 * w)], 7, pos=(s * .13, 0, -.004)), col, ua, dye)
        g = (glove, 0) if glove else (G(.97), SKIN)
        m.p(blob(.029, 1, (.8, 1.1, 1), 0, rng(3), (s * .136, .19, .02)), g[0], wr, g[1])
        m.p(blob(.012, 1, (1, 1.5, 1), 0, rng(4), (s * .124, .192, .046)), g[0], wr, g[1])


def head(m, fem=False, old=False, brow=0., mouth='line'):
    V, F = blob(.086, 3, (.96, 1.06, .97), 0, rng(2)); low = np.clip(-V[:, 1] / .09, 0, 1)
    V[:, 0] *= 1 - low * (.3 if fem else .2); V[:, 2] *= 1 - low * .1; m.p((V + [0, .532, .006], F), G(1), HEAD, SKIN, 0)
    m.p(beam((0, .545, .083), (0, .517, .101), .014, .012), G(.93), HEAD, SKIN); m.p(blob(.012, 1, (1, .8, 1), 0, rng(1), (0, .516, .094)), G(.95), HEAD, SKIN, 0)
    for s in (-1, 1):
        m.p(blob(.018, 1, (.5, 1, .8), 0, rng(1), (s * .083, .525, .0)), G(.93), HEAD, SKIN, 0)
        m.p(blob(.0165, 2, (1.05, 1.15 if fem else .95, .5), 0, rng(1), (s * .034, .537, .078)), '#fbf7ee', HEAD, 0, 0)
        m.p(blob(.0088, 1, (1, 1.25, .5), 0, rng(1), (s * .032, .537, .0865)), '#3d2f2c', HEAD, 0, 0)
        a, b = np.array([s * .016, .562 - brow * .008, .085]), np.array([s * .052, .564 + brow * .006, .071]); m.p(beam(a, b, .0085, .01), G(.8), HEAD, HAIR)
        if fem:
            m.p(beam((s * .02, .553, .084), (s * .053, .549, .0705), .005), '#3a2a2c', HEAD)
    m.p(box(.03 if mouth == 'line' else .022, .0055, .008, (0, .484, .078)), '#9c4f48', HEAD)
    if old:
        for s in (-1, 1):
            m.p(beam((s * .021, .515, .084), (s * .03, .495, .078), .0045), G(.8), HEAD, SKIN)


# ---------- причёски и бороды ----------
def hair(kind):
    m = H(); r = rng(7)
    cap = lambda k=1., back=0.: blob(.093 * k, 2, (1, .86, 1.03), .035, rng(7), (0, .557, -.014 - back))
    if kind == 'short':
        m.p(cap(), G(1), HEAD, HAIR, .05)
        for i in range(7):
            x = -.06 + i * .02; m.p(beam((x, .6, .06), (x * 1.15 + r.uniform(-.006, .006), .575 + r.uniform(-.008, .01), .09), .02, .012), G(.95), HEAD, HAIR, .06, i)
    elif kind == 'messy':
        m.p(cap(1.02), G(1), HEAD, HAIR, .05)
        for i in range(26):
            a = r.uniform(0, 6.28); e = r.uniform(.15, 1.1); d = np.array([math.cos(a) * math.cos(e), math.sin(e), math.sin(a) * math.cos(e) - .15]); p = np.array([0, .557, -.012]) + d * .075
            if d[2] > .75 and d[1] < .55: continue
            m.p(beam(p, p + d * .04 + [0, -.008, 0], .026, .008), G(1), HEAD, HAIR, .07, i)
    elif kind == 'long':
        m.p(cap(1.03), G(1), HEAD, HAIR, .04)
        for i in range(9):
            a = math.pi * (1.02 + .96 * i / 8) if False else math.pi * i / 8; x, z = math.cos(a) * .078, -math.sin(a) * .07 - .012
            m.p(tube((x, .56, z), (x * 1.12, .4 + r.uniform(-.015, .015), z * 1.25 - .012), .024, .013, 5, 2), G(.96), HEAD, HAIR, .05, i)
        for s in (-1, 1):
            m.p(beam((s * .012, .612, .068), (s * .068, .555, .066), .026, .014), G(1), HEAD, HAIR)
    elif kind == 'braid':
        m.p(cap(1.02), G(1), HEAD, HAIR, .04)
        for i in range(7):
            m.p(blob(.024 - i * .0018, 1, (1, .95, .9), .04, r, (.035 + .012 * i, .5 - .024 * i, -.075 + .022 * i if i > 3 else -.085)), G(1 - .03 * (i % 2)), HEAD, HAIR)
        for s in (-1, 1):
            m.p(beam((s * .008, .615, .066), (s * .07, .558, .062), .026, .014), G(1), HEAD, HAIR)
    elif kind == 'bun':
        m.p(cap(1.01), G(1), HEAD, HAIR, .04); m.p(blob(.038, 1, (1, .9, 1), .04, r, (0, .625, -.055)), G(.94), HEAD, HAIR)
        for s in (-1, 1):
            m.p(beam((s * .066, .565, .05), (s * .074, .49, .045), .013, .008), G(1), HEAD, HAIR)
    elif kind == 'bob':
        m.p(cap(1.04), G(1), HEAD, HAIR, .04)
        for i in range(9):
            a = -.35 + (math.pi + .7) * i / 8; x, z = math.cos(a) * .082, -math.sin(a) * .078 - .006
            m.p(tube((x, .57, z), (x * 1.08, .475, z * 1.05), .026, .02, 5, 2), G(.96), HEAD, HAIR, .05, i)
        for i in range(6):
            x = -.05 + i * .02; m.p(beam((x, .605, .06), (x * 1.1, .572, .089), .021, .012), G(1), HEAD, HAIR, .05, i)
    elif kind == 'grey':          # лысина с седым венчиком
        for i in range(9):
            a = -.1 + (math.pi + .2) * i / 8; m.p(blob(.027, 1, (1, 1.2, 1), .08, r, (math.cos(a) * .077, .535, -math.sin(a) * .075 - .008)), G(1), HEAD, HAIR)
    elif kind == 'tail':
        m.p(cap(1.01), G(1), HEAD, HAIR, .04); m.p(tube((0, .59, -.09), (0, .47, -.135), .03, .008, 6), G(.96), HEAD, HAIR); m.p(lathe([(-.01, .022), (.01, .022)], 6, pos=(0, .592, -.09)), LEATHER, HEAD)
    return m


def beard(kind):
    m = H(); r = rng(9)
    if kind == 'full':
        for i in range(13):
            a = math.pi * (i / 12); x = math.cos(a) * .072; m.p(blob(.024, 1, (1, 1.25, .9), .08, r, (x, .497 - .02 * math.sin(a), math.sin(a) * .068 + .004)), G(.95), HEAD, HAIR)
        for i in range(5):
            m.p(tube((-.032 + .016 * i, .475, .066), (-.02 + .01 * i, .418 + .006 * abs(i - 2), .072), .017, .008, 5, 2), G(1), HEAD, HAIR, .05, i)
        m.p(beam((-.034, .5, .085), (.034, .5, .085), .013), G(.9), HEAD, HAIR)
    elif kind == 'stubble':
        m.p(lathe([(.458, .045), (.478, .068), (.5, .078)], 10, .3, cap=False, pos=(0, 0, .008)), G(.82), HEAD, SKIN)
    elif kind == 'moustache':
        for s in (-1, 1):
            m.p(beam((0, .502, .092), (s * .042, .488, .078), .017, .012), G(.95), HEAD, HAIR)
    elif kind == 'goatee':
        m.p(tube((0, .468, .074), (0, .43, .08), .018, .006, 5, 2), G(.95), HEAD, HAIR)
        for s in (-1, 1):
            m.p(beam((0, .501, .091), (s * .03, .492, .082), .011), G(.9), HEAD, HAIR)
    return m


# ---------- оружие: в правой кисти, рукоять вдоль +Z ----------
def blade(m, h, L, w=.036, bone=WR, col=STEEL, guard=.05, grip=.05, tip=.82):
    z = h[2]; m.p(beam(h - [0, 0, grip], h + [0, 0, .035], .019), LEATHER_D, bone); m.p(blob(.016, 1, (1, 1, 1), 0, rng(1), h - [0, 0, grip + .008]), GOLD, bone)
    m.p(beam(h + [0, guard, .035], h + [0, -guard, .035], .017), GOLD, bone)
    a = h + [0, 0, .04]; k = .0075
    V = [a + [0, w / 2, 0], a + [0, -w / 2, 0], a + [k, 0, 0], a - [k, 0, 0], a + [0, w * .42, L * tip], a + [0, -w * .42, L * tip], a + [k, 0, L * tip], a + [-k, 0, L * tip], a + [0, 0, L]]
    F = [(0, 6, 2), (0, 4, 6), (1, 2, 6), (1, 6, 5), (0, 3, 7), (0, 7, 4), (1, 7, 3), (1, 5, 7), (4, 8, 6), (6, 8, 5), (4, 7, 8), (7, 5, 8)]
    F = F + [(p, r_, q) for p, q, r_ in F]; m.p((np.array(V), F), col, bone, 0, .05)


def pole(m, h, z0, z1, t=.021, col=WOOD, bone=WR):
    m.p(tube(h + [0, 0, z0], h + [0, 0, z1], t * .62, t * .55, 6, 2), col, bone); return h + [0, 0, z1]


def weapon(kind):
    m = H(); h = HAND_R
    if kind == 'fork':
        e = pole(m, h, -.3, .42); m.p(beam(e - [0, .05, 0], e + [0, .05, 0], .018), IRON, WR)
        for y in (-.05, 0, .05):
            m.p(beam(e + [0, y, 0], e + [0, y * .9, .15], .013, .009), STEEL_D, WR)
    elif kind == 'harpoon':
        e = pole(m, h, -.34, .46, col=WOOD_D); m.p(sq(lathe([(0, .016), (.05, .012), (.17, .001)], 5), 1), STEEL, WR) if False else None
        m.p(beam(e - [0, 0, .02], e + [0, 0, .2], .017, .012), STEEL, WR)
        for s in (-1, 1):
            m.p(beam(e + [0, 0, .19], e + [0, s * .042, .11], .012), STEEL, WR)
        m.p(tube(h + [0, 0, .3], h + [0, 0, .36], .02, .02, 6, 1), '#d8c79c', WR)
    elif kind == 'daggers':
        blade(m, h, .2, .03, guard=.03); q = H(); blade(q, HAND_L, .2, .03, WL, guard=.03); m.merge(q)
    elif kind == 'hammer':
        e = pole(m, h, -.1, .3, .026); m.p(box(.075, .17, .085, e - [0, .085, 0], .014), IRON, WR, 0, .04); m.p(box(.081, .03, .09, e - [0, .015, 0], .006), GOLD, WR)
    elif kind == 'cleaver':
        m.p(beam(h - [0, 0, .05], h + [0, 0, .05], .022), WOOD_D, WR); m.p(box(.012, .09, .19, h + [0, -.03, .145], .004), STEEL, WR, 0, .03)
    elif kind == 'bigaxe':
        e = pole(m, h, -.2, .4, .026); 
        for s in (1, -1):
            V = np.array([e + [0, s * .015, -.09], e + [0, s * .015, .0], e + [0, s * .125, .045], e + [0, s * .14, -.045], e + [0, s * .12, -.135]]); k = np.array([.013, 0, 0]); V = np.concatenate([V + k, V - k, ]); V[[2, 3, 4], 0] = h[0] + .002; V[[7, 8, 9], 0] = h[0] - .002
            f = [(0, 1, 2), (0, 2, 3), (0, 3, 4), (5, 7, 6), (5, 8, 7), (5, 9, 8), (0, 4, 9), (0, 9, 5), (1, 6, 7), (1, 7, 2)]; m.p((V, f + [(a, c, b) for a, b, c in f]), STEEL, WR, 0, .04)
        m.p(box(.034, .05, .1, e + [0, -.025, -.045], .006), IRON, WR)
    elif kind == 'axe':
        e = pole(m, h, -.12, .27, .022, WOOD_D); V = np.array([e + [0, .012, -.1], e + [0, .012, -.01], e + [0, -.1, .035], e + [0, -.125, -.05], e + [0, -.1, -.135]]); k = np.array([.012, 0, 0]); V = np.concatenate([V + k, V - k]); V[[2, 3, 4], 0] = h[0] + .002; V[[7, 8, 9], 0] = h[0] - .002
        f = [(0, 1, 2), (0, 2, 3), (0, 3, 4), (5, 7, 6), (5, 8, 7), (5, 9, 8), (0, 4, 9), (0, 9, 5), (1, 6, 7), (1, 7, 2)]; m.p((V, f + [(a, c, b) for a, b, c in f]), STEEL_D, WR, 0, .04)
    elif kind == 'maul':                      # молот громилы
        e = pole(m, h, -.2, .4, .034, WOOD_D); m.p(box(.13, .27, .14, e - [0, .135, .03], .02), '#767b88', WR, 0, .06)
        for y in (-.085, .085):
            m.p(box(.142, .03, .152, e + [0, y - .015, -.036], .004), IRON, WR)
    elif kind == 'sword':
        blade(m, h, .34, .038)
    elif kind == 'great':
        blade(m, h, .54, .05, guard=.075, grip=.12)
    elif kind == 'staff':
        e = pole(m, h, -.3, .36, .024, WOOD_D)
        for i in range(5):
            a = i / 5 * 6.28; m.p(blob(.022, 1, (.7, 1, 1.4), .1, rng(i), e + [math.cos(a) * .03, math.sin(a) * .03, .02]), '#8fb56a', WR)
        m.p(blob(.02, 1, (1, 1, 1), 0, rng(1), e + [0, 0, .03]), '#f6d8e2', WR)
    elif kind == 'fire':
        e = pole(m, h, -.32, .36, .024, '#4d3a3f')
        for i in range(4):
            a = i / 4 * 6.28 + .4; d = np.array([math.cos(a), math.sin(a), 0]); m.p(beam(e, e + d * .045 + [0, 0, .05], .014), GOLD, WR); m.p(beam(e + d * .045 + [0, 0, .05], e + d * .018 + [0, 0, .11], .012, .006), GOLD, WR)
        m.p(blob(.034, 2, (1, 1, 1.25), .06, rng(3), e + [0, 0, .06]), '#ff9a3c', WR, 0, .1, glow=True)
    elif kind == 'stone':
        m.p(blob(.052, 1, (1, .85, 1.1), .2, rng(7), h + [0, -.005, .035]), '#8f8d92', WR, 0, .06)
    elif kind == 'plank':                     # полено или обломок древка: один конец расщеплён
        m.p(beam(h - [0, 0, .07], h + [0, 0, .28], .034, .03), WOOD, WR, 0, .05)
        for x, L in ((-.01, .06), (.008, .1), (.0, .045)):
            m.p(beam(h + [x, x * .8, .26], h + [x * 1.6, x, .28 + L], .013, .003), '#d9b98a', WR)
    elif kind == 'bow':
        h = HAND_L; pts = [h + np.array([0, .235 * math.sin(t), .085 * math.cos(t) - .035]) for t in np.linspace(-1.4, 1.4, 9)]
        for i, (a, b) in enumerate(zip(pts, pts[1:])):
            m.p(beam(a, b, .017 + .008 * (i in (3, 4)), .016), WOOD if i not in (3, 4) else LEATHER, WL)
        mid = (pts[0] + pts[-1]) / 2                 # середина тетивы идёт за рукой, концы держит лук
        for q in (pts[0], pts[-1]):
            for e in ([.002, 0, 0], [0, 0, .002]):
                e = np.array(e); V = np.array([q - e, q + e, mid - e, mid + e])
                m.p((V, [(0, 1, 3), (0, 3, 2), (0, 3, 1), (0, 2, 3)]), '#f3ecda', WL); w = m.wind[-1]; w[np.abs(m.tri[-1][:, :, 1] - mid[1]) < .001] = STRING
        m.p(beam(mid, mid + [0, 0, .36], .009), WOOD, ARROW); m.p(beam(mid + [0, 0, .35], mid + [0, 0, .4], .02, .008), STEEL, ARROW)
        for r in (0, math.pi / 2):
            m.p((np.array([[-.018, .012, 0], [.018, .012, 0], [.012, .075, 0], [-.012, .075, 0]]) @ rot(ry=r).T @ rot(rx=math.pi / 2).T + mid, [(0, 1, 2), (0, 2, 3), (0, 2, 1), (0, 3, 2)]), '#efe6d2', ARROW)
    return m


def offhand(kind):
    m = H(); h = HAND_L
    if kind == 'round':
        t = H(); V, F = lathe([(-.012, .135), (.006, .135), (.022, .08), (.028, .001)], 16)
        for f in F:
            c = V[f].mean(0); on = int(math.atan2(c[2], c[0]) / math.tau * 8 + 16) % 2; t.p((V[f], [(0, 1, 2)]), G(1) if on else '#efe2c6', WL, CLOTH if on else 0, 0)
        t.p(lathe([(-.016, .143), (.012, .143)], 16, cap=False), STEEL_D, WL); t.p(lathe([(.012, .143), (-.016, .143)], 16, cap=False), STEEL_D, WL)
        t.p(blob(.036, 2, (1, .8, 1), 0, rng(1), (0, .022, 0)), STEEL, WL, 0, 0); m.merge(t, h + [.035, .0, .01], R=rot(rz=-math.pi / 2))
    elif kind == 'tower':
        t = H(); n = 7; xs = np.linspace(-1, 1, n); V = []
        for x in xs:
            z = -.055 * x * x; top = .22 - .03 * x * x; V += [(x * .13, top, z), (x * .13, 0., z), (x * .125 * (1 if abs(x) < .1 else 1), -.23 + .12 * abs(x) ** 1.6, z)]
        V = np.array(V); F = []
        for i in range(n - 1):
            for k in (0, 1):
                a, b = i * 3 + k, i * 3 + 3 + k; F += [(a, a + 1, b + 1), (a, b + 1, b)]
        for q, f in enumerate(F):
            on = (q // 4) in (0, 1, 4, 5); t.p((V[list(f)], [(0, 1, 2)]), G(1) if on else '#efe2c6', WL, CLOTH if on else 0, 0); t.p((V[list(f)] - [0, 0, .014], [(0, 2, 1)]), WOOD_D, WL, 0, 0)
        t.p(box(.03, .42, .014, (0, -.215, .002), .003), GOLD, WL); t.p(box(.19, .03, .014, (0, .04, -.008), .003), GOLD, WL); t.p(blob(.032, 2, (1, 1, .7), 0, rng(1), (0, .055, .012)), STEEL, WL, 0, 0)
        m.merge(t, h + [.045, .05, .015], R=rot(ry=math.pi / 2))
    elif kind == 'pan':
        m.p(beam(h - [0, 0, .04], h + [0, 0, .1], .018), IRON, WL); t = H(); t.p(lathe([(-.012, .075), (.02, .088), (.021, .08), (-.004, .068)], 14), '#4a4d57', WL); m.merge(t, h + [.0, 0, .185], R=rot(rz=-math.pi / 2))
    return m


# ---------- одежда ремёсел ----------
def cape(m, col, dye, L=.3, w=.1):
    V = []; n = 5
    for i in range(6):
        k = i / 5; y = .4 - L * k; z = -.078 - .055 * k ** .8
        for j in range(n):
            x = (j / (n - 1) * 2 - 1); V.append((x * (w + .05 * k), y, z - .018 * (1 - x * x) + .01 * math.sin(j * 2.6) * k))
    F = []
    for i in range(5):
        for j in range(n - 1):
            a = i * n + j; F += [(a, a + 1, a + n + 1), (a, a + n + 1, a + n)]
    V = np.array(V); m.p((V, F), col, CAPE, dye); m.p((V, [(a, c, b) for a, b, c in F]), G(.6) if dye else col, CAPE, dye)


def horns(m, x=.088, y=.6, out=.075, up=.12, t=.026, fwd=.03):
    for s in (1, -1):
        q = [np.array(p, float) for p in ((s * x, y, -.005), (s * (x + out * .7), y + .015, .0), (s * (x + out), y + up * .45, fwd * .6), (s * (x + out * .92), y + up, fwd))]
        for i in range(3):
            m.p(tube(q[i], q[i + 1], t * (1 - i * .27), t * (.73 - i * .3), 6, 1), '#f1e6cd', HEAD, 0, .04)
        m.p(blob(t * 1.2, 1, (.7, 1, 1), 0, rng(1), q[0]), IRON, HEAD)


def raider(kind):
    """Враги вылазки в подробностях героев: силуэт и яркий цвет прежние, суставы как у своих. CLOTH: рубаха, TRIM: яркий цвет вида."""
    m = H(); w = {'e_shield': 1.12, 'e_runner': .93, 'e_bow': .95, 'e_brute': 1.3}.get(kind, 1.03); pants = '#4f4a5c'
    if kind == 'e_grunt':
        legs(m, pants, 0, LEATHER_D, True, w); torso(m, G(1), CLOTH, False, w); arms(m, G(1), CLOTH, .5, w * 1.05); belt(m, w=w); skirt(m, G(1), TRIM, .16, .115); cape(m, G(1), TRIM, .25, .095)
        m.p(sq(lathe([(.268, .1 * w), (.31, .113 * w), (.36, .121 * w), (.398, .1 * w)], 10, .314)), '#6b5348', CHEST, 0, .06); m.p(beam((.1, .4, .062), (-.09, .27, .088), .026, .01), G(1), CHEST, TRIM)
        m.p(lathe([(.565, .104), (.6, .101), (.645, .072), (.672, .012)], 9, .39, pos=(0, 0, -.006)), '#8d97ab', HEAD, 0, .04); m.p(lathe([(.562, .11), (.588, .108)], 9, .39, pos=(0, 0, -.006), cap=False), G(1), HEAD, TRIM); m.p(box(.018, .07, .014, (0, .515, .096)), '#8d97ab', HEAD); horns(m)
    elif kind == 'e_shield':
        legs(m, pants, 0, IRON, True, w); torso(m, G(1), CLOTH, False, w); arms(m, G(1), CLOTH, 1., w * 1.1, LEATHER_D); belt(m, w=w * 1.05); skirt(m, G(1), CLOTH, .13, .125); pads(m, G(1), TRIM, .062)
        m.p(sq(lathe([(.268, .108 * w), (.31, .117 * w), (.36, .124 * w), (.4, .1 * w), (.414, .06)], 10, .314)), '#8a94a8', CHEST, 0, .03)
        m.p(lathe([(.5, .1), (.56, .106), (.61, .088), (.655, .04), (.662, .008)], 10, .314, pos=(0, 0, -.014)), STEEL_D, HEAD, 0, .03); m.p(lathe([(.556, .11), (.578, .109)], 10, .314, pos=(0, 0, -.012), cap=False), G(1), HEAD, TRIM); m.p(box(.016, .07, .014, (0, .505, .096)), STEEL_D, HEAD)
        for i in range(7):
            k = i / 6; m.p(box(.03, .1 * (.6 + .4 * math.sin(math.pi * k)), .045, (0, .645 - .07 * k * k, .055 - .17 * k), .006), G(1 - .08 * (i % 2)), HEAD, TRIM)
    elif kind == 'e_bow':
        legs(m, pants, 0, LEATHER, True, w); torso(m, G(1), CLOTH, False, w); arms(m, G(1), CLOTH, 1., w, LEATHER); belt(m, w=w); skirt(m, G(1), CLOTH, .165, .11); quiver(m); cape(m, G(1), TRIM, .22, .088)
        m.p(lathe([(.43, .1), (.48, .112), (.555, .108), (.61, .082, (0, -.012)), (.68, .05, (0, -.04)), (.76, .022, (0, -.075)), (.83, .003, (0, -.12))], 9, .39, pos=(0, 0, -.03)), G(1), HEAD, TRIM, .04); m.p(lathe([(.445, .072), (.485, .084), (.508, .088)], 10, .314, pos=(0, 0, .011), cap=False), G(.62), HEAD, CLOTH)
        V = np.array([(.09, .6, -.03), (.12, .7, -.09), (.13, .8, -.2), (.1, .72, -.15), (.088, .62, -.07)]); f = [(0, 1, 4), (1, 3, 4), (1, 2, 3)]; m.p((V, f + [(a, c, b) for a, b, c in f]), '#efe6d2', HEAD)
    elif kind == 'e_runner':
        legs(m, pants, 0, LEATHER_D, w=w); torso(m, G(1), CLOTH, False, w); arms(m, G(1), CLOTH, 0, w); belt(m, w=w); pouch(m, .055); skirt(m, G(.9), CLOTH, .18, .1)
        m.p(lathe([(.42, .07), (.45, .098), (.49, .1), (.512, .09)], 10, .314, pos=(0, 0, .002), cap=False), G(1), HEAD, TRIM, .04); m.p(tube((-.055, .425, .03), (.055, .425, .03), .034, .034, 7, 1), G(.9), CHEST, TRIM)
        for s, L in ((-1, .3), (1, .22)):       # концы шарфа летят за спиной вместе с костью плаща
            V = np.array([(s * .02, .425, -.075), (s * .07, .41, -.07), (s * .1, .41 - L, -.13), (s * .035, .4 - L, -.135), (s * .045, .42 - L * .5, -.125)]); f = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)]; m.p((V, f + [(a, c, b) for a, b, c in f]), G(1), CAPE, TRIM)
        for s, b in ((1, FAL), (-1, FAR)):
            m.p(lathe([(.215, .029), (.275, .033)], 7, pos=(s * .134, 0, .006)), LEATHER_D, b)
        m.p(beam((.09, .39, .065), (-.08, .26, .078), .02, .008), LEATHER, CHEST)
    elif kind == 'e_brute':
        legs(m, pants, 0, LEATHER_D, True, w); torso(m, G(1), CLOTH, False, w); m.p(sq(blob(.105, 2, (1.1, .9, 1), 0, rng(1), (0, .285, .035))), G(1), CHEST, CLOTH, 0); arms(m, G(1), CLOTH, 0, w * 1.25); belt(m, w=w * 1.12, y=.225); skirt(m, G(1), TRIM, .14, .14); cape(m, G(1), TRIM, .3, .12); pads(m, G(1), TRIM, .072)
        for a, b in (((.12, .4, .07), (-.12, .26, .115)), ((-.12, .4, .07), (.12, .26, .115))):
            m.p(beam(a, b, .03, .012), LEATHER_D, CHEST)
        for i in range(12):
            a = i / 12 * 6.28; m.p(blob(.036, 1, (1, .8, 1), .15, rng(i), (math.cos(a) * .118, .412, math.sin(a) * .08)), '#7d6a58', CHEST, 0, .08)
        for s, b in ((1, FAL), (-1, FAR)):
            m.p(lathe([(.215, .038), (.285, .045)], 8, pos=(s * .134, 0, .005)), IRON, b)
        m.p(lathe([(.445, .098), (.48, .109), (.57, .112), (.62, .084), (.66, .03), (.664, .006)], 10, .314, pos=(0, 0, -.002)), '#7f889a', HEAD, 0, .03); m.p(lathe([(.565, .117), (.59, .115)], 10, .314, pos=(0, 0, -.002), cap=False), G(1), HEAD, TRIM)
        for s in (1, -1):
            m.p(box(.042, .015, .012, (s * .037, .532, .1)), '#ffd98a', HEAD, 0, 0, glow=True)
        m.p(box(.018, .12, .014, (0, .45, .106)), G(1), HEAD, TRIM); horns(m, .1, .6, .13, .15, .042, .06)
    return m


def pads(m, col, dye=0, r=.052):
    for s, b in ((1, UAL), (-1, UAR)):
        m.p(blob(r, 2, (1.05, .72, 1.05), 0, rng(2), (s * .12, .398, 0)), col, b, dye, 0); m.p(lathe([(.372, r * 1.08), (.384, r * 1.04)], 9, pos=(s * .12, 0, 0), cap=False), GOLD if not dye else LEATHER_D, b)


def pouch(m, x, y=.205, z=.07, col=LEATHER):
    m.p(box(.045, .048, .026, (x, y, z), .008), col, PELV); m.p(box(.049, .018, .03, (x, y + .034, z), .004), LEATHER_D, PELV)


def quiver(m):
    V, F = lathe([(0, .03), (.2, .036), (.205, .03)], 7); m.p((V @ rot(rz=-.5).T + [.05, .24, -.105], F), LEATHER, CHEST)
    for i in range(4):
        a = np.array([.135 + i * .012, .425 + (i % 2) * .012, -.105 - .008 * i]); m.p(beam(a, a + [.03, .055, 0], .006), WOOD, CHEST); m.p(beam(a + [.018, .033, 0], a + [.034, .063, 0], .02, .005), '#efe6d2', CHEST)
    m.p(beam((.09, .4, .075), (-.08, .27, .078), .016, .008), LEATHER_D, CHEST)


def outfit(kind, fem=False):
    m = H(); w = {'smith': 1.13, 'woodcutter': 1.14, 'knight': 1.06, 'cook': 1.12}.get(kind, 1.) * (.96 if fem else 1.)
    if kind == 'farmer':
        legs(m, '#8a7a5f', 0, w=w); torso(m, G(1), CLOTH, fem, w); arms(m, G(1), CLOTH, .5, w); belt(m, '#c9b27a', '#c9b27a', w); skirt(m, G(1), CLOTH, .175, .108)
        for s in (-1, 1):
            m.p(beam((s * .05, .415, .05), (s * .045, .25, .083 * w), .022, .008), LEATHER, CHEST); m.p(beam((s * .05, .415, -.045), (s * .04, .25, -.08 * w), .022, .008), LEATHER, CHEST)
        m.p(lathe([(.612, .165), (.618, .16), (.625, .095), (.668, .078), (.678, .02)], 12, pos=(0, -.018, -.012)), '#e2c579', HEAD, 0, .06); m.p(lathe([(.609, .098), (.626, .094)], 12, pos=(0, .002, -.012), cap=False), G(1), HEAD, CLOTH)
        m.p(tube((.0, .43, .05), (.02, .395, .07), .03, .018, 6, 1), G(1), CHEST, TRIM)
    elif kind == 'thief':
        legs(m, '#4c4a58', 0, high=True, w=w); torso(m, G(.9), CLOTH, fem, w); arms(m, G(.9), CLOTH, 1., w, LEATHER_D); belt(m, w=w); pouch(m, .06); pouch(m, -.06); cape(m, G(1), CLOTH, .2, .09)
        m.p(lathe([(.44, .092), (.48, .108), (.55, .107), (.61, .078), (.645, .03), (.655, .006)], 10, .314, pos=(0, 0, -.026)), G(1), HEAD, CLOTH, .03)
        m.p(lathe([(.445, .07), (.485, .083), (.506, .088)], 10, .314, pos=(0, 0, .012), cap=False), G(1), HEAD, TRIM); m.p(beam((.095, .39, .06), (-.085, .26, .07), .022, .008), LEATHER, CHEST)
        for i in range(3):
            q = np.array([.05 - i * .05, .352 - i * .036, .08]); m.p(beam(q, q + [.012, .045, .0], .01), STEEL, CHEST)
    elif kind == 'hunter':
        legs(m, '#6f6450', 0, LEATHER, True, w); torso(m, G(1), CLOTH, fem, w); arms(m, G(1), CLOTH, 1., w, LEATHER); belt(m, w=w); skirt(m, G(1), CLOTH, .165, .112); quiver(m); pouch(m, -.055)
        for i in range(12):
            a = i / 12 * 6.28; m.p(blob(.033, 1, (1, .8, 1), .15, rng(i), (math.cos(a) * .088, .407, math.sin(a) * .066)), '#b59a78', CHEST, 0, .08)
        m.p(lathe([(.588, .108), (.6, .1), (.655, .05), (.668, .01)], 10, pos=(0, 0, -.012)), G(.85), HEAD, CLOTH); m.p(lathe([(.583, .112), (.604, .108)], 10, pos=(0, 0, -.012), cap=False), LEATHER, HEAD)
        V = np.array([(.09, .6, -.01), (.11, .66, -.05), (.12, .73, -.12), (.1, .68, -.09), (.088, .615, -.04)]); f = [(0, 1, 4), (1, 3, 4), (1, 2, 3)]; m.p((V, f + [(a, c, b) for a, b, c in f]), '#e2543f', HEAD)
    elif kind == 'smith':
        legs(m, '#5d5a63', 0, w=w); torso(m, G(1), CLOTH, fem, w); arms(m, G(1), CLOTH, .5, w * 1.12); belt(m, w=w)
        V = np.array([(-.062, .395, .083), (.062, .395, .083), (-.085, .3, .1), (.085, .3, .1), (-.085, .232, .092), (.085, .232, .092)]) * [w, 1, w]; m.p((V, [(0, 2, 1), (1, 2, 3), (2, 4, 3), (3, 4, 5)]), LEATHER, CHEST, 0, .05)
        for s, b in ((1, THL), (-1, THR)):
            V = np.array([(0, .25, .092), (s * .09, .25, .075), (0, .1, .105), (s * .085, .1, .09)]); f = [(0, 2, 1), (1, 2, 3)]; m.p((V, f + [(a, c, d) for a, d, c in f]), LEATHER, b, 0, .05)
        for s, b in ((1, FAL), (-1, FAR)):
            m.p(lathe([(.225, .034), (.262, .038)], 8, pos=(s * .134, 0, .006)), LEATHER_D, b)
        m.p(lathe([(.572, .1), (.6, .098)], 10, pos=(0, 0, -.006), cap=False), G(1), HEAD, TRIM)
    elif kind == 'cook':
        legs(m, '#77706c', 0, w=w); torso(m, G(1), CLOTH, fem, w); m.p(sq(blob(.088, 2, (1, .85, 1), 0, rng(1), (0, .275, .035)), 1), G(1), CHEST, CLOTH, 0); arms(m, G(1), CLOTH, .5, w); belt(m, '#e9e3d6', '#e9e3d6', w * 1.08, .24)
        for s, b in ((1, THL), (-1, THR)):
            V = np.array([(0, .26, .125), (s * .1, .255, .085), (0, .11, .13), (s * .1, .11, .1)]); f = [(0, 2, 1), (1, 2, 3)]; m.p((V, f + [(a, c, d) for a, d, c in f]), '#f4efe4', b)
        m.p(sq(lathe([(.25, .122), (.31, .118), (.37, .1)], 10, .314, cap=False, pos=(0, 0, .012)), .95), '#f4efe4', CHEST)
        m.p(lathe([(.585, .094), (.625, .094)], 10, pos=(0, 0, -.008), cap=False), '#f7f3ea', HEAD); m.p(blob(.105, 2, (1.05, .62, 1.05), .05, rng(5), (0, .655, -.012)), '#fbf8f0', HEAD, 0, .02)
        m.p(tube((-.04, .42, .05), (.045, .42, .05), .02, .02, 6, 1), G(1), CHEST, TRIM)
    elif kind == 'woodcutter':
        legs(m, '#5c5148', 0, LEATHER_D, True, w); torso(m, G(1), CLOTH, fem, w); arms(m, G(1), CLOTH, .5, w * 1.08); belt(m, w=w)
        for y in (.285, .335, .38):
            m.p(sq(lathe([(y, .117 * w), (y + .014, .118 * w)] if y < .37 else [(y, .108 * w), (y + .014, .1 * w)], 10, .314, cap=False)), G(1), CHEST, TRIM)
        for x in (-.05, .05):
            m.p(beam((x, .405, .05), (x, .25, .088 * w), .014, .008), G(1), CHEST, TRIM)
        for i in range(10):
            a = i / 10 * 6.28; m.p(blob(.03, 1, (1, .8, 1), .15, rng(i), (math.cos(a) * .115 * w, .4, math.sin(a) * .075)), '#6d5545', CHEST, 0, .08)
        m.p(lathe([(.578, .099), (.615, .101), (.655, .07), (.675, .01)], 10, pos=(0, 0, -.008)), G(1), HEAD, TRIM, .04); m.p(blob(.02, 1, (1, 1, 1), .1, rng(1), (0, .682, -.008)), '#efe6d2', HEAD)
    elif kind == 'fisher':
        legs(m, '#4f6675', 0, '#3f4a55', True, w); torso(m, G(1), CLOTH, fem, w); arms(m, G(1), CLOTH, 1., w); belt(m, '#d8c79c', '#d8c79c', w); skirt(m, G(1), CLOTH, .15, .12)
        for y in (.3, .345):
            m.p(sq(lathe([(y, .116 * w), (y + .016, .116 * w)], 10, .314, cap=False)), '#f3ead6', CHEST)
        m.p(lathe([(.575, .135, (0, -.02)), (.582, .13, (0, -.02)), (.605, .1), (.65, .075), (.668, .02)], 12, pos=(0, 0, -.01)), '#e0a93c', HEAD, 0, .04)
        for i in range(6):  # сеть через плечо
            m.p(beam((-.1 + .034 * i, .41 - .012 * i, .062), (-.13 + .036 * i, .27, .1), .006), '#d8c79c', CHEST); m.p(beam((-.12, .4 - .026 * i, .07), (.08, .345 - .026 * i, .095), .006), '#d8c79c', CHEST)
        m.p(blob(.024, 1, (1, 1, 1), 0, rng(1), (.075, .275, .105)), '#d4573f', CHEST)
    elif kind == 'healer':
        legs(m, '#8b7d74', 0, LEATHER, w=w); torso(m, G(1), CLOTH, fem, w); arms(m, G(1), CLOTH, 1., w); belt(m, '#d8c79c', '#7fa06c', w); skirt(m, G(1), CLOTH, .06, .15); pouch(m, .062, col='#9a7a4c'); pouch(m, -.06, col='#7f8a55')
        V = []; n = 12
        for y, r in ((.415, .058), (.385, .118), (.33, .142)):
            V += [(math.cos(i / n * 6.283) * r, y - (.03 if y < .34 and i % 2 else 0), math.sin(i / n * 6.283) * r * .82) for i in range(n)]
        F = [t for k in (0, 1) for i in range(n) for t in ((k * n + i, k * n + (i + 1) % n, k * n + n + i), (k * n + (i + 1) % n, k * n + n + (i + 1) % n, k * n + n + i))]; m.p((np.array(V), F), G(1), CHEST, TRIM)
        m.p(blob(.018, 1, (1, 1, .6), 0, rng(1), (0, .395, .088)), '#7fd0a8', CHEST)
        for i in range(5):
            m.p(blob(.018, 1, (1, .8, 1), .1, rng(i), (.05 + .012 * i - .02, .592 - .014 * i, .055 - .02 * i + .01)), ['#f2b8c6', '#fbe9a9', '#f7f3ea'][i % 3], HEAD)
    elif kind == 'militia':
        legs(m, '#6d655f', 0, w=w); torso(m, G(1), CLOTH, fem, w * 1.03); arms(m, G(1), CLOTH, 1., w * 1.05, LEATHER); belt(m, w=w); skirt(m, G(1), CLOTH, .15, .12)
        for i in range(-3, 4):
            m.p(beam((i * .027, .395 - abs(i) * .004, .083 - abs(i) * .008), (i * .028, .262, .08 - abs(i) * .008), .006, .012), G(.72), CHEST, CLOTH)
        pads(m, LEATHER, 0, .046); m.p(lathe([(.578, .148), (.588, .142), (.6, .098), (.645, .072), (.668, .02)], 12, pos=(0, 0, -.004)), STEEL_D, HEAD, 0, .03); m.p(lathe([(.45, .09), (.5, .1), (.585, .1)], 10, .314, pos=(0, 0, -.018), cap=False), G(1), HEAD, TRIM) if False else None
    elif kind == 'mercenary':
        legs(m, '#4d4a55', 0, IRON, True, w); torso(m, G(1), CLOTH, fem, w); arms(m, G(1), CLOTH, 1., w, LEATHER_D); belt(m, w=w); skirt(m, G(1), CLOTH, .15, .118)
        m.p(sq(lathe([(.268, .1), (.31, .112), (.36, .123), (.4, .1), (.413, .06)], 10, .314)), STEEL_D, CHEST, 0, .03); m.p(beam((.1, .4, .062), (-.09, .27, .085), .024, .01), LEATHER, CHEST)
        m.p(blob(.066, 2, (1.1, .78, 1.1), 0, rng(2), (-.125, .4, 0)), STEEL, UAR, 0, 0); m.p(blob(.05, 2, (1.1, .7, 1.1), 0, rng(2), (-.137, .37, 0)), STEEL_D, UAR, 0, 0)
        for s, b in ((1, FAL), (-1, FAR)):
            m.p(lathe([(.222, .032), (.285, .037)], 8, pos=(s * .133, 0, .004)), STEEL_D, b)
        V = []; cape(m, G(1), TRIM, .24, .085); m.p(tube((-.06, .425, .035), (.06, .425, .035), .03, .03, 7, 1), G(1), CHEST, TRIM); m.p(tube((-.06, .425, -.035), (.06, .425, -.035), .03, .03, 7, 1), G(1), CHEST, TRIM)
    elif kind == 'knight':
        legs(m, STEEL_D, 0, STEEL, True, w * 1.05); torso(m, STEEL, 0, fem, w * 1.05); arms(m, STEEL_D, 0, 1., w * 1.1, STEEL_D); belt(m, w=w * 1.06); skirt(m, G(1), CLOTH, .12, .13); pads(m, STEEL, 0, .066); cape(m, G(1), CLOTH, .33, .105)
        m.p(sq(lathe([(.268, .104), (.31, .117), (.36, .128), (.398, .11), (.415, .066)], 10, .314), .8), STEEL, CHEST, 0, .02)
        V = np.array([(-.045, .395, .092), (.045, .395, .092), (.05, .3, .108), (0, .262, .102), (-.05, .3, .108)]); m.p((V, [(0, 2, 1), (0, 4, 2), (4, 3, 2)]), G(1), CHEST, CLOTH); m.p(beam((0, .385, .1), (0, .29, .112), .014, .006), GOLD, CHEST); m.p(beam((-.028, .35, .104), (.028, .35, .104), .014, .006), GOLD, CHEST)
        for s, b in ((1, SHL), (-1, SHR)):
            m.p(blob(.034, 1, (1, 1, .8), 0, rng(1), (s * .053, .132, .024)), STEEL, b, 0, 0)
        m.p(lathe([(.425, .1), (.45, .094)], 10, .314, cap=False), STEEL_D, CHEST)
        V, F = lathe([(.45, .088), (.48, .1), (.57, .106), (.62, .082), (.65, .03), (.654, .005)], 12, .262, pos=(0, 0, -.008)); keep = [f for f in F if not (V[f].mean(0)[2] > .062 and .475 < V[f].mean(0)[1] < .575)]; m.p((V, keep), STEEL, HEAD, 0, .02)
        m.p(beam((-.088, .585, .055), (.088, .585, .055), .02, .012) , GOLD, HEAD); m.p(box(.012, .075, .014, (0, .512, .1)), STEEL, HEAD) if False else None
        for i in range(6):
            k = i / 5; m.p(blob(.026 - .004 * k, 1, (.55, 1, 1.2), .08, rng(i), (0, .665 + .03 * math.sin(k * 2.6), .02 - .15 * k)), G(1), HEAD, CLOTH)
    elif kind == 'mage':
        legs(m, '#54424a', 0, LEATHER_D, w=w); torso(m, G(1), CLOTH, fem, w); arms(m, G(1), CLOTH, 1., w); belt(m, GOLD, '#ff9a3c', w); skirt(m, G(1), CLOTH, .045, .155); cape(m, G(1), CLOTH, .33, .1)
        for s, b in ((1, FAL), (-1, FAR)):
            m.p(lathe([(.205, .05), (.27, .034)], 8, pos=(s * .135, 0, .008), cap=False), G(1), b, CLOTH); m.p(lathe([(.205, .052), (.216, .05)], 8, pos=(s * .135, 0, .008), cap=False), GOLD, b)
        for s in (-1, 1):
            m.p(beam((s * .02, .4, .085), (s * .02, .25, .083), .012, .006), GOLD, CHEST)
        m.p(lathe([(.575, .175), (.583, .17), (.6, .102), (.655, .072), (.71, .045, (0, -.012)), (.76, .012, (.012, -.04))], 12, pos=(0, 0, -.01)), G(.92), HEAD, CLOTH, .03); m.p(lathe([(.592, .106), (.614, .1)], 12, pos=(0, 0, -.01), cap=False), GOLD, HEAD); m.p(blob(.016, 1, (1, 1, .6), 0, rng(1), (0, .602, .095)), '#ff9a3c', HEAD, 0, 0, glow=True)
    return m


def face(kind):
    m = H(); fem = kind.startswith('f'); head(m, fem, 'old' in kind, {'a': 1., 'k': -1.}.get(kind[-1], 0.))
    return m


TRADES = ['farmer', 'thief', 'hunter', 'smith', 'cook', 'woodcutter', 'fisher', 'healer', 'militia', 'mercenary', 'knight', 'mage']


def pieces():
    out = {}
    for t in TRADES:
        out['o_%s_m' % t] = outfit(t); out['o_%s_f' % t] = outfit(t, True)
    for k in ('e_grunt', 'e_shield', 'e_bow', 'e_runner', 'e_brute'):
        out['o_%s_m' % k] = raider(k)
    for k in ('m', 'm_a', 'm_k', 'm_old', 'f', 'f_a', 'f_k', 'f_old'):
        out['f_' + k] = face(k)
    for k in ('short', 'messy', 'long', 'braid', 'bun', 'bob', 'grey', 'tail'):
        out['h_' + k] = hair(k)
    for k in ('full', 'stubble', 'moustache', 'goatee'):
        out['b_' + k] = beard(k)
    for k in ('fork', 'harpoon', 'daggers', 'hammer', 'cleaver', 'bigaxe', 'axe', 'maul', 'sword', 'great', 'staff', 'fire', 'bow', 'stone', 'plank'):
        out['w_' + k] = weapon(k)
    for k in ('round', 'tower', 'pan'):
        out['s_' + k] = offhand(k)
    return out


if __name__ == '__main__':
    p = pieces()
    n = save(os.path.join(OUT, 'heroes.glb'), p, .35, False, 16)
    print('heroes', n, 'треугольников в', len(p), 'деталях;', {k: m.count() for k, m in p.items() if k[0] in 'of'})
