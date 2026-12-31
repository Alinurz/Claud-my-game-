"""Чудовища для 0.9. Пока эскизы для Alinur: одна цельная модель в позе, без костей.
python beasts.py ПАПКА [имя ...]. Смотрят в +Z, рост человека 0,64."""
import math, sys
import numpy as np
from common import Mesh, box, beam, lathe, blob, rot, save
from heroes import tube

BONE, WOOD, WOOD_D, IRON, WEED, WEED_L = '#e6dcc0', '#8a6a4e', '#5f4838', '#6d7686', '#4c6b4a', '#7f9a55'


class B(Mesh):
    def __init__(self, seed):
        super().__init__(); self.r = np.random.default_rng(seed)

    def p(self, vf, col, j=.05, **k):
        return self.add(vf[0], vf[1], col, 0.0, j, rng=self.r, **k)

    def ball(self, at, sq, col, sub=2, noise=.05, **k):
        return self.p(blob(1, sub, sq, noise, self.r, at), col, **k)

    def chain(self, pts, rad, col, n=8, j=.05):
        """Округлая цепь: тело, хвост, лапа. pts: точки, rad: радиусы."""
        for a, b, q, w in zip(pts, pts[1:], rad, rad[1:]):
            self.p(tube(a, b, q, w, n, 2), col, j)
        return self

    def cone(self, a, b, r, col, n=5, bend=(0, 0, 0)):
        """Клык, коготь, рог, шип: от a к b, можно согнуть."""
        a, b, bend = np.array(a, float), np.array(b, float), np.array(bend, float); q = []
        for k in (0, .35, .7, 1):
            q.append(a + (b - a) * k + bend * 4 * k * (1 - k))
        for i in range(3):
            self.p(tube(q[i], q[i + 1], r * (1 - i * .3), r * (.7 - i * .33) + .001, n, 1), col, .03)
        return self

    def leaf(self, a, d, w, col, up=(0, 1, 0), th=.012):
        """Плоский лист: перо, клок шерсти, водоросль. d: направление и длина."""
        a, d = np.array(a, float), np.array(d, float); s = np.cross(d, up); s = s / (np.linalg.norm(s) + 1e-9) * w; h = np.cross(s, d); h = h / (np.linalg.norm(h) + 1e-9) * th
        V = np.array([a - s * .45, a + s * .45, a + d * .55 + s * .5, a + d, a + d * .55 - s * .5, a + d * .4 + h]); V2 = np.concatenate([V, V - [h * 1.0] * 6])
        F = [(0, 1, 5), (1, 2, 5), (2, 3, 5), (3, 4, 5), (4, 0, 5)]; F += [(b + 6, a_ + 6, c + 6) for a_, b, c in F]
        return self.p((V2, np.array(F)), col, .06)


