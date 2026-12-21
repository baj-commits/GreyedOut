#!/usr/bin/env python3
"""
Independent reference implementation ("oracle") of vanilla WoW kill-XP rules,
plus the World of Warcraft: Forever (1.60.1) hotfix layer.

Vanilla rules are a line-by-line port of cmangos/mangos-classic
  commit e3e1c6872e2e9e5b9f97562dcef586d4bfec0a7a
  src/game/Tools/Formulas.h   (IsTrivialLevelDifference L240, GetGrayLevel L305,
                               GetColorCode L316, GetZeroDifference L329,
                               BaseGain L345, Gain L365, xp_in_group_rate L389)
  src/game/Groups/Group.cpp   (GetDataForXPAtKill_helper L596,
                               RewardGroupAtKill_helper L1479, RewardGroupAtKill L1531)
  src/game/Entities/Player.cpp (GiveXP L2757, GetXPRestBonus L7895,
                               RewardSinglePlayerAtKill L19195)
Single-precision float arithmetic (C++ `float`, SSE, FLT_EVAL_METHOD 0) is
emulated with f32() after every operation; std::nearbyint = round-half-even,
std::round = round-half-away-from-zero.

See ORACLE.md for sources and the confidence of each Forever assumption.
Pure Python 3, no dependencies.
"""
from __future__ import annotations

import argparse
import json
import math
import struct
import sys

MAX_PLAYER_LEVEL = 60

# --------------------------------------------------------------------------- #
# float32 helpers
# --------------------------------------------------------------------------- #

def f32(x: float) -> float:
    """Round a Python double to the nearest IEEE-754 single."""
    return struct.unpack("<f", struct.pack("<f", x))[0]


F_0_05 = f32(0.05)
F_1_166 = f32(1.166)
F_1_3 = f32(1.3)
F_1_4 = f32(1.4)


def nearbyint(x: float) -> int:
    """std::nearbyint with default FE_TONEAREST: round half to even."""
    return int(round(x))  # Python round() on a float is exact half-even


def cround(x: float) -> int:
    """std::round: round half away from zero (inputs here are >= 0)."""
    return int(math.floor(x + 0.5)) if x >= 0 else -int(math.floor(-x + 0.5))


# --------------------------------------------------------------------------- #
# Level tables
# --------------------------------------------------------------------------- #

def quest_green_range(level: int) -> int:
    """MaNGOS::XP::GetQuestGreenRange / client trivial-difference table."""
    b = level // 5
    if b <= 1:
        return 4
    if b <= 3:
        return 5
    if b <= 5:
        return 6
    if b <= 7:
        return 7
    return {8: 8, 9: 9, 10: 10, 11: 11}.get(b, 12)


def is_trivial(level: int, mob_level: int) -> bool:
    """MaNGOS::XP::IsTrivialLevelDifference (Formulas.h L240). This is what
    the vanilla server uses for 'gray => no XP' (since cmangos d792d369b)."""
    if level > mob_level:
        return (level - mob_level) > quest_green_range(level)
    return False


def gray_level(level: int) -> int:
    """Highest mob level that is gray (trivial, 0 XP) for `level`.

    Derived from the client trivial table (is_trivial). Identical to the
    classic GetGrayLevel formula for levels 1-59; differs at 60+ where
    GetGrayLevel returns level-9 (51 at 60, a TBC value) but the 1.12 table
    gives level-13 (47 at 60)."""
    return max(0, level - quest_green_range(level) - 1)


def gray_level_legacy(level: int) -> int:
    """MaNGOS::XP::GetGrayLevel verbatim (Formulas.h L305). Used only by the
    server's GetColorCode; XP code no longer uses it."""
    if level <= 5:
        return 0
    if level <= 39:
        return level - 5 - level // 10
    if level <= 59:
        return level - 1 - level // 5
    return level - 9


def zero_difference(level: int) -> int:
    """MaNGOS::XP::GetZeroDifference (Formulas.h L329)."""
    if level < 8:
        return 5
    if level < 10:
        return 6
    if level < 12:
        return 7
    if level < 16:
        return 8
    if level < 20:
        return 9
    if level < 30:
        return 11
    if level < 40:
        return 12
    if level < 45:
        return 13
    if level < 50:
        return 14
    if level < 55:
        return 15
    if level < 60:
        return 16
    return 17


def color(player_level: int, mob_level: int) -> str:
    """Con colour. Same thresholds as GetColorCode (Formulas.h L316), but the
    GRAY boundary uses gray_level() (client trivial table), so the colour is
    always consistent with whether XP is awarded."""
    if mob_level >= player_level + 5:
        return "red"
    if mob_level >= player_level + 3:
        return "orange"
    if mob_level >= player_level - 2:
        return "yellow"
    if mob_level > gray_level(player_level):
        return "green"
    return "gray"


