# Generates GreyedOut/Data/Dungeons.lua from the table below (dev helper, not shipped).
WH = "https://www.wowhead.com/forever/guide/dungeons-overview-locations-details"
IV = "https://www.icy-veins.com/wow-forever/dungeons-overview"
IV9 = "https://www.icy-veins.com/wow-forever/news/all-9-new-wow-forever-dungeons-previewed-how-to-access-level-ranges-locations-and-more/"
IVK = "https://www.icy-veins.com/wow/news/kroldok-stronghold-dungeon-level-range-change-all-9-dungeons-listed/"
def band(lo, hi):
    mlo = max(1, lo - 3)
    mhi = hi + 2 if hi >= 60 else hi
    return mlo, mhi
# key, name, min, max, zone, isNew, classicID, aliases, short, access, source, comment, wings
D = [
 ("rfc","Ragefire Chasm",13,18,"Orgrimmar",False,389,[],["rfc"],"Inside Orgrimmar (Horde city).",WH,None,None),
 ("hot","The Hall of Thanes",13,18,"Ironforge",True,None,["Hall of Thanes"],["hot","thanes"],"Beneath Ironforge, in Alliance territory.",WH+" ; "+IV9,"Icy Veins overview lists 13-20.",None),
 ("rol","Ruins of Lordaeron",15,20,"Tirisfal Glades",True,None,[],["rol","lordaeron"],"Ruined city above the Undercity, in Horde territory.",WH+" ; "+IV9,"Icy Veins overview lists 15-22.",None),
 ("wc","Wailing Caverns",15,25,"The Barrens",False,43,[],["wc"],None,WH,"Icy Veins overview lists 15-24.",None),
 ("dm","The Deadmines",18,23,"Westfall",False,36,["Deadmines"],["vc","deadmines"],None,WH,"Icy Veins overview lists 17-26.",None),
 ("sfk","Shadowfang Keep",22,30,"Silverpine Forest",False,33,[],["sfk"],None,WH,"Icy Veins overview lists 20-30.",None),
 ("stocks","The Stockade",22,30,"Stormwind City",False,34,["Stormwind Stockade","Stockade","The Stockades"],["stocks","stockade"],"Inside Stormwind (Alliance city).",WH,"Icy Veins overview lists 24-32.",None),
 ("exc","Excavation Site: Wetlands",24,29,"Wetlands",True,None,["Excavation Site"],["exc","excavation"],"Near Thelgen Rock and Dun Algaz in the Wetlands.",WH+" ; "+IV9,"Icy Veins overview lists 26-33.",None),
 ("bfd","Blackfathom Deeps",24,32,"Ashenvale",False,48,[],["bfd"],None,WH,None,None),
 ("dal","City of Dalaran",28,33,"Alterac Mountains",True,None,["Dalaran"],["dal","dalaran"],"Needs an attunement chain (Alliance: Southshore, Horde: Tarren Mill). Enter through the sewers.",WH+" ; "+IV9,"Icy Veins overview lists 28-35.",None),
 ("sm","Scarlet Monastery",28,45,"Tirisfal Glades",False,189,[],["sm"],None,WH,"Wing ranges from Wowhead; Icy Veins lists GY 30-38, Lib 33-41, Arm 36-44, Cath 38-46.",[
   ("sm_gy","Graveyard",28,38,["gy","graveyard"]),
   ("sm_lib","Library",29,39,["lib","library"]),
   ("sm_arm","Armory",32,42,["arm","armory","armoury"]),
   ("sm_cath","Cathedral",35,45,["cath","cathedral"]),
 ]),
 ("gnomer","Gnomeregan",29,38,"Dun Morogh",False,90,[],["gnomer","gnome"],None,WH,None,None),
 ("rfk","Razorfen Kraul",30,40,"The Barrens",False,47,[],["rfk"],None,WH,"Icy Veins overview lists 29-38.",None),
 ("drowned","The Drowned City",35,40,"Stranglethorn Vale",True,None,["Drowned City"],["drowned"],"Entrance is underwater off the coast west of Grom'gol.",WH+" ; "+IV9,None,None),
 ("rfd","Razorfen Downs",37,46,"The Barrens",False,129,[],["rfd"],None,IV,"Wowhead's summary table says 40-50 but its own section says 37-46; Icy Veins says 37-46.",None),
 ("kroldok","Krol'dok Stronghold",40,45,"Riverglades",True,None,["Kroldok Stronghold"],["kroldok","krol"],None,WH+" ; "+IVK,"First announced as 40-55; Blizzard corrected it to 40-45.",None),
 ("ulda","Uldaman",42,52,"Badlands",False,70,[],["ulda","uld"],None,WH,"Icy Veins overview lists 41-51.",None),
 ("zf","Zul'Farrak",44,54,"Tanaris",False,209,["Zul Farrak"],["zf"],None,WH,None,None),
 ("mara","Maraudon",45,57,"Desolace",False,349,[],["mara"],None,WH,"Icy Veins overview lists 46-55.",[
   ("mara_wicked","Wicked Grotto",45,53,["purple","wicked"]),
   ("mara_foul","Foulspore Cavern",45,53,["orange","foulspore"]),
   ("mara_falls","Earth Song Falls",48,57,["inner","falls","princess"]),
 ]),
 ("alcaz","Alcaz Prison",48,53,"Dustwallow Marsh",True,None,["Alcaz Island Prison"],["alcaz"],"On Alcaz Island off Dustwallow Marsh.",WH+" ; "+IV9,None,None),
 ("st","Sunken Temple",50,60,"Swamp of Sorrows",False,109,["The Temple of Atal'Hakkar","Temple of Atal'Hakkar"],["st","sunken"],None,WH,None,None),
 ("brd","Blackrock Depths",52,60,"Searing Gorge / Burning Steppes",False,230,[],["brd"],None,WH,None,None),
 ("blackmaw","Blackmaw Hold",55,60,"Azshara",True,None,[],["blackmaw"],"Behind a long-sealed gate in Azshara.",WH+" ; "+IV9,None,None),
 ("brs","Blackrock Spire",55,60,"Searing Gorge / Burning Steppes",False,229,[],["brs"],None,WH,"Upper: Wowhead 58-60, Icy Veins 59-60. Upper was a 10-player instance in Classic Era; Forever group size not verified.",[
   ("brs_lower","Lower",55,60,["lbrs","lower"]),
   ("brs_upper","Upper",58,60,["ubrs","upper"]),
 ]),
 ("shaper","Shaper's Terrace",58,60,"Un'Goro Crater",True,None,["Shapers Terrace"],["shaper","shapers"],"Bring power crystals from around Un'Goro to the consoles inside.",WH+" ; "+IV9,None,None),
 ("diremaul","Dire Maul",54,60,"Feralas",False,429,[],["diremaul"],None,WH+" ; "+IV,"Wowhead lists the whole instance as 58-60; wing ranges from Icy Veins.",[
   ("dm_east","East",54,60,["dme","east"]),
   ("dm_west","West",56,60,["dmw","west"]),
   ("dm_north","North",56,60,["dmn","north","tribute"]),
 ]),
 ("scholo","Scholomance",58,60,"Western Plaguelands",False,289,[],["scholo","scholomance"],None,WH,None,None),
 ("strat","Stratholme",58,60,"Eastern Plaguelands",False,329,[],["strat"],None,WH+" ; "+IV,None,[
   ("strat_live","Live",58,60,["live","living"]),
   ("strat_ud","Undead",58,60,["ud","undead"]),
 ]),
]
def q(s): return '"' + s.replace('\\','\\\\').replace('"','\\"') + '"'
def lst(xs): return "{ " + ", ".join(q(x) for x in xs) + " }" if xs else "{}"
out = []
w = out.append
w('''-- Greyed Out - dungeon data for World of Warcraft: Forever (patch 1.60.1).
-- Generated by tools/gen_dungeons.py: edit the table there and re-run it. Pure Lua (no WoW API).
--
-- Fields
--   key          unique id used by the addon and saved selections
--   name         English instance name (also used to auto-detect the instance)
--   aliases      other names the client or players may use
--   short        abbreviations accepted by /greyed check
--   min, max     recommended level range (see `source`)
--   mobMin/Max   level band of the mobs and bosses inside
--   estimated    true = mob band derived from the level range, not looked up
--   mobs         optional exact per-mob data: { { level = 17, count = 12 }, ... }
--   zone         where the entrance is
--   access       short access note for the panel (nil = nothing special)
--   isNew        one of the 9 dungeons added in Forever
--   classicMapID instance ID used by Classic Era (UNVERIFIED for Forever; only a
--                fallback match after the name match fails)
--   wings        sub-dungeons with their own ranges
--   source       list of pages the level range comes from
--
-- How the estimated mob bands were made (no verified per-mob data was found):
--   mobMin = max(1, min - 3);  mobMax = max, plus 2 when max is 60 (elite bosses).
-- Change EstimateMobBand below and regenerate if better data appears.
-- See docs/DATA_SOURCES.md for every source and what is verified.
local _, ns = ...
ns = ns or {}

local Data = {}
ns.Data = Data

-- The rule used to estimate the mob band from a level range.
function Data.EstimateMobBand(minLevel, maxLevel)
	local lo = math.max(1, minLevel - 3)
	local hi = maxLevel >= 60 and (maxLevel + 2) or maxLevel
	return lo, hi
end

Data.SOURCES = {
	wowhead = "''' + WH + '''",
	icyVeins = "''' + IV + '''",
	icyVeinsNew = "''' + IV9 + '''",
}

Data.dungeons = {''')
for (key,name,lo,hi,zone,new,cid,aliases,short,access,src,comment,wings) in D:
    mlo,mhi = band(lo,hi)
    w("\t{")
    w(f"\t\tkey = {q(key)},")
    w(f"\t\tname = {q(name)},")
    w(f"\t\taliases = {lst(aliases)},")
    w(f"\t\tshort = {lst(short)},")
    w(f"\t\tmin = {lo}, max = {hi},")
    w(f"\t\tmobMin = {mlo}, mobMax = {mhi}, estimated = true,")
    w(f"\t\tzone = {q(zone)},")
    if access: w(f"\t\taccess = {q(access)},")
    if new: w("\t\tisNew = true,")
    if cid: w(f"\t\tclassicMapID = {cid}, -- Classic Era ID, unverified in Forever")
    w("\t\tsource = {")
    for u in src.split(" ; "): w(f"\t\t\t{q(u)},")
    w("\t\t},")
    if comment: w(f"\t\t-- Note: {comment}")
    if wings:
        w("\t\twings = {")
        for (wk,wn,wlo,whi,wshort) in wings:
            a,b = band(wlo,whi)
            w(f"\t\t\t{{ key = {q(wk)}, name = {q(wn)}, min = {wlo}, max = {whi}, mobMin = {a}, mobMax = {b}, estimated = true, short = {lst(wshort)} }},")
        w("\t\t},")
    w("\t},")
