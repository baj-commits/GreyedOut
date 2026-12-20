# Greyed Out: in-game test plan

The code is linted and unit-tested outside the game, but nobody has run it in the client yet. Work through this list on a Forever realm. Each step says what you should see. If something differs, note what you did, what you saw, and the output of `/greyed where`.

Before you start:

- Install as described in [README.md](../README.md), log in and type `/console scriptErrors 1` so Lua errors pop up.
- Set **Options → AddOns → Greyed Out → Group XP cut-off** to 12 (the default).

## 1. Solo

1. Log in without a group. Type `/greyed`.
   - The panel opens with the title "Greyed Out", a dungeon dropdown, your name in your class colour with your level, and "You are not in a group."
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
   - The verdict reads, in green, "All good: full XP for everyone".
   - The detail line says "Mobs A-B (estimate). Full XP while the highest level is C or lower."
3. Have someone log off: their name gets "(offline)". When they log back in, the tag goes away.

## 3. A party with one high-level member

1. Group with someone 13 or more levels above the bottom of a dungeon's range. For example, a level 33 with level 20s, and pick The Deadmines.
   - The verdict turns yellow: "Partial: NN% of mobs give no XP (estimate)".
   - A detail line names the member: "Thalor (33) out-levels the lowest mobs by more than 12."
2. Pick a dungeon that is entirely 13 or more levels below that member, for example Ragefire Chasm with a level 40 in the party.
   - The verdict turns red: "Greyed out: <name> (40) is too high for this dungeon".
3. Check the boundary. With the highest member exactly 12 levels above a mob, that mob still counts as giving XP. One level more and it doesn't.
4. If anyone levels up while the panel is open, their level and the verdict update within about a second.

## 4. Entering an instance

1. Zone into a dungeon with the dropdown on "Auto".
   - The dropdown reads "Auto: <dungeon> (min-max)" and the verdict is for that dungeon.
   - For a wing (Scarlet Monastery, Dire Maul, Stratholme, Blackrock Spire, Maraudon), the whole instance is picked. You can choose the wing from the dropdown.
2. Type `/greyed where`. Note the instance name and ID it prints, especially for the 9 new dungeons. Please report these IDs, since the data file doesn't have them yet.
3. Pick a different dungeon by hand, `/reload` inside the instance, and check that your pick is kept. Leave, enter a *different* dungeon, and check that the pick goes back to auto-detect.

## 5. Mob tooltips

Out of combat, inside a dungeon, in a group:

1. Mouse over a hostile mob that is 13 or more levels below your highest member.
   - The tooltip gets a grey line: "No XP for group: <name> is 13+ levels above".
2. Mouse over a mob within 12 levels of the highest member. There's no extra line.
3. Mouse over friendly NPCs and players. There's no extra line.
4. Outside dungeons (open world) there's never an extra line.

In combat:

5. Pull a mob and mouse over mobs while fighting.
   - No extra line appears, and **no Lua errors** happen (this checks the secret-value handling).
   - The panel shows "Paused in combat" and Share is greyed out.
6. After combat, the panel updates again within about a second.

## 6. Share button

1. In a party, out of combat, click **Share**.
   - Exactly one line appears in party chat, for example: `Greyed Out: The Deadmines (18-23) - about 67% of mobs give no XP. Group levels 33, 21, 21, 20, 19. Mob levels are estimated.`
   - It lists levels and **no player names**.
2. Click it during combat. Nothing is posted: the button is disabled, or a chat-frame note explains why.
3. Solo, click Share. Nothing is posted, and a local message explains why.
4. Inside an instance during a boss encounter, nothing is posted. Expect "Chat is restricted right now…".

## 7. /reload

1. With the panel open, a dungeon picked and the settings changed, type `/reload`.
   - The panel comes back in the same place, at the same scale, with the same pick and settings.
2. Close the panel and `/reload`. It stays closed.

## 8. Changing the threshold setting

1. Set up a party with a "Partial" verdict (see step 3.1).
2. In **Options → AddOns → Greyed Out**, raise **Group XP cut-off** to 20.
   - The verdict turns "All good" and the tooltip line goes away for those mobs.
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
