"""Воины, корабли и боевые предметы. Воин смотрит в +Z, рост около 0,6.

UV.y = номер подвижной части / 8: 0 корпус, 1 левая нога, 2 правая нога, 3 правая рука с оружием,
4 левая рука со щитом или луком, 5 голова, 6 передние ноги коня, 7 задние ноги коня.
Дробная часть номера: +0,15 предплечье и голень, +0,3 оружие и щит в кисти.
Части вращает шейдер soldier.gdshader вокруг опорных точек.
"""
import math, os, sys
from multiprocessing import Pool
import numpy as np
from common import Mesh, box, beam, lathe, blob, rot, hexc, save
from props import mix, WOOD, WOOD_D, WOOD_L, OUT

STEEL, STEEL_D, SKIN, LEATHER, GOLD = '#c3ccd6', '#8d98a8', '#eec6a4', '#8a6450', '#e0b75c'
BONE = '#f1e6cd'
P = lambda i: i / 8
Q = lambda i: (i + .15) / 8        # предплечье или голень: сгибается в локте и колене
GRIP = lambda i: (i + .3) / 8         # то, что в кисти: оружие, щит


def head(m, r, helm=None, hair='#8c5b41', y=.0, plume=None, skin=SKIN):
    V, F = blob(.088, 2, (1, 1.02, .95), 0, r, (0, .47 + y, 0)); m.add(V, F, skin, P(5))
    for s in (-1, 1):
        V, F = box(.014, .022, .01, (s * .032, .462 + y, .08)); m.add(V, F, '#4a3f46', P(5))
    if helm == 'cap':
        V, F = lathe([(.475, .1), (.50, .102), (.555, .07), (.59, .012)], 9, pos=(0, y, -.004)); m.add(V, F, STEEL, P(5), .03, rng=r)
        V, F = box(.018, .07, .016, (0, .44 + y, .09)); m.add(V, F, STEEL_D, P(5))
        V, F = lathe([(.472, .107), (.495, .107)], 9, pos=(0, y, -.004), cap=False); m.add(V, F, STEEL_D, P(5))
    elif helm == 'great':
        V, F = lathe([(.375, .092), (.40, .104), (.535, .104), (.572, .06), (.575, .01)], 9, pos=(0, y, 0)); m.add(V, F, STEEL, P(5), .03, rng=r)
        V, F = box(.13, .017, .02, (0, .47 + y, .092)); m.add(V, F, '#3b3a48', P(5))
        V, F = box(.016, .13, .014, (0, .4 + y, .1)); m.add(V, F, GOLD, P(5))
    elif helm == 'hat':  # шапель
        V, F = lathe([(.50, .165), (.512, .16), (.525, .088), (.575, .06), (.583, .01)], 10, pos=(0, y, 0)); m.add(V, F, STEEL, P(5), .03, rng=r)
    elif helm and helm.startswith('#'):                        # капюшон
        V, F = lathe([(.385, .118), (.45, .112), (.53, .098), (.585, .045), (.60, .008)], 8, .39, pos=(0, y, -.022)); m.add(V, F, helm, P(5), .04, rng=r)
    else:
        V, F = blob(.094, 2, (1, .8, 1), .04, r, (0, .505 + y, -.018)); m.add(V, F, hair, P(5), .04, rng=r)
    if plume:
        V = np.array([(0, .57, .03), (0, .665, .0), (0, .655, -.07), (0, .57, -.12), (.018, .58, -.03), (-.018, .58, -.03)]) + [0, y, 0]
        m.add(V, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5)], plume, P(5))


def horns(m, col, x=.09, y=.52, out=.1, up=.13, fwd=.02, t=.034):
    """Пара изогнутых рогов: главный признак налётчиков издали."""
    for s in (-1, 1):
        a, b, c = (s * x, y, 0), (s * (x + out), y + up * .3, fwd), (s * (x + out * 1.05), y + up, fwd * 2)
        V, F = beam(a, b, t, t * .8); m.add(V, F, col, P(5)); V, F = beam(b, c, t * .8, .005); m.add(V, F, col, P(5))


def crest(m, col, h=.1, z0=.1, z1=-.13, y=.56, w=.028):
    """Гребень вдоль шлема."""
    for i in range(5):
        k = i / 4; z = z0 + (z1 - z0) * k; V, F = box(w, h * (.55 + .45 * math.sin(math.pi * (k * .8 + .2))), .06, (0, y - .02 - .05 * k * k, z), .006); m.add(V, F, col, P(5))


def iron(m, r, col, band, y=.0, R=.108, top=.60):
    """Глухой шлем с прорезью для глаз."""
    V, F = lathe([(.40, R * .93), (.43, R), (.52, R), (.57, R * .68), (top, .012)], 8, .39, pos=(0, y, -.004)); m.add(V, F, col, P(5), .03, rng=r)
    V, F = lathe([(.505, R * 1.06), (.53, R * 1.06)], 8, .39, pos=(0, y, -.004), cap=False); m.add(V, F, band, P(5))
    for s in (-1, 1):
        V, F = box(.045, .016, .014, (s * .035, .465 + y, .096)); m.add(V, F, '#ffd98a', P(5))
    V, F = box(.02, .11, .016, (0, .40 + y, .1)); m.add(V, F, band, P(5))


