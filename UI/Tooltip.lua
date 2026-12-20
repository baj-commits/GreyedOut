-- Greyed Out - one extra line on hostile mob tooltips.
-- Shown only: out of combat, inside a 5-player dungeon, in a group, for an
-- attackable non-player unit with a readable level, when the group rule means
-- nobody in the party gets XP from it. Any secret value means "skip silently".
local _, ns = ...

local L, Calc = ns.L, ns.Calc
local format, type = string.format, type

local Tooltip = {}
ns.Tooltip = Tooltip

local IsSecret, Plain = ns.IsSecret, ns.Plain

-- Returns the text to add, or nil. Separated from the hook for testing.
function Tooltip.GetLine(unit)
	if not ns.db or not ns.db.settings.showTooltip then
		return nil
	end
	if ns.InCombat() then
		return nil
	end
	local state = ns.state
	if state.instanceType ~= "party" or not state.inGroup then
		return nil
	end
	if type(unit) ~= "string" or IsSecret(unit) then
		return nil
	end
	if Plain(UnitIsPlayer(unit)) ~= false then
		return nil -- players, or unknown
	end
	if Plain(UnitCanAttack("player", unit)) ~= true then
		return nil
	end
	local level = Plain(UnitLevel(unit))
	if type(level) ~= "number" or level <= 0 then
		return nil -- secret, unknown, or "??" (far above you: never trivial)
	end
	local members = state.members
	if not members or #members < 2 then
		return nil
	end
	local culprit, gap = Calc.EvaluateMob(level, members, ns.GetOptions())
	if not culprit then
		return nil
	end
	return format(L.TOOLTIP_NO_XP, culprit.name, gap)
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
Tooltip.OnTooltipSetUnit = OnTooltipSetUnit

function Tooltip:Init()
	if self.hooked then
		return
	end
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnTooltipSetUnit)
		self.hooked = true
	end
end
