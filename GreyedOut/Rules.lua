-- Greyed Out - the XP rules for World of Warcraft: Forever (1.60.1).
-- Pure Lua: no WoW API calls, so tests can load this file outside the game.
--
-- This file is the ONE place that decides whether a party member gets kill XP
-- from a mob, and roughly how much. Everything else (panel verdicts, the
-- recommender, the mob tooltip, the share line) asks Rules.MemberGetsXP.
-- docs/MATH.md explains the model in plain English; docs/DATA_SOURCES.md lists sources.
--
-- The rules, in the order they zero a kill:
--
-- 1. LEVEL CAP. A level-60 character never gets kill XP (Player::GiveXP).
--
-- 2. PERSONAL GREY RULE (every kill, solo or grouped).
--    A mob gives a player 0 XP when mobLevel <= greyLevel(playerLevel).
--    greyLevel(L) = L - trivialRange(L) - 1, where trivialRange is the client's
--    own table (UnitQuestTrivialLevelRange / cmangos IsTrivialLevelDifference):
--      1-9: 4 | 10-19: 5 | 20-29: 6 | 30-39: 7 | 40-44: 8 | 45-49: 9 |
--      50-54: 10 | 55-59: 11 | 60: 12          (so greyLevel(60) = 47)
--    Forever computes party XP from each member's OWN level (beta notes,
--    Oct 8 2026: "only the individual's level matters"), so the rule applies
--    to each member on their own.
--
-- 3. GREY TO THE HIGHEST MEMBER (optional, off by default).
--    The superseded Nov 13 2026 hotfix zeroed a dungeon kill for everyone when
--    the mob was trivial to any member. Kept as rule = "nov13_trivial_any" so
--    the ground-truth reports from Nov 13-14 can be replayed, and as the
--    unverified open-world option `worldGreyHighest`.
--
-- 4. FOREVER 12-LEVEL GROUP RULE (5-player dungeons, since Nov 14/15 2026).
--    Kaivax: "the XP nullification only kicks in when the high-level player is
--    more than 12 levels above the level of the enemies."
--    => nobody gets XP when (highestLevel - mobLevel) > 12. Exactly 12 is fine.
--    Checked per mob. Threshold and comparison are configurable.
--
-- AMOUNTS (estimates, shown with "~"): vanilla Gain() from the member's own
-- level (cmangos Formulas.h), x2.5 for elites in a 5-player dungeon (emulator
-- value), x DUNGEON_KILL_MULTIPLIER, then the vanilla group split
-- groupRate(n) * L_i / sum(L). Arithmetic mimics the server's 32-bit floats so
-- results match the independent oracle (research/oracle/xp_oracle.py) exactly.
local _, ns = ...
ns = ns or {}

local floor, frexp, ldexp = math.floor, math.frexp, math.ldexp

local Rules = {}
ns.Rules = Rules

Rules.MAX_LEVEL = 60

-- Forever 12-level rule. Kaivax, EU forum t/642962, 2026-11-15:
-- "more than 12 levels above" => gap > 12 ("gt"). "ge" would mean gap >= 12.
Rules.GROUP_THRESHOLD_DEFAULT = 12
Rules.GROUP_COMPARISON = "gt"
Rules.MIN_THRESHOLD = 1
Rules.MAX_THRESHOLD = 20

-- Which Forever party rule is live. "nov14_12level" (current), "nov13_trivial_any"
-- (Nov 13-14 2026 only, for replaying old reports) or "none".
Rules.RULE_DEFAULT = "nov14_12level"

-- Dungeon kill XP as a share of Classic Era. Kaivax, US forum t/2406555 post
-- #254, 2026-11-10: the Nov 8 hotfix "took dungeon kill XP from 40% of the
-- values in Classic Era to 60% of the values in Classic Era".
-- (Player measurements quoted around 36%; see docs/DATA_SOURCES.md. If Blizzard
-- changes it, change this one number.)
Rules.DUNGEON_KILL_MULTIPLIER = 0.60

