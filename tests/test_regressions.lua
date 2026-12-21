-- Named regressions from the v0.2.0 brief, and ground-truth player reports.
--   lua5.1 tests/test_regressions.lua
-- XP numbers are the worked examples of research/xp_rules.md section 7
-- (Forever x0.60 dungeon multiplier, x2.5 dungeon elites, vanilla split),
-- rounded the way the server rounds.
local DIR = (debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or ".")
package.path = DIR .. "/?.lua;" .. package.path
local H = require("harness")
local J = require("json")
local test, eq, truthy, falsy = H.test, H.eq, H.truthy, H.falsy

local ns = {}
_G.CreateFrame = _G.CreateFrame or function()
	return { RegisterEvent = function() end, UnregisterEvent = function() end, SetScript = function() end }
end
_G.SlashCmdList = _G.SlashCmdList or {}
H.load(ns, "Locales/enUS.lua")
H.load(ns, "Rules.lua")
H.load(ns, "Data/Dungeons.lua")
H.load(ns, "Calc.lua")
H.load(ns, "Core.lua")
local Rules, Calc, Data = ns.Rules, ns.Calc, ns.Data

local function Party(levels)
	local members = {}
	for i, level in ipairs(levels) do
		members[i] = { name = "P" .. i, level = level, class = "WARRIOR", online = true, isPlayer = i == 1 }
	end
	return members
end

-- XP for every member against one mob: list of numbers.
local function XP(levels, mob, elite, ctx)
	ctx = ctx or {}
	ctx.elite = elite
	local out = {}
	for i, level in ipairs(levels) do
		local _, _, xp = Rules.MemberGetsXP(level, mob, levels, ctx)
		out[i] = xp
	end
	return table.concat(out, ",")
end

local function Rec(result, level)
	for _, rec in ipairs(result.personal) do
		if rec.level == level then return rec end
	end
end

print("Named regressions")

test("solo 29 in Ragefire Chasm: red, no XP from any mob", function()
	local r = Calc.EvaluateDungeon(Data.byKey.rfc, Party({ 29 }))
	eq(r.status, "greyed", "status")
	eq(r.xpShare, 0, "share")
	eq(r.personal[1].reason, "grey_personal", "grey to you (grey(29) = 22, RFC mobs 13-16)")
	eq(ns.FormatVerdict(r), "No XP: every mob here is grey to you", "verdict")
	for mob = 13, 16 do
		falsy(Rules.MemberGetsXP(29, mob, { 29 }), "mob " .. mob)
	end
	falsy(ns.BuildShareMessage(r):find("%d+%%"), "share line shows no percentage")
	for _, rec in ipairs(Calc.Recommend(Data.entries, Party({ 29 }))) do
		truthy(rec.entry.key ~= "rfc", "RFC not recommended")
	end
end)

test("solo 22 in Ragefire Chasm: yellow, only the level-16 bosses give XP", function()
	local r = Calc.EvaluateDungeon(Data.byKey.rfc, Party({ 22 }))
	eq(r.status, "partial", "status")
	truthy(r.personal[1].bossesOnly, "bosses only (grey(22) = 15)")
	eq(XP({ 22 }, 16, false), "42", "~42 per normal level-16 kill")
	eq(XP({ 22 }, 16, true), "106", "~106 per elite level-16 kill")
	eq(XP({ 22 }, 15, true), "0", "level-15 trash is grey")
	eq(ns.FormatVerdict(r), "Partial: only the bosses give you XP", "verdict")
end)

test("18/18/18/18/31 in The Deadmines: the 31 gets nothing (grey), the 18s lose mobs 16-18 (group gap)", function()
	local levels = { 31, 18, 18, 18, 18 }
	local r = Calc.EvaluateDungeon(Data.byKey.dm, Party(levels))
	eq(r.status, "partial", "status")
	eq(Rec(r, 31).xpShare, 0, "the 31")
	eq(Rec(r, 31).reason, "grey_personal", "too high (grey to them)")
	local low = Rec(r, 18)
	truthy(low.xpShare > 0 and low.xpShare < 1, "the 18s get part")
	eq(low.reason, "group_gap", "the 18s lose to the group gap")
	eq(XP(levels, 17, false), "0,0,0,0,0", "mob 17: 31 - 17 = 14 > 12")
	eq(XP(levels, 18, false), "0,0,0,0,0", "mob 18: gap 13")
	eq(XP(levels, 19, false), "0,21,21,21,21", "mob 19: 20.8 each")
	eq(XP(levels, 21, false), "0,23,23,23,23", "mob 21: 22.8 each")
	eq(XP(levels, 21, true), "0,57,57,57,57", "mob 21 elite: 57.0 each")
	eq(r.culprits[1].level, 31, "the 31 is named for the group gap")
end)

