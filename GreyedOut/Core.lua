-- Greyed Out - core: saved variables, roster, events, slash commands, sharing.
-- Everything that reads unit data runs out of combat. Values that may be secret
-- (Midnight / 12.x rules, which also apply to WoW Forever) are checked with
-- issecretvalue() before they are compared or used in arithmetic.
local addonName, ns = ...

local L = ns.L
local Rules, Calc, Data = ns.Rules, ns.Calc, ns.Data

local format, tostring, ipairs, pairs, type = string.format, tostring, ipairs, pairs, type
local tinsert, tconcat = table.insert, table.concat

ns.VERSION = "0.2.0"
ns.DB_VERSION = 2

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
	selectedKey = nil,       -- manual dungeon pick, nil = auto
	lastInstanceID = nil,    -- instance we were last in (keeps a pick across /reload)
	observedGray = {},       -- level -> grey level read from the client (player only)
	observedBuild = nil,     -- client build the observations came from
	learnedInstanceIDs = {}, -- instanceID -> dungeon key, for IDs not in the data
	learnedSubzones = {},    -- normalized subzone text -> wing key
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

local function ClientBuild()
	if GetBuildInfo then
		local _, build = GetBuildInfo()
		if type(build) == "string" or type(build) == "number" then
			return tostring(build)
		end
	end
	return nil
end

-- Bring saved data from any earlier version up to DB_VERSION.
local function Migrate(db)
	local version = type(db.version) == "number" and db.version or 1
	if version < 2 then
		-- 0.1.0 stored grey levels without checks, sometimes under the wrong level
		-- (level-up race). They are re-read from the client on the next refresh.
		db.observedGray = {}
		db.observedBuild = nil
	end
	-- Saved picks and learned data must point at entries that still exist.
	if db.selectedKey ~= nil and not Data.byKey[db.selectedKey] then
		db.selectedKey = nil
	end
	for id, key in pairs(db.learnedInstanceIDs) do
		if type(id) ~= "number" or not Data.byKey[key] then
			db.learnedInstanceIDs[id] = nil
		end
	end
	for zone, key in pairs(db.learnedSubzones) do
		local wing = Data.byKey[key]
		if type(zone) ~= "string" or not wing or not wing.parent then
			db.learnedSubzones[zone] = nil
		end
	end
	-- A new client build may change the client's tables: observe again.
	local build = ClientBuild()
	if build and db.observedBuild and db.observedBuild ~= build then
		db.observedGray = {}
	end
	db.observedBuild = build or db.observedBuild
	db.observedGray = Rules.LoadObserved(db.observedGray)
	db.settings.threshold = Rules.NormalizeThreshold(db.settings.threshold)
	db.version = ns.DB_VERSION
end
ns.Migrate = Migrate

local function InitDB()
	if type(GreyedOutDB) ~= "table" then
		GreyedOutDB = {}
	end
	FillDefaults(GreyedOutDB, ns.DEFAULTS)
	Migrate(GreyedOutDB)
	ns.db = GreyedOutDB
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

-- Game difficulty colours: green = fine, yellow = partial, red = no XP.
local STATUS_COLOR_KEY = {
	ok = "standard",
	partial = "difficult",
	greyed = "impossible",
	unknown = "trivial",
	nolevels = "trivial",
	nodata = "trivial",
	raid = "trivial",
}

function ns.ColorFor(key)
	local colors = QuestDifficultyColors or FALLBACK_COLORS
	local color = colors[key] or FALLBACK_COLORS[key] or FALLBACK_COLORS.trivial
	return color.r, color.g, color.b
end

function ns.StatusColor(status)
	return ns.ColorFor(STATUS_COLOR_KEY[status] or "trivial")
end

-- Colour of one member's own result: full, part, none.
function ns.MemberStatus(rec)
	if not rec.online then return "unknown" end
	if rec.capped or rec.xpShare <= 0 then return "greyed" end
	if rec.xpShare >= 1 then return "ok" end
	return "partial"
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
	currentEntry = nil,  -- detected dungeon or wing (nil outside instances)
	detectedWing = nil,  -- wing recognised from subzone / NPC / boss hints
	result = nil,
	recommendations = {},
	dirty = false,
	inCombat = false,
	playerLevelOverride = nil,
	unknownRetries = 0,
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
	-- A manual wing pick inside a winged instance teaches the addon this subzone.
	local entry = key and Data.byKey[key]
	if entry and entry.parent and state.instanceDungeon == entry.parent then
		ns.LearnWing(entry)
	end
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
	local isPlayer = unit == "player" or Plain(UnitIsUnit and UnitIsUnit(unit, "player")) == true
	if isPlayer and state.playerLevelOverride then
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
		isPlayer = isPlayer,
	}
