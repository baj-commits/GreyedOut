-- Greyed Out - core: saved variables, roster, events, slash commands, sharing.
-- Everything that reads unit data runs out of combat. Values that may be secret
-- (Midnight / 12.x rules, which also apply to WoW Forever) are checked with
-- issecretvalue() before they are compared or used in arithmetic.
local addonName, ns = ...

local L = ns.L
local Rules, Calc, Data = ns.Rules, ns.Calc, ns.Data

local format, tostring, ipairs, pairs, type = string.format, tostring, ipairs, pairs, type
local tinsert, tconcat = table.insert, table.concat

ns.VERSION = "0.1.0"

---------------------------------------------------------------------------
-- Saved variables (account-wide, never keyed by realm: Forever realm APIs
-- return empty values and all characters share one mega-realm).
---------------------------------------------------------------------------
ns.DEFAULTS = {
	settings = {
		threshold = Rules.GROUP_THRESHOLD_DEFAULT,
		showTooltip = true,
		lockPanel = false,
		panelScale = 1,
		autoShow = true,
		showMinimap = true,
	},
	panel = {
		shown = false,
		point = "CENTER",
		relativePoint = "CENTER",
		x = 0,
		y = 0,
	},
	minimap = {
		angle = 200,
	},
	selectedKey = nil,      -- manual dungeon pick, nil = auto
	lastInstanceID = nil,   -- instance we were last in (keeps a pick across /reload)
	observedGray = {},      -- level -> grey level read from the client
	learnedInstanceIDs = {}, -- instanceID -> dungeon key, learned from name matches
}

local function FillDefaults(target, defaults)
	for key, value in pairs(defaults) do
		if type(value) == "table" then
			if type(target[key]) ~= "table" then
				target[key] = {}
			end
			FillDefaults(target[key], value)
		elseif target[key] == nil then
			target[key] = value
		end
	end
end

local function InitDB()
	if type(GreyedOutDB) ~= "table" then
		GreyedOutDB = {}
	end
	FillDefaults(GreyedOutDB, ns.DEFAULTS)
	GreyedOutDB.version = 1
	GreyedOutDB.settings.threshold = Rules.NormalizeThreshold(GreyedOutDB.settings.threshold)
	ns.db = GreyedOutDB
	-- Feed previously observed grey levels into the rules.
	Rules.ResetObserved()
	for level, gray in pairs(ns.db.observedGray) do
		if type(level) == "number" and type(gray) == "number" then
			Rules.observedGray[level] = gray
		end
	end
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
function ns.Print(message)
	local chat = DEFAULT_CHAT_FRAME
	if chat then
		chat:AddMessage("|cffffd100" .. L.ADDON_TITLE .. ":|r " .. tostring(message))
	end
end

-- issecretvalue only exists on 12.x-based clients; treat it as absent elsewhere.
local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) == true
end
ns.IsSecret = IsSecret

-- Returns the value, or nil if it is secret (so callers can skip safely).
local function Plain(value)
	if value == nil or IsSecret(value) then
		return nil
	end
	return value
end
ns.Plain = Plain

function ns.InCombat()
	if InCombatLockdown and InCombatLockdown() then
		return true
	end
	return Plain(UnitAffectingCombat and UnitAffectingCombat("player")) == true
end

function ns.IsHardcore()
	if C_GameRules and C_GameRules.IsHardcoreActive then
		return Plain(C_GameRules.IsHardcoreActive()) == true
	end
	return false
end

local FALLBACK_COLORS = {
	standard = { r = 0.25, g = 0.75, b = 0.25 },
	difficult = { r = 1.00, g = 0.82, b = 0.00 },
	impossible = { r = 1.00, g = 0.10, b = 0.10 },
	trivial = { r = 0.50, g = 0.50, b = 0.50 },
}

-- Game difficulty colours: green = fine, yellow = partial, red = greyed out.
local STATUS_COLOR_KEY = {
	ok = "standard",
	partial = "difficult",
	greyed = "impossible",
	unknown = "trivial",
	nolevels = "trivial",
}

function ns.ColorFor(key)
	local colors = QuestDifficultyColors or FALLBACK_COLORS
	local color = colors[key] or FALLBACK_COLORS[key] or FALLBACK_COLORS.trivial
	return color.r, color.g, color.b