# --------------------------------------------------------------------------- #
# Per-unit XP
# --------------------------------------------------------------------------- #

def base_gain_f32(level: int, mob_level: int) -> float:
    """MaNGOS::XP::BaseGain (Formulas.h L345), float32-exact, unrounded."""
    n_base = f32(level * 5 + 45)
    if mob_level >= level:
        diff = min(mob_level - level, 4)          # higher-level bonus capped at +4 (x1.20)
        return f32(n_base * f32(1.0 + f32(F_0_05 * diff)))
    if not is_trivial(level, mob_level):
        zd = zero_difference(level)
        diff = level - mob_level
        return f32(n_base * f32(1.0 - f32(f32(diff) / f32(zd))))
    return 0.0


def elite_multiplier(elite: bool, in_dungeon: bool, in_raid: bool = False,
                     dungeon_elite_mult: float = 2.5) -> float:
    """Formulas.h L374-380: elites x2.5 inside a non-raid instance
    (Map::IsNoRaid == MAP_INSTANCE), x2.0 anywhere else."""
    if not elite:
        return 1.0
    if in_dungeon and not in_raid:
        return f32(dungeon_elite_mult)
    return 2.0


def gain(level: int, mob_level: int, elite: bool, in_dungeon: bool = False,
         in_raid: bool = False, rate: float = 1.0, dungeon_elite_mult: float = 2.5) -> int:
    """MaNGOS::XP::Gain (Formulas.h L365) -> uint32.  `rate` stands in for
    CONFIG_FLOAT_RATE_XP_KILL and is where the Forever dungeon multiplier is
    applied (a server-side kill-XP rate, applied before the final rounding)."""
    xp = base_gain_f32(level, mob_level)
    if xp == 0.0:
        return 0
    xp = f32(xp * elite_multiplier(elite, in_dungeon, in_raid, dungeon_elite_mult))
    # ExperienceMultiplier (creature_template) assumed 1.0; no outside-damage penalty
    return nearbyint(f32(xp * f32(rate)))


def base_xp(player_level: int, mob_level: int, elite: bool, in_dungeon: bool = False) -> int:
    """Vanilla solo kill XP before rested bonus / level cap (= MaNGOS::XP::Gain).
    Elite: x2 in the open world, x2.5 in a 5-man dungeon (cmangos)."""
    return gain(player_level, mob_level, elite, in_dungeon)


def group_rate(count: int, is_raid: bool = False) -> float:
    """MaNGOS::XP::xp_in_group_rate (Formulas.h L389)."""
    if count <= 2:
        return 1.0
    if count == 3:
        return F_1_166
    if count == 4:
        return F_1_3
    if count == 5:
        return F_1_4
    return f32(max(f32(1.0 - f32(count * F_0_05)), f32(0.01)))


def _give_xp(level: int, xp: int, rested, apply_level_cap: bool) -> int:
    """Player::GiveXP (Player.cpp L2757) + GetXPRestBonus (L7895).
    rested: False/0 = none, True = unlimited pool (doubles), int = pool size."""
    if xp < 1:
        return 0
    if apply_level_cap and level >= MAX_PLAYER_LEVEL:
        return 0
    if rested is True:
        bonus = xp
    elif rested:
        bonus = min(int(rested), xp)
    else:
        bonus = 0
    return xp + bonus


# --------------------------------------------------------------------------- #
# Public API
# --------------------------------------------------------------------------- #

def solo_kill_xp(player_level: int, mob_level: int, elite: bool, rested=False,
                 in_dungeon: bool = False, forever: bool = False,
                 forever_dungeon_multiplier: float = 0.6,
                 apply_level_cap: bool = True) -> int:
    """Player::RewardSinglePlayerAtKill: GiveXP(Gain(this, victim)).
    Note: default in_dungeon=False here (solo is usually open world)."""
    rate = forever_dungeon_multiplier if (forever and in_dungeon) else 1.0
    xp = gain(player_level, mob_level, elite, in_dungeon, rate=rate)
    return _give_xp(player_level, xp, rested, apply_level_cap)