def wolf(seed=3):
    """Волк-утопленник: тощий, мокрая шерсть сосульками, рёбра наружу, водоросли, бледные глаза."""
    m = B(seed); r = m.r; FUR, DARK, PALE = '#5d7178', '#3f5057', '#93a7a4'
    m.chain([(0, .33, -.26), (0, .325, -.1), (0, .335, .08), (0, .37, .2)], [.085, .075, .115, .1], FUR, 9)
    for s in (1, -1):
        for i in range(4):   # рёбра
            z = -.13 + i * .055
            m.p(tube((s * .05, .418 - i * .003, z), (s * .125, .345, z + .012), .011, .012, 5, 1), BONE); m.p(tube((s * .125, .345, z + .012), (s * .08, .25, z + .03), .012, .008, 5, 1), BONE)
        f = .07 if s > 0 else -.05
        m.chain([(s * .07, .34, .16), (s * .085, .2, .15 + f), (s * .08, .015, .19 + f)], [.055, .036, .026], FUR); m.p(box(.06, .035, .085, (s * .08, .0, .215 + f), .012), DARK)
        g = -.07 if s > 0 else .05
        m.chain([(s * .06, .32, -.24), (s * .08, .2, -.18 + g), (s * .08, .12, -.3 + g), (s * .08, .01, -.25 + g)], [.07, .045, .03, .026], FUR); m.p(box(.06, .035, .08, (s * .08, .0, -.235 + g), .012), DARK)
        for i in (-1, 0, 1):
            m.cone((s * .08 + i * .018, .015, .25 + f), (s * .08 + i * .02, .0, .29 + f), .008, BONE, 4)
    m.chain([(0, .38, .2), (0, .43, .32), (0, .43, .4)], [.085, .07, .07], FUR); m.ball((0, .435, .42), (.075, .068, .08), FUR)
    m.p(tube((0, .425, .46), (0, .41, .6), .042, .026, 7, 2), PALE); m.p(tube((0, .372, .44), (0, .335, .57), .03, .018, 6, 2), DARK); m.ball((0, .425, .612), (.018, .015, .015), '#26303a', 1)
    m.p(tube((0, .388, .46), (0, .365, .57), .022, .014, 6, 1), '#9c4b4f')
    for s in (1, -1):
        m.cone((s * .045, .48, .39), (s * .07, .575, .355), .026, DARK, 5); m.ball((s * .042, .458, .475), (.013, .012, .012), '#d9ffe9', 1, 0, glow=True)
        for i in range(4):
            m.cone((s * .024, .4, .5 + i * .027), (s * .022, .372, .505 + i * .027), .006, BONE, 4)
    for i in range(16):   # мокрая грива
        t = i / 15; z = .36 - .62 * t; y = .47 - .06 * t
        for s in (1, -1):
            m.leaf((s * .025, y - (.0 if t < .5 else .02), z), (s * r.uniform(.03, .07), r.uniform(.0, .05), -.12), .05, DARK if r.random() < .6 else FUR)
    m.chain([(0, .34, -.3), (0, .3, -.42), (0, .19, -.52), (0, .1, -.55)], [.045, .04, .03, .012], DARK, 6)
    for i in range(9):   # водоросли
        z = r.uniform(-.25, .28); s = 1 if i % 2 else -1
        m.leaf((s * r.uniform(.04, .09), r.uniform(.38, .42), z), (s * .05, -r.uniform(.16, .26), r.uniform(-.04, .04)), .035, WEED if i % 3 else WEED_L, up=(0, 0, 1))
    return m


