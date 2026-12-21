-- Greyed Out: maths audit, failing repro tests (2026-12-21).
-- Every test asserts the CORRECT behaviour under the working model, so each
-- one FAILS against the current addon. Run from anywhere:
--   lua5.1 /home/claude/research/tests_failing/test_audit.lua
--
-- Working model:
--   member m gets kill XP from a mob of level M  <=>
--       M > Rules.GrayLevel(m.level)                     (personal grey rule)
--   and (highestLevel - M) <= 12                          (Forever group rule)
-- Grey level: 1-5 -> 0, 6-39 -> L-floor(L/10)-5, 40-60 -> L-floor(L/5)-1
-- (checked equal to cmangos IsTrivialLevelDifference for every level 1-60).

-- Loader adapted for the repo: tests/ next to this file.
package.path = (debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or ".") .. "/?.lua;" .. package.path
local H = require("harness")
local test, eq, near, truthy, falsy = H.test, H.eq, H.near, H.truthy, H.falsy

-- Same loader as tests/test_calc.lua.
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

-- Same synthetic entry helper as tests/test_calc.lua (min = lo + 3).
local function Band(lo, hi, extra)
	local entry = { key = "t" .. lo .. "_" .. hi, name = "Test " .. lo .. "-" .. hi, min = lo + 3, max = hi,
		mobMin = lo, mobMax = hi, estimated = true }
	entry.fullName = entry.name
	for k, v in pairs(extra or {}) do entry[k] = v end
	return entry
end

local function HasNote(result, note)
	for _, n in ipairs(result.notes or {}) do
		if n == note then return true end
	end
	return false
end

local function IndexOf(list, key)
	for i, r in ipairs(list) do
		if r.entry.key == key then return i end
	end
	return nil
end

-- ADAPTED for v0.2.0 data: the audit was written against the old estimated
-- bands (DM 15-23, RFC 10-18). Data now holds the real NPC levels (DM 16-21,
-- RFC 13-16), so A5, B4, C1 and D5 compute their expectations from the entry's
-- real mob list with the same independent formula instead of hard-coded bands.
-- Each NPC type counts once, spread evenly over its level range.
local function OracleEntryShare(entry, memberLevel, highest)
	local cutoff = highest - 13
	local gray = Rules.FormulaGrayLevel(memberLevel)
	local good, total = 0, 0
	for _, mob in ipairs(entry.mobs) do
		local w = 1 / (mob.hi - mob.lo + 1)
		for m = mob.lo, mob.hi do
			total = total + w
			if m > gray and m > cutoff then good = good + w end
		end
	end
	return good / total
end

-- Reference oracle: share of the band that gives member `level` XP.
local function OracleMemberShare(lo, hi, memberLevel, highest)
	local cutoff = highest - 13
	local gray = Rules.FormulaGrayLevel(memberLevel)
	local good = 0
	for m = lo, hi do
		if m > gray and m > cutoff then good = good + 1 end
	end
	return good / (hi - lo + 1)
end

-- Loads Locales + Core with the few globals Core touches at load time, so the
-- verdict/detail/share text functions can be tested without the WoW client.
local function LoadCore()
	local cns = {}
	local onEvent
	local frame = {}
	function frame.RegisterEvent() end
	function frame.UnregisterEvent() end
	function frame.SetScript(_, name, fn) if name == "OnEvent" then onEvent = fn end end
	_G.CreateFrame = function() return frame end
	_G.SlashCmdList = _G.SlashCmdList or {}
	H.load(cns, "Locales/enUS.lua")
	H.load(cns, "Rules.lua")
	H.load(cns, "Data/Dungeons.lua")
	H.load(cns, "Calc.lua")
	H.load(cns, "Core.lua")
	return cns, function(event, ...) onEvent(frame, event, ...) end
end

print("A. Verdict status must combine the group rule with each member's grey rule")

test("A1 [CRIT] solo 29 in Ragefire Chasm is greyed out (every mob is grey to a 29)", function()
	-- grey(29) = 22; RFC band 10-18 (estimate) or 13-16 (real). Nothing can give XP.
	local r = Calc.EvaluateDungeon(Data.byKey.rfc, Party({ 29 }))
	eq(r.status, "greyed", "status (currently 'partial', 78% from the 12-level rule only)")
	eq(r.xpShare, 0, "xpShare (currently 22%)")
end)

