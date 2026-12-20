-- Unit tests for Rules, Calc and Data. Run from anywhere:
--   lua5.1 tests/test_calc.lua
package.path = (debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or ".") .. "/?.lua;" .. package.path
local H = require("harness")
local test, eq, near, truthy, falsy = H.test, H.eq, H.near, H.truthy, H.falsy

local ns = {}
H.load(ns, "Rules.lua")
H.load(ns, "Data/Dungeons.lua")
H.load(ns, "Calc.lua")
local Rules, Calc, Data = ns.Rules, ns.Calc, ns.Data

local function Party(levels)
	local members = {}
	for i, level in ipairs(levels) do
		members[i] = { name = "P" .. i, level = level, class = "WARRIOR", online = true }
	end
	return members
end

-- A synthetic entry with an even mob band.
local function Band(lo, hi, extra)
	local entry = { key = "t" .. lo .. "_" .. hi, name = "Test " .. lo .. "-" .. hi, min = lo + 3, max = hi,
		mobMin = lo, mobMax = hi, estimated = true }
	entry.fullName = entry.name
	for k, v in pairs(extra or {}) do entry[k] = v end
	return entry
end

print("Rules")

test("default threshold is the verified 12, strict 'more than'", function()
	eq(Rules.GROUP_THRESHOLD_DEFAULT, 12, "threshold")
	eq(Rules.GROUP_COMPARISON, "gt", "comparison")
	eq(Rules.MinNullifyingGap(12), 13, "min gap")
end)

test("gap of exactly 12 keeps XP, 13 removes it", function()
	falsy(Rules.GroupNullifies(30, 18, 12), "gap 12")
	truthy(Rules.GroupNullifies(31, 18, 12), "gap 13")
	falsy(Rules.GroupNullifies(18, 30, 12), "member below mob")
end)

test("'ge' comparison is a one-line switch", function()
	truthy(Rules.GroupNullifies(30, 18, 12, "ge"), "gap 12 with ge")
	falsy(Rules.GroupNullifies(29, 18, 12, "ge"), "gap 11 with ge")
end)

test("cutoff and max safe level are inverse", function()
	eq(Rules.GroupCutoff(31, 12), 18, "cutoff")
	eq(Rules.MaxSafeHighestLevel(18, 12), 30, "max safe")
	for level = 14, 60 do
		local cutoff = Rules.GroupCutoff(level, 12)
		truthy(Rules.GroupNullifies(level, cutoff, 12), "nullifies at cutoff " .. level)
		falsy(Rules.GroupNullifies(level, cutoff + 1, 12), "not above cutoff " .. level)
	end
end)

test("threshold is normalised", function()
	eq(Rules.NormalizeThreshold(nil), 12, "nil")
	eq(Rules.NormalizeThreshold("x"), 12, "string")
	eq(Rules.NormalizeThreshold(0 / 0), 12, "NaN")
	eq(Rules.NormalizeThreshold(0), 1, "low clamp")
	eq(Rules.NormalizeThreshold(99), 30, "high clamp")
	eq(Rules.NormalizeThreshold(12.4), 12, "round down")
	eq(Rules.NormalizeThreshold(12.6), 13, "round up")
end)

test("grey formula matches the published table", function()
	local expected = { [1] = 0, [5] = 0, [6] = 1, [10] = 4, [15] = 9, [20] = 13, [25] = 18, [30] = 22,
		[35] = 27, [39] = 31, [40] = 31, [45] = 35, [50] = 39, [55] = 43, [59] = 47, [60] = 47 }
	for level, gray in pairs(expected) do
		eq(Rules.FormulaGrayLevel(level), gray, "grey level at " .. level)
	end
end)

test("grey rule edge cases", function()
	truthy(Rules.IsGreyFor(40, 31), "40 vs 31 is grey")
	falsy(Rules.IsGreyFor(40, 32), "40 vs 32 is not grey")
	falsy(Rules.IsGreyFor(5, 1), "level 5 never sees grey")
	falsy(Rules.IsGreyFor(nil, 10), "unknown player level")
	falsy(Rules.IsGreyFor(40, nil), "unknown mob level")
end)

test("observed grey level from the client overrides the formula", function()
	Rules.ResetObserved()
	truthy(Rules.SetObservedTrivialRange(40, 7), "accepted")
	local gray, observed = Rules.GrayLevel(40)
	eq(gray, 32, "observed grey level")
	eq(observed, true, "flag")
	falsy(Rules.SetObservedTrivialRange(40, 99), "silly range rejected")
	falsy(Rules.SetObservedTrivialRange(0, 5), "level 0 rejected")
	falsy(Rules.SetObservedTrivialRange(40, 7.5), "fraction rejected")
	Rules.ResetObserved()
	eq(Rules.GrayLevel(40), 31, "back to formula")
end)