-- Elite kill XP. x2 in the open world and raids (wiki + emulator); x2.5 in
-- 5-player dungeons is the cmangos emulator value (commit 45273322b), not
-- confirmed by Blizzard. Amounts only, never whether XP is zero.
Rules.ELITE_MULT_DUNGEON = 2.5
Rules.ELITE_MULT_WORLD = 2.0

-- The reasons MemberGetsXP can give, most personal first.
Rules.REASONS = { "ok", "max_level", "grey_personal", "grey_highest", "group_gap", "rounds_to_zero" }

---------------------------------------------------------------------------
-- Number helpers that mirror the server's C++ arithmetic
---------------------------------------------------------------------------
local function IsInteger(n)
	return type(n) == "number" and n == floor(n)
end
Rules.IsInteger = IsInteger

-- Round a double to the nearest IEEE-754 single (ties to even), like a C++ float.
local TWO24 = 16777216
local function F32(x)
	if x == 0 or x ~= x or x == math.huge or x == -math.huge then
		return x
	end
	local m, e = frexp(x)
	local s = m * TWO24
	local f = floor(s)
	local d = s - f
	if d > 0.5 or (d == 0.5 and f % 2 == 1) then
		f = f + 1
	end
	return ldexp(f, e - 24)
end
Rules.F32 = F32

-- std::nearbyint (ties to even) and std::round (ties away from zero, x >= 0).
local function RoundHalfEven(x)
	local f = floor(x)
	local d = x - f
	if d > 0.5 or (d == 0.5 and f % 2 == 1) then
		return f + 1
	end
	return f
end
local function RoundHalfUp(x)
	return floor(x + 0.5)
end
Rules.RoundHalfEven, Rules.RoundHalfUp = RoundHalfEven, RoundHalfUp

local F_0_05 = F32(0.05)
local GROUP_RATE = { [1] = 1.0, [2] = 1.0, [3] = F32(1.166), [4] = F32(1.3), [5] = F32(1.4) }

---------------------------------------------------------------------------
-- Level tables
---------------------------------------------------------------------------

-- Client trivial-level range (cmangos GetQuestGreenRange / IsTrivialLevelDifference).
function Rules.TrivialRange(level)
	local band = floor(level / 5)
	if band <= 1 then return 4 end
	if band <= 3 then return 5 end
	if band <= 5 then return 6 end
	if band <= 7 then return 7 end
	if band <= 11 then return band end
	return 12
end

-- Highest mob level that gives this level 0 XP, from the verified table.
-- Identical to the warcraft.wiki.gg formula for 1-59; 47 at 60 (not the TBC 51).
function Rules.FormulaGrayLevel(level)
	if not IsInteger(level) or level < 1 then
		return 0
	end
	local gray = level - Rules.TrivialRange(level) - 1
	if gray < 0 then gray = 0 end
	return gray
end

-- Zero-difference table (cmangos GetZeroDifference).
function Rules.ZeroDifference(level)
	if level < 8 then return 5 end
	if level < 10 then return 6 end
	if level < 12 then return 7 end
	if level < 16 then return 8 end
	if level < 20 then return 9 end
	if level < 30 then return 11 end
	if level < 40 then return 12 end
	if level < 45 then return 13 end
	if level < 50 then return 14 end
	if level < 55 then return 15 end
	if level < 60 then return 16 end
	return 17
end

-- Party XP bonus (cmangos xp_in_group_rate; the wiki gives the same values).
function Rules.GroupRate(count)
	if GROUP_RATE[count] then
		return GROUP_RATE[count]
	end
	if count < 1 then return 1.0 end
	local rate = F32(1.0 - F32(count * F_0_05))
	if rate < F32(0.01) then rate = F32(0.01) end
	return F32(rate)
end

