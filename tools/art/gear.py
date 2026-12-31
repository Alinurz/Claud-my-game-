"""Мелочи: стрела, могила, колья площадки."""
import math, sys
import numpy as np
from common import Mesh, box, beam, blob, save
from props import WOOD_D, WOOD_L, OUT

STEEL_D = '#8d98a8'


def arrow():
    m = Mesh(); V, F = beam((0, 0, -.16), (0, 0, .14), .012); m.add(V, F, WOOD_L); V, F = beam((0, 0, .14), (0, 0, .19), .022); m.add(V, F, STEEL_D)
    V = np.array([(0, 0, -.17), (0, .03, -.19), (0, .03, -.12), (0, 0, -.1), (.03, 0, -.19), (.03, 0, -.12)]); F = [(0, 1, 2), (0, 2, 3), (0, 4, 5), (0, 5, 3)]
    m.add(V, F + [(a, c, b) for a, b, c in F], '#f3e6cc'); return m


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


def spikes():
    """Колья: площадка для тренировок в лагере."""
    r = np.random.default_rng(8); m = Mesh()
    for x, z in [(x, z) for x in (-.5, -.17, .17, .5) for z in (-.45, -.15, .15, .45)]:
        a = np.array([x + r.uniform(-.06, .06), -.03, z + r.uniform(-.06, .06)]); b = a + [r.uniform(-.06, .06), r.uniform(.17, .24), r.uniform(-.06, .06)]; V, F = beam(a, b, .05, .004); m.add(V, F, '#cbb48c', jitter=.05, rng=r)
    for z in (-.3, .0, .3):
        V, F = beam((-.62, .015, z), (.62, .015, z + .04), .05); m.add(V, F, WOOD_D, jitter=.05, rng=r)
    return m


if __name__ == '__main__':
    for n in sys.argv[1:] or ['arrow', 'grave', 'spikes']:
        print(n, save(f'{OUT}/{n}.glb', {n: globals()[n]()}, 0 if n == 'arrow' else .35, False, 20))