def _forever_nullified(member_levels, mob_level, in_dungeon, *, forever_rule,
                       group_threshold, threshold_strict, rule_reference,
                       rule_in_open_world) -> bool:
    if forever_rule == "none":
        return False
    if not in_dungeon and not rule_in_open_world:
        return False
    if forever_rule == "nov13_trivial_any":
        return any(is_trivial(l, mob_level) for l in member_levels)
    # "nov14_12level": Kaivax, 2026-11-15: "the XP nullification only kicks in
    # when the high-level player is more than 12 levels above the level of the enemies"
    refs = [max(member_levels)] if rule_reference == "max" else list(member_levels)
    for l in refs:
        d = l - mob_level
        if (d > group_threshold) if threshold_strict else (d >= group_threshold):
            return True
    return False


def group_kill_xp(member_levels, mob_level: int, elite: bool, in_dungeon: bool = True,
                  forever: bool = True, forever_dungeon_multiplier: float = 0.6,
                  group_threshold: int = 12, *,
                  threshold_strict: bool = True,
                  rule_reference: str = "max",
                  rule_in_open_world: bool = False,
                  forever_rule: str = "nov14_12level",
                  forever_group_base: str = "own_level",
                  forever_group_split: str = "level_proportional",
                  rested=None, in_raid: bool = False,
                  apply_level_cap: bool = True,
                  dungeon_elite_mult: float = 2.5) -> list:
    """Per-member kill XP (ints) for a party where every member is alive and in
    reward range (so count = len(member_levels)).

    Vanilla (forever=False) == Group::RewardGroupAtKill:
      not_gray_max = highest member for whom the mob is not trivial
      xp = Gain(not_gray_max, mob)       ; 0 for everyone if no such member
      rate_i = group_rate(count) * L_i / sum(L)
      member gets XP only if L_i <= level(not_gray_max):
        full   : round(xp * rate_i)                 if not_gray_max is the top member
        penalty: round(xp * rate_i * 0.5 + 1)       if a higher member found it gray
      members above not_gray_max get 0.
    Forever (forever=True):
      1. forever_group_base="own_level" (Aggrend, Oct 2026 beta fix: "receive XP
         based on your level relative to the mob"): xp_i = Gain(L_i, mob), no
         half-penalty; members for whom the mob is trivial get 0.
         "vanilla_max" keeps the vanilla max-level base.
         forever_group_split="level_proportional" keeps rate*L_i/sum(L);
         "even" uses rate/count.
      2. Dungeon kills x forever_dungeon_multiplier (Nov 8/9 2026: 40% -> 60%
         of Classic Era), applied as a kill-XP rate inside Gain.
      3. Nullification (dungeons only by default): zero for all if the
         highest-level member is more than `group_threshold` levels above the
         mob (Nov 14/15 2026). forever_rule="nov13_trivial_any" reproduces the
         superseded Nov 13 rule; "none" disables.
    rested: None or a list (per member) of False/True/int pools.
    """
    levels = [int(l) for l in member_levels]
    n = len(levels)
    if n == 0:
        return []
    rested = rested if rested is not None else [False] * n
    count = n
    sum_level = sum(levels)
    grate = group_rate(count, in_raid)
    max_level = max(levels)
    not_gray = [l for l in levels if not is_trivial(l, mob_level)]
    not_gray_max = max(not_gray) if not_gray else None

    kill_rate = forever_dungeon_multiplier if (forever and in_dungeon) else 1.0

    if forever and _forever_nullified(levels, mob_level, in_dungeon,
                                      forever_rule=forever_rule,
                                      group_threshold=group_threshold,
                                      threshold_strict=threshold_strict,
                                      rule_reference=rule_reference,
                                      rule_in_open_world=rule_in_open_world):
        return [0] * n

    out = []
    if forever and forever_group_base == "own_level":
        for l, r in zip(levels, rested):
            xp_i = gain(l, mob_level, elite, in_dungeon, in_raid, kill_rate, dungeon_elite_mult)
            if forever_group_split == "even":
                rate_i = f32(grate / f32(count))
            else:
                rate_i = f32(f32(grate * f32(l)) / f32(sum_level))
            itr = cround(f32(xp_i * rate_i))
            out.append(_give_xp(l, itr, r, apply_level_cap))
        return out

    # vanilla Group::RewardGroupAtKill
    if not_gray_max is None:
        return [0] * n
    xp = gain(not_gray_max, mob_level, elite, in_dungeon, in_raid, kill_rate, dungeon_elite_mult)
    penalty = (max_level != not_gray_max)
    for l, r in zip(levels, rested):
        if l > not_gray_max:
            out.append(0)
            continue
        if forever and forever_group_split == "even":
            rate_i = f32(grate / f32(count))
        else:
            rate_i = f32(f32(grate * f32(l)) / f32(sum_level))
        if penalty:
            itr_f = f32(f32(f32(xp * rate_i) * f32(0.5)) + f32(1.0))
        else:
            itr_f = f32(xp * rate_i)
        out.append(_give_xp(l, cround(itr_f), r, apply_level_cap))
    return out