def body(m, r, tunic, trim, pants='#7d6a63', bulk=1.0, armor=None, y=.0, legs=True, cape=None):
    if legs:
        for s, p in ((1, 1), (-1, 2)):
            V, F = box(.07 * bulk, .09, .077, (s * .05 * bulk, .09, 0), .012); m.add(V, F, pants, P(p))
            V, F = box(.064 * bulk, .085, .07, (s * .05 * bulk, .02, 0), .012); m.add(V, F, pants, Q(p))
            V, F = box(.075 * bulk, .045, .115, (s * .05 * bulk, 0, .014), .014); m.add(V, F, '#5c4a48', Q(p))
    b = bulk
    V, F = lathe([(.13, .118 * b), (.2, .098 * b), (.3, .112 * b), (.375, .085 * b), (.39, .04)], 8, .39, pos=(0, y, 0)); V[:, 2] *= .82; m.add(V, F, tunic, P(0), .025, rng=r)
    V, F = lathe([(.125, .123 * b), (.152, .117 * b)], 8, .39, pos=(0, y, 0), cap=False); V[:, 2] *= .82; m.add(V, F, trim, P(0))
    V, F = lathe([(.2, .104 * b), (.23, .106 * b)], 8, .39, pos=(0, y, 0), cap=False); V[:, 2] *= .84; m.add(V, F, LEATHER, P(0))
    if armor:
        V, F = lathe([(.235, .112 * b), (.31, .124 * b), (.375, .097 * b), (.392, .05)], 8, .39, pos=(0, y, 0)); V[:, 2] *= .86; m.add(V, F, armor, P(0), .03, rng=r)
    if cape:
        V = np.array([(-.09, .38, -.07), (.09, .38, -.07), (-.125, .24, -.13), (.125, .24, -.13), (-.13, .09, -.16), (.13, .09, -.16)]) + [0, y, 0]
        F = [(0, 2, 1), (1, 2, 3), (2, 4, 3), (3, 4, 5)]; m.add(V, F + [(a, c, b_) for a, b_, c in F], cape, P(0))


def arm(m, side, col, part, y=0., b=1., pad=None, glove=SKIN):
    x = side * .125 * b
    e = (x * 1.035, .29 + y, .0225)
    V, F = beam((x * .95, .355 + y, 0), e, .054 * b); m.add(V, F, col, P(part))
    V, F = beam((x * 1.03, .298 + y, .02), (x * 1.12, .225 + y, .045), .05 * b); m.add(V, F, col, Q(part))
    V, F = blob(.031, 1, (1, 1, 1), 0, np.random.default_rng(1), (x * 1.14, .208 + y, .052)); m.add(V, F, glove, Q(part))
    if pad:
        V, F = blob(.056 * b, 1, (1.1, .75, 1), 0, np.random.default_rng(2), (x, .365 + y, 0)); m.add(V, F, pad, P(part))
    return np.array([x * 1.14, .208 + y, .055])


def sword(m, h, L=.27, part=3, col=STEEL, w=.03):
    d = np.array([0, .62, .78]); a = h + d * .03
    V, F = beam(h - d * .04, a, .018); m.add(V, F, LEATHER, GRIP(part))
    V, F = beam(a - [.045, 0, 0], a + [.045, 0, 0], .018); m.add(V, F, GOLD, GRIP(part))
    s = np.array([0, d[2], -d[1]]) * w * .7; t = a + d * L; k = np.array([.007, 0, 0])
    V = np.array([a - s, a + s, a + d * L * .82 + s * .8, t, a + d * L * .82 - s * .8]); V = np.concatenate([V + k, V - k])
    F = [(0, 2, 1), (0, 3, 2), (0, 4, 3), (5, 6, 7), (5, 7, 8), (5, 8, 9)]; m.add(V, F + [(p, u, q) for p, q, u in F], col, GRIP(part))