print("Calc")

test("all-same-level party in its dungeon: full XP", function()
	local dm = Data.byKey.dm
	local result = Calc.EvaluateDungeon(dm, Party({ 20, 20, 20, 20, 20 }))
	eq(result.status, "ok", "status")
	eq(result.noXPShare, 0, "no-XP share")
	eq(#result.culprits, 0, "culprits")
	eq(result.summary.spread, 0, "spread")
	eq(result.estimated, true, "estimated flag")
end)

test("member exactly at the threshold keeps full XP", function()
	local entry = Band(20, 30)
	local result = Calc.EvaluateDungeon(entry, Party({ 22, 23, 32 }))
	eq(result.status, "ok", "status at gap 12")
	eq(result.fullXPMaxHighest, 32, "full XP while highest <= 32")
end)

test("member at threshold + 1 removes XP from the lowest mob", function()
	local entry = Band(20, 30)
	local result = Calc.EvaluateDungeon(entry, Party({ 22, 23, 33 }))
	eq(result.status, "partial", "status at gap 13")
	near(result.noXPShare, 1 / 11, "one level of 11 lost")
	eq(#result.culprits, 1, "one culprit")
	eq(result.culprits[1].level, 33, "culprit level")
	eq(#result.fullCulprits, 0, "nobody greys it all")
	eq(Calc.Percent(result.noXPShare, result.status), 9, "percent")
end)

test("solo player", function()
	local result = Calc.EvaluateDungeon(Data.byKey.dm, Party({ 25 }))
	eq(result.summary.count, 1, "count")
	eq(result.status, "ok", "group rule cannot trigger at this gap")
	near(result.personal[1].greyShare, 4 / 9, "grey share for 25 in mobs 15-23")
	eq(#result.mostlyGrey, 0, "under half is grey")
	near(result.personalShare, 5 / 9, "personal XP share")
end)

test("5-player spread: partial, then greyed out", function()
	local dm = Data.byKey.dm -- estimated mobs 15-23
	eq(dm.mobMin, 15, "mob min")
	eq(dm.mobMax, 23, "mob max")
	local partial = Calc.EvaluateDungeon(dm, Party({ 18, 19, 20, 21, 33 }))
	eq(partial.status, "partial", "status")
	eq(partial.cutoff, 20, "cutoff")
	near(partial.noXPShare, 6 / 9, "share")
	eq(Calc.Percent(partial.noXPShare, "partial"), 67, "percent")
	eq(partial.summary.spread, 15, "spread")

	local greyed = Calc.EvaluateDungeon(dm, Party({ 18, 19, 20, 33, 40 }))
	eq(greyed.status, "greyed", "status")
	eq(greyed.fullCulprits[1].level, 40, "highest named first")
	eq(#greyed.fullCulprits, 1, "only the 40 greys everything")
	eq(#greyed.culprits, 2, "33 also costs some XP")
	eq(#greyed.mostlyGrey, 0, "no mostly-grey note when already greyed out")
end)

test("estimated band vs exact per-mob data", function()
	local members = Party({ 25, 33 })
	local exact = Band(20, 25, { mobs = { { level = 20, count = 9 }, { level = 25, count = 1 } } })
	local band = Band(20, 25)
	local r1 = Calc.EvaluateDungeon(exact, members)
	local r2 = Calc.EvaluateDungeon(band, members)
	near(r1.noXPShare, 0.9, "exact: 9 of 10 mobs are level 20")
	eq(r1.estimated, false, "exact data is not an estimate")
	near(r2.noXPShare, 1 / 6, "band: one level of six")
	eq(r2.estimated, true, "band is an estimate")
	eq(Calc.MobBand(exact), 20, "exact band low")
end)

test("unknown levels and missing entry", function()
	eq(Calc.EvaluateDungeon(Data.byKey.dm, { { name = "X" } }).status, "nolevels", "nolevels")
	eq(Calc.EvaluateDungeon(nil, Party({ 20 })).status, "unknown", "unknown")
	local result = Calc.EvaluateDungeon(Data.byKey.dm, { { name = "A", level = 20 }, { name = "B", level = 0 } })
	eq(result.summary.knownCount, 1, "level 0 ignored")
end)

test("mostly-grey flag for one member", function()
	local entry = Band(30, 33)
	local result = Calc.EvaluateDungeon(entry, Party({ 33, 42 }))
	-- 42: grey at 42-8-1 = 33 -> whole band grey for them; group cutoff 29 -> no group loss
	eq(result.status, "ok", "group still fine")
	eq(#result.mostlyGrey, 1, "one member flagged")
	eq(result.mostlyGrey[1].level, 42, "the 42")
end)

test("mob tooltip check", function()
	falsy(Calc.EvaluateMob(18, Party({ 20, 30 })), "gap 12")
	local culprit, gap = Calc.EvaluateMob(18, Party({ 20, 31, 25 }))
	eq(culprit.level, 31, "culprit")
	eq(gap, 13, "gap shown as 13+")
	falsy(Calc.EvaluateMob(-1, Party({ 60 })), "skull level")
	falsy(Calc.EvaluateMob(10, {}), "no members")
end)

test("threshold option is honoured", function()
	local entry = Band(20, 30)
	eq(Calc.EvaluateDungeon(entry, Party({ 33 }), { threshold = 15 }).status, "ok", "threshold 15")
	eq(Calc.EvaluateDungeon(entry, Party({ 33 }), { threshold = 5 }).status, "partial", "threshold 5")
end)

test("hardcore and raid notes", function()
	local result = Calc.EvaluateDungeon(Data.byKey.dm, Party({ 20, 60 }), { hardcore = true, isRaid = true })
	local notes = table.concat(result.notes, ",")
	eq(notes, "HC_LOCKOUT,HC_SIXTY,RAID", "notes")
	eq(#Calc.EvaluateDungeon(Data.byKey.dm, Party({ 20 })).notes, 0, "no notes by default")
end)

test("partial percent never shows 0 or 100", function()
	eq(Calc.Percent(0.001, "partial"), 1, "low")
	eq(Calc.Percent(0.999, "partial"), 99, "high")
	eq(Calc.Percent(1, "greyed"), 100, "greyed")
end)

test("recommender ordering on synthetic entries", function()
	local a = Band(17, 30) -- min 20
	local b = Band(25, 38) -- min 28
	local c = Band(37, 50) -- min 40: too high for avg 30
	local d = Band(7, 15)  -- greyed out for a 30
	local list = Calc.Recommend({ a, b, c, d }, Party({ 30, 30, 30 }))
	eq(#list, 2, "two candidates")
	eq(list[1].entry, b, "full-XP entry first")
	eq(list[2].entry, a, "partial entry second")
end)

test("recommender ordering properties on real data", function()
	for _, levels in ipairs({ { 30, 30, 30, 30, 30 }, { 18, 19, 20, 21, 33 }, { 45, 46, 48, 50, 52 }, { 58, 60, 60, 59, 60 } }) do
		local list = Calc.Recommend(Data.entries, Party(levels))
		truthy(#list > 0, "has results for " .. table.concat(levels, ","))
		for i = 2, #list do
			local prev, cur = list[i - 1], list[i]
			local bp, bc = math.floor(prev.xpShare * 20 + 0.5), math.floor(cur.xpShare * 20 + 0.5)
			truthy(bp >= bc, "xp share non-increasing at " .. i)
			if bp == bc then
				local pp, pc = math.floor(prev.personalShare * 20 + 0.5), math.floor(cur.personalShare * 20 + 0.5)
				truthy(pp >= pc, "personal share non-increasing at " .. i)
			end
		end
		local median = Calc.Summarize(Party(levels)).median
		for _, r in ipairs(list) do
			truthy(median >= r.entry.min - Calc.ELIGIBLE_BELOW_MIN, "eligible: " .. r.entry.fullName)
		end
	end
end)

test("recommender falls back to closest fits when nothing gives XP", function()
	local list = Calc.Recommend({ Band(7, 15), Band(10, 18), Band(12, 20), Band(14, 22) }, Party({ 60 }))
	eq(#list, 3, "three fallbacks")
	for _, r in ipairs(list) do
		eq(r.xpShare, 0, "all greyed")
	end
	eq(list[1].entry.mobMin, 14, "closest first")
end)

test("median resists one high-level member", function()
	eq(Calc.Summarize(Party({ 15, 15, 16, 17, 60 })).median, 16, "odd count")
	eq(Calc.Summarize(Party({ 20, 30 })).median, 25, "even count")
	local list = Calc.Recommend(Data.entries, Party({ 15, 15, 16, 17, 60 }))
	for _, r in ipairs(list) do
		truthy(r.entry.min <= 18, "carry group gets low dungeons: " .. r.entry.fullName)
		eq(r.status, "greyed", "and they are all greyed out")
	end
end)

test("recommender returns nothing without levels", function()
	eq(#Calc.Recommend(Data.entries, { { name = "X" } }), 0, "empty")
end)

print("Data")

test("every entry is well formed", function()
	local keys = {}
	for _, entry in pairs(Data.byKey) do
		truthy(not keys[entry.key], "unique key " .. entry.key)
		keys[entry.key] = true
		truthy(entry.min <= entry.max, entry.key .. " range")
		truthy(entry.mobMin <= entry.mobMax, entry.key .. " mob band")
		truthy(entry.max <= 60 and entry.min >= 1, entry.key .. " within 1-60")
		truthy(entry.source and #entry.source > 0, entry.key .. " has a source")
		eq(entry.estimated, true, entry.key .. " marked estimated (no verified mob levels yet)")
		local lo, hi = Data.EstimateMobBand(entry.min, entry.max)
		eq(entry.mobMin, lo, entry.key .. " mobMin follows the estimate rule")
		eq(entry.mobMax, hi, entry.key .. " mobMax follows the estimate rule")
	end
end)

test("the nine new dungeons have the announced ranges", function()
	local expected = {
		hot = { 13, 18 }, rol = { 15, 20 }, exc = { 24, 29 }, dal = { 28, 33 }, drowned = { 35, 40 },
		kroldok = { 40, 45 }, alcaz = { 48, 53 }, blackmaw = { 55, 60 }, shaper = { 58, 60 },
	}
	local count = 0
	for key, range in pairs(expected) do
		local entry = Data.byKey[key]
		truthy(entry and entry.isNew, key .. " exists and is new")
		eq(entry.min, range[1], key .. " min")
		eq(entry.max, range[2], key .. " max")
		count = count + 1
	end
	local news = 0
	for _, dungeon in ipairs(Data.dungeons) do
		if dungeon.isNew then news = news + 1 end
	end
	eq(news, count, "exactly nine new dungeons")
end)

test("access notes required by the brief", function()
	truthy(Data.byKey.dal.access:find("attunement"), "Dalaran attunement")
	truthy(Data.byKey.shaper.access:find("power crystals"), "Shaper's crystals")
	truthy(Data.byKey.drowned.access:find("underwater"), "Drowned City underwater")
	truthy(Data.byKey.hot.access:find("Alliance"), "Hall of Thanes faction")
	truthy(Data.byKey.rol.access:find("Horde"), "Ruins of Lordaeron faction")
end)

test("entries are sorted by level and include wings, not parents", function()
	for i = 2, #Data.entries do
		truthy(Data.entries[i - 1].min <= Data.entries[i].min, "sorted at " .. i)
	end
	for _, entry in ipairs(Data.entries) do
		falsy(entry.wings, "no parent in flat list: " .. entry.key)
	end
	eq(Data.byKey.sm_gy.parent, Data.byKey.sm, "wing parent link")
	eq(Data.byKey.sm_gy.fullName, "Scarlet Monastery: Graveyard", "wing full name")
end)

test("search by name, alias, abbreviation and wing", function()
	eq(Data.Search("deadmines"), Data.byKey.dm, "name without 'the'")
	eq(Data.Search("The Deadmines"), Data.byKey.dm, "full name")
	eq(Data.Search("vc"), Data.byKey.dm, "abbreviation")
	eq(Data.Search("sm gy"), Data.byKey.sm_gy, "dungeon + wing code")
	eq(Data.Search("scarlet monastery library"), Data.byKey.sm_lib, "dungeon + wing name")
	eq(Data.Search("dire maul east"), Data.byKey.dm_east, "dire maul east")
	eq(Data.Search("ubrs"), Data.byKey.brs_upper, "ubrs")
	eq(Data.Search("scarlet"), Data.byKey.sm, "several wings -> parent")
	eq(Data.Search("krol'dok"), Data.byKey.kroldok, "apostrophe")
	eq(Data.Search("shaper's terrace"), Data.byKey.shaper, "full new name")
	eq(Data.Search("zzz"), nil, "no match")
	eq(Data.Search(""), nil, "empty")
end)

test("instance detection by name and ID", function()
	eq(Data.FindByInstanceName("The Deadmines"), Data.byKey.dm, "The Deadmines")
	eq(Data.FindByInstanceName("Hall of Thanes"), Data.byKey.hot, "alias")
	eq(Data.FindByInstanceName("The Temple of Atal'Hakkar"), Data.byKey.st, "Sunken Temple alias")
	eq(Data.FindByInstanceName("Stormwind City"), nil, "not a dungeon")
	eq(Data.FindByInstanceID(36), Data.byKey.dm, "classic ID fallback")
	eq(Data.FindByInstanceID(99999, { [99999] = "shaper" }), Data.byKey.shaper, "learned ID")
	eq(Data.FindByInstanceID(nil), nil, "nil ID")
end)

H.finish()
