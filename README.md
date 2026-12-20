# Greyed Out — created by Baj

**Know before you go: is your group about to get greyed out?**

Greyed Out is a small addon for **World of Warcraft: Forever** (patch 1.60.1). Since the November 2026 hotfixes, a dungeon mob gives **no kill XP to anyone in the party** when any member is more than 12 levels above it. Greyed Out shows, before you zone in, whether that will happen to your group, who triggers it, and which dungeons still give everyone XP.

It works when only you have it installed. It sends no addon messages, never posts to chat unless you click **Share**, and does nothing in combat.

## Download

Get the latest `GreyedOut-vX.Y.Z.zip` from the [Releases page](https://github.com/baj-commits/GreyedOut/releases/latest), then follow [Install](#install).

## Features

- **Group XP panel.** Lists every party member with class colour and level, and shows the group's level spread. A verdict line covers the chosen or current dungeon:
  - green *All good: full XP for everyone*
  - yellow *Partial: 38% of mobs give no XP*
  - red *Greyed out: Thalor (52) is too high for this dungeon*

  Below the verdict, a detail line gives the mob levels and the highest party level that still gets full XP. It also warns when a dungeon is mostly grey for one member under the normal personal grey rule.
- **Dungeon picker.** Covers all 28 Forever dungeons from level 13 to 60, including the 9 new ones, plus their wings (Scarlet Monastery, Maraudon, Blackrock Spire, Dire Maul, Stratholme). Inside a dungeon the picker detects it on its own.
- **Best dungeons for this group.** Ranks dungeons by the share of mobs that still give everyone XP, then by how much XP each member personally still gets, then by how well the dungeon fits the group's median level. Hover over a row to see the zone and access notes (attunements, underwater entrance, other faction's territory). Click a row to select it.
- **Mob tooltip line.** Inside a dungeon, out of combat, a hostile mob that would give your party nothing gets an extra line: *No XP for group: Thalor is 13+ levels above*.
- **Share button.** Posts one neutral line to party chat when you click it. It gives levels, not names, so nobody gets singled out. Example: `Greyed Out: The Deadmines (18-23) - about 67% of mobs give no XP. Group levels 33, 21, 21, 20, 19. Mob levels are estimated.`
- **Hardcore aware.** On the Hardcore ruleset (from Feb 4, 2027) it reminds you about the 24-hour lockout below level 60, and that level 60s can't enter lower dungeons with players below 60.
- Native look: the panel is built only from Blizzard's own templates, fonts and difficulty colours. There's a minimap button with no libraries, and an entry in the minimap's addon menu.

## Install

1. Download `GreyedOut-v0.1.0.zip`.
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
| `/greyed where` | Show the current instance name and ID, the dungeon it matched, and your grey level (handy for bug reports) |
| `/greyed share` | Same as the Share button |

## Settings

These are under **Options → AddOns → Greyed Out**:

- **Group XP cut-off (levels)**: default **12**. A mob gives nobody XP when any member is *more than* this many levels above it. Change it only if Blizzard changes the rule.
- **Show the mob tooltip line**: on by default.
- **Show the panel when joining a group**: on by default.
- **Lock the panel**: stops the panel from being dragged.
- **Panel scale**: 60% to 160%.
- **Show the minimap button**: on by default.

Settings and the panel position are saved account-wide in `GreyedOutDB`. Nothing is stored per realm, because Forever has one mega-realm per ruleset and the realm APIs return empty values.

## How the XP rule works

**Group rule (dungeon kills).** Blizzard's Nov 14 hotfix, as posted by Kaivax: "the XP nullification only kicks in when the high-level player is **more than 12** levels above the level of the enemies."

So for every mob, take the highest level in the party:

- `highest − mob ≤ 12`: everyone gets kill XP as usual.
- `highest − mob ≥ 13`: **no one** gets kill XP from that mob.

A group whose highest member is 33 gets nothing from mobs of level 20 or lower. Quest XP isn't affected.