end

local function GatherMembers()
	local members = {}
	local isRaid = IsInRaid() and true or false
	if isRaid then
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
	return members, isRaid
end
ns.GatherMembers = GatherMembers

-- Read the client's own grey threshold for the player's level and remember it.
-- The client colours with UnitEffectiveLevel("player") (DifficultyUtil.lua), so
-- an observation is only stored when the effective level equals the real
-- level, and never while a level-up is still propagating.
local function ObservePlayerGrey()
	if not UnitQuestTrivialLevelRange then
		return
	end
	local level = Plain(UnitLevel("player"))
	if type(level) ~= "number" then
		return
	end
	if state.playerLevelOverride and state.playerLevelOverride ~= level then
		return -- UnitLevel is stale after a ding; the range may already be the new level's
	end
	if UnitEffectiveLevel then
		local effective = Plain(UnitEffectiveLevel("player"))
		if type(effective) ~= "number" or effective ~= level then
			return
		end
	end
	local range = Plain(UnitQuestTrivialLevelRange("player"))
	if type(range) == "number" and Rules.SetObservedTrivialRange(level, range) then
		ns.db.observedGray[level] = Rules.observedGray[level]
	end
end

---------------------------------------------------------------------------
-- Instance and wing detection
---------------------------------------------------------------------------
-- Remember that the current subzone belongs to this wing (works in any locale).
function ns.LearnWing(wing)
	if not wing or not wing.parent or not GetSubZoneText then
		return
	end
	local subzone = Plain(GetSubZoneText())
	local key = Data.Normalize(subzone)
	-- Never learn an area that is just the instance's own name (shared by every wing).
	if key ~= "" and not Data.FindByInstanceName(subzone) then
		ns.db.learnedSubzones[key] = wing.key
	end
end

-- A hint that we are in `wing` (NPC under the mouse, boss kill). Remembered
-- until we leave the instance.
function ns.WingHint(wing)
	if not wing or state.detectedWing == wing then
		return
	end
	if state.instanceDungeon ~= wing.parent then
		return
	end
	state.detectedWing = wing
	ns.LearnWing(wing)
	ns.RequestRefresh()
end

local function ResolveWing(dungeon)
	if not dungeon or not dungeon.wings then
		return dungeon
	end
	local subzone = GetSubZoneText and Plain(GetSubZoneText())
	local wing = Data.WingFromSubzone(dungeon, subzone, ns.db.learnedSubzones)
	if not wing and GetMinimapZoneText then
		wing = Data.WingFromSubzone(dungeon, Plain(GetMinimapZoneText()), ns.db.learnedSubzones)
	end
	if wing then
		state.detectedWing = wing
		return wing
	end
	if state.detectedWing and state.detectedWing.parent == dungeon then
		return state.detectedWing
	end
	return dungeon -- unknown wing: Calc evaluates the best-fitting wing and asks to pick
end

local function DetectInstance()
	local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
	name, instanceType, instanceID = Plain(name), Plain(instanceType), Plain(instanceID)
	-- Kept in saved variables so a /reload inside the same dungeon is not
	-- mistaken for entering a new one.
	local previousID = ns.db.lastInstanceID
	ns.db.lastInstanceID = instanceID
	state.instanceName, state.instanceType, state.instanceID = name, instanceType, instanceID

	local dungeon
	if instanceType == "party" or instanceType == "raid" then
		-- Verified Forever instance IDs first, then the client name in any locale,
		-- then IDs learned in game.
		dungeon = Data.FindByInstanceID(instanceID)
		if not dungeon then
			dungeon = Data.FindByInstanceName(name)
			if dungeon and type(instanceID) == "number" then
				ns.db.learnedInstanceIDs[instanceID] = dungeon.key
			elseif not dungeon then
				dungeon = Data.FindByInstanceID(instanceID, ns.db.learnedInstanceIDs)
			end
		end
	end
	if state.instanceDungeon ~= dungeon then
		state.detectedWing = nil
	end
	state.instanceDungeon = dungeon
	state.currentEntry = ResolveWing(dungeon)

	-- Entering a different dungeon clears a manual pick that does not belong to it.
	if dungeon and instanceID ~= previousID then
		local selected = ns.db.selectedKey and Data.byKey[ns.db.selectedKey]
		if selected and selected ~= dungeon and selected.parent ~= dungeon then
			ns.db.selectedKey = nil
		end
	end