def boar(seed=5):
    """Кабан-таран: гора мышц, костяной лоб, огромные клыки, в холке обломки копий."""
    m = B(seed); r = m.r; HIDE, DARK, SNOUT = '#7a5a4c', '#4b3a38', '#b98676'
    m.chain([(0, .5, -.5), (0, .56, -.2), (0, .66, .18), (0, .6, .42)], [.24, .29, .36, .27], HIDE, 11); m.ball((0, .74, .12), (.27, .2, .34), HIDE)
    for s in (1, -1):
        for z, k in ((.3, 1.), (-.42, .9)):
            f = .1 * s * (1 if z > 0 else -1)
            m.chain([(s * .22, .5, z), (s * .25, .27, z + f), (s * .24, .08, z + f * .5)], [.17 * k, .1 * k, .066], HIDE); m.p(lathe([(0, .08), (.07, .07), (.1, .06)], 7, pos=(s * .24, 0, z + f * .5 + .02)), DARK)
    m.chain([(0, .58, .42), (0, .5, .66), (0, .42, .86)], [.25, .19, .115], HIDE, 9);
    m.p(tube((0, .41, .86), (0, .4, .92), .105, .1, 9, 1), SNOUT)
    for s in (1, -1):
        m.ball((s * .038, .41, .985), (.02, .026, .012), '#3a2628', 1, 0)
        m.cone((s * .11, .36, .78), (s * .2, .62, .98), .05, BONE, 7, bend=(s * .09, -.05, .08)); m.cone((s * .09, .36, .7), (s * .2, .48, .8), .028, BONE, 6, bend=(s * .03, -.02, .02))
        m.leaf((s * .17, .72, .44), (s * .2, .1, -.06), .13, DARK, up=(0, 0, 1), th=.03); m.ball((s * .185, .6, .62), (.028, .028, .028), '#ffcf5a', 1, 0, glow=True)
    # костяной лоб с трещиной и железной скобой
    for x, y, z, w in ((0, .755, .56, .17), (-.1, .83, .42, .12), (.1, .83, .42, .12), (0, .65, .72, .13)):
        m.p(blob(1, 1, (w, .06, w * .85), .06, r, (x, y, z)), BONE, .05)
    m.p(box(.36, .035, .07, (0, .8, .53), .01, R=rot(rx=.7)), IRON)
    for i in range(26):   # щетина
        t = i / 25; z = .42 - .95 * t; y = .9 - .34 * max(0, t - .3) - .25 * max(0, .3 - t)
        for s in (-.5, .5, 0):
            m.leaf((s * .1, y, z), (s * .1 + r.normal(0, .02), r.uniform(.1, .2) * (1.1 - .5 * t), -.13), .07, DARK if r.random() < .75 else '#6b5146')
    for a, b in (((.14, .86, .06), (.36, 1.22, -.16)), ((-.18, .82, -.1), (-.3, 1.12, -.36)), ((.06, .8, -.26), (.02, 1.06, -.6))):
        m.p(beam(a, b, .028), WOOD); m.p(beam(b, np.array(b) + [.01, .035, 0], .02), '#c9a57a')
    m.chain([(0, .6, -.7), (.05, .55, -.8), (.02, .44, -.84)], [.025, .018, .012], DARK, 5); m.leaf((.02, .45, -.84), (0, -.12, 0), .06, DARK, up=(0, 0, 1))
    for i in range(9):   # ракушки на боку
        s = 1 if i % 2 else -1; z = r.uniform(-.45, .3); y = r.uniform(.42, .62); R = .33 + .05 * z
        m.p(blob(1, 1, (.022, .03, .03), .1, r, (s * (R - .02), y, z)), '#cfc7b4')
    return m


