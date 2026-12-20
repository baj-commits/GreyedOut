-- Greyed Out - XP rules for World of Warcraft: Forever.
-- Pure Lua: no WoW API calls, so tests can load this file outside the game.
--
-- Two rules live here:
--
-- 1. GROUP RULE (dungeon kills only).
--    Hotfix Nov 13, 2026: "Killing enemies in dungeons now awards zero experience
--    to all party members if the level of the enemy is trivial to the level of one
--    or more of the party members."
--    Hotfix Nov 14, 2026 (posted by Kaivax, Nov 15): "the XP nullification only
--    kicks in when the high-level player is more than 12 levels above the level of
--    the enemies."
--    => A mob gives NO kill XP to ANYONE when (memberLevel - mobLevel) > 12 for
--       any party member. A gap of exactly 12 still gives XP.
--    Sources: https://eu.forums.blizzard.com/en/wow/t/642962
--             https://www.icy-veins.com/wow-forever/news/level-difference-needed-to-remove-enemy-xp-in-dungeons-increased/
--             https://www.wowhead.com/forever/news/dungeon-mobs-grant-zero-experience-if-trivial-to-anyone-in-party-383880
--    Blizzard has only described it for dungeons/instances. Quest XP is not affected.
--
-- 2. INDIVIDUAL GREY RULE (any kill).
--    A mob at or below a player's "grey level" gives that player no XP.
--    Blizzard has not published the Forever numbers. We use the long-standing
--    formula from https://warcraft.wiki.gg/wiki/Mob_experience (marked "not fully
--    confirmed" there), and at runtime prefer the value the client itself uses to
--    colour mobs grey for your own level (UnitQuestTrivialLevelRange, see Core.lua).
--
-- If Blizzard changes the group rule, change GROUP_THRESHOLD_DEFAULT (or the
-- in-game setting) and, if the wording flips to "12 or more", GROUP_COMPARISON.
local _, ns = ...
ns = ns or {}

local floor = math.floor

local Rules = {}
ns.Rules = Rules

-- Verified default (Kaivax, Nov 15, 2026): "more than 12 levels above".
Rules.GROUP_THRESHOLD_DEFAULT = 12
-- "gt": nullify when gap > threshold (verified wording). "ge": gap >= threshold.
Rules.GROUP_COMPARISON = "gt"
Rules.MIN_THRESHOLD = 1
Rules.MAX_THRESHOLD = 30
Rules.MAX_LEVEL = 60

-- Grey levels the game reported for the player's own level (level -> grey level).
-- Filled by Core from SavedVariables; empty in tests unless a test sets it.
Rules.observedGray = {}

local function IsInteger(n)
	return type(n) == "number" and n == floor(n)
end

-- Clamp and sanitise a threshold value coming from settings.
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
	comparison = comparison or Rules.GROUP_COMPARISON
	if comparison == "ge" then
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

-- Highest mob level that gives the party no XP, given the party's highest level.
-- Mobs at or below this level give no XP to anyone.
function Rules.GroupCutoff(highestLevel, threshold, comparison)
	return highestLevel - Rules.MinNullifyingGap(threshold, comparison)
end

-- Highest party level at which a mob of `mobLevel` still gives everyone XP.
function Rules.MaxSafeHighestLevel(mobLevel, threshold, comparison)
	return mobLevel + Rules.MinNullifyingGap(threshold, comparison) - 1
end

-- Grey level from the published formula (highest mob level giving 0 XP).
-- 1-5: 0 | 6-39: L - floor(L/10) - 5 | 40-60: L - floor(L/5) - 1
-- Level 60 gives 47 (pre-TBC value; warcraft.wiki.gg notes TBC changed it to 51).
function Rules.FormulaGrayLevel(level)
	if not IsInteger(level) or level <= 5 then
		return 0
	end
	if level < 40 then
		return level - floor(level / 10) - 5
	end
	return level - floor(level / 5) - 1
end

-- Record what the client says for the player's own level.
-- trivialRange is UnitQuestTrivialLevelRange("player"): the client colours a mob
-- grey when (playerLevel - mobLevel) > trivialRange.
-- Returns true if the observation was accepted.
function Rules.SetObservedTrivialRange(level, trivialRange)
	if not IsInteger(level) or level < 1 or level > Rules.MAX_LEVEL then
		return false
	end
	if not IsInteger(trivialRange) or trivialRange < 0 or trivialRange > 30 then
		return false
	end
	local gray = level - trivialRange - 1
	if gray < 0 then gray = 0 end
	Rules.observedGray[level] = gray
	return true
end

function Rules.ResetObserved()
	Rules.observedGray = {}
end

-- Grey level used by the addon: the game's own value when known, else the formula.
function Rules.GrayLevel(level)
	local observed = Rules.observedGray[level]
	if observed then
		return observed, true
	end
	return Rules.FormulaGrayLevel(level), false
end

-- True if this mob gives this player no XP under the individual grey rule.
function Rules.IsGreyFor(playerLevel, mobLevel)
	if not IsInteger(playerLevel) or not IsInteger(mobLevel) then
		return false
	end
	return mobLevel <= Rules.GrayLevel(playerLevel)
end

return Rules