end

---------------------------------------------------------------------------
-- Text for verdicts, details and the share line
---------------------------------------------------------------------------
local function Who(member)
	if member.isPlayer then
		return L.YOU
	end
	return member.name
end
ns.Who = Who

local function WhoLevel(member, capital)
	local who = member.isPlayer and (capital and L.YOU_CAP or L.YOU) or member.name
	return format("%s (%d)", who, member.level)
end
ns.WhoLevel = WhoLevel

-- Short reason text for a lost kill.
function ns.ReasonText(reason, member, result)
	if reason == "grey_personal" then
		return member and member.isPlayer and L.REASON_GREY_YOU or L.REASON_GREY
	elseif reason == "group_gap" then
		local culprit = result and (result.culprits and result.culprits[1] or result.culprit)
		if culprit and culprit ~= member then
			return format(L.REASON_GAP_WHO, WhoLevel(culprit))
		end
		return L.REASON_GAP
	elseif reason == "grey_highest" then
		return L.REASON_GREY_HIGHEST
	elseif reason == "max_level" then
		return L.REASON_MAX_LEVEL
	elseif reason == "rounds_to_zero" then
		return L.REASON_TINY
	end
	return reason or ""
end

-- Members who can still level and lose XP, worst first.
local function Losers(result)
	local list = {}
	for _, rec in ipairs(result.levelling or {}) do
		if rec.xpShare < 1 then
			list[#list + 1] = rec
		end
	end
	-- Worst first; on a tie name the player ("you") first, then the highest level.
	table.sort(list, function(a, b)
		if a.xpShare ~= b.xpShare then return a.xpShare < b.xpShare end
		if a.isPlayer ~= b.isPlayer then return a.isPlayer end
		if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) > (b.level or 0) end
		return tostring(a.member.name) < tostring(b.member.name)
	end)
	return list
end
ns.Losers = Losers

-- One short status per member, for panel rows and the chat details.
function ns.FormatMemberStatus(rec, result)
	if not rec.online then
		return L.MEMBER_OFFLINE
	end
	if rec.capped then
		return L.MEMBER_MAX_LEVEL
	end
	if rec.xpShare <= 0 then
		return format(L.MEMBER_NONE, ns.ReasonText(rec.reason, rec.member, result))
	end
	local xp = rec.xpNormal and format(L.MEMBER_XP, rec.xpNormal, rec.xpElite) or ""
	if rec.xpShare >= 1 then
		return format(L.MEMBER_ALL, xp)
	end
	if rec.bossesOnly then
		return format(L.MEMBER_BOSSES, xp)
	end
	return format(L.MEMBER_PART, xp, Calc.Percent(rec.xpShare))
end