**Personal grey rule (any kill).** A mob at or below your grey level gives *you* nothing, whatever the group does. Greyed Out uses the long-standing formula (level 30 → grey at 22, level 40 → 31, level 50 → 39). Once you log in, it switches to the exact value your client uses to colour mobs grey for your own level.

**Percentages.** A dungeon's mobs are treated as a level band (for example 15–23), with levels spread evenly across it. "38% of mobs give no XP" means 38% of that band is at or below the cut-off.

Both rules live in `Rules.lua`. If Blizzard changes the number, change the setting (or `GROUP_THRESHOLD_DEFAULT`). If it changes "more than" to "12 or more", change `GROUP_COMPARISON` from `"gt"` to `"ge"`.

## Known limits

- **Mob levels are estimates.** No verified per-mob level data exists yet for Forever dungeons, so each band is worked out from the dungeon's recommended range, and the UI says "estimate". See [docs/DATA_SOURCES.md](docs/DATA_SOURCES.md) for the rule and how to add exact data.
- **Level ranges differ between sites** (Wowhead and Icy Veins disagree on several). Wowhead's Forever guide is the main source.
- **No addon communication.** Greyed Out reads levels with the normal unit APIs, so other players don't need it. It never sends hidden messages.
- **Nothing in combat.** In combat the panel pauses, the tooltip line is skipped, and Share is disabled. It all updates again when combat ends. Midnight-era secret values are checked with `issecretvalue` and skipped quietly.
- **Offline members are counted.** Blizzard hasn't said whether a party member outside the instance counts. To be safe, Greyed Out counts them and marks them "(offline)".
- **Open world.** Blizzard has described the group rule for dungeons only, so the tooltip line only appears inside 5-player dungeons.
- **Instance detection** matches the English instance name, then falls back to instance IDs it has learned. On non-English clients, pick the dungeon from the dropdown.
- **Grey level at 60** is assumed to be 47, from the pre-TBC formula. Once you are level 60 in game, the client's own value replaces it.
- The panel doesn't close with Escape. That would need a global frame name, and the addon keeps globals to `GreyedOutDB` and its slash commands.

## For developers

Copy or zip the `GreyedOut/` folder into `Interface/AddOns/`. Everything else in this repository is for development.

```
GreyedOut/                    addon folder (copy into Interface/AddOns/)
  GreyedOut_Forever.toc       TOC (Interface 16001, 16002)
  Locales/enUS.lua            ns.L strings
  Rules.lua                   group rule + grey rule (pure Lua)
  Data/Dungeons.lua           dungeon table, search, instance matching (pure Lua; generated)
  Calc.lua                    verdicts, tooltip check, recommender (pure Lua)
  Core.lua                    saved variables, roster, events, slash commands, share
  UI/Panel.lua                the panel
  UI/Tooltip.lua              mob tooltip line
  UI/Options.lua              Settings API page
  UI/Minimap.lua              minimap button + addon compartment entry
docs/DATA_SOURCES.md          sources and what is verified
docs/TESTING.md               in-game test plan
tools/gen_dungeons.py         regenerates GreyedOut/Data/Dungeons.lua
tools/package.py              builds GreyedOut-vX.Y.Z.zip from GreyedOut/ only
tests/                        unit tests + mock WoW client
```

`GreyedOut/Rules.lua`, `GreyedOut/Calc.lua` and `GreyedOut/Data/Dungeons.lua` make no WoW API calls.

Run the checks (Lua 5.1 and luacheck):

```
luacheck .
lua5.1 tests/test_calc.lua
lua5.1 tests/test_wow_load.lua
python3 tools/package.py
```

`tests/test_wow_load.lua` loads every file in TOC order against a mock client. Widget methods are limited to the ones in the 1.60.1 API documentation (`tests/widget_methods.lua`). The test plays through login, grouping, instances, combat, secret values, sharing, slash commands, settings and `/reload`. The in-game checklist is in [docs/TESTING.md](docs/TESTING.md).

`tools/package.py` writes `GreyedOut-vX.Y.Z.zip` with only the `GreyedOut/` folder.

## License

MIT. See [LICENSE](LICENSE).
