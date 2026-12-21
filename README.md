# Greyed Out — created by Baj

**Know before you go: is your group about to get greyed out?**

Greyed Out is a small addon for **World of Warcraft: Forever** (patch 1.60.1). Two rules decide whether you get kill XP in a dungeon: a mob that is **grey to you** gives *you* nothing, and since the November 2026 hotfixes a mob gives **no kill XP to anyone in the party** when the highest member is more than 12 levels above it. Greyed Out shows, before you zone in, what **each member** will get, who or what is costing XP, and which dungeons still give everyone XP.

It works when only you have it installed. It sends no addon messages, never posts to chat unless you click **Share**, and does nothing in combat.

## Download

Get the latest `GreyedOut-vX.Y.Z.zip` from the [Releases page](https://github.com/baj-commits/GreyedOut/releases/latest), then follow [Install](#install).

## Features

- **Group XP panel.** Lists every party member with class colour and level, and **what each of them gets**: about how much XP per kill (normal and elite) and from how much of the dungeon, or why they get nothing ("too high: grey to them", "group gap", "level 60"). A verdict line covers the chosen or current dungeon:
  - green *All good: everyone gets XP from every mob*
  - yellow *Partial: only 67% of mob types give Bram XP*, or *Partial: no XP for Thalor here (too high: grey to them)*
  - red *No XP: every mob here is grey to you* or *No XP for anyone: the mobs are 13+ levels below Thalor (52)*

  Below the verdict, detail lines name who triggers the 12-level rule, give the real mob levels, and the highest party level that still gets XP from every mob.
- **Dungeon picker.** Covers all 28 Forever dungeons from level 13 to 60, including the 9 new ones, plus their wings (Scarlet Monastery, Maraudon, Blackrock Spire, Dire Maul, Stratholme). Inside a dungeon the picker detects it on its own, in any client language. Wings share one instance on Forever, so the addon recognises the wing from the area name, the mobs you mouse over or the bosses you kill; until then it shows the best wing for your group and asks you to pick yours.
- **Best dungeons for this group.** Never lists a dungeon that would give a party member nothing. Never lists a red (no meaningful XP) dungeon, and shows at most 10. Ranks dungeons by the share of mob types the worst-off member still gets XP from, then the average, then how well the dungeon fits the group's median level. If no dungeon gives everyone XP, it says so plainly and shows who gets nothing in the closest fits. Hover over a row to see each member's result, the zone and access notes (attunements, underwater entrance, other faction's territory). Click a row to select it.
- **Mob tooltip line.** Inside a dungeon, out of combat, solo or grouped, a hostile mob that would give you or a party member nothing gets an extra line: *No XP for group: Thalor is 13+ levels above*, *No XP: grey to you*, or *No XP for Thalor (grey) (you: ~23 XP)*.
- **Share button.** Posts one neutral line to party chat when you click it. It gives levels, not names, so nobody gets singled out. Example: `Greyed Out: The Deadmines (18-23) - XP by level: 31: none (grey), 18 x4: 67% of mob types.`
- **Hardcore aware.** On the Hardcore ruleset (from Feb 4, 2027) it reminds you about the 24-hour lockout below level 60, and that level 60s can't enter lower dungeons with players below 60.
- Native look: the panel is built only from Blizzard's own templates, fonts and difficulty colours. There's a minimap button with no libraries, and an entry in the minimap's addon menu.

## Install

1. Download `GreyedOut-v0.2.0.zip`.
2. Extract it so that you end up with `World of Warcraft/_forever_/Interface/AddOns/GreyedOut/GreyedOut_Forever.toc`.
3. Restart the game, or type `/reload`, and enable **Greyed Out** in the AddOns list.

The addon targets `## Interface: 16001, 16002` (live and test realm) and only loads in WoW Forever.

## Slash commands

| Command | What it does |
|---|---|
| `/greyed` | Show or hide the panel (also `/greyedout`) |
| `/greyed check <dungeon>` | Print the verdict for a dungeon. Takes names, abbreviations and wings: `deadmines`, `vc`, `rfc`, `sm gy`, `scarlet monastery library`, `dme`, `ubrs`, `shaper's terrace` |
| `/greyed config` | Open the settings page |
| `/greyed reset` | Reset the panel's position and scale |
| `/greyed where` | Show the current instance name, ID and subzone, the dungeon or wing it matched, and your grey level and where it came from (handy for bug reports) |
| `/greyed share` | Same as the Share button |

## Settings

These are under **Options → AddOns → Greyed Out**:

- **Group XP cut-off (levels)**: default **12** (1–20). A mob gives nobody XP when the highest member is *more than* this many levels above it. Change it only if Blizzard changes the rule.
- **Show the mob tooltip line**: on by default.
- **Show the panel when joining a group**: on by default.
- **Lock the panel**: stops the panel from being dragged.
- **Panel scale**: 60% to 160%.
- **Show the minimap button**: on by default.

Settings and the panel position are saved account-wide in `GreyedOutDB`. Nothing is stored per realm, because Forever has one mega-realm per ruleset and the realm APIs return empty values.

## How the maths works

The full explanation, with worked examples, is in **[docs/MATH.md](docs/MATH.md)**. In short, a party member gets **no** kill XP from a mob when:

1. **They are level 60.**
2. **The mob is grey to them** (personal grey rule, solo or grouped). Grey level = your level − your level's trivial range − 1, from the game client's own table: level 22 → 15, 30 → 22, 40 → 31, 50 → 39, 60 → 47.
3. **The highest member is more than 12 levels above the mob** (Forever's dungeon rule since Nov 14, 2026, as posted by Kaivax). A gap of 12 still gives XP; 13 doesn't. Quest XP isn't affected.

Each mob is checked on its own, with everyone's current level. For the high member, rule 2 always comes first: anything 13 levels below you is already grey to you. So rule 3 only ever costs the *lower* members.

**XP amounts** are estimates and always shown with "~": the vanilla kill XP formula from each member's own level, × 2.5 for elites in a dungeon, × **0.60** (Blizzard: dungeon kill XP is "60% of the values in Classic Era" since Nov 8), split between the party by level with the usual party bonus. Rested XP isn't included.

**Percentages** are of the dungeon's mob types: its real NPCs (Wowhead's Forever database and warcraft.wiki.gg), each NPC type counted once, because spawn counts aren't published.

**Verdicts** are per member: green when everyone who can still level gets XP from every mob, yellow when someone gets XP from only part of the dungeon or none, red when nobody gets meaningful XP.

Everything is decided in one function, `Rules.MemberGetsXP` in `Rules.lua`. It is tested against an independent reference model on about 1.5 million cases with zero mismatches (see [docs/TESTING.md](docs/TESTING.md)). If Blizzard changes the 12, change the setting (or `GROUP_THRESHOLD_DEFAULT`); if "more than" becomes "12 or more", change `GROUP_COMPARISON` to `"ge"`; if the 60% changes, change `DUNGEON_KILL_MULTIPLIER`.

## Known limits

- **XP amounts are estimates.** Blizzard hasn't published Forever's exact split or the dungeon elite multiplier. Who gets XP and who doesn't is the solid part. See [docs/MATH.md](docs/MATH.md) section 5.
- **Mob percentages count NPC types, not kills.** Spawn counts aren't published.
- **A few bosses of the newest dungeons have no published level** (10 in Blackmaw Hold, 7 in Shaper's Terrace, 2 in The Drowned City, 1 in Krol'dok). They are left out rather than guessed, and the panel says so for those dungeons.
- **Raids.** In a group of more than 5 the addon only shows the roster: the dungeon rules are for 5-player parties.
- **Unknown levels** stop a green verdict until the game sends them.
- **Wings.** Forever gives every wing of a dungeon the same instance ID. Recognising the wing uses English area and NPC names (and anything learned in game); otherwise pick your wing from the menu.
- **No addon communication.** Greyed Out reads levels with the normal unit APIs, so other players don't need it. It never sends hidden messages.
- **Nothing in combat.** In combat the panel pauses, the tooltip line is skipped, and Share is disabled. It all updates again when combat ends. Midnight-era secret values are checked with `issecretvalue` and skipped quietly.
- **Offline members are counted** for the 12-level rule. Blizzard hasn't said whether they count; to be safe, Greyed Out assumes they do and says so when an offline member is the cause.
- **Open world.** Blizzard has described the group rule for dungeons only, so the tooltip line only appears inside dungeons.
- The panel doesn't close with Escape. That would need a global frame name, and the addon keeps globals to `GreyedOutDB` and its slash commands.

## For developers

Copy or zip the `GreyedOut/` folder into `Interface/AddOns/`. Everything else in this repository is for development.

```
GreyedOut/                    addon folder (copy into Interface/AddOns/)
  GreyedOut_Forever.toc       TOC (Interface 16001, 16002)
  Locales/enUS.lua            ns.L strings
  Rules.lua                   Rules.MemberGetsXP: every XP rule + XP estimates (pure Lua)
  Data/Dungeons.lua           dungeons, real NPC levels, IDs, names, search (pure Lua; generated)
  Calc.lua                    per-member verdicts, tooltip check, recommender (pure Lua)
  Core.lua                    saved variables, roster, events, slash commands, share
  UI/Panel.lua                the panel
  UI/Tooltip.lua              mob tooltip line
  UI/Options.lua              Settings API page
  UI/Minimap.lua              minimap button + addon compartment entry
docs/MATH.md                  the XP model in plain English, with worked examples
docs/DATA_SOURCES.md          sources and what is verified
docs/TESTING.md               in-game test plan and test suites
tools/gen_dungeons.py         regenerates GreyedOut/Data/Dungeons.lua from tools/data/*.json
tools/oracle/                 independent reference model (Python) for the differential tests
tools/package.py              builds GreyedOut-vX.Y.Z.zip from GreyedOut/ only
tests/                        unit tests, oracle tests, regressions, mock WoW client
```

`GreyedOut/Rules.lua`, `GreyedOut/Calc.lua` and `GreyedOut/Data/Dungeons.lua` make no WoW API calls.

Run the checks (Lua 5.1 and luacheck):

```
luacheck .
lua5.1 tests/test_calc.lua
lua5.1 tests/test_oracle.lua        # needs python3 for the 1.5M-case sweep (~35 s)
lua5.1 tests/test_regressions.lua
lua5.1 tests/test_audit.lua
lua5.1 tests/test_ui_audit.lua
lua5.1 tests/test_wow_load.lua
python3 tools/package.py
```

`tests/test_wow_load.lua` loads every file in TOC order against a mock client. Widget methods are limited to the ones in the 1.60.1 API documentation (`tests/widget_methods.lua`). The test plays through login, grouping, instances, combat, secret values, sharing, slash commands, settings and `/reload`. The in-game checklist is in [docs/TESTING.md](docs/TESTING.md).

`tools/package.py` writes `GreyedOut-vX.Y.Z.zip` with only the `GreyedOut/` folder.

## License

MIT. See [LICENSE](LICENSE).
