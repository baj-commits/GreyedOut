# How Greyed Out does the maths

This page explains, in plain English, how Greyed Out decides whether you and your party get kill XP in a WoW: Forever dungeon, and roughly how much. Everything here lives in one file, `Rules.lua`, in one function, `Rules.MemberGetsXP`. The panel, the dungeon list, the mob tooltip and the Share line all ask that function, so they always agree.

Sources for every number are in [DATA_SOURCES.md](DATA_SOURCES.md).

## 1. Who gets XP from a mob

Greyed Out checks every party member against every mob, one at a time. A member gets **no** kill XP from a mob if any of these is true:

| Rule | When it zeroes a kill | What the addon calls it |
|---|---|---|
| **Level cap** | The member is level 60. | "level 60" |
| **Personal grey rule** | The mob is at or below the member's **grey level** (it shows grey for them). This applies solo and in a group, to each member on their own. | "too high: grey to you / to them" |
| **Forever 12-level rule** | Inside a 5-player dungeon, the **highest** member in the party is **more than 12** levels above the mob. Then nobody gets XP from it. | "group gap" |

If none of these applies, the member gets XP from that mob.

A few points that matter:

- **Every mob is checked on its own.** In one dungeon you can get XP from the bosses but not from the trash.
- **Your current level counts.** Ding in the middle of a run and the lowest mobs may turn grey for you at once.
- **The 12-level rule is strict.** A gap of exactly 12 still gives XP. A gap of 13 gives none. (Blizzard: "more than 12 levels above".)
- **Grey always comes first for the high member.** For every level from 1 to 60, a mob 13 levels below you is already grey to you. So the 12-level rule only ever takes XP away from the *lower* members. The member who triggers it has already lost that mob to their own grey level.
- **When several rules apply, the addon names the most personal one.** The result (0 XP) is the same whichever rule you name, but "grey to you" tells you more than "group gap" when you are the one who's too high.

### Grey levels

