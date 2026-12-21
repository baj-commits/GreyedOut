-- luacheck config for Greyed Out (WoW Forever 1.60.1, Lua 5.1 + WoW API)
std = "lua51"
max_line_length = 160
codes = true
exclude_files = { "tests/**", "tools/**", "docs/**" }
ignore = {
	"212/self", -- unused self in methods
}

-- Globals this addon writes.
globals = {
	"GreyedOutDB",
	"SLASH_GREYEDOUT1",
	"SLASH_GREYEDOUT2",
	"SlashCmdList",
}

-- WoW API and FrameXML globals this addon reads (all checked in the forever branch
-- of github.com/Gethe/wow-ui-source).
read_globals = {
	-- Lua extensions in the WoW client
	"issecretvalue",
	-- Frames / UI
	"CreateFrame", "UIParent", "GameTooltip", "Minimap", "AddonCompartmentFrame",
	"DEFAULT_CHAT_FRAME", "GetCursorPosition",
	"GameTooltip_SetTitle", "GameTooltip_AddNormalLine", "GameTooltip_AddHighlightLine", "GameTooltip_Hide",
	"CreateScrollBoxListLinearView", "ScrollUtil", "CreateDataProvider",
	"MinimalSliderWithSteppersMixin", "Settings",
	"TooltipDataProcessor", "Enum",
	"QuestDifficultyColors", "RAID_CLASS_COLORS", "UNKNOWNOBJECT",
	-- Units / group
	"UnitExists", "UnitName", "UnitLevel", "UnitClass", "UnitIsConnected", "UnitIsPlayer",
	"UnitCanAttack", "UnitAffectingCombat", "UnitQuestTrivialLevelRange",
	"IsInGroup", "IsInRaid", "GetNumGroupMembers", "LE_PARTY_CATEGORY_INSTANCE",
	"InCombatLockdown", "GetInstanceInfo", "UnitIsUnit", "UnitEffectiveLevel", "GetSubZoneText", "GetMinimapZoneText",
	"GetBuildInfo", "C_PlayerInfo", "UnitClassification",
	-- Namespaces
	"C_Timer", "C_ChatInfo", "C_ClassColor", "C_GameRules",
	"SendChatMessage",
}

files["GreyedOut/Locales/"] = { max_line_length = false }
files["GreyedOut/Data/"] = { max_line_length = false } -- generated: long localized-name lists