test("A2 [CRIT] party 40+40 vs mobs 28-31: all grey to both, group rule silent -> greyed", function()
	-- cutoff 27 so the group rule never fires; grey(40) = 31 covers the whole band.
	local r = Calc.EvaluateDungeon(Band(28, 31), Party({ 40, 40 }))
	eq(r.status, "greyed", "status (currently 'ok' = 'All good: full XP for everyone')")
end)

test("A3 [CRIT] SFK 22+31: the 31 loses 5/12 of mobs to grey, so not 'full XP for everyone'", function()
	-- SFK band 19-30; grey(31) = 23 -> 19..23 give the 31 nothing. Group cutoff 18 -> no group loss.
	local r = Calc.EvaluateDungeon(Data.byKey.sfk, Party({ 22, 31 }))
	truthy(r.status ~= "ok", "status must not be 'ok' (currently 'ok')")
	eq(r.status, "partial", "status")
end)

test("A4 [CRIT] existing 'mostly-grey' scenario: 42 gets 0 XP from every mob, verdict says ok", function()
	local r = Calc.EvaluateDungeon(Band(30, 33), Party({ 33, 42 }))
	near(r.personal[1].xpShare, 0, "the 42 personally gets nothing (already computed)")
	truthy(r.status ~= "ok", "status must not be 'ok' when a member gets no XP at all")
end)

test("A5 [CRIT] per-member eligibility is exposed and matches the oracle", function()
	-- Party 18 + 30 in The Deadmines (real mobs 16-21): cutoff 17, grey(18)=12, grey(30)=22.
	local r = Calc.EvaluateDungeon(Data.byKey.dm, Party({ 18, 30 }))
	for _, p in ipairs(r.personal) do
		near(p.xpShare, OracleEntryShare(Data.byKey.dm, p.member.level, 30), "member " .. p.member.level)
	end
	near(OracleMemberShare(15, 23, 30, 30), 1 / 9, "the old band oracle still works")
	-- Status: lows get 6/9, the 30 gets 1/9 -> partial, and the verdict % must describe
	-- the worst-off member (8/9 = 89% give no XP to the 30), not the 33% group-rule loss.
	eq(r.status, "partial", "status")
	truthy(math.abs(r.noXPShare - 8 / 9) < 1e-9 or r.worstNoXPShare,
		"noXPShare is the group-rule-only 3/9; need the per-member worst case (8/9) or a field for it")
end)

print("B. Verdict / detail / share text")

local cns = LoadCore()
local CL, CCalc, CData = cns.L, cns.Calc, cns.Data

test("B1 [CRIT] FormatVerdict must not say 'full XP for everyone' for SFK 22+31", function()
	local r = CCalc.EvaluateDungeon(CData.byKey.sfk, Party({ 22, 31 }))
	local text = cns.FormatVerdict(r)
	truthy(text ~= CL.VERDICT_OK, "verdict text: " .. text)
end)

test("B2 [HIGH] share line for solo 29 in RFC must not say 'about 78% of mobs give no XP'", function()
	local r = CCalc.EvaluateDungeon(CData.byKey.rfc, Party({ 29 }))
	local msg = cns.BuildShareMessage(r)
	falsy(msg:find("78%%"), "share: " .. msg)
end)

test("B3 [HIGH] share line for 40+40 vs mobs 28-31 must not say 'full XP for everyone'", function()
	local r = CCalc.EvaluateDungeon(Band(28, 31), Party({ 40, 40 }))
	local msg = cns.BuildShareMessage(r)
	falsy(msg:find(CL.SHARE_OK, 1, true), "share: " .. msg)
end)

test("B4 [HIGH] detail 'Full XP while the highest level is N' for Deadmines must be 22 (real mobs 16+), not 28", function()
	-- Real lowest mob 16. Full XP for everyone needs grey(highest) < 16: grey(22)=15, grey(23)=16.
	-- The group rule alone would say 16 + 12 = 28. (Old estimated band 15+: 21.)
	local r = CCalc.EvaluateDungeon(CData.byKey.dm, Party({ 20 }))
	eq(r.mobMin, 16, "real lowest mob")
	eq(r.fullXPMaxHighest, 22, "fullXPMaxHighest")
	local found
	for _, line in ipairs(cns.FormatDetails(r)) do
		if line:find("Full XP while") then found = line end
	end
	truthy(found and found:find(" 22 or lower"), "detail line: " .. tostring(found))
end)

