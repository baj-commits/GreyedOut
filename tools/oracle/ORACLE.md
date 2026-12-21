# XP oracle — vanilla kill-XP + WoW: Forever hotfix layer

Independent reference implementation (`xp_oracle.py`). Written without reading the addon in `/home/claude/greyedout`.

Files:
- `xp_oracle.py`: the oracle and its CLI, e.g. `python3 xp_oracle.py --levels 33,21,21,20,19 --mob 18 --elite` (add `--open-world`, `--vanilla`, `--json`, `--rule`, `--non-strict`, `--threshold`, `--mult`, `--group-base`, `--group-split`, `--no-cap`)
- `gen_vectors.py` writes `test_vectors.json` (3000 vectors, seed 1601)
- `test_oracle.py`: self-test, 21,981 checks, all passing

## 1. Primary source

**cmangos/mangos-classic**, https://github.com/cmangos/mangos-classic, commit `e3e1c6872e2e9e5b9f97562dcef586d4bfec0a7a` (HEAD, 2026-12). Line numbers below refer to this commit.

| Function | File:line |
|---|---|
| `IsTrivialLevelDifference(unitLvl, targetLvl)` | `src/game/Tools/Formulas.h:240` |
| `GetQuestGreenRange` (same table) | `src/game/Tools/Formulas.h:274` |
| `GetGrayLevel` | `src/game/Tools/Formulas.h:305` |
| `GetColorCode` | `src/game/Tools/Formulas.h:316` |
| `GetZeroDifference` | `src/game/Tools/Formulas.h:329` |
| `BaseGain` | `src/game/Tools/Formulas.h:345` |
| `Gain` (elite ×2.5/×2.0 at 374–380, `nearbyint` at 386) | `src/game/Tools/Formulas.h:365` |
| `xp_in_group_rate` | `src/game/Tools/Formulas.h:389` |
| `GetDataForXPAtKill_helper` (`member_with_max_level`, `not_gray_member_with_max_level`) | `src/game/Groups/Group.cpp:596` |
| `RewardGroupAtKill_helper` (rate at 1491, itr_xp at 1501, `std::round` at 1503) | `src/game/Groups/Group.cpp:1479` |
| `Group::RewardGroupAtKill` (xp at 1546, group_rate at 1551) | `src/game/Groups/Group.cpp:1531` |
| `Player::GiveXP` (cap at 2768, rested at 2772) | `src/game/Entities/Player.cpp:2757` |
| `Player::GetXPRestBonus` | `src/game/Entities/Player.cpp:7895` |
| `Player::RewardSinglePlayerAtKill` | `src/game/Entities/Player.cpp:19195` |
| Kill dispatch: group vs solo | `src/game/Entities/Unit.cpp:1102` |
| `Creature::IsElite` (elite, rare-elite and boss count; rare does not) | `src/game/Entities/Creature.h:658` |

Relevant history (`git log -- src/game/Tools/Formulas.h`):
- `b597760ac` (2017): adds `IsTrivialLevelDifference`, described as giving "identical result to array lookup found within client".
- `efb987cd5` (2019): rewrites the XP formulas to follow wowwiki Formulas:Mob_XP (oldid 228414) and the archived mosa.unity.ncsu.edu xpgrid. It adds `nearbyint` (round-half-even, based on that spreadsheet) and `std::round` for group shares.
- `d792d369b` (2020): XP, group gray detection and reputation switch from `GetGrayLevel` to `IsTrivialLevelDifference`.
- `bb08101e8` (2020): adds an XP penalty when outside damage helped. The oracle does not model it.
- `c3f63d027` (2025): `nBaseExp` becomes a float.

Cross-check: https://warcraft.wiki.gg/wiki/Mob_experience (retrieved 2026-12-21).

## 2. Vanilla formulas, as implemented

Arithmetic: C++ `float` is emulated with `f32()` after every operation. `Gain` rounds half-to-even (`std::nearbyint`). Group shares round half away from zero (`std::round`).

