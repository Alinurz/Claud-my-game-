"""Лагерь: главный холл и фея. Запуск: python camp_props.py [имя]"""
import math, os, sys
import numpy as np
from common import Mesh, box, beam, lathe, blob, rot, save
from props import OUT, WOOD, WOOD_D, WOOD_L, STONE, STONE_D, STONE_T, TERRA, mix, slab_roof, gable


def hall():
    """Большой холл: спереди открыт, внутри видно всех, кто ждёт. Ширина 6 м, глубина 3,4 м, вход со стороны +Z."""
    r = np.random.default_rng(7); m = Mesh(); W, D, H, R = 6.0, 3.4, 1.5, 1.5
    V, F = box(W + .5, .5, D + .5, (0, -.44, 0), .06, wob=.015, rng=r); m.add(V, F, STONE, jitter=.05, rng=r, top=STONE_T)
    for i in range(12):                                # дощатый пол
        V, F = box(W / 12 - .02, .05, D - .1, (-W / 2 + W / 24 + i * W / 12, .05, 0), .008); m.add(V, F, WOOD_L if i % 2 else '#a5825f', jitter=.05, rng=r)
    for i in range(3):                                 # широкая ступень
        V, F = box(1.0, .12, .5, (-1.02 + i * 1.02, -.08, D / 2 + .42), .03, wob=.02, rng=r); m.add(V, F, STONE_T, jitter=.04, rng=r)
    n = 15
    for i in range(n):                                 # стены из брёвен: сзади целиком, по бокам до половины
        y = .1 + i * .1
        V, F = lathe([(-W / 2 - .12, .06), (W / 2 + .12, .06)], 6); m.add(V @ rot(rz=math.pi / 2).T + [0, y, -D / 2], F, WOOD if i % 2 else WOOD_D, jitter=.05, rng=r)
        if i < 7:
            for s in (-1, 1):
                V, F = lathe([(-D / 2 - .12, .06), (D / 2 - .1, .06)], 6); m.add(V @ rot(rx=math.pi / 2).T + [s * W / 2, y, 0], F, WOOD if i % 2 else WOOD_D, jitter=.05, rng=r)
    for x in (-W / 2, -W / 4 - .3, W / 4 + .3, W / 2):  # столбы с подкосами
        for z in (D / 2, -D / 2):
            V, F = box(.16, H, .16, (x, .05, z), .025); m.add(V, F, WOOD_D, jitter=.03, rng=r)
            V, F = box(.26, .12, .26, (x, .05, z), .02); m.add(V, F, STONE_D)
            for s in (-1, 1):
                if abs(x + s * .45) < W / 2:
                    V, F = beam((x, H - .35, z), (x + s * .42, H + .02, z), .07); m.add(V, F, WOOD)
    for z in (D / 2, -D / 2):
        V, F = box(W + .3, .15, .15, (0, H, z), .02); m.add(V, F, WOOD)
    for s in (-1, 1):
        V, F = box(.15, .15, D + .3, (s * W / 2, H, 0), .02); m.add(V, F, WOOD)
    V, F = gable(W - .1, D, H + .12, R); m.add(V, F, '#e9dcc0')
    for s in (-1, 1):
        x = s * (W / 2 - .02)
        for q in (-1, 1):
            V, F = beam((x, H + .1, q * D * .5), (x, H + R + .1, 0), .1); m.add(V, F, WOOD_D)
        V, F = beam((x, H + .1, 0), (x, H + R, 0), .09); m.add(V, F, WOOD)
    slab_roof(m, W, D, H + .12, R, over=.3, cols=(TERRA, '#a8604f'), courses=7, r=r, thick=.1)
    V, F = beam((-W / 2 - .4, H + R + .16, 0), (W / 2 + .4, H + R + .16, 0), .13); m.add(V, F, WOOD_D)
    for s in (-1, 1):                                  # резные концы конька
        V, F = beam((s * (W / 2 + .35), H + R + .14, 0), (s * (W / 2 + .62), H + R + .5, 0), .09); m.add(V, F, WOOD_D)
    V, F = blob(.1, 1, (1, 1, 1), .02, r, (0, H + R + .32, 0)); m.add(V, F, '#ffd98a', glow=True)
    for x in (-W / 4 - .3, W / 4 + .3):                # фонари у входа и полотнища
        V, F = beam((x, H - .1, D / 2 + .06), (x, H - .1, D / 2 + .3), .035); m.add(V, F, WOOD_D)
        V, F = box(.13, .17, .13, (x, H - .36, D / 2 + .28), .02); m.add(V, F, '#ffd98a', glow=True)
        V, F = box(.17, .04, .17, (x, H - .19, D / 2 + .28), .01); m.add(V, F, STONE_D)
    for x in (-1.5, 0, 1.5):                           # гобелены на задней стене
        V = np.array([(x - .26, 1.42, -D / 2 + .09), (x + .26, 1.42, -D / 2 + .09), (x + .26, .62, -D / 2 + .09), (x, .45, -D / 2 + .09), (x - .26, .62, -D / 2 + .09)])
        m.add(V, [(0, 2, 1), (0, 4, 2), (4, 3, 2)], ['#6f9fa3', '#cf6f5e', '#6f9fa3'][int(x / 1.5) + 1], jitter=.02, rng=r)
        V, F = blob(.08, 1, (1, 1, .3), 0, r, (x, 1.05, -D / 2 + .11)); m.add(V, F, '#f0cd78')
    return {'hall': m}