def crow(seed=8):
    """Человек-ворон: длинный, сутулый, крылья вместо плаща, костяной клюв, перья-ножи."""
    m = B(seed); r = m.r; FEA, BLUE, SKIN, BEAK = '#2f3340', '#46546e', '#8d8580', '#d9c79a'
    for s in (1, -1):   # птичьи ноги
        m.chain([(s * .06, .4, -.02), (s * .1, .26, .06), (s * .09, .1, -.03), (s * .09, .03, .01)], [.06, .038, .02, .018], SKIN, 6); m.ball((s * .075, .35, .01), (.065, .1, .07), FEA)
        for a in (-.5, 0, .5):
            m.cone((s * .09, .02, .01), (s * .09 + .11 * math.sin(a), .0, .01 + .12 * math.cos(a)), .015, SKIN, 5, bend=(0, .015, 0))
        m.cone((s * .09, .02, .0), (s * .09, .0, -.07), .013, SKIN, 5)
    m.chain([(0, .4, -.03), (0, .52, -.02), (0, .66, .03)], [.075, .085, .115], FEA, 9); m.chain([(0, .7, .03), (0, .78, .1)], [.065, .05], FEA)
    m.ball((0, .81, .14), (.075, .075, .085), FEA)   # голова
    m.cone((0, .815, .19), (0, .735, .42), .05, BEAK, 7, bend=(0, .035, 0)); m.cone((0, .78, .19), (0, .725, .34), .028, '#b09a6e', 6)
    for s in (1, -1):
        m.ball((s * .055, .835, .19), (.018, .018, .016), '#ff7a4a', 1, 0, glow=True)
    for i in range(9):   # хохол
        a = r.normal(0, .5); m.leaf((.03 * math.sin(a), .87, .1), (.09 * math.sin(a), r.uniform(.05, .12), -.13), .04, FEA if i % 2 else BLUE)
    for i in range(20):   # воротник
        a = i / 20 * math.tau; m.leaf((.07 * math.cos(a), .73, .04 + .06 * math.sin(a)), (.11 * math.cos(a), -.07, .1 * math.sin(a)), .06, FEA if i % 2 else BLUE)
    for s in (1, -1):   # крылья-руки: левое поднято для броска, правое отведено
        up = s > 0
        sh = np.array([s * .11, .68, .02]); el = np.array([s * .3, .82 if up else .6, .0]); ha = np.array([s * .5, 1.02 if up else .68, .1 if up else .16])
        m.chain([sh, el, ha], [.045, .032, .024], FEA, 7)
        for i in range(11):
            t = i / 10; a = sh + (el - sh) * min(1, t * 2) if t < .5 else el + (ha - el) * (t * 2 - 1)
            L = .24 + .16 * math.sin(math.pi * (t * .8 + .15)); d = np.array([s * (.05 + .28 * t), -1 + (.45 * t if up else .25 * t), -.18]); d /= np.linalg.norm(d)
            m.leaf(a, d * L, .075, FEA if i % 3 else BLUE, up=(0, 0, 1)); m.leaf(a + [0, 0, .015], d * L * .55, .07, BLUE if i % 2 else FEA, up=(0, 0, 1))
        for i in (-1, 0, 1):   # пальцы и перья-ножи
            m.cone(ha, ha + [s * .05 + i * .015, .05 * i, .06], .012, SKIN, 5)
        if up:
            for i in range(3):
                m.leaf(ha + [s * .03, .0, .04], (s * (.03 + .06 * i), .2 - .03 * i, .06), .035, '#aeb9c9', up=(0, 0, 1))
    for i in range(7):   # хвост
        a = (i - 3) * .16; m.leaf((0, .42, -.08), (.3 * math.sin(a), -.24, -.2), .07, FEA if i % 2 else BLUE)
    m.p(tube((-.09, .47, .07), (.09, .47, .07), .014, .014, 5, 1), '#6b4b3a')   # пояс с черепком и монетами
    for x in (-.05, 0, .05):
        m.ball((x, .44, .095), (.018, .022, .012), BONE if x == 0 else '#e3b84f', 1, .03)
    return m


