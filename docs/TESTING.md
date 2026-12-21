# Greyed Out: testing

## Automated tests (run before every release)

Lua 5.1, luacheck and Python 3 (for the reference model). From the repo root:

```
luacheck .
lua5.1 tests/test_calc.lua          # rules, verdicts, recommender, data
lua5.1 tests/test_oracle.lua        # differential test against the reference model (~35 s)
lua5.1 tests/test_regressions.lua   # named regressions + player reports
lua5.1 tests/test_audit.lua         # maths audit repros
lua5.1 tests/test_ui_audit.lua      # UI/Core audit repros (mock client)
lua5.1 tests/test_wow_load.lua      # whole addon in a mock 1.60.1 client
```

Results for v0.2.0:

| Suite | What it checks | Result |
|---|---|---|
| `test_calc.lua` | Grey table at every level, the 12-level rule, reasons, float rounding, XP worked examples, per-member verdicts, recommender, data well-formedness, IDs and localized names, wing hints | 38 / 38 |
| `test_oracle.lua`, vectors | Every one of the 3,000 vectors in `tests/fixtures/oracle_vectors.json` (8,382 member results): gets-XP and XP **exact**, uncapped XP, grey flags | 3,000 / 3,000, 0 mismatches |
| `test_oracle.lua`, sweep | `tools/oracle/sweep.py` streams the reference model's answer for every solo level 1–60, every pair of levels, and 4,000 random 3–5 player parties, each against mob levels 1–63, elite and normal, dungeon and open world: **1,484,280 cases, 4,961,880 member results** | 0 mismatches |
| `test_regressions.lua` | The 8 named regressions (solo 29 RFC, solo 22 RFC, 18×4+31 DM, 33/21/21/20/19 DM, 38/34/31 vs 29–30 elites, 60/52×4 BRD, solo 45 RFD, 30×5 SFK), a ding mid-run, the reliable player report (#1) replayed under the rule of its day, and 4 plausible reports | 15 / 15 |
| `test_audit.lua` | All 27 repros from the maths audit | 27 / 27 |
| `test_ui_audit.lua` | All 17 repros from the UI/Core audit, plus 10 regressions for the independent audit of v0.2.0 (`research/verify/VERDICT.md`): no rounded-up 0%, no red rows, plain "no dungeon" fallback, raid/hidden-panel/cache skips, unknown levels block green, elite tooltip estimate, "mob types" wording, level-60 wording, tie naming, unknown-boss note | 27 / 27 |
| `test_wow_load.lua` | Loads every file in TOC order in a mock client limited to the real 1.60.1 widget API; login, grouping, instances, combat, secret values, sharing, commands, settings, `/reload` | 28 / 28 |
| `luacheck .` | Lint | 0 warnings |
| `research/verify/diff_test.py` (auditor's own differential test, seed 777123) | Shipped `Rules.lua` vs the reference model: solo, every ordered pair and 20,000 random 3–5 parties, dungeon and world, 5.96M cases / 22M member results | 0 mismatches |

**Reference model.** `tools/oracle/xp_oracle.py` was written independently, as a line-by-line port of the vanilla server source (cmangos-classic, commit `e3e1c68`) plus Blizzard's Forever hotfixes, without reading the addon. See `tools/oracle/ORACLE.md`.

**Adapted audit tests.** The audit repros were copied from the research folder with their loaders pointed at `tests/`. Five of them hard-coded the old *estimated* mob bands (Deadmines 15–23, RFC 10–18). With real NPC levels (Deadmines 16–21, RFC 13–16) their expected numbers change, so A5, B4, C1, D5 and UI-1d now compute or state the expectation from the real data with the same rule. What each test checks is unchanged; the comments in each test give the old and new numbers.

**Ground truth.** `tools/data/ground_truth.json` has 25 player reports. Only one is rated reliable (#1, Nov 14: 31/34/38 got 0 XP from level 29–30 elites). It was made under the Nov 13 "trivial to anyone" rule and is replayed under that rule. No reports exist yet under the current 12-level rule.

# In-game test plan

The code is linted and tested outside the game, but this version has not been run in the client yet. Work through this list on a Forever realm. Each step says what you should see. If something differs, note what you did, what you saw, and the output of `/greyed where`.

Before you start:

- Install as described in README.md, log in and type `/console scriptErrors 1` so Lua errors pop up.
- Set **Options → AddOns → Greyed Out → Group XP cut-off** to 12 (the default).

## 1. Solo

1. Log in without a group. Type `/greyed`.
   - The panel opens with the title "Greyed Out", a dungeon dropdown, your name in your class colour with your level, and "You are not in a group."
   - Pick a dungeon well below you (for example Ragefire Chasm at level 29). The verdict is red: "No XP: every mob here is grey to you", and your row says "no XP (too high: grey to you)".
   - Pick a dungeon around your level. Your row shows "~NN XP (~NN elite), every mob" or a share of mob types.
   - With no dungeon picked, the verdict says "Pick a dungeon to see a verdict."
   - The "Best dungeons" list shows dungeons around your level. Hover over a row to see a tooltip with the range, zone and access notes. Click a row and the dropdown and verdict switch to that dungeon.
2. Type `/greyed check deadmines`, then `/greyed check sm gy`, `/greyed check ubrs` and `/greyed check zzz`.
   - Each of the first three prints a coloured verdict and detail lines. `zzz` prints "No dungeon matches".
3. Drag the panel somewhere, `/reload`, and check that it reopens in the same place. Then type `/greyed reset` and check that it moves back to the centre.
4. Check that the minimap button and the minimap addon-menu entry both toggle the panel on left-click and open the settings on right-click.
5. Make sure no chat message was sent at any point.

## 2. A party at the same level

1. Group with 1–4 players within about 3 levels of you (they don't need the addon).
   - The panel opens by itself (the "Show the panel when joining a group" setting).
   - All members are listed with class colours and levels, and the top right says "Levels X-Y (spread N)".
2. Pick a dungeon that matches your level.
   - The verdict reads, in green, "All good: everyone gets XP from every mob", and every member row shows "~NN XP (~NN elite), every mob".
   - The detail line says "Mobs A-B. Full XP while the highest level is C or lower."
   - Kill a few mobs and compare the XP you get with the "~" estimate. It should be in the right ballpark (rested XP doubles it). **Please report real numbers**: party levels, mob level, elite or not, XP gained. They help pin down Forever's exact formula.
3. Have someone log off: their name gets "(offline)". When they log back in, the tag goes away.

## 3. A party with one high-level member

1. Group with someone 13 or more levels above the bottom of a dungeon's range. For example, a level 31 with level 18s, and pick The Deadmines (mobs 16–21).
   - The verdict turns yellow. The 31's row says "no XP (too high: grey to them)"; the 18s' rows show "~22 XP (~54 elite), 67% of mob types".
   - A detail line names the member: "Mobs 18 and below are 13+ levels below Thalor (31): nobody gets XP from them."
2. Pick a dungeon that is entirely 13 or more levels below that member, for example Ragefire Chasm with a level 40 in the party.
   - The verdict turns red: "No XP for anyone: the mobs are 13+ levels below <name> (40)".
3. Check the boundary. With the highest member exactly 12 levels above a mob, that mob still counts as giving XP. One level more and it doesn't.
4. If anyone levels up while the panel is open, their level and the verdict update within about a second.

## 4. Entering an instance

1. Zone into a dungeon with the dropdown on "Auto".
   - The dropdown reads "Auto: <dungeon> (min-max)" and the verdict is for that dungeon.
   - For a wing (Scarlet Monastery, Dire Maul, Stratholme, Blackrock Spire, Maraudon): at first the dropdown shows the wing that best fits the group, and a detail line asks you to pick yours. Mouse over a mob or walk into a named area; the right wing should be picked by itself. Picking the wing by hand also teaches the addon that area.
2. Type `/greyed where`. Note the instance name, ID and subzone it prints, especially inside wings. Please report subzone names per wing (and in non-English clients), since those are not verified yet.
3. Pick a different dungeon by hand, `/reload` inside the instance, and check that your pick is kept. Leave, enter a *different* dungeon, and check that the pick goes back to auto-detect.

## 5. Mob tooltips

Out of combat, inside a dungeon, in a group:

1. Mouse over a hostile mob that is 13 or more levels below your highest member.
   - The tooltip gets a grey line: "No XP for group: <name> is 13+ levels above".
2. Mouse over a mob that is grey to one member but within 12 levels of the highest. The line names who misses out: "No XP for <name> (grey) (you: ~NN XP)".
3. Mouse over a mob that gives everyone XP. There's no extra line.
4. Solo in a dungeon, mouse over a grey mob: "No XP: grey to you".
5. Mouse over friendly NPCs and players. There's no extra line.
6. Outside dungeons (open world) there's never an extra line.

In combat:

5. Pull a mob and mouse over mobs while fighting.
   - No extra line appears, and **no Lua errors** happen (this checks the secret-value handling).
   - The panel shows "Paused in combat" and Share is greyed out.
6. After combat, the panel updates again within about a second.

## 6. Share button

1. In a party, out of combat, click **Share**.
   - Exactly one line appears in party chat, for example: `Greyed Out: The Deadmines (18-23) - XP by level: 31: none (grey), 18 x4: 67% of mob types.`
   - It lists levels and **no player names**.
2. Click it during combat. Nothing is posted: the button is disabled, or a chat-frame note explains why.
3. Solo, click Share. Nothing is posted, and a local message explains why.
4. Inside an instance during a boss encounter, nothing is posted. Expect "Chat is restricted right now…".

## 7. /reload

1. With the panel open, a dungeon picked and the settings changed, type `/reload`.
   - The panel comes back in the same place, at the same scale, with the same pick and settings.
2. Close the panel and `/reload`. It stays closed.

## 8. Changing the threshold setting

1. Set up a party with a group-gap loss (see step 3.1).
2. In **Options → AddOns → Greyed Out**, raise **Group XP cut-off** to 20.
   - The group-gap detail line and the "group gap" reasons go away. Members for whom mobs are grey still lose them (that's the personal rule, which the setting doesn't change).
3. Lower it to 5.
   - More of the dungeon turns grey, and the tooltip line reads "… is 6+ levels above".
4. Set it back to 12.

## 9. Other settings

- **Show the mob tooltip line** off: the line no longer appears.
- **Lock the panel** on: the panel can't be dragged.
- **Panel scale**: the panel resizes right away.
- **Show the minimap button** off: the button is hidden, but the addon-menu entry stays.
- **Show the panel when joining a group** off: joining a party doesn't open the panel.

## 10. Hardcore (from Feb 4, 2027)

On a Hardcore character, in a group with someone below 60, the panel adds "Hardcore: dungeons below 60 have a 24-hour lockout." With a 60 and a player below 60 together, it also adds the note about level 60s not entering lower dungeons.