def kill_xp(member_levels, mob_level, elite, in_dungeon=True, forever=True, **kw):
    """Convenience: solo -> solo_kill_xp, party -> group_kill_xp. A 'party' of
    one is treated as solo (Player::RewardSinglePlayerAtKill), but the Forever
    nullification rule is still checked (it is a no-op solo: >12 levels below
    is always trivial for levels 1-60)."""
    levels = list(member_levels)
    if len(levels) == 1:
        return [solo_kill_xp(levels[0], mob_level, elite, rested=(kw.get("rested") or [False])[0],
                             in_dungeon=in_dungeon, forever=forever,
                             forever_dungeon_multiplier=kw.get("forever_dungeon_multiplier", 0.6),
                             apply_level_cap=kw.get("apply_level_cap", True))
                if not (forever and _forever_nullified(levels, mob_level, in_dungeon,
                        forever_rule=kw.get("forever_rule", "nov14_12level"),
                        group_threshold=kw.get("group_threshold", 12),
                        threshold_strict=kw.get("threshold_strict", True),
                        rule_reference=kw.get("rule_reference", "max"),
                        rule_in_open_world=kw.get("rule_in_open_world", False))) else 0]
    return group_kill_xp(levels, mob_level, elite, in_dungeon, forever, **kw)


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #

def main(argv=None):
    p = argparse.ArgumentParser(description="Vanilla / WoW Forever kill-XP oracle")
    p.add_argument("--levels", required=True, help="comma-separated member levels, e.g. 33,21,21,20,19")
    p.add_argument("--mob", type=int, required=True)
    p.add_argument("--elite", action="store_true")
    p.add_argument("--open-world", action="store_true", help="kill is not in a 5-man dungeon")
    p.add_argument("--vanilla", action="store_true", help="plain vanilla (no Forever rules)")
    p.add_argument("--mult", type=float, default=0.6, help="Forever dungeon kill multiplier")
    p.add_argument("--threshold", type=int, default=12)
    p.add_argument("--non-strict", action="store_true", help="use >= threshold instead of >")
    p.add_argument("--rule-open-world", action="store_true")
    p.add_argument("--rule", default="nov14_12level", choices=["nov14_12level", "nov13_trivial_any", "none"])
    p.add_argument("--group-base", default="own_level", choices=["own_level", "vanilla_max"])
    p.add_argument("--group-split", default="level_proportional", choices=["level_proportional", "even"])
    p.add_argument("--no-cap", action="store_true", help="do not zero XP for level-60 members")
    p.add_argument("--json", action="store_true")
    a = p.parse_args(argv)
    levels = [int(x) for x in a.levels.split(",") if x.strip()]
    kw = dict(group_threshold=a.threshold, threshold_strict=not a.non_strict,
              rule_in_open_world=a.rule_open_world, forever_rule=a.rule,
              forever_group_base=a.group_base, forever_group_split=a.group_split,
              forever_dungeon_multiplier=a.mult, apply_level_cap=not a.no_cap)
    in_dungeon = not a.open_world
    res = kill_xp(levels, a.mob, a.elite, in_dungeon=in_dungeon, forever=not a.vanilla, **kw)
    van = kill_xp(levels, a.mob, a.elite, in_dungeon=in_dungeon, forever=False,
                  apply_level_cap=not a.no_cap)
    rows = []
    for l, x, v in zip(levels, res, van):
        rows.append(dict(level=l, color=color(l, a.mob), gray_level=gray_level(l),
                         zd=zero_difference(l), xp=x, gets_xp=x > 0, vanilla_xp=v))
    if a.json:
        print(json.dumps(dict(mob=a.mob, elite=a.elite, in_dungeon=in_dungeon,
                              forever=not a.vanilla, members=rows), indent=2))
        return 0
    print(f"mob L{a.mob}{' elite' if a.elite else ''} | {'dungeon' if in_dungeon else 'open world'} | "
          f"{'vanilla' if a.vanilla else 'Forever x%.2f, rule=%s thr=%s%d' % (a.mult, a.rule, '>=' if a.non_strict else '>', a.threshold)}")
    print(f"{'lvl':>4} {'color':>7} {'gray<=':>6} {'ZD':>3} {'xp':>6} {'vanilla':>8}")
    for r in rows:
        print(f"{r['level']:>4} {r['color']:>7} {r['gray_level']:>6} {r['zd']:>3} {r['xp']:>6} {r['vanilla_xp']:>8}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
