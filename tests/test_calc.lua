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
	eq(Rules.NormalizeThreshold(99), 20, "high clamp (matches the options slider)")
	eq(Rules.NormalizeThreshold(12.4), 12, "round down")
	eq(Rules.NormalizeThreshold(12.6), 13, "round up")
end)

test("grey table matches the client table at every level 1-60", function()
	local expected = { [1] = 0, [5] = 0, [6] = 1, [9] = 4, [10] = 4, [15] = 9, [20] = 13, [25] = 18, [30] = 22,
		[35] = 27, [39] = 31, [40] = 31, [45] = 35, [50] = 39, [55] = 43, [59] = 47, [60] = 47 }
	for level, gray in pairs(expected) do
		eq(Rules.FormulaGrayLevel(level), gray, "grey level at " .. level)
	end
	-- warcraft.wiki.gg formula for 1-59 (6-39: L - floor(L/10) - 5; 40-59: L - floor(L/5) - 1)
	for level = 1, 59 do
		local wiki = level <= 5 and 0 or (level < 40 and level - math.floor(level / 10) - 5 or level - math.floor(level / 5) - 1)
		eq(Rules.FormulaGrayLevel(level), wiki, "wiki formula at " .. level)
	end
end)

test("grey rule edge cases", function()
	truthy(Rules.IsGreyFor(40, 31), "40 vs 31 is grey")
	falsy(Rules.IsGreyFor(40, 32), "40 vs 32 is not grey")
	falsy(Rules.IsGreyFor(5, 1), "level 5 never sees grey")
	falsy(Rules.IsGreyFor(nil, 10), "unknown player level")
	falsy(Rules.IsGreyFor(40, nil), "unknown mob level")
end)

test("observed grey level is used for the player only, and validated", function()
	Rules.ResetObserved()
	truthy(Rules.SetObservedTrivialRange(40, 7), "accepted (grey 32, within 2 of the table)")
	local gray, observed = Rules.GrayLevel(40, true)
	eq(gray, 32, "player's observed grey level")
	eq(observed, true, "flag")
	eq(Rules.GrayLevel(40), 31, "other members keep the verified table")
	falsy(Rules.SetObservedTrivialRange(40, 99), "silly range rejected")
	falsy(Rules.SetObservedTrivialRange(40, 2), "range far from the table rejected (grey 37)")
	falsy(Rules.SetObservedTrivialRange(0, 5), "level 0 rejected")
	falsy(Rules.SetObservedTrivialRange(40, 7.5), "fraction rejected")
	local clean = Rules.LoadObserved({ [29] = 22, [40] = 99, [30] = -5, foo = 3, [45] = 45 })
	eq(clean[29], 22, "good value kept")
	eq(clean[40], nil, "99 dropped")
	eq(clean[30], nil, "negative dropped")
	eq(clean[45], nil, "grey >= level dropped")
	Rules.ResetObserved()
	eq(Rules.GrayLevel(40, true), 31, "back to the table")
end)

test("float32 helpers mirror C++", function()
	eq(Rules.F32(0.1), 0.100000001490116119384765625, "0.1f")
	eq(Rules.F32(1.4), 1.39999997615814208984375, "1.4f")
	eq(Rules.RoundHalfEven(2.5), 2, "nearbyint 2.5")
	eq(Rules.RoundHalfEven(3.5), 4, "nearbyint 3.5")
	eq(Rules.RoundHalfUp(2.5), 3, "round 2.5")
end)

print("Rules.MemberGetsXP")