function ns.FormatVerdict(result)
	if not result or result.status == "unknown" then
		return L.VERDICT_UNKNOWN
	end
	if result.status == "nolevels" then
		return L.VERDICT_NO_LEVELS
	end
	if result.status == "nodata" then
		return L.VERDICT_NO_DATA
	end
	if result.status == "raid" then
		return L.VERDICT_RAID
	end
	local text
	if result.status == "ok" then
		text = Calc.HasNote(result, "MAX_LEVEL") and L.VERDICT_OK_CAPPED or L.VERDICT_OK
	elseif result.uncertain then
		-- Everyone we can see gets XP from every mob, but a level is unknown.
		text = L.VERDICT_UNCERTAIN
	elseif result.status == "partial" then
		local losers = Losers(result)
		local worst = losers[1]
		-- Everyone loses the same: talk about the group, not one member.
		local same = #losers == #result.levelling and #losers > 1
		for _, rec in ipairs(losers) do
			if rec.xpShare ~= worst.xpShare or rec.bossesOnly ~= worst.bossesOnly then same = false end
		end
		local who = same and L.THE_GROUP or Who(worst.member)
		if worst.xpShare <= 0 then
			text = format(L.VERDICT_PARTIAL_NONE, who, ns.ReasonText(worst.reason, worst.member, result))
		elseif worst.bossesOnly then
			text = format(L.VERDICT_PARTIAL_BOSSES, who)
		else
			text = format(L.VERDICT_PARTIAL, Calc.Percent(worst.xpShare), who)
		end
		if #losers > 1 and not same then
			text = text .. format(L.VERDICT_MORE, #losers - 1)
		end
	elseif result.allCapped then
		if #result.personal == 1 and result.personal[1].isPlayer then
			text = L.VERDICT_GREYED_CAPPED_YOU
		else
			text = L.VERDICT_GREYED_CAPPED
		end
	elseif result.noneOnline then
		text = L.VERDICT_NONE_ONLINE
	else
		-- Nobody gets meaningful XP. Say why, from the most common reason.
		local gap, grey = 0, 0
		for _, rec in ipairs(result.levelling) do
			gap = gap + (rec.gapShare or 0)
			grey = grey + (rec.greyShare or 0)
		end
		local culprit = result.fullCulprits[1] or result.culprits[1]
		local almost = (result.bestShare or 0) > 0 -- a boss or two still gives XP
		if gap > grey and culprit then
			text = format(almost and L.VERDICT_ALMOST_GAP or L.VERDICT_GREYED_GAP, result.minGap, WhoLevel(culprit))
		elseif almost then
			text = L.VERDICT_ALMOST_GREY
		elseif #result.levelling == 1 then
			text = result.levelling[1].member.isPlayer and L.VERDICT_GREYED_YOU
				or format(L.VERDICT_GREYED_ONE, WhoLevel(result.levelling[1].member))
		else
			text = L.VERDICT_GREYED_ALL
		end
	end
	if result.estimated and result.status ~= "ok" then
		text = text .. L.VERDICT_ESTIMATE_SUFFIX
	end
	if result.summary.unknownCount > 0 and not result.uncertain then
		text = text .. format(L.VERDICT_UNKNOWN_SUFFIX, result.summary.unknownCount)
	end
	return text
end

local NOTE_TEXT = {
	HC_LOCKOUT = "DETAIL_HC_LOCKOUT",
	HC_SIXTY = "DETAIL_HC_SIXTY",
	RAID = "DETAIL_RAID",
	MAX_LEVEL = "DETAIL_MAX_LEVEL",
}

-- Detail lines. compact = true leaves out the per-member lines (the panel
-- shows those in its member rows).
function ns.FormatDetails(result, compact)
	local lines = {}
	if not result or result.status == "unknown" or result.status == "nodata" or result.status == "raid" then
		return lines
	end
	if Calc.HasNote(result, "PICK_WING") and result.wingGuess then
		tinsert(lines, format(L.DETAIL_PICK_WING, result.wingGuess.name))
	end
	if result.status == "nolevels" then
		return lines
	end
	if not compact then
		for _, rec in ipairs(result.personal) do
			tinsert(lines, format("%s: %s", WhoLevel(rec.member, true), ns.FormatMemberStatus(rec, result)))
		end
	end
	-- Who triggers the 12-level rule (only when it costs somebody something that
	-- their own grey level would not already take: never for a solo player).
	local gapCosts = false
	for _, rec in ipairs(result.personal) do
		if (rec.gapShare or 0) > 0 then gapCosts = true end
	end
	if #result.culprits > 0 and gapCosts then
		local first = result.culprits[1]
		local cut = result.cutoff
		if #result.culprits > 1 then
			tinsert(lines, format(L.DETAIL_GAP_MANY, cut, result.minGap, WhoLevel(first), #result.culprits - 1))
		else
			tinsert(lines, format(L.DETAIL_GAP, cut, result.minGap, WhoLevel(first)))
		end
	end
	-- Mob levels and the highest level that keeps everything.
	local n = result.fullXPMaxHighest
	local tail
	if n >= Rules.MAX_LEVEL then
		tail = L.DETAIL_NO_GREY_BELOW_CAP
	else
		tail = format(L.DETAIL_FULL_XP_MAX, n)
	end
	if result.estimated then
		tinsert(lines, format(L.DETAIL_MOBS_EST, result.mobMin, result.mobMax, tail))
	else
		tinsert(lines, format(L.DETAIL_MOBS, result.mobMin, result.mobMax, tail))
	end
	if Calc.HasNote(result, "UNKNOWN_LEVELS") then
		tinsert(lines, format(result.summary.unknownCount == 1 and L.DETAIL_UNKNOWN_LEVEL_ONE or L.DETAIL_UNKNOWN_LEVELS,
			result.summary.unknownCount))
	end
	if Calc.HasNote(result, "UNKNOWN_BOSSES") then
		local entry = result.entry
		tinsert(lines, format(L.DETAIL_UNKNOWN_BOSSES, #entry.unknownBosses))
	end
	if result.offlineCulprit then
		tinsert(lines, format(L.DETAIL_OFFLINE_CULPRIT, result.offlineCulprit.name))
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
	if not result or not result.entry or not result.summary or result.summary.knownCount == 0
		or not result.personal then
		return nil
	end
	local verdict
	if result.status == "raid" then
		return nil
	elseif result.status == "ok" then
		verdict = L.SHARE_OK
	elseif result.uncertain then
		verdict = L.SHARE_UNCERTAIN
	elseif result.status == "greyed" then
		local gap, grey = 0, 0
		for _, rec in ipairs(result.levelling or {}) do
			gap = gap + rec.gapShare
			grey = grey + rec.greyShare
		end
		local almost = (result.bestShare or 0) > 0
		if result.allCapped then
			verdict = L.SHARE_GREYED_CAPPED
		elseif result.noneOnline then
			verdict = L.SHARE_NONE_ONLINE
		elseif almost then
			verdict = format(L.SHARE_ALMOST, gap > grey and format(L.SHARE_WHY_ALMOST_GAP, result.minGap)
				or L.SHARE_WHY_ALMOST_GREY)
		elseif gap > grey then
			verdict = format(L.SHARE_GREYED_GAP, result.minGap)
		else
			verdict = L.SHARE_GREYED_GREY
		end
	else
		-- One part per distinct (level, result), e.g. "31: none (grey), 18 x4: 67% of mobs".
		local parts, order = {}, {}
		for _, rec in ipairs(result.personal) do
			local what
			if not rec.online then
				what = L.SHARE_MEMBER_OFFLINE
			elseif rec.capped then
				what = L.SHARE_MEMBER_CAPPED
			elseif rec.xpShare <= 0 then
				what = format(L.SHARE_MEMBER_NONE, rec.reason == "group_gap" and L.SHARE_WHY_GAP or L.SHARE_WHY_GREY)
			elseif rec.xpShare >= 1 then
				what = L.SHARE_MEMBER_ALL
			else
				what = format(L.SHARE_MEMBER_PART, Calc.Percent(rec.xpShare))
			end
			local key = rec.level .. "|" .. what
			if not parts[key] then
				parts[key] = { level = rec.level, what = what, count = 0 }
				tinsert(order, parts[key])
			end
			parts[key].count = parts[key].count + 1
		end
		local list = {}
		for _, part in ipairs(order) do
			local who = part.count > 1 and format(L.SHARE_MEMBER_COUNT, part.level, part.count) or tostring(part.level)
			tinsert(list, format(L.SHARE_MEMBER_GROUP, who, part.what))
		end
		verdict = format(L.SHARE_PARTIAL, tconcat(list, ", "))
	end
	local entry = result.entry
	local unknown = result.summary.unknownCount > 0 and format(L.SHARE_UNKNOWN, result.summary.unknownCount) or ""
	return format(L.SHARE_FORMAT, L.SHARE_PREFIX, entry.fullName or entry.name, entry.min, entry.max,
		verdict, unknown, result.estimated and L.SHARE_ESTIMATE or L.SHARE_XP_NOTE)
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
local UNKNOWN_RETRY_DELAY, UNKNOWN_RETRY_MAX = 2, 5

-- A party bigger than this is a raid: the 5-player dungeon rules don't apply,
-- and evaluating 40 members on every roster event would cost real frame time.
ns.MAX_PARTY = 5

function ns.PanelShown()
	local frame = ns.Panel and ns.Panel.frame
	return frame ~= nil and frame:IsShown() and true or false
end

-- Everything the verdict depends on, as one string: if it has not changed
-- since the last refresh, the old results are reused.
local function Signature(entry, members, options)
	local parts = { entry and entry.key or "-", tostring(options.threshold), tostring(options.hardcore),
		tostring(options.isRaid) }
	for _, m in ipairs(members) do
		local gray = ""
		if m.isPlayer and m.level then
			local g, fromClient = Rules.GrayLevel(m.level, true)
			gray = fromClient and tostring(g) or ""
		end
		parts[#parts + 1] = table.concat({ tostring(m.name), tostring(m.level), tostring(m.online),
			tostring(m.isPlayer), tostring(m.class), gray }, ":")
	end
	return table.concat(parts, "|")
end

-- Compute (or reuse) the verdict, and the recommendations only when someone
-- will see them (needRecommend: the panel is open).
function ns.Evaluate(needRecommend)
	local members = state.members
	local options = ns.GetOptions()
	local entry = ns.GetSelectedEntry()
	if #members > ns.MAX_PARTY then
		state.result = { status = "raid", entry = entry, summary = Calc.Summarize(members), personal = {}, notes = {} }
		state.recommendations = {}
		state.signature, state.recSignature = nil, nil
		return state.result
	end
	local signature = Signature(entry, members, options)
	if signature ~= state.signature or not state.result then
		state.result = Calc.EvaluateDungeon(entry, members, options)
		state.signature = signature
	end
	if needRecommend and signature ~= state.recSignature then
		state.recommendations = Calc.Recommend(Data.entries, members, options)
		state.recSignature = signature
	end
	return state.result
end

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
	local members, isRaid = GatherMembers()
	state.members, state.isRaid = members, isRaid
	state.inGroup = IsInGroup() and true or false
	ns.Evaluate(ns.PanelShown())
	if ns.Panel and ns.Panel.Update then
		ns.Panel:Update() -- cheap: it only sets texts
	end
	-- A member whose level the client does not know yet: look again shortly.
	local unknown = state.result.summary.unknownCount > 0
	if unknown and state.unknownRetries < UNKNOWN_RETRY_MAX then
		state.unknownRetries = state.unknownRetries + 1
		C_Timer.After(UNKNOWN_RETRY_DELAY, ns.RequestRefresh)
	elseif not unknown then
		state.unknownRetries = 0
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
	if InCombatLockdown and InCombatLockdown() then
		ns.Print(L.OPTIONS_COMBAT)
		return
	end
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
	-- Read the roster without touching the panel's state.
	local members = GatherMembers()
	local result = Calc.EvaluateDungeon(entry, members, ns.GetOptions())
	local shown = result.entry or entry
	local verdict = ns.ColorText(ns.FormatVerdict(result), ns.StatusColor(result.status))
	ns.Print(format(L.SLASH_CHECK_RESULT, shown.fullName or shown.name, shown.min, shown.max, verdict))
	for _, line in ipairs(ns.FormatDetails(result)) do
		ns.Print("  " .. line)
	end
end

local function WhereCommand()
	local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
	local entry = state.currentEntry
	local subzone = GetSubZoneText and Plain(GetSubZoneText()) or nil
	ns.Print(format(L.SLASH_WHERE, tostring(Plain(name)), tostring(Plain(instanceType)),
		tostring(Plain(instanceID)), entry and (entry.fullName or entry.name) or L.SLASH_WHERE_NONE, tostring(subzone)))
	local level = Plain(UnitLevel("player"))
	if type(level) == "number" and state.playerLevelOverride and state.playerLevelOverride > level then
		level = state.playerLevelOverride
	end
	if type(level) == "number" then
		local gray, observed = Rules.GrayLevel(level, true)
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
	state.unknownRetries = 0
	if nowInGroup and not wasInGroup then
		handlers.GROUP_JOINED()
	end
	ns.RequestRefresh()
end

function handlers.GROUP_JOINED()
	state.inGroup = true
	if ns.db and ns.db.settings.autoShow and ns.Panel and not ns.InCombat() then
		ns.Panel:Show(true) -- auto-show: does not change the saved "shown" state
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

-- Moving between areas inside a winged instance can tell us the wing.
function handlers.ZONE_CHANGED_INDOORS()
	if state.instanceDungeon and state.instanceDungeon.wings then
		ns.RequestRefresh()
	end
end
handlers.ZONE_CHANGED = handlers.ZONE_CHANGED_INDOORS

-- A boss kill names the wing (English boss names; other locales learn the
-- subzone once the wing is known another way).
function handlers.ENCOUNTER_END(_, encounterName)
	encounterName = Plain(encounterName)
	if type(encounterName) == "string" and state.instanceDungeon and state.instanceDungeon.wings then
		ns.WingHint(Data.WingFromNpc(state.instanceDungeon, encounterName))
	end
end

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