test("33/21/21/20/19 in The Deadmines: nobody gets XP from mobs 16-20; only the level-21 bosses pay", function()
	local levels = { 33, 21, 21, 20, 19 }
	local r = Calc.EvaluateDungeon(Data.byKey.dm, Party(levels))
	eq(r.status, "greyed", "red: nobody gets meaningful XP")
	for mob = 16, 20 do
		eq(XP(levels, mob, false), "0,0,0,0,0", "mob " .. mob)
	end
	eq(XP(levels, 21, false), "0,23,23,22,21", "mob 21: ~23.2 / 23.2 / 22.4 / 21.6 (server rounds Gain first: 21, same as the oracle)")
	eq(XP(levels, 21, true), "0,58,58,56,54", "mob 21 elite: 58.0 / 58.0 / 56.1 / 53.9")
	truthy(Rec(r, 21).bossesOnly, "bosses only for the 21s")
	truthy(ns.FormatVerdict(r):find("^Almost no XP"), "verdict: " .. ns.FormatVerdict(r))
end)

test("38/34/31 vs level 29-30 elites", function()
	local levels = { 38, 34, 31 }
	-- Under the Nov 13 rule (when the report was made): 0 XP for all, as reported.
	local nov13 = { rule = "nov13_trivial_any" }
	eq(XP(levels, 29, true, nov13), "0,0,0", "Nov 13 rule, mob 29")
	eq(XP(levels, 30, true, nov13), "0,0,0", "Nov 13 rule, mob 30")
	-- Under the current rule (since Nov 14/15): the 38 gets 0 (grey), the others get XP.
	eq(XP(levels, 29, true), "0,72,88", "current rule, mob 29: 72.4 / 87.7")
	eq(XP(levels, 30, true), "0,83,97", "current rule, mob 30: 82.8 / 96.5")
	eq(select(2, Rules.MemberGetsXP(38, 29, levels)), "grey_personal", "the 38: grey to them")
end)

test("60/52/52/52/52 in Blackrock Depths: green for the 52s; the 60 is at max level", function()
	local levels = { 60, 52, 52, 52, 52 }
	local r = Calc.EvaluateDungeon(Data.byKey.brd, Party(levels))
	eq(r.status, "ok", "status")
	eq(Rec(r, 60).capped, true, "the 60")
	eq(Rec(r, 52).xpShare, 1, "the 52s")
	eq(XP(levels, 49, false), "0,40,40,40,40", "mob 49: 39.8")
	eq(XP(levels, 59, false), "0,60,60,60,60", "mob 59: 59.7")
	eq(XP(levels, 59, true), "0,149,149,149,149", "mob 59 elite: 149.1")
	eq(ns.FormatVerdict(r), "All good: everyone below 60 gets XP from every mob", "verdict")
end)

test("solo 45 in Razorfen Downs: yellow, the level-34/35 trash is grey", function()
	local r = Calc.EvaluateDungeon(Data.byKey.rfd, Party({ 45 }))
	eq(r.status, "partial", "status")
	eq(XP({ 45 }, 34, false), "0", "mob 34")
	eq(XP({ 45 }, 35, false), "0", "mob 35")
	eq(XP({ 45 }, 36, false), "58", "mob 36: 57.9")
	eq(XP({ 45 }, 41, true), "289", "mob 41 elite: 289.3")
	eq(Rec(r, 45).reason, "grey_personal", "reason")
end)

