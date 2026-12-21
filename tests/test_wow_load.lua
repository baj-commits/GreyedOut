-- luacheck: ignore 212
-- Mock WoW client: stubs the API Greyed Out uses, loads every file in TOC order
-- and drives the addon through login, grouping, instances, combat, secret values,
-- sharing, slash commands, settings and a /reload.
--   lua5.1 tests/test_wow_load.lua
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
-- Tests
---------------------------------------------------------------------------
local ns

print("Load")

test("TOC targets Forever and lists every Lua file", function()
	local files, interface = TocFiles()
	eq(interface, "16001, 16002", "interface")
	eq(#files, 9, "file count")
	for _, file in ipairs(files) do
		truthy(io.open(ROOT .. "/GreyedOut/" .. file), "exists: " .. file)
	end
end)

test("loads in TOC order without errors and leaks no stray globals", function()
	local before = {}
	ns = LoadAddon(function()
		for k in pairs(_G) do before[k] = true end
	end)
	local allowed = { SLASH_GREYEDOUT1 = true, SLASH_GREYEDOUT2 = true }
	for k in pairs(_G) do
		if not before[k] then
			truthy(allowed[k], "unexpected global " .. tostring(k))
		end
	end
	local handlers = 0
	for _ in pairs(SlashCmdList) do handlers = handlers + 1 end
	eq(handlers, 1, "one slash handler")
	eq(SLASH_GREYEDOUT1, "/greyed", "slash command")
	truthy(SlashCmdList.GREYEDOUT, "slash handler")
	truthy(ns.Rules and ns.Calc and ns.Data and ns.Panel and ns.Tooltip and ns.Options and ns.Minimap, "modules")
end)

test("ADDON_LOADED creates the saved variables and the settings page", function()
	Fire("ADDON_LOADED", "SomeOtherAddon")
	eq(GreyedOutDB, nil, "ignores other addons")
	Fire("ADDON_LOADED", "GreyedOut")
	truthy(GreyedOutDB, "db")
	eq(GreyedOutDB.settings.threshold, 12, "default threshold")
	for _, variable in ipairs({ "GREYEDOUT_THRESHOLD", "GREYEDOUT_TOOLTIP", "GREYEDOUT_AUTOSHOW", "GREYEDOUT_LOCK",
		"GREYEDOUT_SCALE", "GREYEDOUT_MINIMAP" }) do
		truthy(settingsRegistry[variable], "setting " .. variable)
	end
	truthy(settingsRegistry.__category, "category registered")
	for k in pairs(GreyedOutDB) do
		falsy(type(k) == "string" and k:find("%-"), "no realm-style keys")
	end
end)

test("PLAYER_LOGIN builds the UI, hooks tooltips, adds the minimap entries", function()
	Fire("PLAYER_LOGIN")
	FlushTimers()
	truthy(ns.Panel.frame, "panel")
	eq(ns.Panel.frame.__template, "DefaultPanelTemplate", "panel template")
	eq(#tooltipPostCalls, 1, "one tooltip hook")
	eq(tooltipPostCalls[1].kind, Enum.TooltipDataType.Unit, "unit tooltip")
	eq(#compartment, 1, "addon compartment entry")
	truthy(ns.Minimap.button, "minimap button")
	eq(#ns.state.members, 1, "solo")
	eq(#calls.chat, 0, "nothing posted")
	falsy(ns.Panel.frame:IsShown(), "panel hidden by default")
end)

print("Group and instance")

test("joining a party auto-shows the panel and lists members", function()
	SetParty({ { "Bram", 21 }, { "Cass", 19 }, { "Dace", 20 }, { "Thalor", 33 } })
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	truthy(ns.Panel.frame:IsShown(), "auto-shown")
	eq(#ns.state.members, 5, "five members")
	truthy(FindPanelText(ns, "Levels 19%-33"), "spread line")
	eq(#calls.chat, 0, "joining posts nothing")
end)

test("entering The Deadmines auto-detects it and shows a per-member verdict", function()
	-- Party 20 (you), 21, 19, 20, 33. Real Deadmines mobs are 16-21: the 33 is
	-- more than 12 levels above mobs 16-20 and every mob is grey to them.
	world.instance = { "The Deadmines", "party", 1, "Normal", 5, 0, false, 36, 5 }
	Fire("ZONE_CHANGED_NEW_AREA")
	FlushTimers()
	eq(ns.state.currentEntry.key, "dm", "detected")
	eq(ns.state.result.status, "greyed", "status: only the level-21 bosses give XP")
	eq(GreyedOutDB.learnedInstanceIDs[36], nil, "verified ID: nothing to learn")
	truthy(FindPanelText(ns, "^Almost no XP: most mob types are 13%+ levels below Thalor %(33%)"), "verdict line")
	truthy(FindPanelText(ns, "Mobs 20 and below are 13%+ levels below Thalor %(33%)"), "names the member kindly")
	truthy(FindPanelText(ns, "no XP %(too high: grey to them%)"), "the 33's own row")
	truthy(FindPanelText(ns, "bosses only"), "the others' rows")
	truthy(#ns.state.recommendations > 0, "recommendations")
end)

test("level-up event updates the roster", function()
	world.units.party4.level = 40
	Fire("UNIT_LEVEL", "party4")
	FlushTimers()
	eq(ns.state.result.status, "greyed", "now greyed out")
	truthy(FindPanelText(ns, "^No XP for anyone: the mobs are 13%+ levels below Thalor %(40%)"), "greyed verdict")
	Fire("UNIT_LEVEL", "nameplate3") -- mobs levelling do not trigger work
	eq(#timers, 0, "nameplate ignored")
	world.units.party4.level = 33
	Fire("UNIT_LEVEL", "party4")
	FlushTimers()
end)

print("Tooltip")

test("hostile mob tooltip gets the no-XP line out of combat", function()
	eq(HoverMob(18), "No XP for group: Thalor is 13+ levels above", "mob 18 vs 33")
	eq(HoverMob(21), "No XP for Thalor (grey) (you: ~23 XP)", "gap of exactly 12: only the 33's own grey level")
	eq(HoverMob(26), nil, "nobody loses XP")
	eq(HoverMob(18, false), nil, "friendly NPC")
end)

test("no tooltip work at all in combat", function()
	world.combat = true
	local before = calls.UnitLevel
	eq(HoverMob(18), nil, "no line")
	eq(calls.UnitLevel, before, "UnitLevel not called in combat")
	world.combat = false
end)

test("secret values are skipped silently", function()
	world.units.mouseover = { name = SECRET, level = SECRET, hostile = true, isPlayer = false }
	GameTooltip.unit = "mouseover"
	GameTooltip.lines = {}
	tooltipPostCalls[1].fn(GameTooltip, {})
	eq(#GameTooltip.lines, 0, "secret level -> no line")
	GameTooltip.unit = SECRET
	tooltipPostCalls[1].fn(GameTooltip, {})
	eq(#GameTooltip.lines, 0, "secret unit token -> no line")
end)

test("tooltip line can be switched off", function()
	settingsRegistry.GREYEDOUT_TOOLTIP:SetValue(false)
	FlushTimers()
	eq(HoverMob(18), nil, "off")
	settingsRegistry.GREYEDOUT_TOOLTIP:SetValue(true)
	FlushTimers()
	eq(HoverMob(18), "No XP for group: Thalor is 13+ levels above", "back on")
end)

test("tooltip only inside dungeons", function()
	world.instance = { "Westfall", "none", 0, "", 5, 0, false, 0, 0 }
	Fire("ZONE_CHANGED_NEW_AREA")
	FlushTimers()
	eq(HoverMob(18), nil, "open world")
	world.instance = { "The Deadmines", "party", 1, "Normal", 5, 0, false, 36, 5 }
	Fire("ZONE_CHANGED_NEW_AREA")
	FlushTimers()
end)

print("Combat and odd roster data")

test("events in combat wait until combat ends", function()
	world.combat = true
	Fire("PLAYER_REGEN_DISABLED")
	world.units.party2.level = 25
	Fire("UNIT_LEVEL", "party2")
	FlushTimers()
	truthy(ns.state.dirty, "marked dirty")
	eq(ns.state.members[3].level, 19, "not re-read in combat")
	falsy(ns.Panel.frame.ShareButton:IsEnabled(), "share disabled in combat")
	world.combat = false
	Fire("PLAYER_REGEN_ENABLED")
	FlushTimers()
	falsy(ns.state.dirty, "clean")
	eq(ns.state.members[3].level, 25, "updated after combat")
	truthy(ns.Panel.frame.ShareButton:IsEnabled(), "share enabled again")
end)

test("secret, unknown and offline party data does not break anything", function()
	world.units.party1.name = SECRET
	world.units.party2.level = SECRET
	world.units.party3.connected = false
	world.units.party3.class = nil
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	eq(ns.state.members[2].name, "Unknown", "secret name")
	eq(ns.state.members[3].level, nil, "secret level")
	eq(ns.state.members[4].online, false, "offline")
	truthy(FindPanelText(ns, "%(offline%)"), "offline tag")
	truthy(FindPanelText(ns, "Lvl %?%?"), "unknown level shown as ??")
	world.units.party1.name = "Bram"
	world.units.party2.level = 19
	world.units.party3.connected = true
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
end)

test("player level-up uses the event's level before UnitLevel catches up", function()
	Fire("PLAYER_LEVEL_UP", 21)
	FlushTimers()
	eq(ns.state.members[1].level, 21, "override used")
	world.units.player.level = 21
	Fire("GROUP_ROSTER_UPDATE")
	FlushTimers()
	eq(ns.state.playerLevelOverride, nil, "override cleared")
end)

test("the client's grey threshold is recorded for the player's level", function()
	eq(GreyedOutDB.observedGray[21], 21 - 6 - 1, "observed")
end)

print("Share")

test("share posts one neutral line to party on click only", function()
	eq(#calls.chat, 0, "nothing posted so far")
	ns.Panel.frame.ShareButton.__scripts.OnClick()
	eq(#calls.chat, 1, "one message")
	eq(calls.chat[1].channel, "PARTY", "party channel")
	falsy(calls.chat[1].msg:find("Thalor"), "no names in chat")
	truthy(calls.chat[1].msg:find("The Deadmines"), "dungeon named")
	truthy(calls.chat[1].msg:find("almost no XP"), "verdict, without names")
	if os.getenv("SHOW_SAMPLES") then
		print("       sample share: " .. calls.chat[1].msg)
		print("       sample verdict: " .. ns.FormatVerdict(ns.state.result))
		for _, line in ipairs(ns.FormatDetails(ns.state.result)) do print("       sample detail: " .. line) end
	end
end)

test("share refuses in combat and during chat lockdown", function()
	world.combat = true
	ns.Share()
	world.combat = false
	world.lockdown = true
	ns.Share()
	world.lockdown = false
	eq(#calls.chat, 1, "still one message")
end)

test("share uses instance chat in an instance group", function()
	world.instanceGroup = true
	ns.Share()
	world.instanceGroup = false
	eq(calls.chat[2].channel, "INSTANCE_CHAT", "instance chat")
end)

print("Commands, menus and settings")

test("slash commands", function()
	calls.print = {}
	SlashCmdList.GREYEDOUT("check sm gy")
	truthy(calls.print[1]:find("Scarlet Monastery: Graveyard"), "check prints verdict")
	SlashCmdList.GREYEDOUT("check zzz")
	truthy(calls.print[#calls.print]:find("No dungeon matches"), "unknown dungeon")
	SlashCmdList.GREYEDOUT("check")
	truthy(calls.print[#calls.print]:find("Usage"), "usage")
	SlashCmdList.GREYEDOUT("config")
	eq(calls.openedCategory, 4242, "opens settings by category ID")
	SlashCmdList.GREYEDOUT("where")
	truthy(calls.print[#calls.print - 1]:find("instanceID 36"), "where shows the ID")
	SlashCmdList.GREYEDOUT("reset")
	eq(GreyedOutDB.panel.x, 0, "position reset")
	SlashCmdList.GREYEDOUT("bogus")
	truthy(calls.print[#calls.print]:find("/greyed check"), "help")
	local shown = ns.Panel.frame:IsShown()
	SlashCmdList.GREYEDOUT("")
	eq(ns.Panel.frame:IsShown(), not shown, "toggle")
	SlashCmdList.GREYEDOUT("")
	eq(#calls.chat, 2, "commands never post to chat")
end)

test("dungeon dropdown lists every dungeon and wing, and selects", function()
	local dropdown = ns.Panel.frame.Dropdown
	local radios = {}
	local root = {
		SetScrollMode = function() end,
		CreateRadio = function(_, text, isSelected, setSelected, data)
			radios[#radios + 1] = { text = text, isSelected = isSelected, setSelected = setSelected, data = data }
		end,
	}
	dropdown.__menu(dropdown, root)
	local wings = 0
	for _, dungeon in ipairs(ns.Data.dungeons) do
		wings = wings + #(dungeon.wings or {})
	end
	eq(#radios, 1 + #ns.Data.dungeons + wings, "auto + dungeons + wings")
	for _, radio in ipairs(radios) do
		if radio.data == "sm_gy" then radio.setSelected(radio.data) end
	end
	FlushTimers()
	eq(GreyedOutDB.selectedKey, "sm_gy", "selected")
	eq(ns.state.result.entry.key, "sm_gy", "result follows selection")
	truthy(dropdown.__text:find("Graveyard"), "dropdown text")
	radios[1].setSelected(radios[1].data)
	FlushTimers()
	eq(GreyedOutDB.selectedKey, nil, "back to auto")
	truthy(dropdown.__text:find("^Auto: The Deadmines"), "auto text")
end)

test("recommendation rows render, show tooltips and select on click", function()
	local box = ns.Panel.frame.ScrollBox
	local items = box.__provider.items
	truthy(#items > 0, "rows")
	local row = NewWidget("Button")
	box.__view.init(row, items[1])
	truthy(row.Name.__text, "row name")
	truthy(row.Share.__text:find("%% of types") or row.Share.__text:find("no XP"), "row share")
	row.__scripts.OnEnter(row)
	truthy(#GameTooltip.lines > 0, "row tooltip")
	box.__view.init(row, items[#items]) -- reuse path
	row.__scripts.OnClick(row)
	FlushTimers()
	eq(GreyedOutDB.selectedKey, items[#items].entry.key, "row click selects")
	ns.SelectEntry(nil)
	FlushTimers()
end)

test("changing the threshold setting re-evaluates", function()
	eq(ns.state.result.status, "greyed", "12: almost no XP")
	settingsRegistry.GREYEDOUT_THRESHOLD:SetValue(20)
	FlushTimers()
	eq(ns.state.result.status, "partial", "20: the group rule is gone, the 33 still gets nothing (grey)")
	eq(ns.state.result.groupNoXPShare, 0, "20: no group-rule loss")
	settingsRegistry.GREYEDOUT_THRESHOLD:SetValue(12)
	FlushTimers()
	eq(ns.state.result.status, "greyed", "12 again")
end)

test("scale, lock and minimap settings apply", function()
	settingsRegistry.GREYEDOUT_SCALE:SetValue(1.25)
	eq(ns.Panel.frame.__scale, 1.25, "scale")
	settingsRegistry.GREYEDOUT_LOCK:SetValue(true)
	ns.Panel.frame.__scripts.OnDragStart(ns.Panel.frame) -- must not error
	settingsRegistry.GREYEDOUT_MINIMAP:SetValue(false)
	falsy(ns.Minimap.button:IsShown(), "minimap hidden")
	settingsRegistry.GREYEDOUT_MINIMAP:SetValue(true)
	truthy(ns.Minimap.button:IsShown(), "minimap shown")
	ns.Minimap.button.__scripts.OnDragStart(ns.Minimap.button)
	ns.Minimap.button.__scripts.OnUpdate(ns.Minimap.button)
	truthy(type(GreyedOutDB.minimap.angle) == "number", "angle saved")
	compartment[1].func(nil, { buttonName = "LeftButton" })
	compartment[1].func(nil, { buttonName = "RightButton" })
	FlushTimers()
end)

test("hardcore notes appear when the ruleset is active", function()
	world.hardcore = true
	ns.RequestRefresh()
	FlushTimers()
	truthy(FindPanelText(ns, "24%-hour lockout"), "lockout note")
	world.hardcore = false
	ns.RequestRefresh()
	FlushTimers()
end)

print("Reload")

test("entering a different dungeon clears a manual pick from elsewhere", function()
	ns.SelectEntry("rfc")
	FlushTimers()
	world.instance = { "Shadowfang Keep", "party", 1, "Normal", 5, 0, false, 33, 5 }
	Fire("PLAYER_ENTERING_WORLD")
	FlushTimers()
	eq(GreyedOutDB.selectedKey, nil, "cleared")
	eq(ns.state.result.entry.key, "sfk", "auto-detected SFK")
	world.instance = { "The Deadmines", "party", 1, "Normal", 5, 0, false, 36, 5 }
	Fire("PLAYER_ENTERING_WORLD")
	FlushTimers()
end)

test("/reload keeps settings, panel state and learned data", function()
	ns.Panel:Show()
	ns.SelectEntry("rfc")
	FlushTimers()
	local saved = GreyedOutDB
	ns = LoadAddon()
	GreyedOutDB = saved
	Fire("ADDON_LOADED", "GreyedOut")
	Fire("PLAYER_LOGIN")
	Fire("PLAYER_ENTERING_WORLD")
	FlushTimers()
	truthy(ns.Panel.frame:IsShown(), "panel shown again")
	eq(ns.state.result.entry.key, "rfc", "selection kept")
	eq(ns.Rules.observedGray[21], 14, "observed grey reloaded")
	eq(GreyedOutDB.version, 2, "saved data version")
	eq(#calls.chat, 2, "reload posts nothing")
end)

test("leaving the group", function()
	SetParty({})
	Fire("GROUP_LEFT")
	FlushTimers()
	eq(#ns.state.members, 1, "solo again")
	truthy(FindPanelText(ns, "not in a group"), "solo note")
	eq(HoverMob(5), "No XP: grey to you", "solo: a grey mob still gets a line")
	eq(HoverMob(20), nil, "solo: a mob that gives XP gets none")
end)

H.finish()
