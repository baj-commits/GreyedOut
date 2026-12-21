-- luacheck: ignore 212
-- UI/Core audit repros for Greyed Out (AUDIT ONLY - the addon is not modified).
-- The mock client below is copied verbatim from greyedout/tests/test_wow_load.lua
-- (only testDir changed); the tests at the bottom are new. Every test here
-- describes the CORRECT behaviour, so each one is expected to FAIL today.
--   lua5.1 /home/claude/research/tests_failing/test_ui_audit.lua
-- Loader adapted for the repo: tests/ next to this file.
local testDir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or "."
package.path = testDir .. "/?.lua;" .. package.path
local H = require("harness")
local test, eq, truthy, falsy = H.test, H.eq, H.truthy, H.falsy
local ROOT = H.root()

---------------------------------------------------------------------------
-- Widget mocks. Only methods that exist in the 1.60.1 widget API (generated
-- list) or in the Blizzard mixins we use are available; anything else is nil,
-- so a typo or a removed method fails loudly.
---------------------------------------------------------------------------
local WIDGET_METHODS = {}
for _, name in ipairs(dofile(testDir .. "/widget_methods.lua")) do
	WIDGET_METHODS[name] = true
end
-- Methods that come from Blizzard Lua mixins on the templates we use.
local MIXIN_METHODS = {
	SetTitle = "DefaultPanelTemplate (TitledPanelMixin)",
	SetupMenu = "WowStyle1DropdownTemplate (DropdownButtonMixin)",
	OverrideText = "WowStyle1DropdownTemplate (DropdownSelectionTextMixin)",
	SetDataProvider = "WowScrollBoxList (ScrollBoxListMixin)",
}

local created = {}
local Widget = {}