def round_shield(m, h, R=.125, a='#cf6f5e', b='#f3e6cc', part=4, out=1):
    t = Mesh(); n = 10
    V, F = lathe([(-.012, R), (.008, R), (.02, R * .62), (.026, .001)], n); C = np.array([hexc(a if (i // 1) % 2 == 0 else b) for i in range(n)] * 4 + [hexc(a)] * 2)
    fc = np.array([hexc(a if int(math.atan2(*V[f].mean(0)[[2, 0]]) / math.tau * 4 + 8) % 2 else b) for f in F])
    for f, c in zip(F, fc):
        t.add(V[f], [(0, 1, 2)], c, GRIP(part))
    V, F = lathe([(-.016, R * 1.07), (.012, R * 1.07)], n, cap=False); t.add(V, F, STEEL_D, GRIP(part))
    V, F = blob(.03, 1, (1, .7, 1), 0, np.random.default_rng(1), (0, .026, 0)); t.add(V, F, GOLD, GRIP(part))
    m.merge(t, h + [out * .012, -.0, .045], R=rot(rx=math.pi / 2, ry=out * .35))


def tall_shield(m, h, a, b, part=4, H=.34, W=.2):
    t = Mesh(); xs = np.linspace(-1, 1, 5); V = []
    for x in xs:
        z = -.045 * x * x
        V += [(x * W / 2, H * .5 - .03 * x * x, z), (x * W / 2, -H * .5 + .05 * abs(x), z)]
    V = np.array(V); F = []
    for i in range(4):
        a_, b_ = i * 2, i * 2 + 2; F += [(a_, a_ + 1, b_ + 1), (a_, b_ + 1, b_)]
    for k, f in enumerate(F):
        t.add(V[list(f)], [(0, 1, 2)], a if k // 2 in (0, 3) else b, GRIP(part)); t.add(V[list(f)] - [0, 0, .014], [(0, 2, 1)], WOOD_D, GRIP(part))
    V, F = box(.026, H * .98, .02, (0, -H * .49, -.0)); t.add(V, F, STEEL_D, GRIP(part))
    V, F = blob(.034, 1, (1, 1, .6), 0, np.random.default_rng(1), (0, 0, .014)); t.add(V, F, STEEL, GRIP(part))
    m.merge(t, h + [-.02, .0, .06], ry=.25)


def spear(m, h, L=.95, part=3, tip=STEEL, w=.02):
    a = h + [0, -.2, -.01]; b = a + np.array([0, L, .03])
    V, F = beam(a, b, w); m.add(V, F, WOOD_L, GRIP(part))
    V, F = lathe([(0, .012), (.04, .03), (.13, .001)], 4, pos=b); m.add(V, F, tip, GRIP(part))


def axe(m, h, L=.27, part=3, big=False, col=STEEL_D):
    d = np.array([0, .72, .69]); b = h + d * L; a = h - d * .06; k = 2.0 if big else 1
    V, F = beam(a, b, .02 * (1.4 if big else 1)); m.add(V, F, WOOD, GRIP(part))
    f = np.array([0, d[2], -d[1]]) * -1; e = .012 * k
    for s in ((1, -1) if big else (1,)):
        q = f * -s
        V = np.array([b - d * .01, b - d * .06 * k, b + q * .075 * k + d * .035 * k, b + q * .085 * k - d * .035 * k, b + q * .07 * k - d * .1 * k]); V = np.concatenate([V + [e, 0, 0], V - [e, 0, 0]])
        F = [(0, 2, 3), (0, 3, 1), (1, 3, 4), (5, 8, 7), (5, 6, 8), (6, 9, 8)]; m.add(V, F + [(p, u, v) for p, v, u in F], col, GRIP(part))


def bow(m, h, R=.2, part=4, col=WOOD):
    pts = [h + np.array([0, -.075 * math.cos(t) + .03, R * math.sin(t)]) for t in np.linspace(-1.35, 1.35, 7)]
    for a, b in zip(pts, pts[1:]):
        V, F = beam(a, b, .02); m.add(V, F, col, GRIP(part))
    V, F = beam(pts[0], pts[-1], .006); m.add(V, F, '#efe6d2', GRIP(part))


def quiver(m, r, y=0.):
    V, F = lathe([(0, .032), (.17, .036)], 6); V = V @ rot(rz=-.45).T + [.03, .2 + y, -.115]; m.add(V, F, LEATHER, P(0))
    for i in range(3):
        a = np.array([.10 + i * .012, .36 + y, -.115 - .01 * i]); V, F = beam(a, a + [.03, .07, 0], .014); m.add(V, F, '#f3e6cc', P(0))


def soldier(kind):
    r = np.random.default_rng(5); m = Mesh()
    coral, cream, dark = '#cf6f5e', '#f3e6cc', '#a94f45'
    en, en_d, en_t = '#66718c', '#565f7a', '#9fb4bd'
    # у каждого вида врага один яркий цвет и свой силуэт: узнаются с дальней камеры
    RED, TEAL, LIME, PLUM, AMBER, FIRE = '#d8452f', '#2fb3ae', '#a9cf3e', '#b455d8', '#f0ad25', '#ff7d22'
    if kind == 'sword':
        body(m, r, coral, cream, armor=STEEL); arm(m, 1, coral, 4); h = arm(m, -1, coral, 3); head(m, r, 'cap'); sword(m, h); round_shield(m, arm(Mesh(), 1, coral, 4), .13)
    elif kind == 'spear':
        body(m, r, '#e2b45f', cream, armor='#b88a5a'); arm(m, 1, '#e2b45f', 4); h = arm(m, -1, '#e2b45f', 3); head(m, r, 'hat'); spear(m, h, 1.02); round_shield(m, arm(Mesh(), 1, coral, 4), .095, '#e2b45f', '#8a6450')
    elif kind == 'pike':
        body(m, r, '#c9824a', cream, armor=STEEL_D, bulk=1.08); arm(m, 1, '#c9824a', 4); h = arm(m, -1, '#c9824a', 3); head(m, r, 'cap', plume='#c9824a'); spear(m, h, 1.62)
    elif kind == 'archer':
        body(m, r, '#7fa06c', cream); arm(m, 1, '#7fa06c', 4); arm(m, -1, '#7fa06c', 3); head(m, r, '#6b8c5e'); bow(m, arm(Mesh(), 1, coral, 4)); quiver(m, r)
    elif kind == 'heavy':
        body(m, r, dark, GOLD, bulk=1.22, armor=STEEL, cape=dark); arm(m, 1, STEEL_D, 4, b=1.2, pad=STEEL, glove=STEEL_D); h = arm(m, -1, STEEL_D, 3, b=1.2, pad=STEEL, glove=STEEL_D); head(m, r, 'great', plume=coral); axe(m, h, .42, big=True, col=STEEL)
    elif kind == 'veteran':                          # закрытый золотой шлем с высоким гребнем, плащ, меч и большой щит
        body(m, r, dark, GOLD, bulk=1.14, armor='#8b95a6', cape=dark); arm(m, 1, STEEL_D, 4, b=1.12, pad=GOLD, glove=STEEL_D); h = arm(m, -1, STEEL_D, 3, b=1.12, pad=GOLD, glove=STEEL_D); iron(m, r, STEEL, GOLD, R=.106, top=.6); crest(m, cream, .2, z1=-.17, w=.045)
        sword(m, h, .34, w=.036); round_shield(m, arm(Mesh(), 1, coral, 4, b=1.12), .155, dark, GOLD)
    elif kind == 'crossbow':
        body(m, r, '#7e95ad', cream, armor='#8a6450'); arm(m, 1, '#7e95ad', 4); h = arm(m, -1, '#7e95ad', 3); head(m, r, 'cap'); quiver(m, r)
        V, F = beam(h + [.04, 0, -.05], h + [.04, .0, .24], .034); m.add(V, F, WOOD, GRIP(3))
        for s in (-1, 1):
            V, F = beam(h + [.04, .01, .22], h + [.04 + s * .13, .01, .16], .02); m.add(V, F, WOOD_D, GRIP(3)); V, F = beam(h + [.04 + s * .13, .01, .16], h + [.04, .015, .08], .006); m.add(V, F, '#efe6d2', GRIP(3))
    elif kind == 'berserk':
        body(m, r, '#a9765a', '#6d5348', pants='#6f7f8c', cape='#8a6a55'); arm(m, 1, SKIN, 4); h = arm(m, -1, SKIN, 3); head(m, r, None, '#d98a4e'); axe(m, h, .28, 3, col=STEEL); axe(m, arm(Mesh(), 1, SKIN, 4), .28, 4, col=STEEL)
        V, F = lathe([(.375, .02), (.41, .055), (.45, .06)], 6, pos=(0, 0, .05)); m.add(V, F, '#d98a4e', P(5))
    elif kind == 'cavalry':
        t = Mesh(); body(t, r, coral, cream, armor=STEEL, legs=False, cape=coral); arm(t, 1, coral, 4); h = arm(t, -1, coral, 3); head(t, r, 'cap', plume=cream); spear(t, h, 1.15); round_shield(t, arm(Mesh(), 1, coral, 4), .11)
        for s in (-1, 1):
            V, F = beam((s * .08, .17, 0), (s * .15, .02, .06), .07); t.add(V, F, '#7d6a63', P(0))
        m.merge(t, (0, .27, -.02)); c = '#b98a68'
        V, F = blob(.16, 2, (.8, .82, 1.65), .02, r, (0, .33, -.02)); m.add(V, F, c, P(0), .025, rng=r)
        V, F = beam((0, .36, .2), (0, .56, .35), .115, .13); m.add(V, F, c, P(0)); V, F = blob(.07, 1, (.75, .85, 1.7), 0, r, (0, .585, .42)); m.add(V, F, c, P(0))
        V, F = beam((0, .42, .19), (0, .66, .3), .03, .09); m.add(V, F, '#6d4c3f', P(0)); V, F = beam((0, .4, -.27), (0, .17, -.36), .05); m.add(V, F, '#6d4c3f', P(0))
        for s in (-1, 1):
            V, F = box(.02, .05, .02, (s * .03, .63, .36)); m.add(V, F, c, P(0))
            for z, p in ((.17, 6), (-.19, 7)):
                V, F = box(.05, .27, .055, (s * .07, 0, z), .01, .9); m.add(V, F, mix(c, '#5c4a48', .3), P(p))
        V, F = box(.29, .16, .3, (0, .27, -.02), .03); m.add(V, F, cream, P(0))
    elif kind == 'e_grunt':
        body(m, r, en, RED, '#5a5468', cape=RED); arm(m, 1, en, 4); h = arm(m, -1, en, 3); head(m, r, '#8d97ab'); horns(m, BONE, .085, .53, .085, .12, .02, .036); axe(m, h, .3); round_shield(m, arm(Mesh(), 1, coral, 4), .15, RED, '#f0dcc0')
    elif kind == 'e_shield':
        body(m, r, en_d, TEAL, '#5a5468', 1.12, armor='#8a94a8'); arm(m, 1, en_d, 4, pad=TEAL); h = arm(m, -1, en_d, 3, pad=TEAL); head(m, r, 'cap'); crest(m, TEAL, .15, w=.04); sword(m, h, .22, col='#c3ccd6'); tall_shield(m, arm(Mesh(), 1, coral, 4), TEAL, '#8fe0d8', H=.46, W=.27)
    elif kind == 'e_bow':
        body(m, r, '#6b7a78', LIME, '#5a5468', .94, cape=LIME); arm(m, 1, '#6b7a78', 4, b=.94); arm(m, -1, '#6b7a78', 3, b=.94); head(m, r, LIME); V, F = lathe([(.545, .06), (.62, .04), (.74, .004)], 6, pos=(0, 0, -.05)); m.add(V, F, LIME, P(5)); bow(m, arm(Mesh(), 1, coral, 4), R=.25, col='#5c4238'); quiver(m, r)
        V = np.array([(.06, .55, -.04), (.075, .72, -.16), (.10, .70, -.10), (.075, .56, .0)]); m.add(V, [(0, 1, 2), (0, 2, 3), (2, 1, 0), (3, 2, 0)], '#d9e6dc', P(5))
    elif kind == 'e_runner':
        body(m, r, '#7a6a86', PLUM, '#5a5468', .88); arm(m, 1, SKIN, 4, b=.92); h = arm(m, -1, SKIN, 3, b=.92); head(m, r, None, '#4a4254'); sword(m, h, .24, col='#dfe6ec'); sword(m, arm(Mesh(), 1, coral, 4), .24, 4, col='#dfe6ec')
        V, F = lathe([(.375, .1), (.41, .108), (.455, .097)], 8, pos=(0, 0, .005), cap=False); m.add(V, F, PLUM, P(5))
        for s, l in ((-1, .3), (1, .22)):               # концы шарфа летят за спиной
            V = np.array([(s * .03, .42, -.09), (s * .09, .40, -.08), (s * .13, .36, -.09 - l), (s * .05, .39, -.1 - l)]); m.add(V, [(0, 1, 2), (0, 2, 3), (2, 1, 0), (3, 2, 0)], PLUM, P(0))
    elif kind == 'e_brute':                          # великан с бычьими рогами и молотом
        body(m, r, '#5e6884', AMBER, '#5a5468', 1.42, armor='#8a6450', cape=AMBER); arm(m, 1, SKIN, 4, b=1.4, pad=AMBER); h = arm(m, -1, SKIN, 3, b=1.4, pad=AMBER); iron(m, r, '#7f889a', AMBER, R=.115); horns(m, BONE, .1, .5, .17, .15, .06, .055)
        d = np.array([0, .72, .69]); b = h + d * .45; V, F = beam(h - d * .08, b, .034); m.add(V, F, WOOD, GRIP(3)); V, F = beam(b - [0, .09, -.09], b + [0, .09, -.09], .13); m.add(V, F, '#767b88', GRIP(3), .04, rng=r)
    elif kind == 'e_jarl':                           # вождь: крылатый золотой шлем, алый плащ, огромная секира
        red = '#b5473f'; body(m, r, '#4d5676', GOLD, '#5a5468', 1.25, armor='#8b95a6', cape=red); arm(m, 1, '#39405a', 4, b=1.2, pad=GOLD, glove=STEEL_D); h = arm(m, -1, '#39405a', 3, b=1.2, pad=GOLD, glove=STEEL_D); iron(m, r, GOLD, red, R=.112, top=.63); crest(m, red, .16)
        for s in (-1, 1):
            for i in range(3):
                V = np.array([(s * .108, .50 + i * .02, .02), (s * .108, .50 + i * .02, -.05), (s * (.21 - i * .02), .60 + i * .055, -.09)]); m.add(V, [(0, 1, 2), (2, 1, 0)], '#f6efdd', P(5))
        V, F = blob(.07, 1, (1.5, .6, 1.2), .05, r, (0, .385, -.05)); m.add(V, F, '#8c7a6a', P(0)); axe(m, h, .46, big=True, col='#c3ccd6')
    elif kind == 'e_hurler':                         # великан-лучник: маска-череп и лук в рост
        body(m, r, '#6b7a78', LIME, '#5a5468', 1.25, armor='#7d6a58', cape=LIME); arm(m, 1, SKIN, 4, b=1.2, pad='#8c7a6a'); arm(m, -1, SKIN, 3, b=1.2, pad='#8c7a6a'); head(m, r, LIME); bow(m, arm(Mesh(), 1, coral, 4, b=1.2), R=.36, col='#5c4238'); quiver(m, r)
        V, F = blob(.1, 1, (1, .95, .75), .02, r, (0, .505, .05)); m.add(V, F, BONE, P(5)); V, F = beam((0, .47, .1), (0, .43, .17), .09, .05); m.add(V, F, BONE, P(5))
        for s in (-1, 1):
            V, F = box(.036, .036, .02, (s * .04, .50, .115)); m.add(V, F, '#3b3a48', P(5))
            for q in ((.2, .72), (.13, .76)):
                V, F = beam((s * .06, .56, .0), (s * q[0], q[1], -.05), .026, .006); m.add(V, F, '#cdb58f', P(5))
    elif kind == 'e_giant':                          # белый исполин: ледяные латы, меховой ворот, башенный щит и булава
        w, w2, ice = '#eef2f4', '#c9d3dc', '#8fc3d1'
        body(m, r, w2, ice, '#8d98a8', 1.5, armor=w, cape=w); arm(m, 1, w2, 4, b=1.45, pad=w, glove=w2); h = arm(m, -1, w2, 3, b=1.45, pad=w, glove=w2)
        iron(m, r, w, ice, R=.118, top=.60); horns(m, w2, .1, .5, .07, .2, -.02, .05)
        V, F = blob(.115, 1, (1.65, .55, 1.25), .06, r, (0, .385, -.02)); m.add(V, F, '#fbfbf8', P(0), .03, rng=r)
        d = np.array([0, .72, .69]); q = h + d * .36; V, F = beam(h - d * .08, q, .034); m.add(V, F, '#8a7a70', GRIP(3)); V, F = blob(.085, 1, (1, 1, 1), .12, r, q); m.add(V, F, w2, GRIP(3), .04, rng=r)
        tall_shield(m, arm(Mesh(), 1, coral, 4, b=1.45), w, ice, H=.48, W=.3)
    elif kind == 'e_leaper':                         # варвар-прыгун: голый торс, рогатый шлем, два больших топора
        body(m, r, SKIN, FIRE, pants='#7a5548', bulk=1.1, cape='#8a5644'); arm(m, 1, SKIN, 4, b=1.1, pad='#7a4a3c'); h = arm(m, -1, SKIN, 3, b=1.1, pad='#7a4a3c'); head(m, r, 'cap'); horns(m, BONE, .09, .53, .09, .12, .03, .036); crest(m, FIRE, .24, z1=-.17, w=.045)
        for g, pt in ((h, 3), (arm(Mesh(), 1, SKIN, 4, b=1.1), 4)):
            axe(m, g, .36, pt, col='#c3ccd6')
        V, F = lathe([(.375, .02), (.41, .06), (.46, .065)], 6, pos=(0, 0, .055)); m.add(V, F, FIRE, P(5))
        V, F = box(.17, .03, .02, (0, .3, .085)); m.add(V, F, FIRE, P(0))
    elif kind == 'engineer':
        body(m, r, '#a784b0', cream, armor='#8a6450'); arm(m, 1, '#a784b0', 4, pad='#8a6450'); h = arm(m, -1, '#a784b0', 3); head(m, r, 'hat')
        d = np.array([0, .72, .69]); b = h + d * .24; V, F = beam(h - d * .06, b, .024); m.add(V, F, WOOD, GRIP(3)); V, F = beam(b - [0, .055, -.055], b + [0, .055, -.055], .075); m.add(V, F, STEEL, GRIP(3))
        for i in range(3):
            V, F = beam((-.14 + i * .02, .24 + i * .05, -.13), (.15, .3 + i * .05, -.13), .042); m.add(V, F, WOOD_L if i % 2 else WOOD, P(0))
    return m


def longship(seed, L, W, benches):
    """Ладья налётчиков: нос в +Z, палуба на высоте 0,22."""
    r = np.random.default_rng(seed); m = Mesh(); n = 13; prof = [(-.22, .06), (-.05, .62), (.14, .92), (.3, 1.0)]
    V = []
    for i in range(n):
        t = i / (n - 1) * 2 - 1; k = max(.03, 1 - abs(t) ** 2.6); up = .62 * abs(t) ** 5 + .1 * t * t
        for s in (1, -1):
            for y, q in prof:
                V.append((s * W / 2 * q * k, y + up * (1.15 if y > .1 else .8), t * L / 2 * (1 + .06 * y)))
    V = np.array(V); F = []
    for i in range(n - 1):
        for s in (0, 1):
            for j in range(3):
                a, b = i * 8 + s * 4 + j, (i + 1) * 8 + s * 4 + j; q = [(a, a + 1, b + 1), (a, b + 1, b)]
                F += q if s == 0 else [(x, z, y) for x, y, z in q]
        a, b = i * 8, (i + 1) * 8; F += [(a, b + 4, a + 4), (a, b, b + 4)]
    F = np.array(F); f0 = F[0]; nn = np.cross(V[f0[1]] - V[f0[0]], V[f0[2]] - V[f0[0]])
    if nn[0] < 0:
        F = F[:, ::-1]
    C = np.array([hexc('#4d4350'), hexc('#5f4f55'), hexc('#7a6259'), hexc('#a98a6c')] * (2 * n))
    m.add(V, F, C, jitter=.04, rng=r); m.add(V * [.93, 1, .97], F[:, ::-1], '#5c4a48')
    V, F = box(W * .8, .05, L * .72, (0, .06, 0)); m.add(V, F, '#8d7360', jitter=.02, rng=r)
    for i in range(benches):
        z = (i - (benches - 1) / 2) * L * .62 / max(1, benches - 1)
        for s in (-1, 1):
            V, F = beam((s * W * .42, .36, z), (s * (W * .5 + .62), -.06, z - .16), .035); m.add(V, F, WOOD_L); V, F = beam((s * (W * .5 + .5), .0, z - .13), (s * (W * .5 + .74), -.12, z - .19), .03, .09); m.add(V, F, WOOD_L)
            t = Mesh(); round_shield(t, np.zeros(3), .13, '#5f7f8a' if i % 2 else '#3d4458', '#8fa7b0' if i % 2 else '#5f7f8a', 0); m.merge(t, (s * (W * .5 + .0), .3, z + .16), ry=s * math.pi / 2)
    V, F = beam((0, .05, .05), (0, 1.55, .05), .07); m.add(V, F, WOOD_D); V, F = beam((-W * .95, 1.45, .06), (W * .95, 1.45, .06), .05); m.add(V, F, WOOD_D)
    nx, ny = 8, 4; V, C = [], []
    for i in range(nx + 1):
        for j in range(ny + 1):
            u, v = i / nx * 2 - 1, j / ny; V.append((u * W * .9 * (1 - .1 * v), 1.42 - .92 * v, .1 + .3 * math.sin(v * math.pi * .8) * (1 - .35 * u * u)))
    V = np.array(V)
    for i in range(nx):
        for j in range(ny):
            a, b = i * (ny + 1) + j, (i + 1) * (ny + 1) + j; f = [(a, a + 1, b + 1), (a, b + 1, b)]
            m.add(V, f + [(x, z, y) for x, y, z in f], '#3f7078' if (i // 2) % 2 else '#d9d3c4')
    V, F = beam((0, .85, L * .53), (0, 1.2, L * .55), .09, .12); m.add(V, F, '#7a6259'); V, F = beam((0, 1.16, L * .53), (0, 1.12, L * .62), .1); m.add(V, F, '#a98a6c')
    return m


def arrow():
    m = Mesh(); V, F = beam((0, 0, -.16), (0, 0, .14), .012); m.add(V, F, WOOD_L); V, F = beam((0, 0, .14), (0, 0, .19), .022); m.add(V, F, STEEL_D)
    V = np.array([(0, 0, -.17), (0, .03, -.19), (0, .03, -.12), (0, 0, -.1), (.03, 0, -.19), (.03, 0, -.12)]); F = [(0, 1, 2), (0, 2, 3), (0, 4, 5), (0, 5, 3)]
    m.add(V, F + [(a, c, b) for a, b, c in F], '#f3e6cc'); return m


def flag():
    m = Mesh(); V, F = lathe([(0, .02), (1.18, .013)], 5); m.add(V, F, WOOD_D)
    return m


def flag_cloth():
    c = Mesh(); nx, ny = 7, 2; V, W = [], []
    for i in range(nx + 1):
        for j in range(ny + 1):
            V.append((i / nx * .46, 1.15 - .28 * j / ny * (1 - .25 * i / nx), 0)); W.append(i / nx)
    F = []
    for i in range(nx):
        for j in range(ny):
            a, b = i * (ny + 1) + j, (i + 1) * (ny + 1) + j; F += [(a, b + 1, b), (a, a + 1, b + 1)]
    c.add(V, F, '#ffffff', wind=W); return c


def boss(kind):
    """Вожаки: заметны издали, у каждого свой силуэт."""
    r = np.random.default_rng(9); m = Mesh()
    if kind == 'b_iron':                             # чёрное железо, багровый плащ, шлем-наковальня, молот в рост
        k, k2, red = '#3c3f4d', '#23252f', '#c4392f'
        body(m, r, k2, red, k2, 1.5, armor=k, cape=red); arm(m, 1, k, 4, b=1.45, pad='#565b6d', glove=k2); h = arm(m, -1, k, 3, b=1.45, pad='#565b6d', glove=k2); iron(m, r, '#565b6d', red, R=.12, top=.58); horns(m, '#d9c9a8', .1, .5, .2, .06, .1, .06)
        V, F = box(.3, .05, .16, (0, .575, -.01), .01); m.add(V, F, k, P(5))
        for s in (-1, 1):
            for i in range(3):
                a = np.array([s * (.17 + i * .03), .41 - i * .015, -.02]); V, F = beam(a, a + [s * .05, .1, 0], .035, .004); m.add(V, F, '#d9c9a8', P(4 if s > 0 else 3))
        d = np.array([0, .72, .69]); b = h + d * .5; V, F = beam(h - d * .12, b, .036); m.add(V, F, WOOD_D, GRIP(3)); V, F = beam(b - [0, .12, -.12], b + [0, .12, -.12], .17); m.add(V, F, '#6b7084', GRIP(3), .04, rng=r); V, F = beam(b - [0, .125, -.125], b - [0, .06, -.06], .185); m.add(V, F, red, GRIP(3))
    elif kind == 'b_frost':                          # ледяная корона, белая шкура, посох-глыба
        w, ice, deep = '#f3f7fa', '#7fc4dd', '#3f7fa6'
        body(m, r, deep, ice, '#5d6f86', 1.4, armor=w, cape=w); arm(m, 1, ice, 4, b=1.35, pad=w, glove='#bfe3ee'); h = arm(m, -1, ice, 3, b=1.35, pad=w, glove='#bfe3ee'); head(m, r, None, '#eef6fa', skin='#bfe0ea')
        for i in range(7):
            a = (i - 3) * .42; q = np.array([math.sin(a) * .1, .55, math.cos(a) * .09 - .02]); V, F = beam(q, q + [math.sin(a) * .05, .12 + .1 * (i % 2 == 1) + .06 * (i == 3), 0], .04, .003); m.add(V, F, ice, P(5))
        V, F = lathe([(.0, .19), (.2, .13)], 9, pos=(0, .0, -.0)); V[:, 2] *= .8; m.add(V, F, w, P(0), .03, rng=r)
        V, F = blob(.12, 1, (1.7, .6, 1.3), .08, r, (0, .39, -.02)); m.add(V, F, w, P(0), .03, rng=r); d = np.array([0, .9, .44]); b = h + d * .42; V, F = beam(h - d * .2, b, .032); m.add(V, F, '#c9d8e2', GRIP(3))
        for q in ((0, .17, 0), (.07, .1, .02), (-.07, .11, -.02)):
            V, F = beam(b - d * .05, b + np.array(q) + d * .05, .09, .004); m.add(V, F, ice, GRIP(3))
    else:                                            # рыжая воительница: коса, волчья шкура, два огненных топора
        body(m, r, '#7b2f3a', GOLD, '#4b3b3f', 1.12, armor='#a9763f', cape='#8d8a93'); arm(m, 1, SKIN, 4, b=1.12, pad='#8d8a93'); h = arm(m, -1, SKIN, 3, b=1.12, pad='#8d8a93'); head(m, r, None, '#e2622b')
        for s in (-1, 1):
            for i in range(4):
                V, F = blob(.04 - i * .004, 1, (1, 1.1, 1), 0, r, (s * (.085 + .012 * i), .46 - i * .06, .02 + .015 * i)); m.add(V, F, '#e2622b', P(5))
        V, F = lathe([(.51, .1), (.535, .1)], 9, pos=(0, 0, -.01), cap=False); m.add(V, F, GOLD, P(5)); horns(m, BONE, .085, .52, .06, .16, .0, .034); V, F = blob(.1, 1, (1.6, .5, 1.2), .08, r, (0, .385, -.04)); m.add(V, F, '#a7a4ad', P(0), .03, rng=r)
        for g, pt in ((h, 3), (arm(Mesh(), 1, SKIN, 4, b=1.12), 4)):
            axe(m, g, .4, pt, big=True, col='#f0a03c')
    return m


TEAM = {'sword': ['#cf6f5e'], 'spear': ['#e2b45f'], 'pike': ['#c9824a'], 'archer': ['#7fa06c'], 'heavy': ['#a94f45', '#cf6f5e'], 'crossbow': ['#7e95ad'], 'berserk': ['#8a6a55'], 'cavalry': ['#cf6f5e'], 'engineer': ['#a784b0']}


def cloth(m, kind):
    """Ткань своих воинов красит шейдер в цвет знамени: такие грани помечены COLOR.a = 0, в цвете остаётся только светотень."""
    main = [hexc(c) for c in TEAM.get(kind, [])]
    for i, c in enumerate(m.col):
        for t in main:
            on = np.abs(c / (c.mean((1, 2), keepdims=True) + 1e-6) - t / t.mean()).max((1, 2)) < .03
            if on.any():
                k = np.clip(c[on].mean(2, keepdims=True) / t.mean(), .6, 1.15) * .85; c[on] = np.repeat(k, 3, 2); m.glow[i][on] = True
    return m


def grave():
    """Могила отряда: холмик, камни вокруг, плита и череп."""
    r = np.random.default_rng(4); m = Mesh(); V, F = blob(.36, 2, (1, .42, 1.35), .05, r, (0, -.02, 0)); m.add(V, F, '#8b7560', jitter=.05, rng=r, top='#a08a6c')
    for i in range(11):
        a = i / 11 * math.tau; V, F = blob(.075 + r.uniform(-.015, .02), 1, (1, .75, 1), .1, r, (math.sin(a) * .38, .02, math.cos(a) * .5)); m.add(V, F, '#b9b2ad', jitter=.06, rng=r)
    V, F = box(.34, .46, .07, (0, .0, -.42), .03); m.add(V, F, '#a9a4a6', jitter=.04, rng=r); V, F = beam((-.09, .3, -.375), (.09, .3, -.375), .035); m.add(V, F, '#6f6b74'); V, F = beam((0, .2, -.375), (0, .38, -.375), .035); m.add(V, F, '#6f6b74')
    V, F = blob(.105, 2, (1, .95, 1.05), 0, r, (0, .25, .12)); m.add(V, F, '#f4ecdb'); V, F = box(.11, .07, .09, (0, .13, .17), .012); m.add(V, F, '#e6dcc6')
    for s in (-1, 1):
        V, F = blob(.031, 1, (1, 1.1, .7), 0, r, (s * .042, .245, .215)); m.add(V, F, '#3b3640')
    V, F = beam((.3, 0, -.3), (.34, .02, -.3), .05); m.add(V, F, WOOD_D)
    return m


def fort_tower():
    """Сторожевая вышка из брёвен, 2,2 в высоту."""
    r = np.random.default_rng(6); m = Mesh()
    for x in (-1, 1):
        for z in (-1, 1):
            V, F = beam((x * .42, -.1, z * .42), (x * .3, 1.45, z * .3), .1); m.add(V, F, WOOD, jitter=.05, rng=r); V, F = beam((x * .32, 1.4, z * .32), (x * .32, 2.05, z * .32), .06); m.add(V, F, WOOD_D)
    for z in (-1, 1):
        V, F = beam((-.4, .25, z * .4), (.32, 1.2, z * .32), .06); m.add(V, F, WOOD_D); V, F = beam((z * .4, .25, .4), (z * .32, 1.2, -.32), .06); m.add(V, F, WOOD_D)
    V, F = box(.86, .07, .86, (0, 1.42, 0), .01); m.add(V, F, WOOD_L, jitter=.05, rng=r)
    for i in range(4):
        a = i * math.pi / 2; V, F = box(.86, .22, .05, (0, 1.5, .41), .01); m.add(V @ rot(ry=a).T, F, mix(WOOD, WOOD_L, .4), jitter=.05, rng=r)
    V, F = lathe([(2.02, .68), (2.5, .02)], 4, math.pi / 4); m.add(V, F, '#c98a55', jitter=.05, rng=r)
    V, F = blob(.1, 1, (1, 1.1, 1), 0, r, (0, 1.86, .1)); m.add(V, F, SKIN); V, F = lathe([(1.86, .13), (1.99, .02)], 7, pos=(0, 0, .09)); m.add(V, F, '#6b8c5e')
    return m


def spikes():
    r = np.random.default_rng(8); m = Mesh()
    for x, z in [(x, z) for x in (-.5, -.17, .17, .5) for z in (-.45, -.15, .15, .45)]:
        a = np.array([x + r.uniform(-.06, .06), -.03, z + r.uniform(-.06, .06)]); b = a + [r.uniform(-.06, .06), r.uniform(.17, .24), r.uniform(-.06, .06)]; V, F = beam(a, b, .05, .004); m.add(V, F, '#cbb48c', jitter=.05, rng=r)
    for z in (-.3, .0, .3):
        V, F = beam((-.62, .015, z), (.62, .015, z + .04), .05); m.add(V, F, WOOD_D, jitter=.05, rng=r)
    return m


def torch():
    m = Mesh(); V, F = beam((0, 0, 0), (0, .3, .02), .024); m.add(V, F, WOOD_D)
    V, F = lathe([(.27, .03), (.33, .055), (.4, .035), (.48, .002)], 6); m.add(V, F, '#ffb347', glow=True); V, F = lathe([(.29, .02), (.34, .034), (.41, .002)], 5, pos=(0, .0, .025)); m.add(V, F, '#fff0a8', glow=True); return m


KINDS = ['sword', 'spear', 'archer', 'heavy', 'crossbow', 'berserk', 'cavalry', 'e_grunt', 'e_shield', 'e_bow', 'e_runner', 'e_brute', 'e_jarl', 'e_hurler', 'e_giant', 'e_leaper', 'engineer', 'pike', 'veteran']
ITEMS = {f's_{k}': (lambda k=k: cloth(soldier(k), k)) for k in KINDS} | {f's_{k}': (lambda k=k: boss(k)) for k in ('b_iron', 'b_frost', 'b_sigga')} | {
    'grave': grave, 'fort_tower': fort_tower, 'spikes': spikes, 'torch': torch,
    'ship_s': lambda: longship(1, 3.0, .95, 3), 'ship_m': lambda: longship(2, 4.2, 1.2, 4), 'ship_l': lambda: longship(3, 5.6, 1.5, 6),
    'arrow': arrow, 'squad_flag': lambda: {'pole': flag(), 'cloth': flag_cloth()}}


def build(n):
    m = ITEMS[n](); return n, save(f'{OUT}/{n}.glb', m if isinstance(m, dict) else {n: m}, 0 if n in ('arrow', 'squad_flag', 'torch') else .35, n.startswith('s_'), 20)


if __name__ == '__main__':
    with Pool(4) as p:
        for n, t in p.imap_unordered(build, sys.argv[1:] or list(ITEMS)):
            print(f'{n:12s} {t:5d}')