end

function ns.StatusColor(status)
	return ns.ColorFor(STATUS_COLOR_KEY[status] or "trivial")
end

function ns.ColorText(text, r, g, b)
	local floor = math.floor
	return format("|cff%02x%02x%02x%s|r", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5), text)
end

function ns.ClassColorName(name, class)
	if class and C_ClassColor and C_ClassColor.GetClassColor then
		local color = C_ClassColor.GetClassColor(class)
		if color then
			return color:WrapTextInColorCode(name)
		end
	end
	local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if color and color.colorStr then
		return "|c" .. color.colorStr .. name .. "|r"
	end
	return name
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
ns.state = {
	members = {},
	inGroup = false,
	isRaid = false,
	instanceName = nil,
	instanceType = nil,
	instanceID = nil,
	currentEntry = nil,
	result = nil,
	recommendations = {},
	dirty = false,
	inCombat = false,
	playerLevelOverride = nil,
}
local state = ns.state

function ns.GetOptions()
	return {
		threshold = ns.db and ns.db.settings.threshold or Rules.GROUP_THRESHOLD_DEFAULT,
		hardcore = ns.IsHardcore(),
		isRaid = state.isRaid,
	}
end

function ns.GetSelectedEntry()
	local key = ns.db and ns.db.selectedKey
	if key and Data.byKey[key] then
		return Data.byKey[key], false
	end
	return state.currentEntry, true
end

function ns.SelectEntry(key)
	if key ~= nil and not Data.byKey[key] then
		key = nil
	end
	ns.db.selectedKey = key
	ns.RequestRefresh()
end

---------------------------------------------------------------------------
-- Roster
---------------------------------------------------------------------------
local function BuildMember(unit)
	if not UnitExists(unit) then
		return nil
	end
	local name = Plain(UnitName(unit))
	if type(name) ~= "string" or name == "" then
		name = UNKNOWNOBJECT or "?"
	end
	local level = Plain(UnitLevel(unit))
	if type(level) ~= "number" or level <= 0 then
		level = nil
	end
	if unit == "player" and state.playerLevelOverride then
		-- PLAYER_LEVEL_UP can fire before UnitLevel("player") updates.
		if not level or level < state.playerLevelOverride then
			level = state.playerLevelOverride
		else
			state.playerLevelOverride = nil
		end
	end
	local _, class = UnitClass(unit)
	class = Plain(class)
	if type(class) ~= "string" then
		class = nil
	end
	local connected = Plain(UnitIsConnected(unit))
	return {
		unit = unit,
		name = name,
		level = level,
		class = class,
		online = connected ~= false,
		isPlayer = unit == "player",
	}
end

local function GatherMembers()
	local members = {}
	state.isRaid = IsInRaid() and true or false
	state.inGroup = IsInGroup() and true or false
	if state.isRaid then
		for i = 1, GetNumGroupMembers() do
			local member = BuildMember("raid" .. i)
			if member then
				tinsert(members, member)
			end
		end
	else
		local player = BuildMember("player")
		if player then
			tinsert(members, player)
		end
		for i = 1, 4 do
			local member = BuildMember("party" .. i)
			if member then
				tinsert(members, member)
			end
		end
	end
	state.members = members
	return members
end

-- Read the client's own grey threshold for the player's level and remember it.
local function ObservePlayerGrey()
	if not UnitQuestTrivialLevelRange then
		return
	end
	local level = Plain(UnitLevel("player"))
	local range = Plain(UnitQuestTrivialLevelRange("player"))
	if type(level) == "number" and type(range) == "number" then
		if Rules.SetObservedTrivialRange(level, range) then
			ns.db.observedGray[level] = Rules.observedGray[level]
		end
	end
end

