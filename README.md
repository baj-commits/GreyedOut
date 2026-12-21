## Greyed Out
**Know before you go: is your group about to get greyed out?**

In WoW Forever, dungeon kill XP has two catches:
- **Grey mobs give you nothing.** If a mob is grey to you, you get no XP from it.
- **One high-level player can cancel XP for everyone.** If anyone in the party is more than 12 levels above a mob, nobody gets XP from it.

Greyed Out checks both rules for every player and every mob, so you know before you zone in, not halfway through the run.

### What it shows
**Party panel**
- Every party member with their level, about how much XP they get per kill (normal and elite), and from how much of the dungeon
- The reason when someone gets nothing: *grey to them*, *group gap* or *level 60*
- A clear verdict for the dungeon you're in or pick:
  - 🟢 everyone gets XP from every mob
  - 🟡 someone misses out on part of it
  - 🔴 nobody gets meaningful XP

**Best dungeons for this group**
- Ranked by what the worst-off player actually gets
- Never suggests a dungeon where someone gets 0 XP
- If nothing works for the whole group, it says so and shows who's blocking it

**Mob tooltips**
- Inside a dungeon, mobs that give no XP are marked: *No XP: grey to you*, or the name of who's cancelling it

**Share, politely**
- One click posts a short summary to party chat. It lists levels, not names, so nobody gets blamed, and it only posts when you click.

### Covers every dungeon
- All 28 WoW Forever dungeons, including the 9 new ones (Hall of Thanes, Ruins of Lordaeron, Excavation Site, City of Dalaran, Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, Shaper's Terrace)
- Real mob levels for every dungeon and wing (834 mob types)
- Wings are handled separately: Scarlet Monastery, Dire Maul, Maraudon, Blackrock Spire, Stratholme
- Detects your dungeon automatically on English, German, French, Spanish, Portuguese, Russian, Korean and Chinese clients

### Plays by the rules
- Works with only you having it installed
- Never posts, whispers, invites or kicks on its own
- Does nothing in combat
- Looks like part of the default UI

### Commands
- `/greyed` opens the panel
- `/greyed check <dungeon>` gives a quick verdict, e.g. `/greyed check rfc`
- `/greyed config` opens settings (also under Options → AddOns)

### How accurate is it?
Who gets XP and who doesn't follows Blizzard's published rules. It was tested against an independent model of the game's XP maths on over 1.4 million party and mob combinations, with zero mismatches. XP *amounts* are marked "~", because Blizzard hasn't published every detail of Forever's party split. A few bosses in the new dungeons have no published level yet; the addon says so instead of guessing.

Spot a wrong number? Open an issue on GitHub with your party's levels, the dungeon and what the addon said.

*AI disclosure: Greyed Out is built with the help of AI (Anthropic's Claude) under my direction. It's free and open source, so anyone can check the code on GitHub.*