---------------------------------------------------------------------------
-- The client's own grey level for the player (read in Core, validated here)
---------------------------------------------------------------------------
-- level -> grey level read from UnitQuestTrivialLevelRange("player"). Used only
-- for the player's own row; other members always use the verified table.
Rules.observedGray = {}
Rules.MAX_OBSERVED_DRIFT = 2

-- Accept a grey level only if it is sane: 0 <= grey < level and within
-- MAX_OBSERVED_DRIFT of the verified table (stops corrupt or stale data from
-- turning every mob grey).
function Rules.IsPlausibleGray(level, gray)
	if not IsInteger(level) or level < 1 or level > Rules.MAX_LEVEL then return false end
	if not IsInteger(gray) or gray < 0 or gray >= level then return false end
	return math.abs(gray - Rules.FormulaGrayLevel(level)) <= Rules.MAX_OBSERVED_DRIFT
end

-- trivialRange is UnitQuestTrivialLevelRange("player"); the client colours a mob
-- grey when (effectiveLevel - mobLevel) > trivialRange (DifficultyUtil.lua).
-- Returns true if the observation was accepted.
function Rules.SetObservedTrivialRange(level, trivialRange)
	if not IsInteger(trivialRange) or trivialRange < 0 or trivialRange > 30 then
		return false
	end
	if not IsInteger(level) then
		return false
	end
	local gray = level - trivialRange - 1
	if gray < 0 then gray = 0 end
	if not Rules.IsPlausibleGray(level, gray) then
		return false
	end
	Rules.observedGray[level] = gray
	return true
end

-- Load saved observations, dropping anything implausible. Returns the clean table.
function Rules.LoadObserved(saved)
	Rules.observedGray = {}
	local clean = {}
	if type(saved) == "table" then
		for level, gray in pairs(saved) do
			if Rules.IsPlausibleGray(level, gray) then
				Rules.observedGray[level] = gray
				clean[level] = gray
			end
		end
	end
	return clean
end

function Rules.ResetObserved()
	Rules.observedGray = {}
end

-- Grey level for a level. With isPlayer, the client's own value wins when known.
-- Returns grey, fromClient.
function Rules.GrayLevel(level, isPlayer)
	if isPlayer then
		local observed = Rules.observedGray[level]
		if observed then
			return observed, true
		end
	end
	return Rules.FormulaGrayLevel(level), false
end

-- True if this mob is grey (0 XP) to a player of this level.
function Rules.IsGreyFor(playerLevel, mobLevel, isPlayer)
	if not IsInteger(playerLevel) or not IsInteger(mobLevel) then
		return false
	end
	return mobLevel <= Rules.GrayLevel(playerLevel, isPlayer)
end

---------------------------------------------------------------------------
-- The 12-level group rule
---------------------------------------------------------------------------
function Rules.NormalizeThreshold(threshold)
	if type(threshold) ~= "number" or threshold ~= threshold then
		return Rules.GROUP_THRESHOLD_DEFAULT
	end
	threshold = floor(threshold + 0.5)
	if threshold < Rules.MIN_THRESHOLD then return Rules.MIN_THRESHOLD end
	if threshold > Rules.MAX_THRESHOLD then return Rules.MAX_THRESHOLD end
	return threshold
end

-- Smallest level gap that triggers the group rule (13 for "gt" with 12).
function Rules.MinNullifyingGap(threshold, comparison)
	threshold = Rules.NormalizeThreshold(threshold)
	if (comparison or Rules.GROUP_COMPARISON) == "ge" then
		return threshold
	end
	return threshold + 1
end

-- True if a member of this level stops the whole party getting XP from this mob.
function Rules.GroupNullifies(memberLevel, mobLevel, threshold, comparison)
	if not IsInteger(memberLevel) or not IsInteger(mobLevel) then
		return false
	end
	return (memberLevel - mobLevel) >= Rules.MinNullifyingGap(threshold, comparison)
end

-- Highest mob level that the group rule zeroes, given the party's highest level.
function Rules.GroupCutoff(highestLevel, threshold, comparison)
	return highestLevel - Rules.MinNullifyingGap(threshold, comparison)