---------------------------------------------------------------------------
-- Instance detection
---------------------------------------------------------------------------
local function DetectInstance()
	local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
	name, instanceType, instanceID = Plain(name), Plain(instanceType), Plain(instanceID)
	-- Kept in saved variables so a /reload inside the same dungeon is not
	-- mistaken for entering a new one.
	local previousID = ns.db.lastInstanceID
	ns.db.lastInstanceID = instanceID
	state.instanceName, state.instanceType, state.instanceID = name, instanceType, instanceID

	local entry
	if instanceType == "party" then
		entry = Data.FindByInstanceName(name)
		if entry and type(instanceID) == "number" then
			ns.db.learnedInstanceIDs[instanceID] = entry.key
		elseif not entry then
			entry = Data.FindByInstanceID(instanceID, ns.db.learnedInstanceIDs)
		end
	end
	state.currentEntry = entry

	-- Entering a different dungeon clears a manual pick that does not belong to it.
	if entry and instanceID ~= previousID then
		local selected = ns.db.selectedKey and Data.byKey[ns.db.selectedKey]
		if selected and selected ~= entry and selected.parent ~= entry then
			ns.db.selectedKey = nil
		end
	end
end

---------------------------------------------------------------------------
-- Text for verdicts, details and the share line
---------------------------------------------------------------------------
function ns.FormatVerdict(result)
	if not result or result.status == "unknown" then
		return L.VERDICT_UNKNOWN
	end
	if result.status == "nolevels" then
		return L.VERDICT_NO_LEVELS
	end
	local text
	if result.status == "ok" then
		text = L.VERDICT_OK
	elseif result.status == "partial" then
		text = format(L.VERDICT_PARTIAL, Calc.Percent(result.noXPShare, "partial"))
	else
		local list = #result.fullCulprits > 0 and result.fullCulprits or result.culprits
		local first = list[1] or result.summary.highest
		if #list > 1 then
			text = format(L.VERDICT_GREYED_MANY, first.name, first.level, #list - 1)
		else
			text = format(L.VERDICT_GREYED, first.name, first.level)
		end
	end
	if result.estimated and result.status ~= "ok" then
		text = text .. L.VERDICT_ESTIMATE_SUFFIX
	end
	return text
end

local NOTE_TEXT = {
	HC_LOCKOUT = "DETAIL_HC_LOCKOUT",
	HC_SIXTY = "DETAIL_HC_SIXTY",
	RAID = "DETAIL_RAID",
}

function ns.FormatDetails(result)
	local lines = {}
	if not result or result.status == "unknown" or result.status == "nolevels" then
		return lines
	end
	if result.status == "partial" and #result.culprits > 0 then
		local first = result.culprits[1]
		if #result.culprits > 1 then
			tinsert(lines, format(L.DETAIL_PARTIAL_WHO_MANY, first.name, first.level, #result.culprits - 1, result.threshold))
		else
			tinsert(lines, format(L.DETAIL_PARTIAL_WHO, first.name, first.level, result.threshold))
		end
	end
	if result.estimated then
		tinsert(lines, format(L.DETAIL_MOBS, result.mobMin, result.mobMax, L.DETAIL_ESTIMATE, result.fullXPMaxHighest))
	else
		tinsert(lines, format(L.DETAIL_MOBS_EXACT, result.mobMin, result.mobMax, result.fullXPMaxHighest))
	end
	if #result.mostlyGrey > 0 then
		local names = {}
		for _, member in ipairs(result.mostlyGrey) do
			tinsert(names, member.name)
		end
		tinsert(lines, format(L.DETAIL_MOSTLY_GREY, tconcat(names, ", ")))
	end
	for _, note in ipairs(result.notes) do
		if NOTE_TEXT[note] then
			tinsert(lines, L[NOTE_TEXT[note]])
		end
	end
	return lines
end

-- Neutral one-liner for party chat. It lists levels, never names.
function ns.BuildShareMessage(result)
	if not result or not result.entry or not result.summary or result.summary.knownCount == 0 then
		return nil
	end
	local verdict
	if result.status == "ok" then
		verdict = L.SHARE_OK
	elseif result.status == "partial" then
		verdict = format(L.SHARE_PARTIAL, Calc.Percent(result.noXPShare, "partial"))
	else
		verdict = format(L.SHARE_GREYED, result.threshold)
	end
	local levels = {}
	for _, member in ipairs(result.summary.sorted) do
		tinsert(levels, tostring(member.level))
	end
	local entry = result.entry
	return format(L.SHARE_FORMAT, L.SHARE_PREFIX, entry.fullName or entry.name, entry.min, entry.max,
		verdict, tconcat(levels, ", "), result.estimated and L.SHARE_ESTIMATE or "")
end

-- Only ever called from a button click or a typed command: never automatic.
function ns.Share()
	local result = state.result
	if not result or not result.entry then
		ns.Print(L.SHARE_NO_DUNGEON)
		return false
	end
	if ns.InCombat() or (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()) then
		ns.Print(L.SHARE_LOCKDOWN)
		return false
	end
	local message = ns.BuildShareMessage(result)
	if not message then
		ns.Print(L.VERDICT_NO_LEVELS)
		return false
	end
	local channel
	if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
		channel = "INSTANCE_CHAT"
	elseif IsInRaid() then
		channel = "RAID"
	elseif IsInGroup() then
		channel = "PARTY"
	end
	if not channel then
		ns.Print(format(L.SHARE_NOT_GROUPED, ns.FormatVerdict(result)))
		return false
	end
	if C_ChatInfo and C_ChatInfo.SendChatMessage then
		C_ChatInfo.SendChatMessage(message, channel)
	else
		SendChatMessage(message, channel)
	end
	return true
end

---------------------------------------------------------------------------
-- Refresh (throttled, out of combat only)
---------------------------------------------------------------------------
function ns.Refresh()
	if not ns.db then
		return
	end
	if ns.InCombat() then
		state.dirty = true
		state.inCombat = true
		if ns.Panel and ns.Panel.SetCombat then
			ns.Panel:SetCombat(true)
		end
		return
	end
	state.dirty = false
	state.inCombat = false
	DetectInstance()
	ObservePlayerGrey()
	local members = GatherMembers()
	local options = ns.GetOptions()
	local entry = ns.GetSelectedEntry()
	state.result = Calc.EvaluateDungeon(entry, members, options)
	state.recommendations = Calc.Recommend(Data.entries, members, options)
	if ns.Panel and ns.Panel.Update then
		ns.Panel:Update()
	end
end

local refreshPending = false
function ns.RequestRefresh()
	if refreshPending then
		return
	end
	refreshPending = true
	C_Timer.After(0.25, function()
		refreshPending = false
		ns.Refresh()
	end)
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
function ns.TogglePanel()
	if ns.Panel then
		ns.Panel:Toggle()
	end
end

function ns.OpenOptions()
	if ns.settingsCategory and Settings and Settings.OpenToCategory then
		Settings.OpenToCategory(ns.settingsCategory:GetID())
	end
end

function ns.ResetPanel()
	local defaults = ns.DEFAULTS.panel
	for key, value in pairs(defaults) do
		if key ~= "shown" then
			ns.db.panel[key] = value
		end
	end
	ns.db.settings.panelScale = ns.DEFAULTS.settings.panelScale
	if ns.Panel and ns.Panel.ApplySettings then
		ns.Panel:ApplySettings()
	end
	ns.Print(L.SLASH_RESET)
end

function ns.ApplySettings()
	ns.db.settings.threshold = Rules.NormalizeThreshold(ns.db.settings.threshold)
	if ns.Panel and ns.Panel.ApplySettings then
		ns.Panel:ApplySettings()
	end
	if ns.Minimap and ns.Minimap.Update then
		ns.Minimap:Update()
	end
	ns.RequestRefresh()
end

local function CheckCommand(query)
	if not query or query == "" then
		ns.Print(L.SLASH_CHECK_USAGE)
		return
	end
	local entry = Data.Search(query)
	if not entry then
		ns.Print(format(L.SLASH_CHECK_NOTFOUND, query))
		return
	end
	if ns.InCombat() then
		ns.Print(L.PANEL_COMBAT)
		return
	end
	local members = GatherMembers()
	local result = Calc.EvaluateDungeon(entry, members, ns.GetOptions())
	local verdict = ns.ColorText(ns.FormatVerdict(result), ns.StatusColor(result.status))
	ns.Print(format(L.SLASH_CHECK_RESULT, entry.fullName or entry.name, entry.min, entry.max, verdict))
	for _, line in ipairs(ns.FormatDetails(result)) do
		ns.Print("  " .. line)
	end
end

local function WhereCommand()
	local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
	local entry = state.currentEntry
	ns.Print(format(L.SLASH_WHERE, tostring(Plain(name)), tostring(Plain(instanceType)),
		tostring(Plain(instanceID)), entry and entry.name or L.SLASH_WHERE_NONE))
	local level = Plain(UnitLevel("player"))
	if type(level) == "number" then
		local gray, observed = Rules.GrayLevel(level)
		ns.Print(format(L.SLASH_GREY_DEBUG, level, gray, observed and L.SLASH_GREY_OBSERVED or L.SLASH_GREY_FORMULA))
	end
end

function ns.HandleSlash(message)
	message = type(message) == "string" and message or ""
	local command, rest = message:match("^%s*(%S*)%s*(.-)%s*$")
	command = (command or ""):lower()
	if command == "" or command == "toggle" or command == "show" then
		ns.TogglePanel()
	elseif command == "check" then
		CheckCommand(rest)
	elseif command == "config" or command == "options" then
		ns.OpenOptions()
	elseif command == "reset" then
		ns.ResetPanel()
	elseif command == "where" or command == "debug" then
		WhereCommand()
	elseif command == "share" then
		ns.Share()
	else
		ns.Print(L.SLASH_HELP)
	end
end

SLASH_GREYEDOUT1 = "/greyed"
SLASH_GREYEDOUT2 = "/greyedout"
SlashCmdList.GREYEDOUT = function(message)
	ns.HandleSlash(message)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function IsGroupUnit(unit)
	if type(unit) ~= "string" or IsSecret(unit) then
		return false
	end
	return unit == "player" or unit:find("^party%d") ~= nil or unit:find("^raid%d") ~= nil
end

local eventFrame = CreateFrame("Frame")
ns.eventFrame = eventFrame

local handlers = {}

function handlers.ADDON_LOADED(loadedName)
	if loadedName ~= addonName then
		return
	end
	eventFrame:UnregisterEvent("ADDON_LOADED")
	InitDB()
	if ns.Options and ns.Options.Init then
		ns.Options:Init()
	end
end

function handlers.PLAYER_LOGIN()
	if ns.Panel and ns.Panel.Init then
		ns.Panel:Init()
	end
	if ns.Tooltip and ns.Tooltip.Init then
		ns.Tooltip:Init()
	end
	if ns.Minimap and ns.Minimap.Init then
		ns.Minimap:Init()
	end
	state.inGroup = IsInGroup() and true or false
	ns.RequestRefresh()
end

function handlers.GROUP_ROSTER_UPDATE()
	local wasInGroup = state.inGroup
	local nowInGroup = IsInGroup() and true or false
	state.inGroup = nowInGroup
	if nowInGroup and not wasInGroup then
		handlers.GROUP_JOINED()
	end
	ns.RequestRefresh()
end

function handlers.GROUP_JOINED()
	state.inGroup = true
	if ns.db and ns.db.settings.autoShow and ns.Panel and not ns.InCombat() then
		ns.Panel:Show()
	end
	ns.RequestRefresh()
end

function handlers.GROUP_LEFT()
	state.inGroup = IsInGroup() and true or false
	ns.RequestRefresh()
end

function handlers.UNIT_LEVEL(unit)
	if IsGroupUnit(unit) then
		ns.RequestRefresh()
	end
end
handlers.UNIT_CONNECTION = handlers.UNIT_LEVEL

function handlers.PLAYER_LEVEL_UP(newLevel)
	newLevel = Plain(newLevel)
	if type(newLevel) == "number" then
		state.playerLevelOverride = newLevel
	end
	ns.RequestRefresh()
end

function handlers.PLAYER_ENTERING_WORLD()
	ns.RequestRefresh()
end
handlers.ZONE_CHANGED_NEW_AREA = handlers.PLAYER_ENTERING_WORLD

function handlers.PLAYER_REGEN_DISABLED()
	state.inCombat = true
	if ns.Panel and ns.Panel.SetCombat then
		ns.Panel:SetCombat(true)
	end
end

function handlers.PLAYER_REGEN_ENABLED()
	state.inCombat = false
	if ns.Panel and ns.Panel.SetCombat then
		ns.Panel:SetCombat(false)
	end
	if state.dirty then
		ns.RequestRefresh()
	end
end

for event in pairs(handlers) do
	eventFrame:RegisterEvent(event)
end
eventFrame:SetScript("OnEvent", function(_, event, ...)
	local handler = handlers[event]
	if handler then
		handler(...)
	end
end)
