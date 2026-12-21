-- Greyed Out - one extra line on hostile mob tooltips.
-- Shown only: out of combat, inside a dungeon, for an attackable non-player
-- unit with a readable level, when you or a party member would get no XP from
-- it (grey to them, or the 12-level group rule). Works solo too. Any secret
-- value means "skip silently".
local _, ns = ...

local L, Calc, Data = ns.L, ns.Calc, ns.Data
local format, type, tconcat = string.format, type, table.concat

local Tooltip = {}
ns.Tooltip = Tooltip

local IsSecret, Plain = ns.IsSecret, ns.Plain

-- The unit the tooltip shows. GameTooltip:GetUnit() goes through
-- UnitTokenFromGUID, which is secret under identity restrictions; the
-- mouseover token is still readable, so fall back to it.
local function ResolveUnit(unit)
	if type(unit) == "string" and not IsSecret(unit) then
		return unit
	end
	if UnitExists and Plain(UnitExists("mouseover")) == true then
		return "mouseover"
	end
	return nil
end
Tooltip.ResolveUnit = ResolveUnit

local function MobLevel(unit)
	local level
	if UnitEffectiveLevel then
		level = Plain(UnitEffectiveLevel(unit))
	end
	if type(level) ~= "number" or level == 0 then
		level = Plain(UnitLevel(unit))
	end
	if type(level) ~= "number" or level == 0 then
		return nil
	end
	return level -- -1 = "??" (skull): Calc treats it as level 63
end

-- Does the client itself colour this mob grey for the player?
local function PlayerTrivial(unit)
	if C_PlayerInfo and C_PlayerInfo.GetContentDifficultyCreatureForPlayer and Enum
		and Enum.RelativeContentDifficulty then
		local difficulty = Plain(C_PlayerInfo.GetContentDifficultyCreatureForPlayer(unit))
		if type(difficulty) == "number" then
			return difficulty == Enum.RelativeContentDifficulty.Trivial
		end
	end
	return nil
end

-- Elite, rare elite and world bosses give elite XP (x2.5 in a dungeon).
local ELITE_CLASSIFICATION = { elite = true, rareelite = true, worldboss = true }
local function IsElite(unit)
	if not UnitClassification then return false end
	local classification = Plain(UnitClassification(unit))
	return type(classification) == "string" and ELITE_CLASSIFICATION[classification] == true
end
Tooltip.IsElite = IsElite

local SHORT = {
	grey_personal = "TOOLTIP_SHORT_GREY",
	group_gap = "TOOLTIP_SHORT_GAP",
}

-- Builds the line from Calc.EvaluateMob's answer. Separated for testing.
function Tooltip.FormatLine(info)
	if not info then
		return nil
	end
	local you = info.player
	if info.everyone then
		if #info.losers == 1 and you and not you.ok then
			if you.reason == "group_gap" and info.culprit then
				return format(L.TOOLTIP_NO_XP_GAP, info.culprit.name, info.gap)
			end
			return L.TOOLTIP_NO_XP_YOU
		end
		local gap, grey, highest = 0, 0, 0
		for _, loser in ipairs(info.losers) do
			if loser.reason == "group_gap" then gap = gap + 1
			elseif loser.reason == "grey_highest" then highest = highest + 1
			else grey = grey + 1 end
		end
		if gap > 0 and info.culprit then
			return format(L.TOOLTIP_NO_XP_GAP, info.culprit.name, info.gap)
		end
		if highest > 0 then
			return L.TOOLTIP_NO_XP_HIGHEST
		end
		return L.TOOLTIP_NO_XP_ALL
	end
	local names = {}
	for _, loser in ipairs(info.losers) do
		local short = SHORT[loser.reason] and L[SHORT[loser.reason]]
		local who = loser.member.isPlayer and L.YOU or loser.member.name
		names[#names + 1] = short and format("%s (%s)", who, short) or who
	end
	local line = format(L.TOOLTIP_NO_XP_FOR, tconcat(names, ", "))
	if you and you.ok and you.xp and you.xp > 0 then
		line = line .. format(L.TOOLTIP_YOU_GET, you.xp)
	end
	return line
end

-- Returns the text to add, or nil. Separated from the hook for testing.
function Tooltip.GetLine(unit)
	if not ns.db or not ns.db.settings.showTooltip then
		return nil
	end
	if ns.InCombat() then
		return nil
	end
	local state = ns.state
	if state.instanceType ~= "party" and state.instanceType ~= "raid" then
		return nil
	end
	if not state.instanceDungeon then
		return nil
	end
	unit = ResolveUnit(unit)
	if not unit then
		return nil
	end
	if Plain(UnitIsPlayer(unit)) ~= false then
		return nil -- players, or unknown
	end
	if Plain(UnitCanAttack("player", unit)) ~= true then
		return nil
	end
	-- Inside a winged instance, an NPC that lives in only one wing tells us where we are.
	if state.instanceDungeon.wings then
		local name = Plain(UnitName(unit))
		if type(name) == "string" then
			ns.WingHint(Data.WingFromNpc(state.instanceDungeon, name))
		end
	end
	local level = MobLevel(unit)
	if not level then
		return nil -- secret or unknown
	end
	local members = state.members
	if not members or #members < 1 then
		return nil
	end
	local options = ns.GetOptions()
	options.playerTrivial = PlayerTrivial(unit)
	options.elite = IsElite(unit)
	return Tooltip.FormatLine(Calc.EvaluateMob(level, members, options))
end

local function OnTooltipSetUnit(tooltip)
	if tooltip ~= GameTooltip then
		return
	end
	-- Cheap exits first; no unit APIs are touched in combat.
	if not ns.db or not ns.db.settings.showTooltip or ns.InCombat() then
		return
	end
	local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
	if not ok then
		return
	end
	local success, line = pcall(Tooltip.GetLine, unit)
	if success and line then
		local r, g, b = ns.ColorFor("trivial")
		tooltip:AddLine(line, r, g, b)
	end
end

function Tooltip:Init()
	if self.hooked then
		return
	end
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnTooltipSetUnit)
		self.hooked = true
	end
end