test("reasons", function()
	local ok, reason, xp = Rules.MemberGetsXP(29, 16, { 29 })
	falsy(ok, "solo 29 vs 16")
	eq(reason, "grey_personal", "personal grey wins over the 12-level gap")
	eq(xp, 0, "xp")
	ok, reason = Rules.MemberGetsXP(18, 17, { 18, 31 })
	eq(reason, "group_gap", "18 with a 31 vs mob 17")
	ok, reason = Rules.MemberGetsXP(60, 55, { 60 })
	eq(reason, "max_level", "level 60")
	ok, reason = Rules.MemberGetsXP(34, 29, { 38, 34, 31 }, { rule = "nov13_trivial_any" })
	eq(reason, "grey_highest", "Nov 13 rule: grey to the 38")
	ok, reason = Rules.MemberGetsXP(34, 29, { 38, 34, 31 }, { inDungeon = false, worldGreyHighest = true })
	eq(reason, "grey_highest", "optional open-world rule")
	ok, reason, xp = Rules.MemberGetsXP(34, 29, { 38, 34, 31 })
	truthy(ok and reason == "ok" and xp > 0, "current rule: the 34 gets XP")
	eq(select(2, Rules.MemberGetsXP(nil, 10, {})), "unknown", "unknown level")
end)

test("the 12-level rule: gap 12 keeps XP, 13 removes it, configurable", function()
	-- the 25 (grey 18) is never grey to mob 21; only the 12-level rule can zero it
	truthy(Rules.MemberGetsXP(25, 21, { 25, 33 }), "33 vs 21: gap 12")
	eq(select(2, Rules.MemberGetsXP(25, 21, { 25, 34 })), "group_gap", "34 vs 21: gap 13")
	eq(select(2, Rules.MemberGetsXP(25, 21, { 25, 33 }, { comparison = "ge" })), "group_gap", "ge: gap 12")
	truthy(Rules.MemberGetsXP(25, 21, { 25, 34 }, { threshold = 13 }), "threshold 13")
	truthy(Rules.MemberGetsXP(25, 21, { 25, 40 }, { inDungeon = false }), "open world: no group rule")
	truthy(Rules.MemberGetsXP(25, 21, { 25, 40 }, { rule = "none" }), "rule off")
	-- article boundary examples: 42 vs 30 gets XP, 43 vs 30 gets 0 (for the lower member)
	truthy(Rules.MemberGetsXP(32, 30, { 32, 42 }), "42 vs 30")
	falsy(Rules.MemberGetsXP(32, 30, { 32, 43 }), "43 vs 30")
end)

test("XP estimates: worked examples from xp_rules.md", function()
	-- b. solo 22 vs a level-16 elite boss in RFC: ~105.7 -> 106; normal 42.3 -> 42
	eq(select(3, Rules.MemberGetsXP(22, 16, { 22 }, { elite = true })), 106, "solo 22 vs 16 elite")
	eq(select(3, Rules.MemberGetsXP(22, 16, { 22 })), 42, "solo 22 vs 16 normal")
	-- c. 18s with a 31 vs mob 19/20/21: 20.8 / 21.8 / 22.8
	local party = { 31, 18, 18, 18, 18 }
	eq(select(3, Rules.MemberGetsXP(18, 19, party)), 21, "mob 19")
	eq(select(3, Rules.MemberGetsXP(18, 20, party)), 22, "mob 20")
	eq(select(3, Rules.MemberGetsXP(18, 21, party)), 23, "mob 21")
	-- open world has no 0.6 multiplier and x2 elites
	eq(select(3, Rules.MemberGetsXP(30, 30, { 30 }, { inDungeon = false })), 195, "solo same level open world")
	eq(select(3, Rules.MemberGetsXP(30, 30, { 30 }, { inDungeon = false, elite = true })), 390, "x2 elite open world")
	eq(select(3, Rules.MemberGetsXP(30, 30, { 30 })), 117, "x0.6 in a dungeon")
	eq(Rules.DUNGEON_KILL_MULTIPLIER, 0.60, "multiplier constant")
end)