**Trivial (gray)**: `is_trivial(L, m) = L > m and (L - m) > R(L)`, where `R` depends on `L // 5`: 0–1 → 4, 2–3 → 5, 4–5 → 6, 6–7 → 7, 8 → 8, 9 → 9, 10 → 10, 11 → 11, 12+ → 12.
`gray_level(L) = max(0, L - R(L) - 1)`, which is the highest mob level that gives 0 XP.

**Color**: red if `m >= L+5`, orange if `m >= L+3`, yellow if `m >= L-2`, green if `m > gray_level(L)`, otherwise gray. This is `GetColorCode`, except the gray boundary uses the trivial table.

**ZD** (`GetZeroDifference`): `<8`→5, `<10`→6, `<12`→7, `<16`→8, `<20`→9, `<30`→11, `<40`→12, `<45`→13, `<50`→14, `<55`→15, `<60`→16, otherwise 17.

**BaseGain(L, m)**, with `B = 5L + 45`:
- If `m >= L`: `B × (1 + 0.05 × min(m-L, 4))`. Higher-level mobs give +5% per level, capped at +4 levels (×1.20), so red pays the same as orange.
- If `m < L` and not trivial: `B × (1 - (L-m)/ZD(L))`.
- Otherwise: 0.

**Gain**: `nearbyint(BaseGain × elite × ExperienceMultiplier(=1) × RATE_XP_KILL)`.
- Elite is ×2.5 when the map is a non-raid instance (`IsNoRaid`) and ×2.0 elsewhere, including the open world and raids.
- The oracle applies the Forever dungeon multiplier where `RATE_XP_KILL` sits (`rate` argument).

**Solo**: `GiveXP(Gain(L, m))`. A player at level 60 or above gets nothing (`level >= MAX_PLAYER_LEVEL` returns early). Rested adds `min(rest_pool, xp)`, so with a big enough pool XP doubles.

**Group** (all members alive and in range, so `count = n`):
1. `sum = Σ L_i`. `top` is the highest level. `ngmax` is the highest level among members for whom the mob is not trivial.
2. If there is no `ngmax`, everyone gets 0. Otherwise `xp = Gain(ngmax, m)`, computed once from that member's level, and `grate = xp_in_group_rate(n)`: 1, 1, 1.166, 1.3, 1.4. For more than 5, `max(1 - 0.05n, 0.01)`. The source comments this as "completely guesswork".
3. Member `i` gets XP only if `L_i <= ngmax`, with `rate_i = grate × L_i / sum`:
   - `round(xp × rate_i)` if `ngmax == top`
   - otherwise the penalty case: `round(xp × rate_i × 0.5 + 1)`.
4. `GiveXP` applies, so level 60 gets 0 and rested applies.

## 3. Where vanilla source and wiki disagree, or are unclear

| Topic | cmangos | warcraft.wiki.gg | Oracle choice |
|---|---|---|---|
| Gray level at 60 | `GetGrayLevel(60) = 51` (TBC value), but XP code uses the trivial table, which gives **47** | Lists 51 for 60–70 (TBC). Its own 40–59 formula gives 47, which it calls pre-TBC | **47** (`gray_level`). `gray_level_legacy` keeps 51 |
| Gray levels 1–59 | `GetGrayLevel` and the trivial table agree | Same formulas | Identical |
| Elite in a 5-man dungeon | ×2.5 (non-raid instance) | "Elite mobs give 2×"; "about 2.5× in instances" is a community observation | ×2.5 (`dungeon_elite_mult`) |
| Group bonus table | 1.0/1.0/1.166/1.3/1.4, marked "guesswork" in source | Same values, "limited testing" | Same |
| Group split | Proportional to level, base computed from the highest **non-gray** member, with a half+1 penalty when a higher member finds the mob gray | Proportional (2-player trials, 35/34 vs 30 → 65/63). Says the case where the mob is gray to the higher member is "unknown" | cmangos |
| Rounding | Half-to-even for kill XP, half-up for group shares | Not specified | cmangos |