A mob is grey for you when `your level − mob level` is more than your level's *trivial range*. The table is the game client's own (it's the same one the client uses to colour mobs grey):

| Your level | 1–9 | 10–19 | 20–29 | 30–39 | 40–44 | 45–49 | 50–54 | 55–59 | 60 |
|---|---|---|---|---|---|---|---|---|---|
| Trivial range | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 |

So your grey level is `your level − range − 1`. Examples: 22 → 15, 29 → 22, 30 → 22, 40 → 31, 45 → 35, 52 → 41, 60 → **47**. (Some websites say 51 at level 60. That is the Burning Crusade value; the Forever client uses 47.)

For **your own** character, Greyed Out also reads the value your client actually uses (`UnitQuestTrivialLevelRange`). It uses that value only if it is within 2 levels of the table. In the mob tooltip it also asks the client whether that exact mob shows grey for you. Other party members always use the table.

## 2. How much XP (estimates, always shown with "~")

These numbers are **estimates**. Blizzard has not published Forever's exact formula. They are close enough to compare dungeons and to see who is being short-changed.

1. **Base XP** for a mob at your level: `45 + 5 × your level`.
2. **Mob level adjustment:**
   - Higher mob: +5% per level above you, up to +20% (4 levels).
   - Lower mob (not grey): `× (1 − levels below you ÷ ZD)`, where ZD is 5 at low level and rises to 17 at 60 (11 for levels 20–29, 12 for 30–39, 15 for 50–54).
3. **Elite:** × 2.5 in a 5-player dungeon. This is the value the vanilla server emulator uses. Blizzard has not confirmed it, so treat elite numbers as rougher still.
4. **Forever dungeon multiplier:** × **0.60**. Blizzard (Kaivax, Nov 10, 2026) said the Nov 8 hotfix "took dungeon kill XP from 40% of the values in Classic Era to 60%". This is one constant, `Rules.DUNGEON_KILL_MULTIPLIER`.
5. **Party split:** each member gets `party bonus × your level ÷ (sum of the party's levels)`. Party bonus: 1.0 for 2, 1.166 for 3, 1.3 for 4, 1.4 for 5. Members who get nothing still count in the sum.
6. **Rested XP** is not shown. It doubles a kill while your rested bar lasts.

The addon copies the vanilla server's rounding and 32-bit float maths. That's why its numbers match the independent reference model exactly (see "How we know it's right" below).

Forever changed one thing in October 2026: each member's XP is worked out from **their own level**, not from the highest member's ("only the individual's level matters"). Greyed Out follows that.

## 3. From mobs to a dungeon verdict

Each dungeon has a list of its real NPCs with their levels (from Wowhead's Forever database, or warcraft.wiki.gg for the 9 new dungeons). Spawn counts aren't published, so **each NPC type counts once**. An NPC that spawns at levels 13–15 counts one third at each level. "40% of mob types" means 40% of the dungeon's NPC types, weighted that way. The addon always says "mob types" so nobody reads it as "40% of kills".

For each member, Greyed Out works out:

- the **share** of the dungeon's mobs that give them XP,
- **why** they lose the rest (grey to them, group gap, level 60),
- **~XP per kill**, normal and elite, averaged over the mobs that pay them.

Then the verdict:

| Colour | Meaning |
|---|---|
| 🟢 green | Everyone who can still level gets XP from **every** mob. |
| 🟡 yellow | Someone gets XP from only part of the dungeon, or someone gets none while others do. Also used when everyone visible gets everything but a member's level is still unknown: an unknown member could be anyone. |
| 🔴 red | Nobody gets meaningful XP (every member gets XP from less than 5% of the mob types, for example only one boss). |

Level-60 members are listed ("no XP, level 60") but don't turn a dungeon yellow, because they can't get kill XP anywhere.

**Best dungeons for this group** only lists dungeons where *every* member who can still level gets at least some XP. It never lists a red dungeon and shows at most 10. It ranks them by the worst-off member's share, then the average share, then how well the dungeon's level range fits the group. The percentage on each row is the worst-off member's share of mob types, and 0 is never rounded up. When no dungeon gives everyone XP, the list says "No dungeon gives everyone XP with this group" and shows, for the closest fits, which levels get nothing.

"**Full XP while the highest level is N or lower**" is the highest party level at which nobody loses a single mob of that dungeon: not to the 12-level rule, and not to their own grey level.

**Wings.** Scarlet Monastery, Dire Maul, Maraudon, Blackrock Spire and Stratholme each share one instance ID on Forever, so the game doesn't say which wing you are in. Greyed Out tries the area name, NPCs you mouse over and bosses you kill. Until it knows, it shows the wing that suits your group best and asks you to pick yours.

## 4. Worked examples

All mob levels are the real Forever NPC levels. XP is per kill, before rested.

**Solo level 29 in Ragefire Chasm → 🔴 no XP.** RFC's mobs are 13–16. Your grey level at 29 is 22, so every mob is grey to you. (0.1.0 said "Partial", because it only checked the 12-level rule against a guessed 10–18 range.)

**Solo level 22 in Ragefire Chasm → 🟡 bosses only.** Grey level 22 → 15. The trash (13–15) is grey. The four level-16 bosses pay about **42 XP** (normal) or **~106 XP** (elite): `(45 + 5×22) × (1 − 6/11) × 2.5 × 0.6 ≈ 106`.

**18/18/18/18/31 in The Deadmines → 🟡.** Mobs are 16–21.
- The 31 (grey level 23) gets **nothing**: every mob is grey to them.
- 31 − 18 = 13, so mobs 16–18 give **nobody** XP (group gap).
- The 18s get XP from mobs 19–21 (about 67% of the mob types): ~21–23 XP each per normal kill, ~52–57 per elite.

**33/21/21/20/19 in The Deadmines → 🔴 almost no XP.** The 33 is more than 12 levels above mobs 16–20, so nobody gets XP from those. Only the level-21 bosses pay: about 23/23/22/21 XP (normal) or 58/58/56/54 (elite) to the 21/21/20/19. The 33 gets nothing (all grey).

**38/34/31 against level 29–30 elites.**
- Today: the 38 gets nothing (grey level 30). The gap is only 8–9, so the 12-level rule doesn't fire. The 34 gets ~72–83 XP and the 31 ~88–97 XP per elite.
- On Nov 13–14, 2026 (the "trivial to anyone" hotfix), all three got 0. That matches the forum report "we are getting 0 XP killing lvl 29-30 elite mobs".

**60/52/52/52/52 in Blackrock Depths → 🟢.** Mobs are 48–59. The highest gap is 60 − 48 = 12, so the 12-level rule never fires. Grey level at 52 is 41. Each 52 gets ~36 XP (level 48 mob) to ~60 XP (level 56+ mob) per normal kill, and ~91–149 per elite. The 60 gets nothing (level cap), but still counts in the party split.

**Solo level 45 in Razorfen Downs → 🟡.** Grey level 35, so the level 34–35 trash is grey (about 22% of the mob types). The rest (36–42) pay ~58–127 XP (normal) or ~145–318 (elite).

**Five level 30s in Shadowfang Keep → 🟡.** Grey level 22. Mobs 18–22 are grey to all five because of the **personal** rule, not the group rule (30 − 18 = 12 is fine). Mobs 23–26 pay ~14–22 XP per member per normal kill (~34–55 elite).

## 5. Things nobody has confirmed (and what the addon assumes)

| Question | Assumption | Effect if wrong |
|---|---|---|
| Does the 12-level rule look at offline members or members outside the instance? | Yes: everyone in the party counts (the safe choice). The panel says so when an offline member is the cause. | The verdict is too pessimistic while someone is offline. |
| Exact Forever party split | The vanilla split, from each member's own level. | XP amounts only. Never changes who gets XP. |
| Elite multiplier in dungeons | × 2.5 (emulator). | Elite amounts only. |
| Lower-level mob XP | Vanilla formula. Players report Forever pays 4–20% less for green mobs. | Amounts may be a bit high. |
| Mob spawn counts | Each NPC type counts once. | Percentages are per NPC type, not per kill. |
| Open world | The 12-level rule is off (Blizzard only described dungeons). An option exists for "nobody gets XP if the mob is grey to the highest member", based on one player report. | The tooltip line only shows inside dungeons anyway. |

## 6. How we know it's right

- An **independent reference model** (`tools/oracle/xp_oracle.py`) was written from the vanilla server source (cmangos) and Blizzard's Forever hotfix notes, without looking at the addon. The addon matches it **exactly** (who gets XP and the XP numbers) on 3,000 hand-picked cases and on an exhaustive sweep of about 1.5 million: every solo level 1–60, every pair of levels, and 4,000 random 3–5 player parties, each against every mob level 1–63, elite and normal, dungeon and open world.
- Named regressions (above) and real player reports are tests too. See [TESTING.md](TESTING.md).