test("FullXPMaxHighest is the min of the group rule, the grey rule and 60", function()
	eq(Rules.FullXPMaxHighest(13), 18, "RFC")
	eq(Rules.FullXPMaxHighest(16), 22, "Deadmines")
	eq(Rules.FullXPMaxHighest(55), 60, "capped at 60")
	for lo = 1, 63 do
		local n = Rules.FullXPMaxHighest(lo)
		falsy(Rules.IsGreyFor(n, lo) and n > 1, "no grey at N for " .. lo)
		falsy(Rules.GroupNullifies(n, lo), "no gap at N for " .. lo)
		truthy(n == 60 or Rules.IsGreyFor(n + 1, lo) or Rules.GroupNullifies(n + 1, lo), "N is the highest for " .. lo)
	end
end)

print("Calc")

test("all-same-level party in its dungeon: everyone gets XP from every mob", function()
	local result = Calc.EvaluateDungeon(Data.byKey.dm, Party({ 20, 20, 20, 20, 20 }))
	eq(result.status, "ok", "status")
	eq(result.noXPShare, 0, "no-XP share")
	eq(#result.culprits, 0, "culprits")
	eq(result.summary.spread, 0, "spread")
	eq(result.estimated, false, "real mob data")
	truthy(result.personal[1].xpNormal > 0 and result.personal[1].xpElite > result.personal[1].xpNormal, "estimates")
end)

test("member exactly at the threshold keeps XP; one more level removes the lowest mob", function()
	-- Band 30-40 so nobody's own grey level matters: grey(42)=33... use members 34-42.
	local entry = Band(30, 40)
	local fine = Calc.EvaluateDungeon(entry, Party({ 37, 38, 42 }))
	-- grey(42) = 33: the 42 loses 30-33 personally, the group rule is silent (gap 12)
	eq(fine.groupNoXPShare, 0, "gap 12: group rule silent")
	eq(#fine.culprits, 0, "no culprit at gap 12")
	local gap = Calc.EvaluateDungeon(entry, Party({ 37, 38, 43 }))
	near(gap.groupNoXPShare, 1 / 11, "gap 13 removes mob 30 for everyone")
	eq(#gap.culprits, 1, "one culprit")
	eq(gap.culprits[1].level, 43, "culprit level")
	eq(#gap.fullCulprits, 0, "nobody greys it all")
	near(gap.personal[3].gapShare, 1 / 11, "the 37 loses one level to the group rule")
	near(gap.personal[2].greyShare, 1 / 11, "the 38 loses mob 30 to its own grey level (38 -> 30)")
end)

test("solo player: personal grey rule decides", function()
	local result = Calc.EvaluateDungeon(Data.byKey.rfc, Party({ 29 }))
	eq(result.status, "greyed", "solo 29 in RFC")
	eq(result.xpShare, 0, "no XP at all")
	eq(result.personal[1].reason, "grey_personal", "reason")
	result = Calc.EvaluateDungeon(Data.byKey.rfc, Party({ 22 }))
	eq(result.status, "partial", "solo 22 in RFC")
	truthy(result.personal[1].bossesOnly, "only the level-16 bosses give XP")
end)

test("estimated band vs per-mob data", function()
	local members = Party({ 25, 32 })
	local exact = Band(20, 25, { mobs = { { level = 20, count = 9 }, { level = 25, count = 1 } } })
	local band = Band(20, 25)
	local r1 = Calc.EvaluateDungeon(exact, members)
	local r2 = Calc.EvaluateDungeon(band, members)
	-- grey(32) = 24: the 32 gets only the level-25 mob; gap 12 keeps the 20s for the 25
	near(r1.personal[1].xpShare, 0.1, "32 gets 1 mob of 10")
	near(r2.personal[1].xpShare, 1 / 6, "band: 1 level of 6")
	eq(r1.personal[2].xpShare, 1, "25 gets everything")
	eq(r1.estimated, false, "exact data is not an estimate")
	eq(r2.estimated, true, "band is an estimate")
	eq(Calc.MobBand(exact), 20, "exact band low")
	local r3 = Calc.EvaluateDungeon(exact, Party({ 30 }))
	near(r3.xpShare, 0.1, "count-weighted: only the 1 level-25 mob of 10 is not grey to a 30")
end)

test("unknown levels and missing entry", function()
	eq(Calc.EvaluateDungeon(Data.byKey.dm, { { name = "X" } }).status, "nolevels", "nolevels")
	eq(Calc.EvaluateDungeon(nil, Party({ 20 })).status, "unknown", "unknown")
	local result = Calc.EvaluateDungeon(Data.byKey.dm, { { name = "A", level = 20 }, { name = "B", level = 0 } })
	eq(result.summary.knownCount, 1, "level 0 ignored")
	truthy(Calc.HasNote(result, "UNKNOWN_LEVELS"), "but noted")
	eq(Calc.EvaluateDungeon({ key = "x", name = "X", fullName = "X" }, Party({ 20 })).status, "nodata", "no mobs")
end)

test("a member at 0 XP is never 'ok'", function()
	local result = Calc.EvaluateDungeon(Band(30, 33), Party({ 33, 42 }))
	eq(result.status, "partial", "the 42 gets nothing")
	eq(result.personal[1].xpShare, 0, "the 42")
	eq(result.personal[1].reason, "grey_personal", "because it is grey to them")
	eq(#result.mostlyGrey, 1, "flagged")
end)

test("level-60 members do not count against the verdict", function()
	local result = Calc.EvaluateDungeon(Data.byKey.brd, Party({ 60, 52, 52, 52, 52 }))
	eq(result.status, "ok", "the 52s get everything")
	truthy(Calc.HasNote(result, "MAX_LEVEL"), "noted")
	eq(result.personal[1].capped, true, "the 60 is capped")
	eq(Calc.EvaluateDungeon(Data.byKey.brd, Party({ 60 })).status, "greyed", "a lone 60 gets nothing")
end)

test("mob tooltip check", function()
	eq(Calc.EvaluateMob(23, Party({ 25, 30 })), nil, "not grey to anyone (grey(30) = 22), gap 7")
	local info = Calc.EvaluateMob(18, Party({ 20, 31, 25 }))
	eq(info.culprit.level, 31, "culprit")
	eq(info.gap, 13, "gap shown as 13+")
	eq(info.everyone, true, "nobody gets XP")
	info = Calc.EvaluateMob(21, Party({ 20, 30 }))
	eq(#info.losers, 1, "grey to the 30 only")
	eq(info.losers[1].reason, "grey_personal", "reason")
	eq(info.everyone, false, "the 20 still gets XP")
	eq(Calc.EvaluateMob(-1, Party({ 60, 50 })), nil, "skull mob: treated as 63, the 60 is capped")
	eq(Calc.EvaluateMob(10, {}), nil, "no members")
	truthy(Calc.EvaluateMob(10, Party({ 20 })), "solo grey mob")
end)

test("threshold option is honoured", function()
	local entry = Band(30, 40)
	eq(Calc.EvaluateDungeon(entry, Party({ 37, 44 }), { threshold = 15 }).groupNoXPShare, 0, "threshold 15")
	truthy(Calc.EvaluateDungeon(entry, Party({ 37, 44 }), { threshold = 5 }).groupNoXPShare > 0, "threshold 5")
end)

test("hardcore and raid notes", function()
	local result = Calc.EvaluateDungeon(Data.byKey.dm, Party({ 20, 60 }), { hardcore = true, isRaid = true })
	local notes = table.concat(result.notes, ",")
	eq(notes, "MAX_LEVEL,HC_LOCKOUT,HC_SIXTY,RAID", "notes")
	eq(#Calc.EvaluateDungeon(Data.byKey.dm, Party({ 20 })).notes, 0, "no notes by default")
end)

test("partial percent never shows 0 or 100", function()
	eq(Calc.Percent(0.001, "partial"), 1, "low")
	eq(Calc.Percent(0.999, "partial"), 99, "high")
	eq(Calc.Percent(1, "greyed"), 100, "greyed")
	eq(Calc.Percent(0.999, nil), 99, "no status: never rounds a loss up to 100")
end)

test("recommender ordering on synthetic entries", function()
	local a = Band(22, 30) -- min 25: grey(30)=22 -> mob 22 lost
	local b = Band(25, 38) -- min 28: all fine for a 30
	local c = Band(37, 50) -- min 40: too high for median 30
	local d = Band(7, 15)  -- all grey for a 30
	local list = Calc.Recommend({ a, b, c, d }, Party({ 30, 30, 30 }))
	eq(#list, 2, "two candidates")
	eq(list[1].entry, b, "full-XP entry first")
	eq(list[2].entry, a, "partial entry second")
end)

test("recommender never lists a dungeon that gives a member nothing", function()
	for _, levels in ipairs({ { 30, 30, 30, 30, 30 }, { 18, 19, 20, 21, 33 }, { 45, 46, 48, 50, 52 },
		{ 58, 60, 60, 59, 60 }, { 29 }, { 40 }, { 22, 31 } }) do
		local list = Calc.Recommend(Data.entries, Party(levels))
		truthy(#list > 0, "has results for " .. table.concat(levels, ","))
		local useful = list[1].xpShare > 0
		for i, r in ipairs(list) do
			if useful then
				truthy(r.xpShare > 0, "every member gets XP: " .. r.entry.fullName)
				for _, rec in ipairs(r.levelling) do
					truthy(rec.xpShare > 0, "member " .. rec.level .. " in " .. r.entry.fullName)
				end
			end
			if i > 1 and useful then
				local bp, bc = math.floor(list[i - 1].xpShare * 20 + 0.5), math.floor(r.xpShare * 20 + 0.5)
				truthy(bp >= bc, "worst-member share non-increasing at " .. i)
			end
		end
	end
end)

test("when nothing gives everyone XP: no recommendations, and the closest fits say who blocks them", function()
	local list = Calc.Recommend({ Band(7, 15), Band(10, 18), Band(12, 20), Band(14, 22) }, Party({ 40 }))
	eq(#list, 0, "nothing recommended")
	eq(list.none, true, "flagged")
	eq(#list.blocked, 3, "three closest fits kept for the explanation")
	for _, r in ipairs(list.blocked) do
		eq(r.xpShare, 0, "all greyed")
		eq(r.fallback, true, "marked as fallback")
		eq(Calc.Blockers(r)[1].level, 40, "the 40 blocks it")
	end
	eq(list.blocked[1].entry.mobMin, 14, "closest first")
end)

test("median resists one high-level member", function()
	eq(Calc.Summarize(Party({ 15, 15, 16, 17, 60 })).median, 16, "odd count")
	eq(Calc.Summarize(Party({ 20, 30 })).median, 25, "even count")
	local list = Calc.Recommend(Data.entries, Party({ 15, 15, 16, 17, 60 }))
	eq(#list, 0, "the 60 blocks everything")
	for _, r in ipairs(list.blocked) do
		truthy(r.entry.min <= 19, "carry group gets low dungeons: " .. r.entry.fullName)
		eq(r.status, "greyed", "and the 60 kills XP in all of them")
	end
end)

test("recommender returns nothing without levels", function()
	eq(#Calc.Recommend(Data.entries, { { name = "X" } }), 0, "empty")
end)

test("winged dungeon: best wing + pick-your-wing note", function()
	local r = Calc.EvaluateDungeon(Data.byKey.sm, Party({ 40, 40, 40 }))
	truthy(Calc.HasNote(r, "PICK_WING"), "note")
	eq(r.wingGuess.parent, Data.byKey.sm, "a wing of SM")
	eq(r.status, "ok", "the best wing gives everyone XP")
	eq(r.wingGuess, Calc.BestWing(Data.byKey.sm, Party({ 40, 40, 40 })), "same pick")
end)

print("Data")

test("every entry is well formed and uses real mob data", function()
	local keys = {}
	for _, entry in pairs(Data.byKey) do
		truthy(not keys[entry.key], "unique key " .. entry.key)
		keys[entry.key] = true
		truthy(entry.min <= entry.max, entry.key .. " range")
		truthy(entry.mobMin <= entry.mobMax, entry.key .. " mob band")
		truthy(entry.max <= 60 and entry.min >= 1, entry.key .. " within 1-60")
		truthy(entry.source and #entry.source > 0, entry.key .. " has a source")
		eq(entry.estimated, false, entry.key .. " has real mob levels")
		if not entry.wings then
			truthy(#entry.mobs >= 5, entry.key .. " lists its NPCs")
			local lo, hi = Calc.MobBand(entry)
			eq(lo, entry.mobMin, entry.key .. " mobMin = lowest NPC")
			eq(hi, entry.mobMax, entry.key .. " mobMax = highest NPC")
			for _, mob in ipairs(entry.mobs) do
				truthy(mob.lo >= 1 and mob.hi <= 63 and mob.lo <= mob.hi, entry.key .. " " .. mob.n)
			end
		end
	end
end)

test("instance IDs and localized names from instances.json", function()
	local ids = { rfc = 389, hot = 3065, rol = 2999, wc = 43, dm = 36, sfk = 33, stocks = 34, exc = 2998, bfd = 48,
		dal = 2959, sm = 189, gnomer = 90, rfk = 47, drowned = 2970, rfd = 129, kroldok = 3039, ulda = 70, zf = 209,
		mara = 349, alcaz = 2994, st = 109, brd = 230, blackmaw = 2974, brs = 229, shaper = 3001, diremaul = 429,
		scholo = 289, strat = 329 }
	for key, id in pairs(ids) do
		eq(Data.FindByInstanceID(id), Data.byKey[key], key .. " by ID " .. id)
	end
	eq(Data.FindByInstanceName("Todesminen"), Data.byKey.dm, "deDE")
	eq(Data.FindByInstanceName("Мертвые копи"), Data.byKey.dm, "ruRU (non-ASCII)")
	eq(Data.FindByInstanceName("死亡矿井"), Data.byKey.dm, "zhCN")
	eq(Data.FindByInstanceName("Gouffre de Ragefeu"), Data.byKey.rfc, "frFR")
	eq(Data.FindByInstanceName("Stormwind Stockade"), Data.byKey.stocks, "client enUS name")
	eq(Data.FindByInstanceName("Deadmines"), Data.byKey.dm, "client enUS name without The")
end)

test("wing hints: subzone, learned subzone, unique NPC names", function()
	local sm = Data.byKey.sm
	eq(Data.WingFromSubzone(sm, "Cathedral"), Data.byKey.sm_cath, "wing name")
	eq(Data.WingFromSubzone(sm, "Huntsman's Cloister"), Data.byKey.sm_lib, "subzone hint")
	eq(Data.WingFromSubzone(sm, "Kathedrale", { kathedrale = "sm_cath" }), Data.byKey.sm_cath, "learned (any locale)")
	eq(Data.WingFromSubzone(sm, "Nowhere"), nil, "unknown")
	eq(Data.WingFromNpc(sm, "Bloodmage Thalnos"), Data.byKey.sm_gy, "GY boss")
	eq(Data.WingFromNpc(sm, "High Inquisitor Whitemane"), Data.byKey.sm_cath, "Cathedral boss")
	eq(Data.WingFromNpc(Data.byKey.strat, "Bloodmage Thalnos"), nil, "other dungeon")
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
	eq(Data.FindByInstanceID(36), Data.byKey.dm, "verified ID")
	eq(Data.FindByInstanceID(99999, { [99999] = "shaper" }), Data.byKey.shaper, "learned ID")
	eq(Data.FindByInstanceID(nil), nil, "nil ID")
end)

H.finish()