end

-- Highest party level at which the group rule leaves a mob of `mobLevel` alone.
function Rules.MaxSafeHighestLevel(mobLevel, threshold, comparison)
	return mobLevel + Rules.MinNullifyingGap(threshold, comparison) - 1
end

-- Highest level whose own grey level is still below mobLevel (no grey loss).
function Rules.MaxLevelWithoutGrey(mobLevel)
	local best = 0
	for level = 1, Rules.MAX_LEVEL do
		if Rules.FormulaGrayLevel(level) < mobLevel then
			best = level
		end
	end
	return best
end

-- Highest party level at which a party still gets XP from every mob of
-- `lowestMob` and above, under both rules (capped at MAX_LEVEL).
function Rules.FullXPMaxHighest(lowestMob, threshold, comparison)
	if not IsInteger(lowestMob) then return nil end
	local best = math.min(Rules.MAX_LEVEL, Rules.MaxSafeHighestLevel(lowestMob, threshold, comparison),
		Rules.MaxLevelWithoutGrey(lowestMob))
	if best < 1 then best = 1 end
	return best
end

---------------------------------------------------------------------------
-- XP amounts (vanilla Gain, 32-bit float like the server)
---------------------------------------------------------------------------

-- cmangos BaseGain: unrounded XP for one kill, from the player's own level.
function Rules.BaseGain(level, mobLevel)
	local base = F32(level * 5 + 45)
	if mobLevel >= level then
		local diff = mobLevel - level
		if diff > 4 then diff = 4 end -- +5% per level, capped at +20%
		return F32(base * F32(1.0 + F32(F_0_05 * diff)))
	end
	if mobLevel <= Rules.FormulaGrayLevel(level) then
		return 0
	end
	local zd = Rules.ZeroDifference(level)
	return F32(base * F32(1.0 - F32(F32(level - mobLevel) / F32(zd))))
end

-- cmangos Gain: rounded kill XP before the party split. `rate` is the server
-- kill-XP rate, where Forever's dungeon multiplier sits.
function Rules.Gain(level, mobLevel, elite, inDungeon, rate, eliteMult)
	local xp = Rules.BaseGain(level, mobLevel)
	if xp == 0 then
		return 0
	end
	if elite then
		local mult = inDungeon and (eliteMult or Rules.ELITE_MULT_DUNGEON) or Rules.ELITE_MULT_WORLD
		xp = F32(xp * F32(mult))
	end
	return RoundHalfEven(F32(xp * F32(rate or 1)))
end

---------------------------------------------------------------------------
-- The single source of truth
---------------------------------------------------------------------------
local function Context(context)
	context = context or {}
	local c = {
		inDungeon = context.inDungeon ~= false,
		elite = context.elite and true or false,
		rule = context.rule or Rules.RULE_DEFAULT,
		threshold = Rules.NormalizeThreshold(context.threshold or Rules.GROUP_THRESHOLD_DEFAULT),
		comparison = context.comparison or Rules.GROUP_COMPARISON,
		multiplier = context.multiplier or Rules.DUNGEON_KILL_MULTIPLIER,
		eliteMult = context.eliteMult or Rules.ELITE_MULT_DUNGEON,
		applyCap = context.applyCap ~= false,
		worldGreyHighest = context.worldGreyHighest and true or false,
		memberGray = context.memberGray,
		splitLevels = context.splitLevels,
	}
	return c
end
Rules.Context = Context

local function Highest(levels)
	local top
	for _, level in ipairs(levels) do
		if IsInteger(level) and (not top or level > top) then
			top = level
		end
	end
	return top
end

