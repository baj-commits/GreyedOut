# Greyed Out: data sources

Research date: 2026-12-21 (updated for v0.2.0 on 2026-12-22). Game version checked: WoW Forever 1.60.1 (build 71542, FrameXML mirror dated 2026-12-18).

The research behind v0.2.0 (XP rules, an independent reference model, mob levels, instance IDs, player reports) is kept with the generator in `tools/data/` and `tools/oracle/`. [MATH.md](MATH.md) explains the model in plain English. **Section 8 lists every place where sources disagreed and what was decided.**

Legend: **Verified** means confirmed in a primary source (Blizzard post or the client's own UI code) or in two independent secondary sources that agree. **Reported** means one secondary source. **Estimated** means we worked it out ourselves, and the addon labels it as an estimate.

## 1. Client and API facts

| Fact | Status | Source |
|---|---|---|
| `## Interface: 16001` (test realm `16002`) | Verified | [warcraft.wiki.gg TOC format](https://warcraft.wiki.gg/wiki/TOC_format); [Patch 1.60.1 API changes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes) |
| `_Forever` TOC suffix (an alias of `_Camelot`) | Verified | TOC format page; [Patch 1.60.1 API change notes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes/notes) |
| "Shares Mainline WoW's UI architecture, including the vast majority of APIs available in 12.1.5" | Verified (quote) | API change notes, 2026-09-15 |
| Classic Era addons don't load | Inferred, not stated directly | Forever reads `_Forever`/`_Mainline` TOCs with interface 16001. A Classic Era TOC (`_Vanilla`, 115xx) doesn't match. |
| Realm APIs (`GetRealmName`, `GetRealmID`, …) return "" or 0 on Forever | Verified | API change notes, 2026-11-19 |
| Secret values: `issecretvalue`, `canaccessvalue`, `issecrettable`, `canaccesstable` | Verified | [Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values); `FrameScriptDocumentation.lua` in the forever branch |
| Comparing secrets or doing arithmetic on them raises a Lua error | Verified | [Patch 12.0.0 API notes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes) |
| Combat log events aren't available to addons | Verified | Patch 12.0.0 API notes |
| Chat is locked down during encounters (`C_ChatInfo.InChatMessagingLockdown`) | Verified | Patch 12.0.0 notes; `ChatInfoDocumentation.lua` |
| `C_ChatInfo.SendChatMessage` (the global `SendChatMessage` is deprecated) | Verified | `ChatInfoDocumentation.lua`, `Blizzard_DeprecatedChatInfo` |
| `UnitLevel`, `UnitEffectiveLevel`, `UnitClass`, `UnitName`, `UnitIsConnected`, `UnitCanAttack`, `UnitIsPlayer`, `UnitQuestTrivialLevelRange`, `C_PlayerInfo.GetContentDifficultyCreatureForPlayer`, `GetInstanceInfo`, `GetSubZoneText`, `C_GameRules.IsHardcoreActive`, `C_ClassColor.GetClassColor` | Verified | `Blizzard_APIDocumentationGenerated` in the forever branch |
| `GetNumGroupMembers`, `IsInGroup`, `IsInRaid`, `LE_PARTY_CATEGORY_INSTANCE` | Verified by use | Not in the generated docs, but called by Forever FrameXML (`UnitPopupSharedButtonMixins.lua`, `GamepadRadial.lua`) |
| Events `GROUP_ROSTER_UPDATE`, `GROUP_JOINED`, `GROUP_LEFT`, `UNIT_LEVEL`, `PLAYER_LEVEL_UP`, `UNIT_CONNECTION`, `ZONE_CHANGED_NEW_AREA`, `ZONE_CHANGED`, `ZONE_CHANGED_INDOORS`, `ENCOUNTER_END` (payload `encounterID, encounterName, …`), `PLAYER_ENTERING_WORLD`, `PLAYER_REGEN_ENABLED/DISABLED`, `ADDON_LOADED`, `PLAYER_LOGIN` | Verified | Generated API docs (`LiteralName`); `ENCOUNTER_END` also seen firing in Forever dungeons (forever-run-tracker probe, build 71309) |
| `UnitIsUnit`, `UnitEffectiveLevel`, `GetSubZoneText`, `GetMinimapZoneText`, `GetBuildInfo` | Verified | `UnitDocumentation.lua`, `ZoneScriptDocumentation.lua`, `BuildDocumentation.lua` (forever branch) |
| Settings API: `RegisterVerticalLayoutCategory`, `RegisterAddOnSetting(category, variable, key, table, type, name, default)`, `CreateCheckbox`, `CreateSlider`, `CreateSliderOptions`, `RegisterAddOnCategory`, `OpenToCategory(categoryID)` | Verified | `Blizzard_Settings_Shared/Blizzard_Settings.lua` (forever branch); [Settings API](https://warcraft.wiki.gg/wiki/Settings_API) |
| Templates `DefaultPanelTemplate`, `UIPanelCloseButtonDefaultAnchors`, `InsetFrameTemplate`, `UIPanelButtonTemplate`, `WowStyle1DropdownTemplate`, `WowScrollBoxList`, `MinimalScrollBar` | Verified | `Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml`, `Blizzard_Menu/Mainline/MenuTemplates.xml`, `Blizzard_SharedXML/Shared/Scroll/*` (all loaded for the `camelot`/Forever game type) |
| `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, …)` | Verified | `Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua`; used the same way by `Blizzard_PTRFeedback` |
| Addon compartment (`AddonCompartmentFrame:RegisterAddon`) exists in Forever | Verified | `Blizzard_Minimap/Camelot/AddonCompartment.*` |
| Difficulty colours `QuestDifficultyColors.standard/difficult/impossible/trivial` | Verified | `Blizzard_FrameXMLBase/Constants.lua` |
| The client colours a mob grey when `UnitEffectiveLevel("player") - mobLevel > UnitQuestTrivialLevelRange("player")` | Verified | `Blizzard_FrameXMLUtil/Mainline/DifficultyUtil.lua` (`GetRelativeDifficultyColor`) |
| The target frame colours attackable units with `C_PlayerInfo.GetContentDifficultyCreatureForPlayer(unit)` (`Enum.RelativeContentDifficulty.Trivial` = grey) | Verified | `Blizzard_UnitFrame/Mainline/TargetFrame.lua` (`CheckLevel`) |
| Every widget method the addon calls exists in the 1.60.1 widget API | Verified by test | `tests/widget_methods.lua` is generated from `Simple*APIDocumentation.lua`, and the mock harness fails on any other method |

## 2. The group XP rule

| Fact | Status | Source |
|---|---|---|
| Nov 13 hotfix: "Killing enemies in dungeons now awards zero experience to all party members if the level of the enemy is trivial to the level of one or more of the party members" | Verified | [Wowhead news](https://www.wowhead.com/forever/news/dungeon-mobs-grant-zero-experience-if-trivial-to-anyone-in-party-383880); [Icy Veins](https://www.icy-veins.com/wow-forever/news/wow-forever-players-push-back-on-zero-xp-for-trivial-dungeon-enemies/) |
| Nov 14 hotfix, posted by Kaivax on Nov 15: "the XP nullification only kicks in when the high-level player is **more than 12** levels above the level of the enemies" | Verified (Blizzard post) | [EU forums, Kaivax](https://eu.forums.blizzard.com/en/wow/t/642962); [Icy Veins](https://www.icy-veins.com/wow-forever/news/level-difference-needed-to-remove-enemy-xp-in-dungeons-increased/); [Warcraft Tavern](https://www.warcrafttavern.com/forever/news/dungeon-kill-experience-changed-again-in-wow-forever/) |
| So the threshold is strict: a gap of 12 still gives XP and a gap of 13 doesn't. The addon uses `gap > 12`. | Verified | The Icy Veins summary says "12 or more". That conflicts with the Blizzard quote, and the quote wins. kami-labs reads it the same way (> 12). |
| The rule compares each party member's level with the **enemy's level** | Verified | Same posts |
| It applies to dungeon kills only, not quest XP. Blizzard hasn't described it for the open world. | Verified for dungeons. The open world is not covered. | All sources describe instances only. One forum player claims it also applies in the open world; Blizzard hasn't confirmed this. |
| It doesn't apply to instances that were already running when it was deployed | Verified | Kaivax post |
| Earlier version (Nov 13 to 14): XP was removed if mobs were trivial (grey) to anyone | Verified | Wowhead; Warcraft Tavern |
| No later change up to 2026-12-21 | Checked | Searched the December 2026 hotfix coverage and found no further change |
| Dungeon **kill** XP raised 50% on Nov 8: "took dungeon kill XP from 40% of the values in Classic Era to 60% of the values in Classic Era". The addon uses **0.60** (`Rules.DUNGEON_KILL_MULTIPLIER`). | Verified (Blizzard post) | Kaivax, [US forums t/2406555 post #254](https://us.forums.blizzard.com/en/wow/t/2406555/254), 2026-11-10 9:35pm; [Icy Veins](https://www.icy-veins.com/wow-forever/news/wow-forever-players-blame-dungeon-xp-nerfs-for-toxic-groups-and-healer-shortages/); [guided.news](https://guided.news/en/news/wow-forever-dungeon-xp-boost-group-fix/). See section 8.1. |
| Individual XP: since an October beta fix, each character's own level against the enemy sets its own reward (not the group's highest). Beta notes, Oct 8: "We've reverted the calculation to the Classic Era behavior, where only the individual's level matters." | Verified (Blizzard notes) | [Beta Development Notes, Oct 8](https://eu.forums.blizzard.com/en/wow/t/631316/5); guided.news, citing Josh Greenfield |
| Vanilla kill XP formulas (base `45 + 5L`, +5%/level up to +20%, zero-difference table, party bonus 1/1/1.166/1.3/1.4, split by level share, rounding) | Verified (emulator source) | cmangos/mangos-classic `src/game/Tools/Formulas.h` and `Groups/Group.cpp`, commit `e3e1c68`; matches [warcraft.wiki.gg Mob experience](https://warcraft.wiki.gg/wiki/Mob_experience) |
| Elites ×2.5 in 5-player dungeons (×2 elsewhere) | Emulator only (cmangos `45273322b`); the wiki calls 2.5 a community observation. **Estimate.** | cmangos `Formulas.h`; warcraft.wiki.gg |
| The forum thread "The majority WANTS increased dungeon XP" (~6,900 replies) | Exists (linked by guided.news). Reply count **not verified** | n/a |

## 3. The individual grey rule

| Fact | Status | Source |
|---|---|---|
| Grey mobs give that player no XP, solo or grouped | Verified | cmangos `BaseGain` returns 0 when `IsTrivialLevelDifference` is true; [Warcraft Tavern XP guide](https://www.warcrafttavern.com/forever/guides/experience/); forum report (US t/2415267, a 33 got 0 XP in BFD "because the mobs were gray for me") |
| Grey level = `L − trivialRange(L) − 1`, trivial range 4 (1–9), 5 (10–19), 6 (20–29), 7 (30–39), 8 (40–44), 9 (45–49), 10 (50–54), 11 (55–59), 12 (60) | Verified | cmangos `IsTrivialLevelDifference` (commit `b597760ac`: "identical result to array lookup found within client"); the Forever client's `DifficultyUtil.lua` uses the same comparison with `UnitQuestTrivialLevelRange`; [API_UnitQuestTrivialLevelRange](https://warcraft.wiki.gg/wiki/API_UnitQuestTrivialLevelRange) (50 → 10, 60 → 12) |
| Same as the wiki formula (6–39: `L − floor(L/10) − 5`; 40–59: `L − floor(L/5) − 1`) for every level 1–59 | Verified (checked in tests) | [warcraft.wiki.gg Mob experience](https://warcraft.wiki.gg/wiki/Mob_experience) |
| Level 60 → grey at **47** | Verified (client table + emulator) | The wiki's 51 is the Burning Crusade value. See section 8.3. |
| Forever changed grey levels | No evidence (no patch note or hotfix mentions it) | Hotfix lists Nov 8 – Dec 18 checked |
| Runtime check | Implemented | For your own character the addon reads `UnitQuestTrivialLevelRange("player")` (only when `UnitEffectiveLevel` equals `UnitLevel` and no level-up is pending) and uses it if it is within 2 levels of the table. In the tooltip it also asks `C_PlayerInfo.GetContentDifficultyCreatureForPlayer`. Other members always use the table. `/greyed where` shows which source applies. |

## 4. Hardcore ruleset

| Fact | Status | Source |
|---|---|---|
| Launches Feb 4, 2027 | Verified | [Warcraft Tavern](https://www.warcrafttavern.com/forever/news/wow-forever-hardcore-arrives-february-4-with-new-rules/); [MassivelyOP](https://massivelyop.com/2026/12/17/world-of-warcraft-forever-gets-its-hardcore-ruleset-on-february-4/) |
| Below level 60, dungeons have 24-hour lockouts | Verified (quote) | Warcraft Tavern |
| Level 60 players can't enter lower-level dungeons with players below 60 | Verified (quote) | Warcraft Tavern, quoting Blizzard |
| Detection through `C_GameRules.IsHardcoreActive()` | API verified. Behaviour on Forever Hardcore realms **not tested** (they aren't live yet). | `GameRulesDocumentation.lua` |

## 5. Dungeon list and level ranges

Primary list: [Wowhead "Dungeons overview" for Forever](https://www.wowhead.com/forever/guide/dungeons-overview-locations-details), last updated 2026-11-26 for 1.60.1. Wing ranges for Dire Maul come from the [Icy Veins dungeons overview](https://www.icy-veins.com/wow-forever/dungeons-overview) (updated 2026-12-15). Access notes for the new dungeons come from [Icy Veins' preview of all 9](https://www.icy-veins.com/wow-forever/news/all-9-new-wow-forever-dungeons-previewed-how-to-access-level-ranges-locations-and-more/).

| Dungeon | Range used | Status | Other values seen |
|---|---|---|---|
| Ragefire Chasm | 13–18 | Verified (Wowhead = Icy Veins) | |
| **The Hall of Thanes** (new) | 13–18 | Verified (announcement, Wowhead, wiki) | Icy Veins overview and Method list 13–20 |
| **Ruins of Lordaeron** (new) | 15–20 | Verified (announcement, Wowhead) | Icy Veins overview 15–22 |
| Wailing Caverns | 15–25 | Reported (Wowhead) | Icy Veins 15–24 |
| The Deadmines | 18–23 | Reported (Wowhead) | Icy Veins 17–26 |
| Shadowfang Keep | 22–30 | Reported (Wowhead) | Icy Veins 20–30 |
| The Stockade | 22–30 | Reported (Wowhead) | Icy Veins 24–32 |
| **Excavation Site: Wetlands** (new) | 24–29 | Verified (announcement, Wowhead) | Icy Veins overview 26–33 |
| Blackfathom Deeps | 24–32 | Verified (Wowhead = Icy Veins) | |
| **City of Dalaran** (new) | 28–33 | Verified (announcement, Wowhead) | Icy Veins overview 28–35 |
| Scarlet Monastery (GY 28–38, Lib 29–39, Arm 32–42, Cath 35–45) | Wowhead | Reported | Icy Veins: GY 30–38, Lib 33–41, Arm 36–44, Cath 38–46 |
| Gnomeregan | 29–38 | Verified (Wowhead = Icy Veins) | |
| Razorfen Kraul | 30–40 | Reported (Wowhead) | Icy Veins 29–38 |
| **The Drowned City** (new) | 35–40 | Verified | |
| Razorfen Downs | 37–46 | Verified (Icy Veins, and Wowhead's own section) | Wowhead's summary table says 40–50 |
| **Krol'dok Stronghold** (new) | 40–45 | Verified (Blizzard corrected it from 40–55) | [Icy Veins](https://www.icy-veins.com/wow/news/kroldok-stronghold-dungeon-level-range-change-all-9-dungeons-listed/) |
| Uldaman | 42–52 | Reported (Wowhead) | Icy Veins 41–51 |
| Zul'Farrak | 44–54 | Verified (Wowhead = Icy Veins) | |
| Maraudon (Wicked Grotto 45–53, Foulspore 45–53, Earth Song Falls 48–57) | Wowhead | Reported | Icy Veins 46–55 overall |
| **Alcaz Prison** (new) | 48–53 | Verified | |
| Sunken Temple | 50–60 | Verified (Wowhead = Icy Veins) | |
| Blackrock Depths | 52–60 | Verified (Wowhead = Icy Veins) | |
| **Blackmaw Hold** (new) | 55–60 | Verified | |
| Blackrock Spire (Lower 55–60, Upper 58–60) | Wowhead | Reported | Icy Veins Upper 59–60. Upper was a 10-player instance in Classic Era; the Forever group size wasn't checked. |
| **Shaper's Terrace** (new) | 58–60 | Verified | |
| Dire Maul (East 54–60, West 56–60, North 56–60) | Icy Veins | Reported | Wowhead lists the whole instance as 58–60 |
| Scholomance | 58–60 | Verified | |
| Stratholme (Live 58–60, Undead 58–60) | Verified | | |

Locations and access notes: Wowhead and Icy Veins. Dalaran needs an attunement chain (Alliance: "An Alarming Request" in Southshore; Horde: "Key to the City" in Tarren Mill). Shaper's Terrace needs power crystals from Un'Goro. The Drowned City has an underwater entrance. The Hall of Thanes is in Alliance territory and Ruins of Lordaeron in Horde territory.

## 6. Mob levels: real NPC levels

Every dungeon and wing now lists its hostile NPC types with their level ranges and elite/boss flags. `tools/gen_dungeons.py` writes `Data/Dungeons.lua` from:

| Data | Source | Coverage |
|---|---|---|
| `tools/data/mob_levels.json` | Wowhead **Forever** zone NPC tabs (the level column of each zone's NPC list, e.g. [RFC](https://www.wowhead.com/forever/zone=2437)), scraped 2026-12-21. NPCs flagged as summons, adds or event-only are left out. | The 19 classic dungeons and all their wings (28 entries) |
| `tools/data/mob_levels_new9.json` | warcraft.wiki.gg NPC infoboxes for each boss and trash type, cross-checked with Icy Veins, Warcraft Tavern, Method and Metaforge guides | The 9 new Forever dungeons |

Rules the generator follows:

- **Weighting.** Spawn counts are not published, so each NPC type counts once, spread evenly over its level range. The data format accepts a `count` if real counts appear later.
- **Elite.** Wowhead's "elite", "boss" and "rare" classifications count as elite. Dungeon rares are rare elites in Classic; this only changes amounts.
- **Skull (`??`) bosses.** Wowhead Forever lists some UBRS bosses as "?? Boss". Their database level (60–62) is kept and they are flagged `skull`. In the tooltip a mob whose level reads `-1` is treated as level 63. Either way such a mob is never grey to anyone, and never 13+ levels below anyone, so it gives XP to everyone below 60.
- **Unknown levels.** Bosses whose level is blank on the wiki (Umbra and Gill in The Drowned City, Kroog in Krol'dok, five bosses and five rares in Blackmaw Hold (10 of its 12), seven of Shaper's Terrace's 12) are **skipped**, not guessed. The generator prints each one and stores them as `unknownBosses`; the panel and `/greyed check` add "N boss(es) here have no published level and are not counted" for those dungeons. This can skew "bosses only" and the percentages there, but not eligibility for anyone up to 60 if those bosses are at least as high as the trash.
- **Levels 61–62** (Shaper's Terrace, Dire Maul, Scholomance, Stratholme, UBRS) are kept.
- `estimated = true` remains only as a fallback for an entry with no mob list. No entry uses it today.

Resulting mob ranges (lowest–highest NPC):

| Dungeon | Mobs | Dungeon | Mobs |
|---|---|---|---|
| Ragefire Chasm | 13–16 | Razorfen Downs | 34–42 |
| The Hall of Thanes | 14–16 | Krol'dok Stronghold | 38–45 |
| Ruins of Lordaeron | 15–20 | Uldaman | 35–47 |
| Wailing Caverns | 17–22 | Zul'Farrak | 42–48 |
| The Deadmines | 16–21 | Maraudon: Wicked Grotto / Foulspore / Earth Song Falls | 42–49 / 44–48 / 45–51 |
| Shadowfang Keep | 18–26 | Alcaz Prison | 48–53 |
| The Stockade | 23–29 | Sunken Temple | 45–55 |
| Excavation Site: Wetlands | 26–31 | Blackrock Depths | 48–59 |
| Blackfathom Deeps | 22–28 | Blackmaw Hold | 55–60 |
| City of Dalaran | 28–33 | Blackrock Spire: Lower / Upper | 52–60 / 56–62 |
| SM: Graveyard / Library / Armory / Cathedral | 30–34 / 33–37 / 35–40 / 37–42 | Shaper's Terrace | 58–62 |
| Gnomeregan | 25–34 | Dire Maul: East / West / North | 54–59 / 55–61 / 57–62 |
| Razorfen Kraul | 22–33 | Scholomance | 57–62 |
| The Drowned City | 36–40 | Stratholme: Live / Undead | 55–62 / 55–62 |

## 7. Instance IDs and names

| Data | Status | Source |
|---|---|---|
| Instance IDs (8th return of `GetInstanceInfo`) for all 28 dungeons: the classic ones keep their Classic Era IDs (RFC 389, WC 43, DM 36, SFK 33, Stockade 34, BFD 48, Gnomeregan 90, RFK 47, SM 189, RFD 129, Uldaman 70, ZF 209, Maraudon 349, ST 109, BRD 230, BRS 229, Dire Maul 429, Scholomance 289, Stratholme 329); new: Hall of Thanes 3065, Ruins of Lordaeron 2999, Excavation Site 2998, Dalaran 2959, Drowned City 2970, Krol'dok 3039, Alcaz 2994, Blackmaw 2974, Shaper's Terrace 3001 | Verified (up to 6 sources agree; 14 confirmed by in-game recordings) | `tools/data/instances.json`: Polestar, spoken-wow, DeathNotificationLib, forever-run-tracker, fellowship-ledger addon data; warcraft.wiki.gg InstanceID |
| Client instance names in deDE, frFR, esES, esMX, ptBR, ruRU, koKR, zhCN, zhTW | Verified (client `Map.MapName_lang`, 1.60.1.70959; two sources match on all 252 values) | spoken-wow `Data/Dungeons.lua`; DeathNotificationLib |
| itIT | **Unverified** (no Italian Forever client found). English names are used. | n/a |
| English client names differ from common names: "Deadmines", "Stormwind Stockade", "Sunken Temple" | Verified | Same |
| Wings share one instance ID and name on Forever (SM 189, Dire Maul 429, Maraudon 349, BRS 229, Stratholme 329); inside SM `C_Map` returns no map | Verified (SM, DM, Strat); likely (Maraudon, BRS) | Polestar recordings; fellowship-ledger `Wings.lua` |
| Wing detection hints: English subzone names per wing | **Unverified** for Forever (Classic layout, from memory). Only used as hints, together with NPC names from the mob data, boss kills, and subzones learned in game. | n/a |

Detection order: verified instance ID → client name in any locale → IDs learned in game (`GreyedOutDB.learnedInstanceIDs`). For a winged instance: subzone text (including subzones learned in game, in any locale) → an NPC you mouse over that lives in only one wing → a boss kill → otherwise "pick your wing", showing the wing that fits the group best.

## 8. Where sources disagreed, and what was decided

### 8.1 Dungeon kill multiplier: 0.60, not ~0.36

- `xp_rules.md` quoted Kaivax: "from 40% … to 60%" of Classic Era. The ground-truth research could not find that wording in a Blizzard post and listed player measurements of roughly 24% → 36%.
- **Checked the primary source:** Kaivax, US forums, thread t/2406555 ("The majority WANTS increased dungeon XP"), **post #254, 2026-11-10 9:35pm**: the hotfix "took dungeon kill XP from 40% of the values in Classic Era to 60% of the values in Classic Era". (The page was read through a summarising fetch tool; the quoted wording, post number and date came back consistently.)
- **Decision:** 0.60, in one constant (`Rules.DUNGEON_KILL_MULTIPLIER`). Every XP number in the UI is marked "~".
- The lower player figures may include things Blizzard's 60% does not: the reported 4–20% cut for lower-level (green) mobs, the party split, and missing rested XP. They affect amounts only, never whether XP is zero.

### 8.2 Mob levels of the 9 new dungeons: wiki levels, not guide estimates

`mob_levels.json` had only `guide_estimate` values for the 9 new dungeons (Wowhead Forever publishes no levels for them). `mob_levels_new9.json` has real per-NPC levels from warcraft.wiki.gg. **Decision:** use `mob_levels_new9.json`.

| Dungeon | Guide estimate (trash / bosses) | Wiki NPC levels (trash / bosses) |
|---|---|---|
| The Hall of Thanes | 13–16 / 15–18 | 14–15 / 14–16 |
| Ruins of Lordaeron | 15–18 / 17–20 | 15–17 / 17–20 |
| Excavation Site: Wetlands | 24–28 / 26–29 | 26–29 / 28–31 (above the advertised 24–29) |
| City of Dalaran | 28–31 / 30–33 | 28–30 / 29–33 |
| The Drowned City | 35–38 / 37–40 | 36–38 / 37–40 |
| Krol'dok Stronghold | 40–44 / 42–45 | 38–42 / 42–45 (non-elite Twilight Peons at 38–39) |
| Alcaz Prison | 48–51 / 50–53 | 48–49 / 50–53 |
| Blackmaw Hold | 55–59 / 58–60 | 55–57 / 58–60 (several bosses unknown) |
| Shaper's Terrace | 58–60 / 60–62 | 58–61 / 61–62 (several bosses unknown) |

Where the wiki's instance page and its NPC pages disagree on a final boss's level (Dalaran 31 vs 33, Alcaz 51 vs 53, Blackmaw 57 vs 60), the NPC page is used.

### 8.3 Grey level at 60: 47, not 51

The wiki's level-60 grey level (51) is the Burning Crusade rule. The client's trivial table and the vanilla emulator's XP code both give 47, and `UnitQuestTrivialLevelRange` returns 12 at level 60. **Decision:** 47. It only matters for the grey colour; a 60 gets no kill XP anyway.

### 8.4 Open world: no party rule by default

`xp_rules.md` (section 5, step 3) suggests, as a conservative guess, that in the open world nobody gets XP when the mob is grey to the highest member. The reference model does not apply any party rule outside dungeons. Blizzard's beta note says a "vastly higher" member stops everyone's XP but gives no threshold, and only one player report (Barrens, Nov 16) supports the guess. **Decision:** off by default, matching the reference model and Blizzard's dungeon-only hotfix wording. It exists as an option (`worldGreyHighest`) in `Rules.MemberGetsXP`. The addon's tooltip and verdicts are for dungeons only, so players don't see a difference.

### 8.5 Vanilla "half + 1" party penalty: not applied

In the vanilla emulator, when the mob is grey to the highest member the others get roughly half. Forever's Oct 8 notes say "only the individual's level matters". **Decision:** each member's XP comes from their own level, with no penalty (same as the reference model). Amounts only.

### 8.6 "38/34/31 vs level 29–30 elites → 0 XP for all"

That outcome is the reliable forum report from Nov 14, made under the Nov 13 "trivial to anyone" rule. Under the current rule (since Nov 14/15) the gap is only 8–9, so the 34 and 31 get XP and only the 38 (for whom the mobs are grey) gets nothing. **Decision:** the addon follows the current rule. The test suite checks both: the Nov 13 rule reproduces "0 for all", and the current rule gives 0 / ~72–83 / ~88–97. No player report under the current rule exists yet.

### 8.7 Razorfen Downs recommended range

The mob research lists 40–50 (Wowhead's summary table). Wowhead's own RFD section and Icy Veins say 37–46. **Decision:** keep 37–46. Recommended ranges only affect the dungeon list's level fit, never XP.

### 8.8 Rounding of worked examples

`xp_rules.md` quotes unrounded amounts (e.g. 21.6). The server rounds each kill's XP before splitting it, so the addon (and the reference model) give 21 there. Both agree exactly.