## 4. WoW: Forever layer (applied when `forever=True`)

| # | Rule | Source | Confidence | Flag (default) |
|---|---|---|---|---|
| F1 | Dungeon kill XP ×0.6 of Classic Era. A hotfix on Nov 8 (notes dated Nov 9, 2026) raised "Experience rewarded for all enemy kills in dungeons" by 50%, described as 40% → 60% of Classic Era. Applies to every kill in a dungeon (solo or group, elite or not). Applied before `nearbyint`, as a kill-XP rate | Kaivax, Blizzard forums: hotfix list https://us.forums.blizzard.com/en/wow/t/2403040 (Nov 9 entry, "+50%") and thread "dungeon-enemy-xp-increased-november-8" /t/2406595. The 40%/60% wording comes from secondary reports (guided.news). Warcraft Tavern quotes "increased kill experience in dungeons by 50%" | +50%: **high**. Absolute 0.6: **medium**, since the forum page itself was not retrievable and only the "+50%" wording was confirmed verbatim. Order relative to rounding: **low** | `forever_dungeon_multiplier=0.6` |
| F2 | 12-level nullification: zero XP to all party members when the highest-level member is **more than** 12 levels above the mob | Kaivax, "Player-Level Dungeon XP Adjustment", Nov 14/15: "the XP nullification only kicks in when the high-level player is more than 12 levels above the level of the enemies" (https://eu.forums.blizzard.com/en/wow/t/642962, us /t/2416343) | Rule: **high**. Strict `>`: **high**, from the wording (Icy Veins paraphrased it as "12 or more"). "Highest member": **high**. Comparing the max member with "any member" gives the same result for `>` | `group_threshold=12`, `threshold_strict=True`, `rule_reference="max"` |
| F3 | F2 applies only in dungeons, not in the open world | Nov 13 text says "Killing enemies in dungeons…". The Nov 15 text says "experience gains in instances". No Blizzard post mentions the open world; only unconfirmed player reports do | **medium-high** | `rule_in_open_world=False` |
| F4 | Superseded Nov 13 rule: zero XP to all if the mob is trivial to one or more members | Hotfix list /t/2403040, Nov 13 entry | **high** that it existed. It is not the default because F2 replaced it | `forever_rule="nov13_trivial_any"` (default `"nov14_12level"`) |
| F5 | In a group, each member's XP is based on **their own** level relative to the mob, not the highest member's. Aggrend (Oct 2026 beta): "In previous beta builds, the XP earned per kill was awarded based on the highest level person in the group… With this fix, you should now receive XP based on your level relative to the mob as intended." The oracle uses `Gain(L_i)` for each member, drops the vanilla half+1 penalty, and gives 0 to members who find the mob gray | X post https://x.com/AggrendWoW/status/2108238985848123826, quoted by Warcraft Tavern (2026-10-08). The X page itself could not be fetched (robots) | Direction: **medium-high**. Exact math: **low** | `forever_group_base="own_level"` (alt `"vanilla_max"`) |
| F6 | The split still uses `group_rate × L_i / sum(L)` | No source; this is the minimal change from vanilla | **low** | `forever_group_split="level_proportional"` (alt `"even"` = rate/n) |
| F7 | Gray/trivial thresholds, ZD, the elite multiplier and the group bonus table are unchanged from vanilla | No Forever source gives different numbers | **medium** | — |
| F8 | Not modeled: a reported open-world reduction of 4–20% for *green* mobs (Reddit, cited by Icy Veins; Blizzard dev Zirene said lower XP is "intended" because of food XP buffs). It has no formula | Icy Veins, 2026-10-05 | **unknown** | not implemented |
| F9 | Level cap 60. Members at 60 get 0 XP. Vectors also include `expected_xp_uncapped` | `Player::GiveXP` | **high** | `apply_level_cap=True` |

Because the 1–60 trivial ranges never exceed 12 levels, any mob more than 12 levels below a player is already gray to them. F2 is therefore a no-op solo, and in groups it only affects members who are lower than the top member.

## 5. Test vectors (`test_vectors.json`)

The file has 3000 vectors. Each vector has: `member_levels`, `mob_level`, `elite`, `in_dungeon`, `expected_xp` (Forever defaults), `gets_xp`, `expected_xp_uncapped`, `gets_xp_uncapped`, `vanilla_xp`, `colors`, `trivial` and `forever_nullified`.

Tags:
- Required named cases, each with elite and normal mobs, in dungeons and the open world: `solo29`, `solo22`, `p18x4_31`, `p33_21_21_20_19`, `p38_34_31`, `p60_52x4`, `solo45`, `p30x5`
- `solo_edge`: levels 1–60 at the gray, ZD, +4 and +5 boundaries
- `rule12_edge` / `rule12_edge_ow`: gaps of 11, 12 and 13
- `random`: random parties

Assumptions: all members are alive and in range, there is no rested XP, and `ExperienceMultiplier` is 1.

## 6. Gray level and ZD, levels 1–60
| Lvl | Gray ≤ (XP, client table) | cmangos GetGrayLevel | ZD | Lvl | Gray ≤ | GetGrayLevel | ZD |
|---|---|---|---|---|---|---|---|
| 1 | 0 | 0 | 5 | 31 | 23 | 23 | 12 |
| 2 | 0 | 0 | 5 | 32 | 24 | 24 | 12 |
| 3 | 0 | 0 | 5 | 33 | 25 | 25 | 12 |
| 4 | 0 | 0 | 5 | 34 | 26 | 26 | 12 |
| 5 | 0 | 0 | 5 | 35 | 27 | 27 | 12 |
| 6 | 1 | 1 | 5 | 36 | 28 | 28 | 12 |
| 7 | 2 | 2 | 5 | 37 | 29 | 29 | 12 |
| 8 | 3 | 3 | 6 | 38 | 30 | 30 | 12 |
| 9 | 4 | 4 | 6 | 39 | 31 | 31 | 12 |
| 10 | 4 | 4 | 7 | 40 | 31 | 31 | 13 |
| 11 | 5 | 5 | 7 | 41 | 32 | 32 | 13 |
| 12 | 6 | 6 | 8 | 42 | 33 | 33 | 13 |
| 13 | 7 | 7 | 8 | 43 | 34 | 34 | 13 |
| 14 | 8 | 8 | 8 | 44 | 35 | 35 | 13 |
| 15 | 9 | 9 | 8 | 45 | 35 | 35 | 14 |
| 16 | 10 | 10 | 9 | 46 | 36 | 36 | 14 |
| 17 | 11 | 11 | 9 | 47 | 37 | 37 | 14 |
| 18 | 12 | 12 | 9 | 48 | 38 | 38 | 14 |
| 19 | 13 | 13 | 9 | 49 | 39 | 39 | 14 |
| 20 | 13 | 13 | 11 | 50 | 39 | 39 | 15 |
| 21 | 14 | 14 | 11 | 51 | 40 | 40 | 15 |
| 22 | 15 | 15 | 11 | 52 | 41 | 41 | 15 |
| 23 | 16 | 16 | 11 | 53 | 42 | 42 | 15 |
| 24 | 17 | 17 | 11 | 54 | 43 | 43 | 15 |
| 25 | 18 | 18 | 11 | 55 | 43 | 43 | 16 |
| 26 | 19 | 19 | 11 | 56 | 44 | 44 | 16 |
| 27 | 20 | 20 | 11 | 57 | 45 | 45 | 16 |
| 28 | 21 | 21 | 11 | 58 | 46 | 46 | 16 |
| 29 | 22 | 22 | 11 | 59 | 47 | 47 | 16 |
| 30 | 22 | 22 | 12 | 60 | 47 | 51 | 17 |