local function NewWidget(kind, parent, template)
	local w = setmetatable({ __kind = kind, __parent = parent, __template = template, __scripts = {},
		__shown = true, __events = {}, __enabled = true }, Widget)
	created[#created + 1] = w
	return w
end

local impl = {}
function impl:SetScript(name, fn) self.__scripts[name] = fn end
function impl:GetScript(name) return self.__scripts[name] end
function impl:HookScript(name, fn) self.__scripts[name] = fn end
function impl:Show() self.__shown = true end
function impl:Hide() self.__shown = false end
function impl:SetShown(v) self.__shown = v and true or false end
function impl:IsShown() return self.__shown end
function impl:SetText(t) self.__text = t end
function impl:GetText() return self.__text end
function impl:CreateFontString() return NewWidget("FontString", self) end
function impl:CreateTexture() return NewWidget("Texture", self) end
function impl:RegisterEvent(e) self.__events[e] = true end
function impl:UnregisterEvent(e) self.__events[e] = nil end
function impl:GetPoint() return "TOPLEFT", nil, "TOPLEFT", 120, -80 end
function impl:GetWidth() return 140 end
function impl:GetCenter() return 500, 400 end
function impl:GetEffectiveScale() return 1 end
function impl:GetFrameLevel() return 2 end
function impl:SetEnabled(v) self.__enabled = v and true or false end
function impl:IsEnabled() return self.__enabled end
function impl:SetScale(s) self.__scale = s end
function impl:SetTitle(t) self.__title = t end
function impl:SetupMenu(gen) self.__menu = gen end
function impl:OverrideText(t) self.__text = t end
function impl:SetDataProvider(p) self.__provider = p end
function impl:SetTextColor(r, g, b) self.__color = { r, g, b } end

local function noop() end
Widget.__index = function(_, key)
	if impl[key] then return impl[key] end
	if WIDGET_METHODS[key] or MIXIN_METHODS[key] then return noop end
	return nil
end

---------------------------------------------------------------------------
-- World state the API mocks read from.
---------------------------------------------------------------------------
local SECRET = setmetatable({}, {
	__tostring = function() error("secret value used in tostring") end,
	__concat = function() error("secret value concatenated") end,
	__lt = function() error("secret value compared") end,
	__le = function() error("secret value compared") end,
	__add = function() error("secret arithmetic") end,
	__sub = function() error("secret arithmetic") end,
	__len = function() error("secret length") end,
})

local world
local calls

local function ResetWorld()
	world = {
		units = {
			player = { name = "Mira", level = 20, class = "PRIEST", connected = true, isPlayer = true },
		},
		inGroup = false, inRaid = false, instanceGroup = false,
		combat = false, lockdown = false,
		instance = { "Elwynn Forest", "none", 0, "", 5, 0, false, 0, 0 },
		trivialRange = 6,
		hardcore = false,
	}
	calls = { UnitLevel = 0, chat = {}, print = {}, openedCategory = nil }
end
ResetWorld()

local function U(unit)
	return world.units[unit]
end

---------------------------------------------------------------------------
-- Global API
---------------------------------------------------------------------------
local timers = {}
local function FlushTimers()
	local guard = 0
	while #timers > 0 do
		local queue = timers
		timers = {}
		for _, fn in ipairs(queue) do fn() end
		guard = guard + 1
		assert(guard < 20, "timer loop")
	end
end

local settingsRegistry, tooltipPostCalls, compartment = {}, {}, {}
local slashTable = {}

local function InstallGlobals()
	_G.SlashCmdList = slashTable
	_G.issecretvalue = function(v) return v == SECRET end
	_G.UIParent = NewWidget("Frame")
	_G.Minimap = NewWidget("Minimap")
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) calls.print[#calls.print + 1] = msg end }
	_G.UNKNOWNOBJECT = "Unknown"
	_G.LE_PARTY_CATEGORY_INSTANCE = 2
	_G.QuestDifficultyColors = {
		standard = { r = 0.25, g = 0.75, b = 0.25 }, difficult = { r = 1, g = 0.82, b = 0 },
		impossible = { r = 1, g = 0.1, b = 0.1 }, trivial = { r = 0.5, g = 0.5, b = 0.5 },
	}
	_G.RAID_CLASS_COLORS = { PRIEST = { colorStr = "ffffffff" }, WARRIOR = { colorStr = "ffc69b6d" } }
	_G.Enum = { TooltipDataType = { Unit = 2 } }

	_G.CreateFrame = function(kind, _, parent, template)
		return NewWidget(kind, parent, template)
	end
	_G.GetCursorPosition = function() return 520, 430 end
	_G.InCombatLockdown = function() return world.combat end
	_G.UnitAffectingCombat = function(unit) return unit == "player" and world.combat end
	_G.UnitExists = function(unit) return U(unit) ~= nil end
	_G.UnitName = function(unit) local u = U(unit); return u and u.name, nil end
	_G.UnitLevel = function(unit)
		calls.UnitLevel = calls.UnitLevel + 1
		local u = U(unit); return u and u.level or 0
	end
	_G.UnitClass = function(unit) local u = U(unit); if u then return u.class, u.class, 1 end end
	_G.UnitIsConnected = function(unit) local u = U(unit); return u and u.connected end
	_G.UnitIsPlayer = function(unit) local u = U(unit); return u and u.isPlayer or false end
	_G.UnitCanAttack = function(_, unit) local u = U(unit); return u and u.hostile or false end
	_G.UnitQuestTrivialLevelRange = function() return world.trivialRange end
	_G.IsInGroup = function(category)
		if category == LE_PARTY_CATEGORY_INSTANCE then return world.instanceGroup end
		return world.inGroup
	end
	_G.IsInRaid = function() return world.inRaid end
	_G.GetNumGroupMembers = function()
		local n = 0
		for unit in pairs(world.units) do if unit ~= "mouseover" then n = n + 1 end end
		return n
	end
	_G.GetInstanceInfo = function() return unpack(world.instance) end
	_G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
	_G.C_ChatInfo = {
		SendChatMessage = function(msg, channel) calls.chat[#calls.chat + 1] = { msg = msg, channel = channel } end,
		InChatMessagingLockdown = function() return world.lockdown end,
	}
	_G.SendChatMessage = function() error("deprecated global SendChatMessage should not be used") end
	_G.C_ClassColor = {
		GetClassColor = function(class)
			return { WrapTextInColorCode = function(_, text) return "|cff" .. class .. text .. "|r" end }
		end,
	}
	_G.C_GameRules = { IsHardcoreActive = function() return world.hardcore end }

	_G.GameTooltip = NewWidget("GameTooltip")
	GameTooltip.lines = {}
	function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
	function GameTooltip:GetUnit() return "Some Mob", self.unit end
	function GameTooltip:SetOwner() end
	_G.GameTooltip_SetTitle = function(tt, text) tt.lines[#tt.lines + 1] = text end
	_G.GameTooltip_AddNormalLine = function(tt, text) tt.lines[#tt.lines + 1] = text end
	_G.GameTooltip_AddHighlightLine = function(tt, text) tt.lines[#tt.lines + 1] = text end
	_G.GameTooltip_Hide = function() end

	_G.TooltipDataProcessor = {
		AddTooltipPostCall = function(kind, fn) tooltipPostCalls[#tooltipPostCalls + 1] = { kind = kind, fn = fn } end,
	}
	_G.AddonCompartmentFrame = { RegisterAddon = function(_, data) compartment[#compartment + 1] = data end }

	_G.CreateDataProvider = function(tbl) return { items = tbl } end
	_G.CreateScrollBoxListLinearView = function()
		local view = {}
		function view:SetElementExtent(e) self.extent = e end
		function view:SetElementInitializer(kind, fn) self.kind, self.init = kind, fn end
		return view
	end
	_G.ScrollUtil = { InitScrollBoxListWithScrollBar = function(box, _, view) box.__view = view end }

	_G.MinimalSliderWithSteppersMixin = { Label = { Right = 2 } }
	_G.Settings = {
		VarType = { Boolean = "boolean", Number = "number", String = "string" },
		RegisterVerticalLayoutCategory = function(name)
			return { name = name, GetID = function() return 4242 end }
		end,
		RegisterAddOnSetting = function(category, variable, key, tbl, varType, name, default)
			assert(type(category) == "table", "category")
			assert(type(tbl) == "table", "variable table")
			assert(type(default) == varType, variable .. " default type")
			if tbl[key] == nil then tbl[key] = default end
			local setting = { variable = variable, key = key, tbl = tbl, name = name }
			function setting:SetValueChangedCallback(fn) self.callback = fn end
			function setting:SetValue(v) self.tbl[self.key] = v; if self.callback then self.callback(self, v) end end
			settingsRegistry[variable] = setting
			return setting
		end,
		CreateCheckbox = function(_, setting) assert(setting, "checkbox setting") end,
		CreateSlider = function(_, setting, options) assert(setting and options, "slider") end,
		CreateSliderOptions = function(lo, hi, step)
			assert(lo < hi and step > 0, "slider range")
			return { SetLabelFormatter = function(self, _, fn) self.formatter = fn end }
		end,
		RegisterAddOnCategory = function(category) settingsRegistry.__category = category end,
		OpenToCategory = function(id) calls.openedCategory = id end,
	}
end

---------------------------------------------------------------------------
-- Loading in TOC order
---------------------------------------------------------------------------
local function TocFiles()
	local files, interface = {}, nil
	for line in io.lines(ROOT .. "/GreyedOut/GreyedOut_Forever.toc") do
		local value = line:match("^##%s*Interface:%s*(.+)$")
		if value then interface = value end
		if not line:match("^#") and line:match("%S") then
			files[#files + 1] = (line:gsub("\\", "/"):gsub("%s+$", ""))
		end
	end
	return files, interface
end

local eventFrames
local function LoadAddon(beforeFiles)
	created = {}
	timers = {}
	settingsRegistry, tooltipPostCalls, compartment = {}, {}, {}
	slashTable = {}
	InstallGlobals()
	if beforeFiles then beforeFiles() end
	local ns = {}
	local files = TocFiles()
	for _, file in ipairs(files) do
		local chunk = assert(loadfile(ROOT .. "/GreyedOut/" .. file))
		chunk("GreyedOut", ns)
	end
	eventFrames = {}
	for _, w in ipairs(created) do
		if next(w.__events) and w.__scripts.OnEvent then
			eventFrames[#eventFrames + 1] = w
		end
	end
	return ns
end

local function Fire(event, ...)
	for _, frame in ipairs(eventFrames) do
		if frame.__events[event] then
			frame.__scripts.OnEvent(frame, event, ...)
		end
	end
end

local function SetParty(levels)
	for i = 1, 4 do world.units["party" .. i] = nil end
	for i, spec in ipairs(levels) do
		world.units["party" .. i] = { name = spec[1], level = spec[2], class = "WARRIOR", connected = true, isPlayer = true }
	end
	world.inGroup = #levels > 0
end

local function FindPanelText(ns, pattern)
	local frame = ns.Panel.frame
	for _, w in ipairs(created) do
		if w.__kind == "FontString" and type(w.__text) == "string" and w.__text:find(pattern) then
			local p = w.__parent
			while p do
				if p == frame then return w.__text end
				p = p.__parent
			end
		end
	end
	return nil
end

local function HoverMob(level, hostile)
	world.units.mouseover = { name = "Defias Thug", level = level, hostile = hostile ~= false, isPlayer = false, connected = true }
	GameTooltip.unit = "mouseover"
	GameTooltip.lines = {}
	for _, hook in ipairs(tooltipPostCalls) do
		hook.fn(GameTooltip, {})
	end
	return GameTooltip.lines[1]
end

---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Audit helpers
---------------------------------------------------------------------------
local ns

-- Fresh client + fresh (or given) SavedVariables, logged in, timers flushed.
local function Boot(setup, savedDB)
	ResetWorld()
	if setup then setup() end
	_G.GreyedOutDB = savedDB
	ns = LoadAddon(function()
		-- extra APIs a fix could use (present in the 1.60.1 UI source)
		_G.UnitEffectiveLevel = function(unit) local u = U(unit); return u and (u.effectiveLevel or u.level) or 0 end
		_G.GetSubZoneText = function() return world.subzone or "" end
		_G.GetMinimapZoneText = function() return world.subzone or "" end
		_G.UnitIsTrivial = function(unit) local u = U(unit); return u and u.trivial or false end
		_G.C_PlayerInfo = { GetContentDifficultyCreatureForPlayer = function(unit)
			local u = U(unit); return u and u.trivial and 0 or 1 end }
		_G.Enum.RelativeContentDifficulty = { Trivial = 0, Easy = 1, Fair = 2, Difficult = 3, Impossible = 4 }
	end)
	Fire("ADDON_LOADED", "GreyedOut")
	Fire("PLAYER_LOGIN")
	Fire("PLAYER_ENTERING_WORLD")
	FlushTimers()
	return ns
end

local RFC = { "Ragefire Chasm", "party", 1, "Normal", 5, 0, false, 389, 5 }

local function PanelVerdict() return ns.Panel.frame.Verdict.__text end
local function PanelDetails() return ns.Panel.frame.Details.__text or "" end

-- Formula grey level (warcraft.wiki.gg) -> client trivial range for that level.
local function RangeFor(level)
	local gray = level <= 5 and 0 or (level < 40 and (level - math.floor(level / 10) - 5) or (level - math.floor(level / 5) - 1))
	return level - gray - 1
end

---------------------------------------------------------------------------
-- 1. Verdict / panel text vs the individual grey rule
---------------------------------------------------------------------------
print("Solo level 29 in Ragefire Chasm (user report)")

test("UI-1a solo 29 in RFC: verdict must not be 'partial' (player gets 0 XP from every mob)", function()
	Boot(function()
		world.units.player.level = 29
		world.trivialRange = RangeFor(29) -- 6 -> grey at 22 and below
		world.instance = RFC
	end)
	eq(ns.state.currentEntry and ns.state.currentEntry.key, "rfc", "detected RFC")
	-- every RFC mob (10-18) is <= 22, so the only member gets nothing
	eq(ns.state.result.status, "greyed", "status")
end)

test("UI-1b solo 29 in RFC: panel headline must not imply some mobs give XP", function()
	falsy(PanelVerdict():find("^Partial"), "verdict text was: " .. tostring(PanelVerdict()))
end)

test("UI-1c solo 29: recommendation list must not offer RFC as giving XP", function()
	for _, r in ipairs(ns.state.recommendations) do
		if r.entry.key == "rfc" then
			error("RFC listed with group xpShare=" .. r.xpShare .. " personalShare=" .. r.personalShare)
		end
	end
end)

test("UI-1d RFC detail 'Full XP while the highest level is N or lower' must be true at N", function()
	local n = tonumber(PanelDetails():match("highest level is (%d+) or lower"))
	truthy(n, "detail line present: " .. PanelDetails())
	-- at level N the player's own grey level must be below the lowest RFC mob
	-- ADAPTED for v0.2.0 data: the lowest RFC mob is 13 (real NPC levels), not the old estimate 10.
	local lowest = ns.Data.byKey.rfc.mobMin
	eq(lowest, 13, "real lowest RFC mob")
	falsy(ns.Rules.IsGreyFor(n, lowest), "level " .. n .. " already has grey mobs (grey<=" .. ns.Rules.GrayLevel(n) .. ") in RFC")
	truthy(ns.Rules.IsGreyFor(n + 1, lowest), "N is the highest such level")
end)

print("Party of five level-22s in RFC")

test("UI-1e 'All good: full XP for everyone' must not show when most mobs are grey to everyone", function()
	Boot(function()
		world.units.player.level = 22
		world.trivialRange = RangeFor(22)
		world.instance = RFC
	end)
	SetParty({ { "Bram", 22 }, { "Cass", 22 }, { "Dace", 22 }, { "Eli", 22 } })
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	local p = ns.state.result.personal[1]
	truthy(p.greyShare > 0.5, "sanity: >50% grey for each (greyShare=" .. p.greyShare .. ")")
	falsy(PanelVerdict():find("full XP for everyone"), "verdict: " .. PanelVerdict())
end)

test("UI-1f share line must not post 'full XP for everyone' in the same case", function()
	local msg = ns.BuildShareMessage(ns.state.result)
	falsy(msg:find("full XP for everyone"), "share: " .. msg)
end)

---------------------------------------------------------------------------
-- 2. Unknown levels
---------------------------------------------------------------------------
print("Unknown member levels")

test("UI-2 a member with unknown level must not produce an unqualified 'All good'", function()
	Boot(function()
		world.units.player.level = 16
		world.trivialRange = RangeFor(16)
		world.instance = RFC
	end)
	SetParty({ { "Bram", 16 }, { "Cass", 16 } })
	world.units.party3 = { name = "Twink", level = 0, class = "WARRIOR", connected = true, isPlayer = true } -- not yet known
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	eq(ns.state.result.summary.count, 4, "4 members")
	eq(ns.state.result.summary.knownCount, 3, "3 known")
	local text = PanelVerdict() .. " " .. PanelDetails()
	truthy(text:find("unknown") or text:find("%?%?") or text:find("not available"),
		"verdict hides the unknown member: " .. PanelVerdict())
end)

---------------------------------------------------------------------------
-- 3. Grey observation
---------------------------------------------------------------------------
print("Grey observation")

test("UI-3a PLAYER_LEVEL_UP race: stale UnitLevel must not store the new range under the old level", function()
	Boot(function()
		world.units.player.level = 29
		world.trivialRange = RangeFor(29)
	end)
	eq(ns.Rules.observedGray[29], 22, "sanity: 29 -> 22 observed")
	-- Ding 30. Core itself assumes UnitLevel("player") can still say 29 at
	-- refresh time (that's why playerLevelOverride exists); the trivial
	-- range is already the level-30 value.
	world.trivialRange = RangeFor(30) -- 7
	Fire("PLAYER_LEVEL_UP", 30, 10, 10, 0, 0, 1, 1, 1, 1, 1)
	FlushTimers()
	eq(ns.state.members[1].level, 30, "sanity: roster uses the override")
	eq(GreyedOutDB.observedGray[29], 22, "persisted grey for 29 (got level-30 range keyed as 29)")
end)

test("UI-3b corrupt saved grey levels must be rejected on load", function()
	Boot(function()
		world.units.player.level = 20
		world.trivialRange = RangeFor(20)
	end, { observedGray = { [29] = 40, [35] = -3, [45] = 45 } })
	local g29 = ns.Rules.GrayLevel(29)
	truthy(g29 < 29 and g29 >= 0, "GrayLevel(29) = " .. g29)
	local g45 = ns.Rules.GrayLevel(45)
	truthy(g45 < 45, "GrayLevel(45) = " .. g45)
end)

test("UI-3c observation should use UnitEffectiveLevel (what DifficultyUtil uses)", function()
	Boot(function()
		world.units.player.level = 29
		world.units.player.effectiveLevel = 40 -- e.g. scaled / synced (no known case on Forever yet)
		world.trivialRange = RangeFor(40) -- client range follows the EFFECTIVE level
	end)
	eq(ns.Rules.observedGray[29], nil, "range for effective 40 stored under real level 29 (formula says 22)")
end)

---------------------------------------------------------------------------
-- 4. Instance detection (wings)
---------------------------------------------------------------------------
print("Instance detection")

test("UI-4 inside SM Cathedral the auto pick must be the wing, not the whole of SM", function()
	Boot(function()
		world.units.player.level = 38
		world.trivialRange = RangeFor(38)
		world.instance = { "Scarlet Monastery", "party", 1, "Normal", 5, 0, false, 189, 5 }
		world.subzone = "Cathedral"
	end)
	SetParty({ { "Bram", 40 }, { "Cass", 36 } })
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	local e = ns.state.result.entry
	eq(e and e.key, "sm_cath", "auto entry")
end)

test("UI-4b ... and so must not report 'partial' for a 36-40 group in Cathedral (32-45)", function()
	eq(ns.state.result.status, "ok", "status with parent band 25-45")
end)

---------------------------------------------------------------------------
-- 5. Tooltip
---------------------------------------------------------------------------
print("Tooltip")

test("UI-5a mob grey to the player personally gets a line", function()
	Boot(function()
		world.units.player.level = 29
		world.trivialRange = RangeFor(29)
		world.instance = RFC
	end)
	SetParty({ { "Bram", 29 } })
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	world.units.mouseover = { name = "Trogg", level = 18, hostile = true, isPlayer = false, connected = true, trivial = true }
	GameTooltip.unit = "mouseover"
	GameTooltip.lines = {}
	for _, hook in ipairs(tooltipPostCalls) do hook.fn(GameTooltip, {}) end
	truthy(GameTooltip.lines[1], "no line although mob 18 is grey (<=22) to both 29s")
end)

test("UI-5b solo: a grey mob gets a line too (solo kill XP is 0 as well)", function()
	SetParty({})
	Fire("GROUP_LEFT")
	FlushTimers()
	world.units.mouseover = { name = "Trogg", level = 18, hostile = true, isPlayer = false, connected = true, trivial = true }
	GameTooltip.unit = "mouseover"
	GameTooltip.lines = {}
	for _, hook in ipairs(tooltipPostCalls) do hook.fn(GameTooltip, {}) end
	truthy(GameTooltip.lines[1], "no line when solo")
end)

test("UI-5c secret token from GetUnit (UnitTokenFromGUID is SecretWhenUnitIdentityRestricted): fall back to mouseover", function()
	Boot(function()
		world.units.player.level = 20
		world.trivialRange = RangeFor(20)
		world.instance = { "The Deadmines", "party", 1, "Normal", 5, 0, false, 36, 5 }
	end)
	SetParty({ { "Thalor", 33 } })
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	world.units.mouseover = { name = "Defias Thug", level = 18, hostile = true, isPlayer = false, connected = true }
	GameTooltip.unit = SECRET
	GameTooltip.lines = {}
	for _, hook in ipairs(tooltipPostCalls) do hook.fn(GameTooltip, {}) end
	truthy(GameTooltip.lines[1], "silent: secret token, readable mouseover ignored")
end)

---------------------------------------------------------------------------
-- 6. Panel roster
---------------------------------------------------------------------------
print("Panel roster")

test("UI-6 raid of 8: the culprit outside the 5 visible rows must be shown or counted", function()
	Boot(function()
		world.units.player.level = 18
		world.trivialRange = RangeFor(18)
		world.instance = RFC
	end)
	world.inGroup, world.inRaid = true, true
	for i = 1, 7 do
		world.units["raid" .. i] = { name = "R" .. i, level = (i == 7) and 40 or 18, class = "WARRIOR", connected = true, isPlayer = true }
	end
	world.units.raid7.name = "Zed"
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	local found = false
	for _, row in ipairs(ns.Panel.frame.MemberRows) do
		local t = (row.name.__text or "") .. (row.level.__text or "")
		if t:find("Zed") or t:find("more") then found = true end
	end
	truthy(found, "verdict blames Zed (" .. PanelVerdict() .. ") but the member list neither shows Zed nor '+N more'")
end)

test("UI-7 auto-show on group join must not make the panel open at every later solo login", function()
	Boot(function()
		world.units.player.level = 20
		world.trivialRange = RangeFor(20)
	end)
	SetParty({ { "Bram", 20 } })
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	truthy(ns.Panel.frame:IsShown(), "sanity: auto-shown")
	SetParty({})
	Fire("GROUP_LEFT")
	FlushTimers()
	local saved = GreyedOutDB
	Boot(nil, saved) -- /reload while solo
	falsy(ns.Panel.frame:IsShown(), "panel re-opened solo because auto-show wrote panel.shown=true")
end)

---------------------------------------------------------------------------
-- Round 2: fixes for the independent v0.2.0 audit (research/verify/VERDICT.md)
---------------------------------------------------------------------------
print("Round 2 (independent audit)")

local Calc2, Data2, L2

local function P2(levels)
	local m = {}
	for i, l in ipairs(levels) do m[i] = { name = "P" .. i, level = l, online = true, isPlayer = i == 1 } end
	return m
end

test("R2-1 fallback never shows '1% XP' for a dungeon where a member gets 0", function()
	Boot(function()
		world.units.player.level = 31
		world.trivialRange = RangeFor(31)
	end)
	Calc2, Data2, L2 = ns.Calc, ns.Data, ns.L
	eq(Calc2.Percent(0, "partial"), 0, "0 is never rounded up")
	eq(Calc2.Percent(0.001, "partial"), 1, "a sliver still shows 1%")
	eq(Calc2.Percent(1, "partial"), 100, "everything is 100")
	SetParty({ { "Bram", 18 }, { "Cass", 18 }, { "Dace", 18 }, { "Eli", 18 } })
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	local list = ns.state.recommendations
	for _, r in ipairs(list) do
		for _, rec in ipairs(r.levelling) do
			truthy(rec.xpShare > 0, r.entry.key .. ": member " .. rec.level .. " gets 0 but it is recommended")
		end
	end
	-- The panel: either real recommendations, or the plain "nobody" header.
	local box = ns.Panel.frame.ScrollBox
	for _, item in ipairs(box.__provider.items) do
		local row = NewWidget("Button")
		box.__view.init(row, item)
		falsy(row.Share.__text:find("^.-1%% of types"), "row shows 1%: " .. row.Share.__text)
		if item.fallback then
			truthy(row.Share.__text:find("no XP"), "fallback row names the blocker: " .. row.Share.__text)
		end
	end
	if list.none then
		eq(ns.Panel.frame.BestHeader.__text, L2.PANEL_BEST_NONE, "plain header")
	end
end)

test("R2-1b a group nothing suits gets 'No dungeon gives everyone XP' and who blocks it", function()
	local list = Calc2.Recommend(Data2.entries, P2({ 15, 15, 16, 17, 60 }))
	eq(#list, 0, "no recommendations")
	truthy(list.none and #list.blocked > 0, "explained")
	local blocker = Calc2.Blockers(list.blocked[1])[1]
	truthy(blocker and blocker.level < 60, "the 60 is capped; the low members are the ones who get nothing")
	for _, r in ipairs(list.blocked) do eq(r.fallback, true, r.entry.key) end
end)

test("R2-1c red rows (e.g. Uldaman at 3%) are never listed under Best dungeons", function()
	local list = Calc2.Recommend(Data2.entries, P2({ 58, 58, 58, 58, 58 }))
	truthy(#list > 0 and #list <= Calc2.MAX_RECOMMEND, "capped list: " .. #list)
	for _, r in ipairs(list) do
		truthy(r.status ~= "greyed", "red row listed: " .. r.entry.key)
	end
end)

test("R2-2 raids are skipped, a hidden panel skips the recommender, unchanged rosters are reused", function()
	local evals, recs = 0, 0
	local origE, origR = ns.Calc.EvaluateDungeon, ns.Calc.Recommend
	ns.Calc.EvaluateDungeon = function(...) evals = evals + 1; return origE(...) end
	ns.Calc.Recommend = function(...) recs = recs + 1; return origR(...) end
	ns.Panel:Hide()
	world.units.party1.level = 19 -- roster changes while the panel is hidden
	Fire("UNIT_LEVEL", "party1"); FlushTimers()
	eq(recs, 0, "hidden panel: no recommender")
	truthy(evals > 0, "the verdict itself is still kept up to date")
	local e1 = evals
	ns.RequestRefresh(); FlushTimers()
	eq(evals, e1, "same roster: verdict reused")
	ns.Panel:Show(); FlushTimers()
	eq(recs, 1, "panel opened: recommender once")
	ns.RequestRefresh(); FlushTimers()
	eq(recs, 1, "same roster: recommendations reused")
	world.inGroup, world.inRaid = true, true
	for i = 1, 40 do
		world.units["raid" .. i] = { name = "R" .. i, level = 40 + i % 20, class = "WARRIOR", connected = true, isPlayer = true }
	end
	Fire("GROUP_ROSTER_UPDATE"); FlushTimers()
	local before = evals
	local t = os.clock()
	Fire("GROUP_ROSTER_UPDATE"); FlushTimers()
	eq(evals, before, "40-player raid: no dungeon evaluation")
	eq(ns.state.result.status, "raid", "raid status")
	truthy(os.clock() - t < 0.05, "raid refresh is cheap")
	for i = 1, 40 do world.units["raid" .. i] = nil end
	world.inRaid = false
	ns.Calc.EvaluateDungeon, ns.Calc.Recommend = origE, origR
end)

test("R2-3 an unknown level blocks green and says so", function()
	local members = P2({ 18, 18, 18, 18 })
	members[5] = { name = "Twink", level = nil, online = true }
	local r = Calc2.EvaluateDungeon(Data2.byKey.dm, members)
	truthy(r.status ~= "ok", "not green")
	eq(r.uncertain, true, "uncertain")
	local text = ns.FormatVerdict(r)
	falsy(text:find("^All good"), "verdict: " .. text)
	truthy(text:find("unknown"), "caveat in the verdict: " .. text)
	local details = table.concat(ns.FormatDetails(r), " | ")
	truthy(details:find("1 member's level is unknown"), "detail: " .. details)
	falsy(ns.BuildShareMessage(r):find("everyone gets XP"), "share line")
end)

test("R2-4 tooltip '(you: ~N XP)' uses the elite multiplier for elite mobs", function()
	Boot(function()
		world.units.player.level = 30
		world.trivialRange = RangeFor(30)
		world.instance = RFC
	end)
	_G.UnitClassification = function(unit) local u = U(unit); return u and u.classification or "normal" end
	SetParty({ { "Thalor", 45 } })
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	local function Hover(classification)
		world.units.mouseover = { name = "Trogg", level = 33, hostile = true, isPlayer = false, connected = true,
			classification = classification }
		GameTooltip.unit = "mouseover"
		GameTooltip.lines = {}
		for _, hook in ipairs(tooltipPostCalls) do hook.fn(GameTooltip, {}) end
		return GameTooltip.lines[1] or ""
	end
	local normal, elite = Hover("normal"), Hover("elite")
	local xn, xe = tonumber(normal:match("~(%d+) XP")), tonumber(elite:match("~(%d+) XP"))
	eq(xn, ns.Rules.MemberGetsXP(30, 33, { 30, 45 }) and select(3, ns.Rules.MemberGetsXP(30, 33, { 30, 45 })), "normal: " .. normal)
	eq(xe, select(3, ns.Rules.MemberGetsXP(30, 33, { 30, 45 }, { elite = true })), "elite: " .. elite)
	truthy(xe > 2 * xn, "elite is ~2.5x")
	eq(Hover("rareelite"):match("~(%d+) XP"), tostring(xe), "rare elite too")
	_G.UnitClassification = nil
end)

test("R2-5 percentages are labelled as mob types everywhere", function()
	for key, text in pairs(ns.L) do
		if type(text) == "string" then
			falsy(text:find("%% of mobs"), key .. ": " .. text)
		end
	end
	truthy(ns.L.MEMBER_PART:find("mob types"), "member rows")
	truthy(ns.L.PANEL_XP_PCT:find("types"), "list rows")
	truthy(ns.L.PANEL_ROW_TT_XP:find("Blizzard"), "60% attributed to Blizzard")
	truthy(ns.L.PANEL_ROW_TT_TYPES:find("mob type"), "row tooltip explains the percentages")
end)

test("R2-6a 'everyone is level 60' only when it is true", function()
	local members = { { name = "Max", level = 60, online = true, isPlayer = true },
		{ name = "Alt", level = 25, online = false } }
	local r = Calc2.EvaluateDungeon(Data2.byKey.sfk, members)
	falsy(ns.FormatVerdict(r):find("everyone is level 60"), "offline 25: " .. ns.FormatVerdict(r))
	eq(ns.FormatVerdict(r), ns.L.VERDICT_NONE_ONLINE, "nobody online can level")
	r = Calc2.EvaluateDungeon(Data2.byKey.sfk, { { name = "Max", level = 60, online = true, isPlayer = true } })
	eq(ns.FormatVerdict(r), ns.L.VERDICT_GREYED_CAPPED_YOU, "solo 60")
	r = Calc2.EvaluateDungeon(Data2.byKey.sfk, P2({ 60, 60 }))
	eq(ns.FormatVerdict(r), ns.L.VERDICT_GREYED_CAPPED, "two 60s")
end)

test("R2-6b on a tie the verdict names you, or the group when everyone loses the same", function()
	local same = Calc2.EvaluateDungeon(Data2.byKey.sm_gy, P2({ 40, 40, 40, 40, 40 }))
	local text = ns.FormatVerdict(same)
	truthy(text:find("the group"), "all equal: " .. text)
	falsy(text:find("more lose"), "no '+N more' for the group")
	local members = { { name = "Zed", level = 40, online = true }, { name = "Me", level = 40, online = true, isPlayer = true },
		{ name = "Low", level = 34, online = true } }
	local r = Calc2.EvaluateDungeon(Data2.byKey.sm_gy, members)
	truthy(ns.FormatVerdict(r):find(" you XP"), "tie names you: " .. ns.FormatVerdict(r))
end)

test("R2-6c bosses without a published level are noted (Blackmaw Hold)", function()
	local entry = Data2.byKey.blackmaw
	eq(#entry.unknownBosses, 10, "10 of Blackmaw's bosses and rares have no level")
	local r = Calc2.EvaluateDungeon(entry, P2({ 56, 56 }))
	truthy(Calc2.HasNote(r, "UNKNOWN_BOSSES"), "note")
	local details = table.concat(ns.FormatDetails(r), " | ")
	truthy(details:find("10 boss%(es%) here have no published level"), "detail: " .. details)
	eq(Calc2.HasNote(Calc2.EvaluateDungeon(Data2.byKey.dm, P2({ 20 })), "UNKNOWN_BOSSES"), false, "not elsewhere")
end)

H.finish()