test("B5 [MED] FormatDetails with comparison 'ge' must not say 'by more than 12'", function()
	-- Rules.lua documents 'ge' as the one-line switch; the text keeps saying "more than".
	local r = CCalc.EvaluateDungeon(Band(20, 30), Party({ 22, 32 }), { comparison = "ge" })
	eq(r.status, "partial", "precondition: gap 12 nullifies with ge")
	for _, line in ipairs(cns.FormatDetails(r)) do
		falsy(line:find("more than 12"), "detail: " .. line)
	end
end)

print("C. fullXPMaxHighest")

test("C1 [HIGH] RFC (real mobs 13-16): highest level with full XP for everyone is 18, not 25", function()
	-- grey(18)=12 < 13, grey(19)=13 -> a 19 already loses the level-13 mobs. (Old band 10-18: 15.)
	eq(Calc.EvaluateDungeon(Data.byKey.rfc, Party({ 13 })).fullXPMaxHighest, 18, "fullXPMaxHighest")
end)

test("C2 [LOW] Stratholme: fullXPMaxHighest is capped at 60 (currently 67)", function()
	local v = Calc.EvaluateDungeon(Data.byKey.strat, Party({ 60 })).fullXPMaxHighest
	truthy(v <= Rules.MAX_LEVEL, "fullXPMaxHighest = " .. tostring(v))
end)