def fairy():
    """Фея-проводница: светящаяся фигурка в платье из лепестков. Крылья отдельным узлом, машет ими игра."""
    r = np.random.default_rng(5); b = Mesh(); skin, dress, gold = '#ffe9d2', '#8fd0c4', '#ffd98a'
    V, F = lathe([(.0, .018), (.05, .03), (.085, .024)], 8, pos=(0, .1, 0)); b.add(V, F, dress)                     # корпус
    for i in range(7):                                                                                           # юбка из лепестков
        a = i / 7 * math.tau; c, s = math.cos(a), math.sin(a)
        V = np.array([(c * .02, .115, s * .02), (c * .06 - s * .034, .06, s * .06 + c * .034), (c * .08, .015, s * .08), (c * .06 + s * .034, .06, s * .06 - c * .034)])
        f = [(0, 1, 2), (0, 2, 3)]; b.add(V, f + [(p, u, q) for p, q, u in f], dress if i % 2 else '#b9e6cf', wind=[0, .2, .5, .2])
    for s in (-1, 1):
        V, F = beam((s * .014, .06, 0), (s * .018, -.06, -.01), .014); b.add(V, F, skin)
        V, F = beam((s * .028, .175, 0), (s * .075, .125, .03), .011); b.add(V, F, skin)
    V, F = blob(.043, 2, (1, 1.05, 1), 0, r, (0, .235, 0)); b.add(V, F, skin)
    V, F = blob(.047, 2, (1.05, 1, 1), .03, r, (0, .248, -.014)); b.add(V, F, '#f0b45e')                          # волосы
    V, F = blob(.024, 1, (1, 1, 1), 0, r, (0, .305, -.012)); b.add(V, F, '#f0b45e')
    for s in (-1, 1):
        V, F = blob(.0065, 1, (1, 1.3, .6), 0, r, (s * .016, .234, .04)); b.add(V, F, '#4a4048')
    V, F = beam((.075, .125, .03), (.12, .2, .06), .007); b.add(V, F, gold)                                       # палочка с огоньком
    V, F = blob(.018, 1, (1, 1, 1), 0, r, (.122, .206, .062)); b.add(V, F, gold, glow=True)
    w = Mesh()                                                                                                   # правое крыло, корень в нуле
    for k, (L, up, h) in enumerate(((.19, .1, .06), (.13, -.05, .045))):
        V = np.array([(0, 0, 0), (L * .45, up + h, 0), (L, up + h * .6, 0), (L * .92, up - h * .3, 0), (L * .4, up * .2 - h * .6, 0)])
        f = [(0, 1, 2), (0, 2, 3), (0, 3, 4)]; w.add(V, f + [(p, u, q) for p, q, u in f], '#e6fbff' if k == 0 else '#cdeff0', glow=True)
    return {'body': b, 'wing': w}


MODELS = {'hall': hall, 'fairy': fairy}
if __name__ == '__main__':
    for name in sys.argv[1:] or MODELS:
        print(name, save(f'{OUT}/{name}.glb', MODELS[name](), 1.1 if name == 'hall' else 0, name == 'hall'), 'треугольников')
