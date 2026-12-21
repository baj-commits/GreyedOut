#!/usr/bin/env python3
"""Exhaustive sweep for tests/test_oracle.lua (dev only, not shipped).

Streams one line per case, computed by the independent oracle xp_oracle.py
(a port of cmangos-classic plus the WoW: Forever hotfix layer, defaults):

    <levels comma-separated>;<mob>;<elite 0/1>;<in_dungeon 0/1>;<xp comma-separated>

Cases:
  solo   every level 1-60                     x mob 1-63 x elite x dungeon/world
  pairs  every unordered pair (L1 <= L2)      x mob 1-63 x elite x dungeon/world
  random N parties of 3-5 (seeded)            x mob 1-63 x elite x dungeon/world
Usage: python3 sweep.py [random_parties=4000] [seed=20261221]
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xp_oracle as O  # noqa: E402


def emit(out, levels, mob, elite, dun):
    xp = O.kill_xp(levels, mob, elite, in_dungeon=dun, forever=True)
    out.write("%s;%d;%d;%d;%s\n" % (",".join(map(str, levels)), mob, int(elite), int(dun),
                                    ",".join(map(str, xp))))


def main():
    n_random = int(sys.argv[1]) if len(sys.argv) > 1 else 4000
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else 20261221
    out = sys.stdout
    combos = [(e, d) for e in (False, True) for d in (True, False)]
    for L in range(1, 61):
        for mob in range(1, 64):
            for e, d in combos:
                emit(out, [L], mob, e, d)
    for a in range(1, 61):
        for b in range(a, 61):
            for mob in range(1, 64):
                for e, d in combos:
                    emit(out, [b, a], mob, e, d)
    rnd = random.Random(seed)
    for _ in range(n_random):
        n = rnd.choice([3, 4, 5])
        style = rnd.random()
        if style < 0.5:  # realistic: clustered around a base level
            base = rnd.randint(1, 60)
            spread = rnd.choice([1, 3, 6, 10, 15])
            levels = [min(60, max(1, base + rnd.randint(-spread, spread))) for _ in range(n)]
        else:  # anything goes
            levels = [rnd.randint(1, 60) for _ in range(n)]
        for mob in range(1, 64):
            for e, d in combos:
                emit(out, levels, mob, e, d)


if __name__ == "__main__":
    main()