-- Does a member of `memberLevel` get kill XP from a mob of `mobLevel`?
--
-- partyLevels: levels of every party member the server may count for the
--   party rules, INCLUDING this member (nil or {} = solo).
-- context (all optional):
--   inDungeon (true)   5-player dungeon kill (Forever rules + multiplier)
--   elite (false)      the mob is elite (amount only)
--   rule               "nov14_12level" (default) | "nov13_trivial_any" | "none"
--   threshold, comparison   the 12-level rule (12, "gt")
--   multiplier         dungeon kill multiplier (0.60)
--   memberGray         this member's grey level, if the client told us
--   splitLevels        levels sharing the XP (default partyLevels)
--   worldGreyHighest   open world: nobody gets XP when the mob is grey to the
--                      highest member (one player report; off by default)
--   applyCap (true)    level-60 members get nothing
--
-- Returns ok (boolean), reason, xp (estimated XP for this kill, before rested).
-- reason: "ok" | "max_level" | "grey_personal" | "grey_highest" | "group_gap"
--         | "rounds_to_zero" (eligible, but the estimated share rounds to 0).
local EMPTY = {}

function Rules.MemberGetsXP(memberLevel, mobLevel, partyLevels, context)
	if not IsInteger(memberLevel) or not IsInteger(mobLevel) or memberLevel < 1 then
		return false, "unknown", 0
	end
	-- Read the context directly (no table is built: this runs for every
	-- member x mob x dungeon on a refresh).
	local c = context or EMPTY
	-- Rules are evaluated independently; the reason reported is the most
	-- personal one (the outcome is the same whatever the order).
	if c.applyCap ~= false and memberLevel >= Rules.MAX_LEVEL then
		return false, "max_level", 0
	end
	local gray = c.memberGray
	if not IsInteger(gray) then
		gray = Rules.FormulaGrayLevel(memberLevel)
	end
	if mobLevel <= gray then
		return false, "grey_personal", 0
	end
	if type(partyLevels) ~= "table" or #partyLevels == 0 then
		partyLevels = { memberLevel }
	end
	local highest = Highest(partyLevels) or memberLevel
	if memberLevel > highest then highest = memberLevel end
	local inDungeon = c.inDungeon ~= false
	if inDungeon then
		local rule = c.rule or Rules.RULE_DEFAULT
		if rule == "nov13_trivial_any" then
			if mobLevel <= Rules.FormulaGrayLevel(highest) then
				return false, "grey_highest", 0
			end
		elseif rule ~= "none" then
			if Rules.GroupNullifies(highest, mobLevel, c.threshold or Rules.GROUP_THRESHOLD_DEFAULT,
				c.comparison or Rules.GROUP_COMPARISON) then
				return false, "group_gap", 0
			end
		end
	elseif c.worldGreyHighest and mobLevel <= Rules.FormulaGrayLevel(highest) then
		return false, "grey_highest", 0
	end

	-- Amount: own-level Gain, Forever multiplier, vanilla split.
	local rate = inDungeon and (c.multiplier or Rules.DUNGEON_KILL_MULTIPLIER) or 1
	local xp = Rules.Gain(memberLevel, mobLevel, c.elite and true or false, inDungeon, rate,
		c.eliteMult or Rules.ELITE_MULT_DUNGEON)
	local split = c.splitLevels or partyLevels
	local count, sum = 0, 0
	for _, level in ipairs(split) do
		if IsInteger(level) then
			count = count + 1
			sum = sum + level
		end
	end
	if count > 1 then
		local share = F32(F32(Rules.GroupRate(count) * F32(memberLevel)) / F32(sum))
		xp = RoundHalfUp(F32(xp * share))
	end
	if xp < 1 then
		return false, "rounds_to_zero", 0
	end
	return true, "ok", xp
end

-- Convenience: per-member results for a whole party against one mob.
-- Returns a list of { ok, reason, xp } in the order of `levels`.
function Rules.PartyXP(levels, mobLevel, context)
	local out = {}
	for i, level in ipairs(levels) do
		local ok, reason, xp = Rules.MemberGetsXP(level, mobLevel, levels, context)
		out[i] = { ok = ok, reason = reason, xp = xp }
	end
	return out
end

return Rules
