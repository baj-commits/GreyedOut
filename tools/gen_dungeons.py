#!/usr/bin/env python3
"""Generate Data/Dungeons.lua (dev helper, not shipped).

Reads the research JSON in tools/data/:
  mob_levels.json       Wowhead Forever NPC levels for the 28 classic dungeons and wings
  mob_levels_new9.json  warcraft.wiki.gg NPC levels for the 9 new Forever dungeons
  instances.json        instance IDs (GetInstanceInfo #8) and localized client names
and the hand-kept metadata table META below (recommended ranges, zones, aliases).

Run:  python3 tools/gen_dungeons.py        (writes GreyedOut/Data/Dungeons.lua, prints a report)
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DATA = os.path.join(HERE, "data")

WH = "https://www.wowhead.com/forever/guide/dungeons-overview-locations-details"
IV = "https://www.icy-veins.com/wow-forever/dungeons-overview"
IV9 = "https://www.icy-veins.com/wow-forever/news/all-9-new-wow-forever-dungeons-previewed-how-to-access-level-ranges-locations-and-more/"
IVK = "https://www.icy-veins.com/wow/news/kroldok-stronghold-dungeon-level-range-change-all-9-dungeons-listed/"

# key, name, min, max, zone, isNew, aliases, short, access, rangeSource, comment,
# mobKey (mob_levels.json key | "new9:<name>"), instKey (instances.json key), wings
# wings: (key, name, min, max, short, mobKey, instWing, subzoneHints)
# subzoneHints: English GetSubZoneText() names inside the wing, from memory of the
# Classic layout. UNVERIFIED on Forever; only used as a hint (the wing name itself
# and NPC names are also matched, and learned subzones are remembered).
META = [
    ("rfc", "Ragefire Chasm", 13, 18, "Orgrimmar", False, [], ["rfc"], "Inside Orgrimmar (Horde city).", WH, None,
     "RFC", "ragefire_chasm", None),
    ("hot", "The Hall of Thanes", 13, 18, "Ironforge", True, ["Hall of Thanes"], ["hot", "thanes"],
     "Beneath Ironforge, in Alliance territory.", WH + " ; " + IV9, "Icy Veins overview lists 13-20.",
     "new9:The Hall of Thanes", "hall_of_thanes", None),
    ("rol", "Ruins of Lordaeron", 15, 20, "Tirisfal Glades", True, [], ["rol", "lordaeron"],
     "Ruined city above the Undercity, in Horde territory.", WH + " ; " + IV9, "Icy Veins overview lists 15-22.",
     "new9:Ruins of Lordaeron", "ruins_of_lordaeron", None),
    ("wc", "Wailing Caverns", 15, 25, "The Barrens", False, [], ["wc"], None, WH, "Icy Veins overview lists 15-24.",
     "WC", "wailing_caverns", None),
    ("dm", "The Deadmines", 18, 23, "Westfall", False, ["Deadmines"], ["vc", "deadmines"], None, WH,
     "Icy Veins overview lists 17-26.", "DM_VC", "deadmines", None),
    ("sfk", "Shadowfang Keep", 22, 30, "Silverpine Forest", False, [], ["sfk"], None, WH,
     "Icy Veins overview lists 20-30.", "SFK", "shadowfang_keep", None),
    ("stocks", "The Stockade", 22, 30, "Stormwind City", False, ["Stormwind Stockade", "Stockade", "The Stockades"],
     ["stocks", "stockade"], "Inside Stormwind (Alliance city).", WH, "Icy Veins overview lists 24-32.",
     "STOCKS", "stockade", None),
    ("exc", "Excavation Site: Wetlands", 24, 29, "Wetlands", True, ["Excavation Site"], ["exc", "excavation"],
     "Near Thelgen Rock and Dun Algaz in the Wetlands.", WH + " ; " + IV9,
     "Icy Veins overview lists 26-33. Real mob levels (26-31) sit above the advertised range.",
     "new9:Excavation Site: Wetlands", "excavation_site_wetlands", None),
    ("bfd", "Blackfathom Deeps", 24, 32, "Ashenvale", False, [], ["bfd"], None, WH, None,
     "BFD", "blackfathom_deeps", None),
    ("dal", "City of Dalaran", 28, 33, "Alterac Mountains", True, ["Dalaran"], ["dal", "dalaran"],
     "Needs an attunement chain (Alliance: Southshore, Horde: Tarren Mill). Enter through the sewers.",
     WH + " ; " + IV9, "Icy Veins overview lists 28-35.", "new9:City of Dalaran", "city_of_dalaran", None),
    ("sm", "Scarlet Monastery", 28, 45, "Tirisfal Glades", False, [], ["sm"], None, WH,
     "Wing ranges from Wowhead; Icy Veins lists GY 30-38, Lib 33-41, Arm 36-44, Cath 38-46.",
     None, "scarlet_monastery", [
         ("sm_gy", "Graveyard", 28, 38, ["gy", "graveyard"], "SM_GY", "Graveyard",
          ["Graveyard", "Forlorn Cloister", "Chamber of Atonement", "Honor's Tomb"]),
         ("sm_lib", "Library", 29, 39, ["lib", "library"], "SM_LIB", "Library",
          ["Library", "Huntsman's Cloister", "Gallery of Treasures", "Athenaeum"]),
         ("sm_arm", "Armory", 32, 42, ["arm", "armory", "armoury"], "SM_ARM", "Armory",
          ["Armory", "Training Grounds", "Footman's Armory", "Crusader's Armory", "Hall of Champions"]),
         ("sm_cath", "Cathedral", 35, 45, ["cath", "cathedral"], "SM_CATH", "Cathedral",
          ["Cathedral", "Chapel Gardens", "Crusader's Chapel"]),
     ]),
    ("gnomer", "Gnomeregan", 29, 38, "Dun Morogh", False, [], ["gnomer", "gnome"], None, WH, None,
     "GNOMER", "gnomeregan", None),
    ("rfk", "Razorfen Kraul", 30, 40, "The Barrens", False, [], ["rfk"], None, WH, "Icy Veins overview lists 29-38.",
     "RFK", "razorfen_kraul", None),
    ("drowned", "The Drowned City", 35, 40, "Stranglethorn Vale", True, ["Drowned City"], ["drowned"],
     "Entrance is underwater off the coast west of Grom'gol.", WH + " ; " + IV9, None,
     "new9:The Drowned City", "drowned_city", None),
    ("rfd", "Razorfen Downs", 37, 46, "The Barrens", False, [], ["rfd"], None, IV,
     "Wowhead's summary table says 40-50 but its own section says 37-46; Icy Veins says 37-46.",
     "RFD", "razorfen_downs", None),
    ("kroldok", "Krol'dok Stronghold", 40, 45, "Riverglades", True, ["Kroldok Stronghold"], ["kroldok", "krol"], None,
     WH + " ; " + IVK, "First announced as 40-55; Blizzard corrected it to 40-45.",
     "new9:Krol'dok Stronghold", "kroldok_stronghold", None),
    ("ulda", "Uldaman", 42, 52, "Badlands", False, [], ["ulda", "uld"], None, WH, "Icy Veins overview lists 41-51.",
     "ULDA", "uldaman", None),
    ("zf", "Zul'Farrak", 44, 54, "Tanaris", False, ["Zul Farrak"], ["zf"], None, WH, None,
     "ZF", "zulfarrak", None),
    ("mara", "Maraudon", 45, 57, "Desolace", False, [], ["mara"], None, WH, "Icy Veins overview lists 46-55.",
     None, "maraudon", [
         ("mara_wicked", "Wicked Grotto", 45, 53, ["purple", "wicked"], "MARA_WG", "Wicked Grotto",
          ["Wicked Grotto", "Vyletongue Seat"]),
         ("mara_foul", "Foulspore Cavern", 45, 53, ["orange", "foulspore"], "MARA_FC", "Foulspore Cavern",
          ["Foulspore Cavern", "The Noxious Glade"]),
         ("mara_falls", "Earth Song Falls", 48, 57, ["inner", "falls", "princess"], "MARA_ESF", "Earth Song Falls",
          ["Earth Song Falls", "Zaetar's Grave", "Poison Falls"]),
     ]),
    ("alcaz", "Alcaz Prison", 48, 53, "Dustwallow Marsh", True, ["Alcaz Island Prison"], ["alcaz"],
     "On Alcaz Island off Dustwallow Marsh.", WH + " ; " + IV9, None, "new9:Alcaz Prison", "alcaz_prison", None),
    ("st", "Sunken Temple", 50, 60, "Swamp of Sorrows", False, ["The Temple of Atal'Hakkar", "Temple of Atal'Hakkar"],
     ["st", "sunken"], None, WH, None, "ST", "sunken_temple", None),
    ("brd", "Blackrock Depths", 52, 60, "Searing Gorge / Burning Steppes", False, [], ["brd"], None, WH, None,
     "BRD", "blackrock_depths", None),
    ("blackmaw", "Blackmaw Hold", 55, 60, "Azshara", True, [], ["blackmaw"], "Behind a long-sealed gate in Azshara.",
     WH + " ; " + IV9, None, "new9:Blackmaw Hold", "blackmaw_hold", None),
    ("brs", "Blackrock Spire", 55, 60, "Searing Gorge / Burning Steppes", False, [], ["brs"], None, WH,
     "Upper: Wowhead 58-60, Icy Veins 59-60. Upper was a 10-player instance in Classic Era; Forever group size not verified.",
     None, "blackrock_spire", [
         ("brs_lower", "Lower", 55, 60, ["lbrs", "lower"], "LBRS", "Lower",
          ["Hordemar City", "Mok'Doom", "Tazz'Alaor", "Skitterweb Tunnels", "The Storehouse", "Chamber of Battle"]),
         ("brs_upper", "Upper", 58, 60, ["ubrs", "upper"], "UBRS", "Upper",
          ["Dragonspire Hall", "Hall of Binding", "The Rookery", "Hall of Blackhand", "Blackrock Stadium",
           "The Furnace", "Spire Throne"]),
     ]),
    ("shaper", "Shaper's Terrace", 58, 60, "Un'Goro Crater", True, ["Shapers Terrace", "The Shaper's Terrace"],
     ["shaper", "shapers"], "Bring power crystals from around Un'Goro to the consoles inside.", WH + " ; " + IV9, None,
     "new9:Shaper's Terrace", "shapers_terrace", None),
    ("diremaul", "Dire Maul", 54, 60, "Feralas", False, [], ["diremaul"], None, WH + " ; " + IV,
     "Wowhead lists the whole instance as 58-60; wing ranges from Icy Veins.", None, "dire_maul", [
         ("dm_east", "East", 54, 60, ["dme", "east"], "DM_E", "East", ["Warpwood Quarter", "The Shrine of Eldretharr"]),
         ("dm_west", "West", 56, 60, ["dmw", "west"], "DM_W", "West",
          ["Capital Gardens", "Court of the Highborne", "Prison of Immol'thar"]),
         ("dm_north", "North", 56, 60, ["dmn", "north", "tribute"], "DM_N", "North",
          ["Gordok Commons", "Halls of Destruction", "Gordok's Seat"]),
     ]),
    ("scholo", "Scholomance", 58, 60, "Western Plaguelands", False, [], ["scholo", "scholomance"], None, WH, None,
     "SCHOLO", "scholomance", None),
    ("strat", "Stratholme", 58, 60, "Eastern Plaguelands", False, [], ["strat"], None, WH + " ; " + IV, None,
     None, "stratholme", [
         ("strat_live", "Live", 58, 60, ["live", "living"], "STRAT_LIVE", "Live (Main Gate)",
          ["King's Square", "Market Row", "Crusaders' Square", "The Scarlet Bastion", "The Hall of Lights",
           "The Hoard", "Festival Lane"]),
         ("strat_ud", "Undead", 58, 60, ["ud", "undead"], "STRAT_UD", "Undead (Service Entrance)",
          ["Elders' Square", "The Gauntlet", "Slaughter Square", "The Slaughter House", "Fras Siabi's"]),
     ]),
]

ELITE_CLASSES = {"elite", "rare", "boss"}  # Wowhead "rare" in a dungeon = rare elite (see docs/DATA_SOURCES.md)


def load(name):
    with open(os.path.join(DATA, name), encoding="utf-8") as f:
        return json.load(f)


MOB_LEVELS = {e["key"]: e for e in load("mob_levels.json")["dungeons"]}
NEW9 = {e["name"]: e for e in load("mob_levels_new9.json")}
INSTANCES = load("instances.json")

report = []
UNKNOWN = {}  # entry key -> boss names with no published level (left out, noted in the UI)


def parse_level(value):
    """Return (lo, hi) or None for unknown / '??' levels."""
    if value is None:
        return None
    if isinstance(value, int):
        return (value, value)
    m = re.match(r"^\s*(\d+)\s*(?:-\s*(\d+))?\s*$", str(value))
    if not m:
        return None
    lo = int(m.group(1))
    return (lo, int(m.group(2) or lo))


def mobs_for(mob_key, label):
    """List of dicts: n, lo, hi, elite, boss, skull. Plus a source tag."""
    out = []
    UNKNOWN[label] = []
    if mob_key.startswith("new9:"):
        e = NEW9[mob_key[5:]]
        for b in e["bosses"]:
            lv = parse_level(b.get("level"))
            if not lv:
                report.append(f"{label}: skipped boss '{b['name']}' (level {b.get('level')!r}: not published)")
                UNKNOWN[label].append(b["name"])
                continue
            out.append(dict(n=b["name"], lo=lv[0], hi=lv[1], elite=True, boss=True, skull=False))
        for t in e["trash"]:
            out.append(dict(n=t["name"], lo=t["minLevel"], hi=t["maxLevel"], elite=bool(t["elite"]), boss=False,
                            skull=False))
        return out, "wiki", e["sources"][:3]
    e = MOB_LEVELS[mob_key]
    for x in e["npcs"]:
        if x.get("excludedFromRange"):
            continue
        skull = "??" in (x.get("note") or "")
        out.append(dict(n=x["name"], lo=x["minLevel"], hi=x["maxLevel"], elite=x["classification"] in ELITE_CLASSES,
                        boss=x["classification"] == "boss", skull=skull))
    if e["source_kind"] != "forever":
        report.append(f"{label}: WARNING source_kind {e['source_kind']}")
    return out, "wowhead", e["source_url"][:2]


def inst_rows(inst_key, wing=None):
    rows = [r for r in INSTANCES if r["key"] == inst_key]
    if wing:
        rows = [r for r in rows if r.get("wing") == wing]
    assert rows, (inst_key, wing)
    return rows


def names_for(inst_key):
    names = set()
    ids = set()
    for r in inst_rows(inst_key):
        ids.update(r["instanceIDs"])
        names.add(r["name_enUS"])
        names.add(r["client_map_name_enUS"])
        for loc, n in r["names"].items():
            if loc == "itIT":  # unverified (no Italian Forever client found): English fallback already included
                continue
            names.add(n)
        for loc, n in (r.get("area_name_variants_not_map_names") or {}).items():
            names.add(n)
    return sorted(names), sorted(ids)


def q(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def lst(xs):
    return "{ " + ", ".join(q(x) for x in xs) + " }" if xs else "{}"


def mob_lines(mobs, indent):
    lines = [indent + "mobs = {"]
    for m in sorted(mobs, key=lambda m: (m["lo"], m["hi"], m["n"])):
        flags = []
        if m["elite"]:
            flags.append("elite = true")
        if m["boss"]:
            flags.append("boss = true")
        if m["skull"]:
            flags.append("skull = true")
        lines.append(f"{indent}\t{{ n = {q(m['n'])}, lo = {m['lo']}, hi = {m['hi']}" +
                     ("" if not flags else ", " + ", ".join(flags)) + " },")
    lines.append(indent + "},")
    return lines


def band(mobs):
    return min(m["lo"] for m in mobs), max(m["hi"] for m in mobs)


out = []
w = out.append
w('''-- Greyed Out - dungeon data for World of Warcraft: Forever (patch 1.60.1).
-- GENERATED by tools/gen_dungeons.py from the research JSON in tools/data/.
-- Do not edit by hand: change the generator or its data and re-run it.
-- Pure Lua (no WoW API). See docs/DATA_SOURCES.md for every source.
--
-- Fields
--   key          unique id used by the addon and saved selections
--   name         English name; names = every localized client name (detection)
--   instanceIDs  GetInstanceInfo() instance IDs on Forever (wings share their parent's)
--   aliases      other names players use; short = abbreviations for /greyed check
--   min, max     recommended level range (see `source`)
--   mobs         every hostile NPC type: n = name, lo..hi = level range,
--                elite / boss / skull flags (skull = "??" in the client; its
--                database level is kept, and it is never grey to anyone)
--   mobMin/Max   lowest and highest mob level (derived from mobs)
--   estimated    true only when no real mob data exists (none today)
--   mobSource    "wowhead" (Wowhead Forever NPC tabs) or "wiki" (warcraft.wiki.gg)
--   unknownBosses bosses/rares with no published level: left out of mobs, noted in the UI
--   wings        sub-dungeons; subzones = English subzone hints (unverified)
local _, ns = ...
ns = ns or {}

local Data = {}
ns.Data = Data

-- Fallback for an entry with no mob data: mobs from (min - 3) to max.
function Data.EstimateMobBand(minLevel, maxLevel)
	local lo = math.max(1, minLevel - 3)
	return lo, maxLevel
end

Data.SOURCES = {
	wowhead = "''' + WH + '''",
	icyVeins = "''' + IV + '''",
	icyVeinsNew = "''' + IV9 + '''",
}

Data.dungeons = {''')

total_npcs = 0
for (key, name, lo, hi, zone, new, aliases, short, access, src, comment, mob_key, inst_key, wings) in META:
    names, ids = names_for(inst_key)
    w("\t{")
    w(f"\t\tkey = {q(key)},")
    w(f"\t\tname = {q(name)},")
    w(f"\t\taliases = {lst(aliases)},")
    w(f"\t\tshort = {lst(short)},")
    w(f"\t\tnames = {lst(names)},")
    w(f"\t\tinstanceIDs = {{ {', '.join(str(i) for i in ids)} }},")
    w(f"\t\tmin = {lo}, max = {hi},")
    w(f"\t\tzone = {q(zone)},")
    if access:
        w(f"\t\taccess = {q(access)},")
    if new:
        w("\t\tisNew = true,")
    w("\t\tsource = {")
    for u in src.split(" ; "):
        w(f"\t\t\t{q(u)},")
    w("\t\t},")
    if comment:
        w(f"\t\t-- Note: {comment}")
    if mob_key:
        mobs, kind, urls = mobs_for(mob_key, key)
        total_npcs += len(mobs)
        mlo, mhi = band(mobs)
        w(f"\t\tmobMin = {mlo}, mobMax = {mhi}, estimated = false, mobSource = {q(kind)},")
        w(f"\t\tmobURLs = {lst(urls)},")
        if UNKNOWN.get(key):
            w(f"\t\tunknownBosses = {lst(UNKNOWN[key])}, -- no published level: not counted")
        out.extend(mob_lines(mobs, "\t\t"))
        report.append(f"{key}: {len(mobs)} NPC types, mobs {mlo}-{mhi} ({kind})")
    if wings:
        allmobs = []
        w("\t\twings = {")
        for (wk, wn, wlo, whi, wshort, wmob, winst, subzones) in wings:
            inst_rows(inst_key, winst)  # asserts the wing exists in instances.json
            mobs, kind, urls = mobs_for(wmob, wk)
            total_npcs += len(mobs)
            allmobs += mobs
            mlo, mhi = band(mobs)
            w("\t\t\t{")
            w(f"\t\t\t\tkey = {q(wk)}, name = {q(wn)}, min = {wlo}, max = {whi}, short = {lst(wshort)},")
            w(f"\t\t\t\tsubzones = {lst(subzones)},")
            w(f"\t\t\t\tmobMin = {mlo}, mobMax = {mhi}, estimated = false, mobSource = {q(kind)},")
            w(f"\t\t\t\tmobURLs = {lst(urls)},")
            out.extend(mob_lines(mobs, "\t\t\t\t"))
            w("\t\t\t},")
            report.append(f"{wk}: {len(mobs)} NPC types, mobs {mlo}-{mhi} ({kind})")
        w("\t\t},")
        mlo, mhi = band(allmobs)
        w(f"\t\tmobMin = {mlo}, mobMax = {mhi}, estimated = false, -- whole instance; evaluate a wing")
    w("\t},")

with open(os.path.join(HERE, "dungeons_runtime.lua"), encoding="utf-8") as f:
    w("}\n")
    w(f.read())

path = os.path.join(ROOT, "GreyedOut", "Data", "Dungeons.lua")
with open(path, "w", encoding="utf-8") as f:
    f.write("\n".join(out))
print("\n".join(report))
print(f"ok: {len(META)} dungeons, {total_npcs} NPC types -> {path}", file=sys.stderr)