test("C3 [HIGH] fullXPMaxHighest matches the oracle for every real entry", function()
	local bad = {}
	for _, e in ipairs(Data.entries) do
		local lo = e.mobMin
		local want = 1
		for L = 1, 60 do
			if Rules.FormulaGrayLevel(L) < lo and L - lo <= 12 then want = L end
		end
		local got = Calc.EvaluateDungeon(e, Party({ e.min })).fullXPMaxHighest
		if got ~= want then bad[#bad + 1] = e.key .. " " .. got .. "->" .. want end
	end
	eq(#bad, 0, "wrong: " .. table.concat(bad, ", "))
end)

print("D. Recommender")

test("D1 [HIGH] solo 29 is not recommended dungeons that are fully grey to them", function()
	local list = Calc.Recommend(Data.entries, Party({ 29 }))
	local grey = {}
	for _, r in ipairs(list) do
		if r.personalShare == 0 then grey[#grey + 1] = r.entry.key .. "(~" .. Calc.Percent(r.xpShare) .. "% XP shown)" end
	end
	eq(#grey, 0, "fully grey but recommended: " .. table.concat(grey, ", "))
end)

test("D2 [HIGH] solo 40 is not recommended SFK / Stockade / Excavation (all grey at 31)", function()
	local list = Calc.Recommend(Data.entries, Party({ 40 }))
	falsy(IndexOf(list, "sfk"), "sfk listed")
	falsy(IndexOf(list, "stocks"), "stocks listed")
	falsy(IndexOf(list, "exc"), "exc listed")
end)

test("D3 [HIGH] ranking prefers the dungeon where the group actually earns more XP", function()
	-- Solo 29. A: mobs 17-25 -> group share 100%, personal 3/9 = 33%.
	--          B: mobs 16-35 -> group share 95%, personal 13/20 = 65%.
	local A, B = Band(17, 25), Band(16, 35)
	local list = Calc.Recommend({ A, B }, Party({ 29 }))
	eq(list[1].entry.key, B.key, "first (A = t17_25 wins today because group xpShare is the primary key)")
end)

test("D4 [MED] real data, solo 29: Wailing Caverns (21% real XP) ranks above Deadmines (11%)", function()
	local list = Calc.Recommend(Data.entries, Party({ 29 }))
	local wc, dm = IndexOf(list, "wc"), IndexOf(list, "dm")
	truthy(dm == nil or (wc ~= nil and wc < dm), "wc at " .. tostring(wc) .. ", dm at " .. tostring(dm))
end)

test("D5 [MED] panel row % for a solo 29 shows real XP, not the group-rule share", function()
	-- Real data: Deadmines (16-21) is now fully grey to a 29 (0%), so check SFK (18-26),
	-- where the 12-level rule costs nothing but grey costs most of the dungeon.
	local r = Calc.EvaluateDungeon(Data.byKey.dm, Party({ 29 }))
	eq(Calc.Percent(r.xpShare, r.status), 0, "Deadmines row percent")
	r = Calc.EvaluateDungeon(Data.byKey.sfk, Party({ 29 }))
	local want = math.floor(OracleEntryShare(Data.byKey.sfk, 29, 29) * 100 + 0.5)
	truthy(want > 0 and want < 100, "sanity: partial (" .. want .. ")")
	eq(Calc.Percent(r.xpShare, r.status), want, "SFK row percent")
	truthy(1 - r.groupNoXPShare > r.xpShare, "group-rule-only share is higher")
end)

print("E. Tooltip (Calc.EvaluateMob)")

test("E1 [HIGH] mob 31 with party 40+40: grey to everyone -> tooltip must flag no XP", function()
	truthy(Calc.EvaluateMob(31, Party({ 40, 40 })), "EvaluateMob returned nil (no tooltip line)")
end)

test("E2 [HIGH] mob 21 with party 20+30: grey to the 30 -> tooltip must flag the 30 gets none", function()
	-- grey(30) = 22. Gap 9 so the group rule is silent, but the 30 earns nothing.
	truthy(Calc.EvaluateMob(21, Party({ 20, 30 })), "EvaluateMob returned nil")
end)

print("F. Unknown / offline members")

test("F1 [MED] an unknown-level member must not yield a confident 'full XP for everyone'", function()
	local members = Party({ 20 })
	members[2] = { name = "Unknown", level = nil, online = true }
	local r = Calc.EvaluateDungeon(Data.byKey.dm, members)
	truthy(r.status ~= "ok" or HasNote(r, "UNKNOWN_LEVELS"),
		"status '" .. r.status .. "' with 1 of 2 levels unknown and no note")
end)

test("F2 [MED] an offline culprit is surfaced (vanilla only counts members in range)", function()
	local members = Party({ 20 })
	members[2] = { name = "Alt", level = 60, online = false }
	local r = Calc.EvaluateDungeon(Data.byKey.dm, members)
	truthy(r.status ~= "greyed" or HasNote(r, "OFFLINE_CULPRIT"),
		"greyed by an offline member with no note")
end)

print("G. Data")

test("G1 [HIGH] researched mob bands (Wowhead Forever NPC tabs) match Data", function()
	-- RFC from research/raw/notes.txt; others from research/progress/2-mob-levels.log.
	local real = { rfc = { 13, 16 }, wc = { 17, 22 }, dm = { 16, 21 }, sfk = { 18, 26 }, stocks = { 23, 29 }, bfd = { 22, 28 } }
	local bad = {}
	for key, b in pairs(real) do
		local e = Data.byKey[key]
		if e.mobMin ~= b[1] or e.mobMax ~= b[2] then
			bad[#bad + 1] = string.format("%s %d-%d (real %d-%d)", key, e.mobMin, e.mobMax, b[1], b[2])
		end
	end
	table.sort(bad)
	eq(#bad, 0, table.concat(bad, "; "))
end)

test("G2 [MED] auto-detect of a winged dungeon does not evaluate the whole-instance band", function()
	-- All four SM wings share instance 189 / name "Scarlet Monastery". The parent band 25-45
	-- is wrong for every wing: party 40x3 -> parent 33% grey; Cathedral 0%; Graveyard 50%.
	local parent = Data.FindByInstanceName("Scarlet Monastery")
	truthy(parent.wings == nil or HasNote(Calc.EvaluateDungeon(parent, Party({ 40, 40, 40 })), "PICK_WING"),
		"parent SM evaluated as one 25-45 band, no wing prompt")
end)

print("H. Robustness / persistence / rounding")

test("H1 [LOW] an entry without a mob band does not raise a Lua error", function()
	local ok, err = pcall(Calc.EvaluateDungeon, { key = "x", name = "X", fullName = "X", min = 20, max = 25 }, Party({ 22 }))
	truthy(ok, "error: " .. tostring(err))
end)

test("H2 [LOW] partial result never shows '100% XP' in the list row (exact mob counts)", function()
	local e = Band(20, 30, { mobs = { { level = 20, count = 1 }, { level = 30, count = 299 } } })
	local r = Calc.EvaluateDungeon(e, Party({ 33 }))
	eq(r.status, "partial", "precondition")
	truthy(Calc.Percent(r.xpShare, nil) < 100, "UI/Panel.lua:166 shows 100% for a partial verdict")
end)

test("H3 [MED] corrupt observed grey level in SavedVariables is rejected on load", function()
	local core, fire = LoadCore()
	_G.GreyedOutDB = { observedGray = { [40] = 99, [30] = -5 } }
	fire("ADDON_LOADED", "GreyedOut")
	eq(core.Rules.GrayLevel(40), 31, "grey level at 40 (99 accepted => every mob grey)")
	eq(core.Rules.GrayLevel(30), 22, "grey level at 30")
	_G.GreyedOutDB = nil
end)

H.finish()