def crab(seed=9):
    """Краб-великан: на панцире ракушки и обломок корабля, левая клешня дробит, снизу мягкое брюхо."""
    m = B(seed); r = m.r; SH, SH_D, SOFT = '#b5614f', '#7f3f3d', '#e8c9a4'
    V, F = blob(1, 3, (.78, .4, .6), .02, r, (0, .62, 0)); V[:, 1] = np.where(V[:, 1] < .6, .6 - (.6 - V[:, 1]) * .45, V[:, 1]); m.p((V, F), SH, .06, top='#c9765c')
    m.p(blob(1, 2, (.62, .2, .48), .02, r, (0, .47, .03)), SOFT, .04)
    for i in range(22):   # гребень шипов по краю панциря
        a = i / 22 * math.tau; c, s = math.cos(a), math.sin(a)
        if s > .75: continue
        m.cone((c * .74, .62, s * .57), (c * .9, .68, s * .7), .06, SH_D, 5)
    for x, z, h in ((.3, -.1, .16), (-.34, .05, .14), (.05, -.34, .15), (-.1, .22, .1), (.45, .15, .1)):
        y = .62 + .4 * math.sqrt(max(0, 1 - (x / .78) ** 2 - (z / .6) ** 2)); m.cone((x, y - .03, z), (x * 1.2, y + h, z * 1.2), .07, SH_D, 6)
    for s in (1, -1):   # ноги
        for i, z in enumerate((.2, -.05, -.3)):
            o = r.normal(0, .02); k = (i - 1) * -.2
            m.chain([(s * .55, .5, z), (s * .95, .72 + o, z + k), (s * 1.12, .34, z + k * 1.6)], [.085, .07, .05], SH, 7); m.cone((s * 1.12, .34, z + k * 1.6), (s * 1.2, .0, z + k * 1.9), .05, SH_D, 6)
        m.chain([(s * .16, .66, .5), (s * .19, .84, .6)], [.035, .025], SH, 6); m.ball((s * .19, .88, .61), (.052, .055, .052), '#f4efe0', 2, 0); m.ball((s * .19, .885, .652), (.022, .032, .016), '#20242c', 1, 0)
        for i in range(3):   # ротовые щупальца
            m.cone((s * (.05 + i * .05), .5, .56), (s * (.03 + i * .06), .36, .64), .022, SOFT, 5)
    def claw(s, k, base, wrist):
        m.chain([(s * .5, .52, .38), base, wrist], [.1 * k, .1 * k, .11 * k], SH, 8); w = np.array(wrist, float)
        m.p(blob(1, 2, (.2 * k, .24 * k, .27 * k), .03, r, w + [0, .02, .2 * k]), SH, .05, top='#c9765c')
        m.cone(w + [-s * .1 * k, .08 * k, .36 * k], w + [-s * .2 * k, .1 * k, .86 * k], .13 * k, SH_D, 7, bend=(s * -.12 * k, .06 * k, 0)); m.cone(w + [s * .12 * k, -.02 * k, .34 * k], w + [-s * .1 * k, .0, .8 * k], .1 * k, SH_D, 7, bend=(s * .16 * k, -.03 * k, 0))
        for i in range(3):
            m.ball(w + [-s * .13 * k, .05 * k, (.46 + i * .1) * k], (.03 * k,) * 3, BONE, 1, .05)
    claw(1, 1.25, (.92, .5, .62), (.86, .52, .86)); claw(-1, .72, (-.8, .5, .6), (-.66, .5, .84))
    # обломок корабля и мачта на спине
    for i in range(4):
        m.p(box(.62 - .08 * i, .035, .11, (-.12 + .02 * i, .93 + .02 * (i % 2), -.3 + i * .125), .008, R=rot(ry=.12 * (i - 1), rz=.13)), WOOD if i % 2 else WOOD_D)
    m.p(beam((-.12, .9, -.12), (-.28, 1.5, -.3), .06), WOOD_D); m.p(beam((-.42, 1.3, -.24), (-.02, 1.38, -.27), .03), WOOD)
    m.leaf((-.22, 1.36, -.24), (-.04, -.34, .05), .3, '#cdbfa4', up=(0, 0, 1), th=.01)
    for i in range(16):
        a = r.uniform(0, math.tau); q = r.uniform(.3, .8); x, z = .78 * q * math.cos(a), .6 * q * math.sin(a); y = .62 + .4 * math.sqrt(max(0, 1 - q * q))
        m.p(lathe([(-.02, .05), (.05, .024)], 6, pos=(x, y, z)), '#d8d0bd'); 
    for i in range(12):
        a = i / 12 * math.tau + .2; m.leaf((.7 * math.cos(a), .66, .52 * math.sin(a)), (.07 * math.cos(a), -r.uniform(.2, .36), .06 * math.sin(a)), .06, WEED if i % 3 else WEED_L, up=(math.sin(a), 0, -math.cos(a)))
    return m


MODELS = {'wolf': wolf, 'boar': boar, 'crow': crow, 'crab': crab}

if __name__ == '__main__':
    for n in sys.argv[2:] or MODELS:
        print(n, save(f'{sys.argv[1]}/{n}.glb', {n: MODELS[n]()}, .5, True, 24))
