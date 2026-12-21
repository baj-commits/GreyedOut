#!/usr/bin/env python3
"""Generate test_vectors.json from xp_oracle (deterministic, seed 1601)."""
import json
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xp_oracle as O  # noqa: E402

DEFAULTS = dict(forever=True, forever_dungeon_multiplier=0.6, group_threshold=12,
                threshold_strict=True, rule_reference="max", rule_in_open_world=False,
                forever_rule="nov14_12level", forever_group_base="own_level",
                forever_group_split="level_proportional", apply_level_cap=True,
                dungeon_elite_mult=2.5, rested=False)


def vec(tag, levels, mob, elite, in_dungeon):
    xp = O.kill_xp(levels, mob, elite, in_dungeon=in_dungeon, forever=True)
    xp_nocap = O.kill_xp(levels, mob, elite, in_dungeon=in_dungeon, forever=True, apply_level_cap=False)
    van = O.kill_xp(levels, mob, elite, in_dungeon=in_dungeon, forever=False)
    nullified = O._forever_nullified(levels, mob, in_dungeon, forever_rule="nov14_12level",
                                     group_threshold=12, threshold_strict=True,
                                     rule_reference="max", rule_in_open_world=False)
    return dict(
        id=None, tag=tag, member_levels=list(levels), mob_level=mob, elite=elite,
        in_dungeon=in_dungeon,
        expected_xp=xp, gets_xp=[x > 0 for x in xp],
        expected_xp_uncapped=xp_nocap, gets_xp_uncapped=[x > 0 for x in xp_nocap],
        vanilla_xp=van,
        colors=[O.color(l, mob) for l in levels],
        trivial=[O.is_trivial(l, mob) for l in levels],
        forever_nullified=bool(nullified),
    )


def main():
    rnd = random.Random(1601)
    out = []
    seen = set()

    def add(tag, levels, mob, elite, in_dungeon):
        key = (tuple(levels), mob, elite, in_dungeon)
        if key in seen:
            return
        seen.add(key)
        out.append(vec(tag, levels, mob, elite, in_dungeon))

    # --- required named cases (both elite flags, dungeon + open world) ---
    named = [
        ("solo29", [29], range(10, 19)),
        ("solo22", [22], range(13, 19)),
        ("p18x4_31", [18, 18, 18, 18, 31], range(15, 24)),
        ("p33_21_21_20_19", [33, 21, 21, 20, 19], range(15, 24)),
        ("p38_34_31", [38, 34, 31], range(29, 31)),
        ("p60_52x4", [60, 52, 52, 52, 52], range(48, 57)),
        ("solo45", [45], [34]),
        ("p30x5", [30] * 5, range(18, 26)),
    ]
    for tag, lv, mobs in named:
        for m in mobs:
            for elite in (True, False):
                for dun in (True, False):
                    add(tag, lv, m, elite, dun)

    # --- boundary sweeps: every level 1-60 solo vs gray edge / ZD edge / +4/+5 ---
    for L in range(1, 61):
        g = O.gray_level(L)
        for m in {max(1, g), g + 1, L - 1, L, L + 4, L + 5, min(63, L + 8)}:
            if 1 <= m <= 63:
                for dun in (True, False):
                    add("solo_edge", [L], m, False, dun)
        # 12-level rule boundary: top member L, mob L-12 / L-13 with a low partner
        for d in (11, 12, 13):
            m = L - d
            if m >= 1:
                partner = max(1, m)
                add("rule12_edge", [L, partner], m, True, True)
                add("rule12_edge_ow", [L, partner], m, True, False)

    # --- random parties up to ~3000 ---
    while len(out) < 3000:
        n = rnd.choice([1, 2, 3, 4, 5, 5, 5])
        base = rnd.randint(1, 60)
        spread = rnd.choice([0, 2, 5, 10, 20])
        levels = [min(60, max(1, base + rnd.randint(-spread, spread))) for _ in range(n)]
        mob = min(63, max(1, rnd.randint(min(levels) - 15, max(levels) + 5)))
        add("random", levels, mob, rnd.random() < 0.5, rnd.random() < 0.6)

    for i, v in enumerate(out):
        v["id"] = i
    doc = dict(
        generator="gen_vectors.py (seed 1601)",
        oracle="xp_oracle.py",
        cmangos_commit="e3e1c6872e2e9e5b9f97562dcef586d4bfec0a7a",
        defaults=DEFAULTS,
        notes=("expected_xp = Forever rules with defaults; level-60 members get 0 (server level cap). "
               "expected_xp_uncapped ignores the cap. vanilla_xp = forever=False. All members alive, "
               "in range, no rested XP, creature ExperienceMultiplier 1.0. A 1-member party is a solo kill."),
        count=len(out),
        vectors=out,
    )
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "test_vectors.json")
    with open(path, "w") as f:
        json.dump(doc, f, indent=1)
    print(f"wrote {len(out)} vectors to {path}")


if __name__ == "__main__":
    main()