w('''}

-- Flat list of selectable entries: dungeons without wings, plus every wing
-- (with a link back to its parent). Built once; Calc and the UI use this.
local entries, byKey = {}, {}
for _, dungeon in ipairs(Data.dungeons) do
	byKey[dungeon.key] = dungeon
	if dungeon.wings then
		for _, wing in ipairs(dungeon.wings) do
			wing.parent = dungeon
			wing.fullName = dungeon.name .. ": " .. wing.name
			wing.zone = dungeon.zone
			wing.access = dungeon.access
			wing.source = dungeon.source
			wing.isNew = dungeon.isNew
			byKey[wing.key] = wing
			entries[#entries + 1] = wing
		end
	else
		entries[#entries + 1] = dungeon
	end
	dungeon.fullName = dungeon.name
end
table.sort(entries, function(a, b)
	if a.min ~= b.min then return a.min < b.min end
	if a.max ~= b.max then return a.max < b.max end
	return a.fullName < b.fullName
end)
Data.entries = entries
Data.byKey = byKey

-- Lower-case, drop a leading "the " and anything that is not a letter or digit.
function Data.Normalize(text)
	if type(text) ~= "string" then return "" end
	text = text:lower():gsub("^the ", "")
	return (text:gsub("[^%w]", ""))
end

-- Find a dungeon (parent level, not wing) by its in-game instance name.
function Data.FindByInstanceName(instanceName)
	local wanted = Data.Normalize(instanceName)
	if wanted == "" then return nil end
	for _, dungeon in ipairs(Data.dungeons) do
		if Data.Normalize(dungeon.name) == wanted then
			return dungeon
		end
		for _, alias in ipairs(dungeon.aliases or {}) do
			if Data.Normalize(alias) == wanted then
				return dungeon
			end
		end
	end
	return nil
end

-- Fallback: match an instance ID (learned IDs first, then Classic Era IDs).
function Data.FindByInstanceID(instanceID, learned)
	if type(instanceID) ~= "number" then return nil end
	if learned and learned[instanceID] and byKey[learned[instanceID]] then
		return byKey[learned[instanceID]]
	end
	for _, dungeon in ipairs(Data.dungeons) do
		if dungeon.classicMapID == instanceID then
			return dungeon
		end
	end
	return nil
end

local function Words(text)
	local words = {}
	for word in text:lower():gmatch("[%w']+") do
		words[#words + 1] = Data.Normalize(word)
	end
	return words
end

local function MatchesName(entry, query)
	if Data.Normalize(entry.fullName or entry.name) == query then return true end
	if Data.Normalize(entry.name) == query and not entry.parent then return true end
	for _, alias in ipairs(entry.aliases or {}) do
		if Data.Normalize(alias) == query then return true end
	end
	for _, short in ipairs(entry.short or {}) do
		if short == query then return true end
	end
	return false
end

-- Find an entry (dungeon or wing) from free text typed by the player.
-- Accepts full names, aliases, abbreviations ("rfc", "sm gy", "dme", "ubrs"),
-- and unique prefixes/substrings ("dead", "scholo").
function Data.Search(text)
	if type(text) ~= "string" then return nil end
	local query = Data.Normalize(text)
	if query == "" then return nil end

	-- 1. Exact name/alias/abbreviation of a wing or dungeon.
	for _, entry in ipairs(entries) do
		if MatchesName(entry, query) then return entry end
	end
	for _, dungeon in ipairs(Data.dungeons) do
		if MatchesName(dungeon, query) then return dungeon end
	end

	-- 2. "<dungeon> <wing>" such as "sm gy" or "dire maul east".
	local words = Words(text)
	if #words >= 2 then
		for _, dungeon in ipairs(Data.dungeons) do
			if dungeon.wings then
				for split = 1, #words - 1 do
					local head = table.concat(words, "", 1, split)
					local tail = table.concat(words, "", split + 1)
					if MatchesName(dungeon, head) then
						for _, wing in ipairs(dungeon.wings) do
							if Data.Normalize(wing.name) == tail then return wing end
							for _, short in ipairs(wing.short or {}) do
								if short == tail then return wing end
							end
						end
					end
				end
			end
		end
	end

	-- 3. Substring of a full name. One match wins; several wings of the same
	--    dungeon return that dungeon; anything else is ambiguous (nil).
	local matches = {}
	for _, entry in ipairs(entries) do
		if Data.Normalize(entry.fullName):find(query, 1, true) then
			matches[#matches + 1] = entry
		end
	end
	if #matches == 1 then
		return matches[1]
	end
	if #matches > 1 then
		local parent = matches[1].parent
		for _, entry in ipairs(matches) do
			if not parent or entry.parent ~= parent then
				return nil
			end
		end
		return parent
	end
	return nil
end

return Data
''')
open(__import__("os").path.join(__import__("os").path.dirname(__import__("os").path.abspath(__file__)), "..", "GreyedOut", "Data", "Dungeons.lua"),"w").write("\n".join(out))
print("ok", len(D))
