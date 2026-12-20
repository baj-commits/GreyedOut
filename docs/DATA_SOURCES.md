# Greyed Out: data sources

Research date: 2026-12-21. Game version checked: WoW Forever 1.60.1 (build 71542, FrameXML mirror dated 2026-12-18).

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
| `UnitLevel`, `UnitClass`, `UnitName`, `UnitIsConnected`, `UnitCanAttack`, `UnitIsPlayer`, `UnitQuestTrivialLevelRange`, `GetInstanceInfo`, `C_GameRules.IsHardcoreActive`, `C_ClassColor.GetClassColor` | Verified | `Blizzard_APIDocumentationGenerated` in the forever branch |
| `GetNumGroupMembers`, `IsInGroup`, `IsInRaid`, `LE_PARTY_CATEGORY_INSTANCE` | Verified by use | Not in the generated docs, but called by Forever FrameXML (`UnitPopupSharedButtonMixins.lua`, `GamepadRadial.lua`) |
| Events `GROUP_ROSTER_UPDATE`, `GROUP_JOINED`, `GROUP_LEFT`, `UNIT_LEVEL`, `PLAYER_LEVEL_UP`, `UNIT_CONNECTION`, `ZONE_CHANGED_NEW_AREA`, `PLAYER_ENTERING_WORLD`, `PLAYER_REGEN_ENABLED/DISABLED`, `ADDON_LOADED`, `PLAYER_LOGIN` | Verified | Generated API docs (`LiteralName`) |
| Settings API: `RegisterVerticalLayoutCategory`, `RegisterAddOnSetting(category, variable, key, table, type, name, default)`, `CreateCheckbox`, `CreateSlider`, `CreateSliderOptions`, `RegisterAddOnCategory`, `OpenToCategory(categoryID)` | Verified | `Blizzard_Settings_Shared/Blizzard_Settings.lua` (forever branch); [Settings API](https://warcraft.wiki.gg/wiki/Settings_API) |
| Templates `DefaultPanelTemplate`, `UIPanelCloseButtonDefaultAnchors`, `InsetFrameTemplate`, `UIPanelButtonTemplate`, `WowStyle1DropdownTemplate`, `WowScrollBoxList`, `MinimalScrollBar` | Verified | `Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml`, `Blizzard_Menu/Mainline/MenuTemplates.xml`, `Blizzard_SharedXML/Shared/Scroll/*` (all loaded for the `camelot`/Forever game type) |
| `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, …)` | Verified | `Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua`; used the same way by `Blizzard_PTRFeedback` |
| Addon compartment (`AddonCompartmentFrame:RegisterAddon`) exists in Forever | Verified | `Blizzard_Minimap/Camelot/AddonCompartment.*` |
| Difficulty colours `QuestDifficultyColors.standard/difficult/impossible/trivial` | Verified | `Blizzard_FrameXMLBase/Constants.lua` |
| The client colours a mob grey when `playerLevel - mobLevel > UnitQuestTrivialLevelRange("player")` | Verified | `Blizzard_FrameXMLUtil/Mainline/DifficultyUtil.lua` |
| Every widget method the addon calls exists in the 1.60.1 widget API | Verified by test | [`tests/widget_methods.lua`](../tests/widget_methods.lua) is generated from `Simple*APIDocumentation.lua`, and the mock harness fails on any other method |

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
| Dungeon **kill** XP raised 50% on Nov 8 (relative: from 40% to 60% of Classic Era) | Verified | [Icy Veins](https://www.icy-veins.com/wow-forever/news/wow-forever-players-blame-dungeon-xp-nerfs-for-toxic-groups-and-healer-shortages/); [guided.news](https://guided.news/en/news/wow-forever-dungeon-xp-boost-group-fix/) |
| Individual XP: since an October beta fix, each character's own level against the enemy sets its own reward (not the group's highest) | Reported | guided.news, citing Josh Greenfield |
| The forum thread "The majority WANTS increased dungeon XP" (~6,900 replies) | Exists (linked by guided.news). Reply count **not verified** | n/a |

## 3. The individual grey rule

| Fact | Status | Source |
|---|---|---|
| Grey mobs give that player no XP | Verified | [Warcraft Tavern XP guide](https://www.warcrafttavern.com/forever/guides/experience/) |
| Grey level formula: 1–5: none; 6–39: `L − floor(L/10) − 5`; 40–59: `L − floor(L/5) − 1` | Long-standing formula, **not confirmed for Forever** | [warcraft.wiki.gg Mob experience](https://warcraft.wiki.gg/wiki/Mob_experience) (itself marked "not fully confirmed"); [games.gg](https://games.gg/world-of-warcraft/guides/wow-forever-no-xp-in-dungeons-why-grey-mobs-give-your-group-nothing/) table (10→4, 20→13, 30→22, 40→31, 50→39) |
| Level 60 → grey at 47 | **Assumption** | The 40–59 formula extended to 60. TBC later changed it to 51. |
| Runtime correction | Implemented | The addon reads `UnitQuestTrivialLevelRange("player")`, the value the client uses to colour mobs grey. It stores the result per level, and that stored value overrides the formula for those levels. `/greyed where` shows which source applies. |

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

## 6. Mob levels: all estimated

No source gives verified per-mob levels for Forever dungeons. Wowhead and Icy Veins guides list bosses but not their levels, and warcraft.wiki.gg shows the retail versions of the original dungeons. So **every** mob band is estimated, the data marks it `estimated = true`, and the UI shows "estimate".

The estimate rule (`Data.EstimateMobBand`):

- `mobMin = max(1, min − 3)`: dungeon trash usually starts a few levels below the recommended minimum.
- `mobMax = max`, plus 2 when `max` is 60, because endgame dungeons have level 61–62 elite bosses.

The addon assumes mob levels are spread evenly across the band. If you get real per-mob levels (from Wowhead NPC pages or your own `/greyed` checks in game), add them to the entry as `mobs = { { level = 17, count = 12 }, … }`. Calc then uses the exact data and the estimate label goes away.

## 7. Instance IDs

`classicMapID` values are the Classic Era instance IDs (RFC 389, WC 43, DM 36, SFK 33, Stockade 34, BFD 48, Gnomeregan 90, RFK 47, SM 189, RFD 129, Uldaman 70, ZF 209, Maraudon 349, ST 109, BRD 230, BRS 229, Dire Maul 429, Scholomance 289, Stratholme 329). They come from memory and are **unverified for Forever**. They are used only as a fallback when the instance name doesn't match. The new dungeons have no known IDs. The addon learns the real ID whenever a name match succeeds and saves it in `GreyedOutDB.learnedInstanceIDs`. Type `/greyed where` in a dungeon to see it.
