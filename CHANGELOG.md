# Changelog

## 0.1.0 (2026-12-21)

First release for World of Warcraft: Forever 1.60.1 (Interface 16001, 16002).

- Group XP panel: party members with class colours and levels, level spread, and a green, yellow or red verdict for the chosen or current dungeon that names the member who triggers it.
- Dungeon picker covering all 28 Forever dungeons (13–60, including the 9 new ones) and their wings. It detects the dungeon you are in.
- "Best dungeons for this group" list, ranked by the share of mobs that still give everyone XP.
- Mob tooltip line inside dungeons, out of combat only: "No XP for group: <name> is 13+ levels above".
- Share button that posts one neutral line (levels, no names) to party or instance chat. It only posts when you click it.
- Settings page (Options → AddOns): group XP cut-off (default 12, "more than"), tooltip line, auto-show on joining a group, lock, scale, minimap button.
- Slash commands: `/greyed`, `/greyed check <dungeon>`, `/greyed config`, `/greyed reset`, `/greyed where`, `/greyed share`.
- Hardcore reminders (24-hour lockout below 60; level 60s can't enter lower dungeons with players below 60).
- Reads the client's own grey-level value for your level and uses it in place of the formula.
- All mob level bands are estimates and are labelled as such.