test("30x5 in Shadowfang Keep: yellow, mobs 18-22 grey to all five (personal rule, not the group rule)", function()
	local levels = { 30, 30, 30, 30, 30 }
	local r = Calc.EvaluateDungeon(Data.byKey.sfk, Party(levels))
	eq(r.status, "partial", "status")
	eq(r.groupNoXPShare, 0, "the 12-level rule costs nothing (30 - 18 = 12)")
	eq(#r.culprits, 0, "no group-gap culprit")
	for _, rec in ipairs(r.personal) do
		eq(rec.reason, "grey_personal", "each loses to their own grey level")
	end
	eq(XP(levels, 22, false), "0,0,0,0,0", "mob 22 grey")
	eq(XP(levels, 23, false), "14,14,14,14,14", "mob 23: 13.6")
	eq(XP(levels, 26, true), "55,55,55,55,55", "mob 26 elite: 54.6")
end)

test("a ding mid-run uses the new level at once", function()
	-- Each mob is checked against current levels: 18 -> 19 makes mob 13 grey.
	truthy(Rules.MemberGetsXP(18, 13, { 18 }), "at 18")
	falsy(Rules.MemberGetsXP(19, 13, { 19 }), "at 19")
	local before = Calc.EvaluateDungeon(Data.byKey.rfc, Party({ 18 }))
	local after = Calc.EvaluateDungeon(Data.byKey.rfc, Party({ 19 }))
	eq(before.status, "ok", "before")
	eq(after.status, "partial", "after")
end)

print("Ground truth (tools/data/ground_truth.json)")

local reports = J.readFile(H.root() .. "/tools/data/ground_truth.json")
local ERA = { nov13_any_grey = "nov13_trivial_any", nov14_12level = "nov14_12level" }

-- Every reliable report with party and mob levels: replay it under the rule
-- that was live at the time and compare the outcome (0 XP for all, or XP).
local reliable = 0
for _, report in ipairs(reports) do
	if report.reliability == "reliable" then
		reliable = reliable + 1
		test(string.format("#%d (%s): %s", report.id, report.date, report.quote), function()
			local rule = ERA[report.rule_era]
			truthy(rule, "era " .. tostring(report.rule_era))
			truthy(#report.party_levels > 0 and #report.mob_levels > 0, "levels known")
			local anyXP = false
			for _, mob in ipairs(report.mob_levels) do
				for _, level in ipairs(report.party_levels) do
					if Rules.MemberGetsXP(level, mob, report.party_levels, { elite = report.elite == true, rule = rule }) then
						anyXP = true
					end
				end
			end
			eq(anyXP, report.xp_amount ~= 0, "someone got XP (" .. report.outcome .. ")")
		end)
	end
end
test("there is at least one reliable report", function()
	truthy(reliable >= 1, "reliable reports: " .. reliable)
end)

-- Plausible reports with enough detail, as consistency checks.
test("#2 plausible: 31 + 34 without the 38 got XP from 29-30 elites (~200/mob)", function()
	local nov13 = { rule = "nov13_trivial_any", elite = true }
	for _, mob in ipairs({ 29, 30 }) do
		for _, level in ipairs({ 31, 34 }) do
			truthy(Rules.MemberGetsXP(level, mob, { 31, 34 }, nov13), level .. " vs " .. mob)
		end
	end
	-- ~98-131 per elite kill before rested; rested doubles kill XP -> ~200.
	eq(XP({ 31, 34 }, 29, true, { rule = "nov13_trivial_any" }), "119,98", "amounts")
end)

test("#3 plausible: 36 + 38 vs 29-30 elites, 0 XP to both (Nov 13 rule)", function()
	eq(XP({ 36, 38 }, 29, true, { rule = "nov13_trivial_any" }), "0,0", "mob 29")
	eq(XP({ 36, 38 }, 30, true, { rule = "nov13_trivial_any" }), "0,0", "mob 30")
end)

test("#4 / #8 plausible: a 37-38 in City of Dalaran / Excavation Site zeroed most mobs (Nov 13 rule)", function()
	local opts = { rule = "nov13_trivial_any" }
	local dal = Calc.EvaluateDungeon(Data.byKey.dal, Party({ 32, 33, 38 }), opts)
	truthy(dal.xpShare < 0.5, "Dalaran: most mobs give nobody XP")
	local exc = Calc.EvaluateDungeon(Data.byKey.exc, Party({ 30, 30, 37 }), opts)
	truthy(exc.personal[2].xpShare < 0.5, "Excavation Site: the 30s lose most mobs")
end)

test("#6 plausible: 14-15 + a 21 tank: trash at 14 gave 0, higher bosses gave XP (Nov 13 rule)", function()
	local opts = { rule = "nov13_trivial_any" }
	falsy(Rules.MemberGetsXP(15, 14, { 14, 15, 21 }, opts), "trash at 14 (grey to the 21)")
	truthy(Rules.MemberGetsXP(15, 16, { 14, 15, 21 }, opts), "boss at 16")
end)

H.finish()
