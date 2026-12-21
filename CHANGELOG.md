# Changelog

## 0.2.0 (2026-12-22)

The maths release. Every number and verdict was rebuilt and checked against an independent model of the game's XP rules. If 0.1.0 told you a dungeon was fine and you got no XP, this is the fix.

**Verdicts you can trust**

- **Your own grey level now counts.** A mob that is grey to you gives *you* no XP, in a group or solo. 0.1.0 only looked at the 12-level group rule, so a solo level 29 in Ragefire Chasm was told "Partial" when every mob there gives them nothing. It now says *No XP: every mob here is grey to you*.
- **Each member gets their own result.** The panel shows, for every party member, roughly how much XP they get per kill (normal and elite) and from how much of the dungeon, or why they get nothing: "too high: grey to them", "group gap" or "level 60".
- **"All good" means all good.** Green now means everyone who can still level gets XP from every mob. Yellow means someone gets XP from only part of the dungeon, or none. Red means nobody gets meaningful XP. The old "full XP for everyone" text is gone, along with any wording that promised XP that doesn't exist.
- **Who to blame, and for what.** The member who triggers the 12-level rule is named only when it actually costs someone else XP, and the text uses the real gap ("13+ levels") whatever the threshold setting is.
- **"Full XP while the highest level is N or lower" is now true.** It used to ignore grey levels (and could say 67). It now honours both rules and the level cap.
- **Level 60s** are shown as "no XP (level 60)" and no longer turn a dungeon yellow for the people who are still levelling.
- **XP estimates.** About how much XP per kill each member gets, always marked "~". Based on Blizzard's statement that dungeon kills give 60% of Classic Era XP.

**Real mob levels**

- Every dungeon and wing now uses the real levels of its NPCs (Wowhead's Forever database, and warcraft.wiki.gg for the 9 new dungeons) instead of a guessed band. Ragefire Chasm is 13–16, not 10–18; The Deadmines 16–21; Excavation Site 26–31 (higher than its advertised range). The "(estimate)" labels are gone.
- Percentages say what they are: "% of mob types" (each kind of NPC counted once, because spawn counts aren't published).
- Dungeons where some bosses have no published level (Blackmaw Hold, Shaper's Terrace, The Drowned City, Krol'dok) say so.
- The verdict can now say "only the bosses give you XP".

**Best dungeons list**

- Never recommends a dungeon that is grey to someone in the party, and never lists a red one. At most 10 rows.
- Ranks by what the worst-off member actually gets, not by the group-rule share. A share of nothing is shown as 0%, never rounded up to "1%", and a partial share never shows as 100%.
- When no dungeon gives everyone XP, the list says so plainly ("No dungeon gives everyone XP with this group") and shows, for the closest fits, which levels get nothing, instead of pretending they fit.

**Mob tooltip**

- Uses both rules: a mob that is grey to you, or to a party member, gets a line (*No XP: grey to you*, *No XP for Thalor (grey) (you: ~23 XP)*). It also checks the colour your client gives the mob.
- The "(you: ~N XP)" estimate counts elite mobs as elite.
- Works solo inside a dungeon.
- No longer goes silent when the game hides the unit token (falls back to the mouseover).
- "??" (skull) mobs are understood: they are never grey.

**Finding your dungeon**

- Detects the dungeon by its real Forever instance ID, including the 9 new dungeons, and by its name in every client language (German, French, Spanish, Portuguese, Russian, Korean, Chinese).
- Winged dungeons (Scarlet Monastery, Dire Maul, Maraudon, Blackrock Spire, Stratholme) are no longer judged as one big level band. The addon recognises your wing from the area, the mobs you mouse over or the bosses you kill, and remembers it. Until then it shows the wing that suits your group and asks you to pick yours.

**Party and level changes**

- Levelling up mid-run updates everything at once, and your grey level is never stored under the wrong level after a ding.
- Members whose level the game hasn't sent yet are shown as "??". The verdict can't be green until their level is known, it says so ("1 member's level is unknown"), and the addon looks again a few seconds later.
- "Everyone is level 60" only shows when it's true. A solo 60 sees "you are level 60", and a 60 whose lower-level friends are offline sees "nobody online can still level".
- When several members lose the same XP, the verdict names you first, or says "the group" when everyone loses the same.
- An offline member who triggers the group rule is pointed out.
- In a raid, the panel always shows the highest members plus "+N more", and skips the dungeon maths (it's for 5-player parties). No more half-second hitches in 40-player raids.
- Much less work in general: results are reused while nothing changes, the dungeon list is only worked out while the panel is open, and the maths itself is about twice as fast.

**Saved settings**

- Settings from 0.1.0 carry over. Grey levels saved by 0.1.0 are thrown away and re-read from the game (some could have been saved under the wrong level), and anything implausible is rejected.
- Joining a group still opens the panel, but no longer makes it open at every later login.

**Other**

- `/greyed check` no longer changes what the panel shows.
- `/greyed where` also prints the subzone and where your grey level came from.
- The options page doesn't try to open in combat.
- The group cut-off setting goes from 1 to 20 (it accepted up to 30 before).
- New [docs/MATH.md](docs/MATH.md) explains the whole model with worked examples.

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
