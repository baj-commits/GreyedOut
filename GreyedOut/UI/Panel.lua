-- Greyed Out - the group XP panel.
-- Built from the client's own templates (all checked against the WoW Forever
-- 1.60.1 FrameXML): DefaultPanelTemplate, UIPanelCloseButtonDefaultAnchors,
-- InsetFrameTemplate, WowStyle1DropdownTemplate, WowScrollBoxList,
-- MinimalScrollBar and UIPanelButtonTemplate.
local _, ns = ...

local L, Calc, Data = ns.L, ns.Calc, ns.Data
local format, ipairs, tconcat = string.format, ipairs, table.concat

local Panel = {}
ns.Panel = Panel

local WIDTH, HEIGHT = 310, 470
local PAD = 12
local MEMBER_ROWS = 5
local ROW_HEIGHT = 16
local LIST_ROW_HEIGHT = 18

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------
local function CreateText(parent, font, justify)
	local text = parent:CreateFontString(nil, "ARTWORK", font)
	text:SetJustifyH(justify or "LEFT")
	return text
end

local function SetupDropdown(frame)
	local dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
	dropdown:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD + 60, -30)
	dropdown:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -30)

	local label = CreateText(frame, "GameFontNormal")
	label:SetPoint("RIGHT", dropdown, "LEFT", -6, 0)
	label:SetText(L.PANEL_DUNGEON)

	local AUTO = "__auto"
	local function IsSelected(key)
		local selected = ns.db and ns.db.selectedKey
		if key == AUTO then
			return selected == nil
		end
		return selected == key
	end
	local function SetSelected(key)
		ns.SelectEntry(key ~= AUTO and key or nil)
	end
	local function Label(entry, indent)
		local text = format("%s (%d-%d)", indent and ("   " .. entry.name) or entry.name, entry.min, entry.max)
		if entry.isNew and not indent then
			text = text .. " |cff8080ff(" .. L.PANEL_NEW .. ")|r"
		end
		return text
	end

	dropdown:SetupMenu(function(_, rootDescription)
		rootDescription:SetScrollMode(20 * 22)
		rootDescription:CreateRadio(L.PANEL_AUTO, IsSelected, SetSelected, AUTO)
		for _, dungeon in ipairs(Data.dungeons) do
			rootDescription:CreateRadio(Label(dungeon), IsSelected, SetSelected, dungeon.key)
			if dungeon.wings then
				for _, wing in ipairs(dungeon.wings) do
					rootDescription:CreateRadio(Label(wing, true), IsSelected, SetSelected, wing.key)
				end
			end
		end
	end)
	frame.Dropdown = dropdown
end

local function SetupMembers(frame)
	local header = CreateText(frame, "GameFontNormal")
	header:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, -64)
	header:SetText(L.PANEL_GROUP)
	frame.GroupHeader = header

	local spread = CreateText(frame, "GameFontHighlightSmall", "RIGHT")
	spread:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -66)
	frame.Spread = spread

	local inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
	inset:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -4, -4)
	inset:SetPoint("RIGHT", frame, "RIGHT", -PAD + 4, 0)
	inset:SetHeight(MEMBER_ROWS * ROW_HEIGHT + 10)
	frame.MemberInset = inset

	frame.MemberRows = {}
	for i = 1, MEMBER_ROWS do
		local name = CreateText(inset, "GameFontHighlight")
		name:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -5 - (i - 1) * ROW_HEIGHT)
		name:SetPoint("RIGHT", inset, "RIGHT", -70, 0)
		name:SetHeight(ROW_HEIGHT)
		name:SetWordWrap(false)
		local level = CreateText(inset, "GameFontHighlight", "RIGHT")
		level:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -8, -5 - (i - 1) * ROW_HEIGHT)
		level:SetHeight(ROW_HEIGHT)
		frame.MemberRows[i] = { name = name, level = level }
	end
end

local function SetupVerdict(frame)
	local verdict = CreateText(frame, "GameFontNormal")
	verdict:SetPoint("TOPLEFT", frame.MemberInset, "BOTTOMLEFT", 4, -8)
	verdict:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
	verdict:SetWordWrap(true)
	frame.Verdict = verdict

	local details = CreateText(frame, "GameFontHighlightSmall")
	details:SetPoint("TOPLEFT", verdict, "BOTTOMLEFT", 0, -4)
	details:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
	details:SetWordWrap(true)
	details:SetSpacing(2)
	frame.Details = details

	local combat = CreateText(frame, "GameFontDisableSmall")
	combat:SetPoint("TOPLEFT", details, "BOTTOMLEFT", 0, -2)
	combat:SetText(L.PANEL_COMBAT)
	combat:Hide()
	frame.CombatNote = combat
end

local function ShowEntryTooltip(row)
	local result = row.result
	if not result then
		return
	end
	local entry = result.entry
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, entry.fullName or entry.name)
	GameTooltip_AddHighlightLine(GameTooltip, format("%d-%d  |  %s", entry.min, entry.max, entry.zone or ""))
	local r, g, b = ns.StatusColor(result.status)
	GameTooltip:AddLine(ns.FormatVerdict(result), r, g, b, true)
	if entry.access then
		GameTooltip_AddNormalLine(GameTooltip, entry.access, true)
	end
	GameTooltip:Show()
end

local function InitListRow(row, result)
	if not row.Name then
		row:SetHeight(LIST_ROW_HEIGHT)
		row.Name = CreateText(row, "GameFontHighlightSmall")
		row.Name:SetPoint("LEFT", row, "LEFT", 4, 0)
		row.Name:SetPoint("RIGHT", row, "RIGHT", -110, 0)
		row.Name:SetWordWrap(false)
		row.Range = CreateText(row, "GameFontDisableSmall", "RIGHT")
		row.Range:SetPoint("RIGHT", row, "RIGHT", -58, 0)
		row.Share = CreateText(row, "GameFontHighlightSmall", "RIGHT")
		row.Share:SetPoint("RIGHT", row, "RIGHT", -4, 0)
		local highlight = row:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetAllPoints()
		highlight:SetColorTexture(1, 1, 1, 0.08)
		row:SetScript("OnEnter", ShowEntryTooltip)
		row:SetScript("OnLeave", GameTooltip_Hide)
		row:SetScript("OnClick", function(self)
			if self.result then
				ns.SelectEntry(self.result.entry.key)
			end
		end)
	end
	row.result = result
	local entry = result.entry
	row.Name:SetText(entry.fullName or entry.name)
	row.Range:SetText(format(L.PANEL_RANGE, entry.min, entry.max))
	local pct = Calc.Percent(result.xpShare, nil)
	local shareText = format(result.estimated and L.PANEL_XP_PCT_EST or L.PANEL_XP_PCT, pct)
	row.Share:SetText(ns.ColorText(shareText, ns.StatusColor(result.status)))
end

local function SetupList(frame)
	local header = CreateText(frame, "GameFontNormal")
	header:SetText(L.PANEL_BEST)
	frame.BestHeader = header

	local scrollBox = CreateFrame("Frame", nil, frame, "WowScrollBoxList")
	local scrollBar = CreateFrame("EventFrame", nil, frame, "MinimalScrollBar")
	scrollBox:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
	scrollBox:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD - 12, 36)
	scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, 0)
	scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 0)

	local view = CreateScrollBoxListLinearView()
	view:SetElementExtent(LIST_ROW_HEIGHT)
	view:SetElementInitializer("Button", InitListRow)
	ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)

	local empty = CreateText(frame, "GameFontDisableSmall")
	empty:SetPoint("TOPLEFT", scrollBox, "TOPLEFT", 4, -4)
	empty:SetText(L.PANEL_NO_RECOMMEND)
	empty:Hide()

	frame.ScrollBox, frame.ScrollBar, frame.EmptyText = scrollBox, scrollBar, empty
end

local function SetupButtons(frame)
	local share = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	share:SetSize(100, 22)
	share:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD, 10)
	share:SetText(L.PANEL_SHARE)
	share:SetScript("OnClick", function()
		ns.Share()
	end)
	frame.ShareButton = share

	local options = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	options:SetSize(100, 22)
	options:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, 10)
	options:SetText(L.PANEL_OPTIONS)
	options:SetScript("OnClick", function()
		ns.OpenOptions()
	end)
	frame.OptionsButton = options
end

function Panel:Init()
	if self.frame then
		return
	end
	local frame = CreateFrame("Frame", nil, UIParent, "DefaultPanelTemplate")
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetFrameStrata("MEDIUM")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(f)
		if not ns.db.settings.lockPanel then
			f:StartMoving()
		end
	end)
	frame:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		Panel:SavePosition()
	end)
	frame:SetTitle(L.ADDON_TITLE)
	frame:Hide()

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonDefaultAnchors")
	close:SetScript("OnClick", function()
		Panel:Hide()
	end)
	frame.CloseButton = close

	self.frame = frame
	SetupDropdown(frame)
	SetupMembers(frame)
	SetupVerdict(frame)
	SetupList(frame)
	SetupButtons(frame)
	self:ApplySettings()
	if ns.db.panel.shown then
		frame:Show()
	end
end

---------------------------------------------------------------------------
-- Position, scale, visibility
---------------------------------------------------------------------------
function Panel:SavePosition()
	local frame = self.frame
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	local saved = ns.db.panel
	saved.point, saved.relativePoint = point or "CENTER", relativePoint or "CENTER"
	saved.x, saved.y = x or 0, y or 0
end

function Panel:ApplySettings()
	local frame = self.frame
	if not frame then
		return
	end
	local saved = ns.db.panel
	frame:SetScale(ns.db.settings.panelScale or 1)
	frame:ClearAllPoints()
	frame:SetPoint(saved.point or "CENTER", UIParent, saved.relativePoint or "CENTER", saved.x or 0, saved.y or 0)
end

function Panel:Show()
	if not self.frame then
		return
	end
	self.frame:Show()
	ns.db.panel.shown = true
	ns.RequestRefresh()
end

function Panel:Hide()
	if not self.frame then
		return
	end
	self.frame:Hide()
	ns.db.panel.shown = false
end

function Panel:Toggle()
	if self.frame and self.frame:IsShown() then
		self:Hide()
	else
		self:Show()
	end
end

function Panel:SetCombat(inCombat)
	local frame = self.frame
	if not frame then
		return
	end
	frame.CombatNote:SetShown(inCombat)
	frame.ShareButton:SetEnabled(not inCombat)
end

---------------------------------------------------------------------------
-- Update from ns.state
---------------------------------------------------------------------------
local function UpdateMembers(frame, state)
	local summary = state.result and state.result.summary
	local members = state.members
	for i, row in ipairs(frame.MemberRows) do
		local member = members[i]
		if member then
			local name = ns.ClassColorName(member.name, member.class)
			if not member.online then
				name = name .. " |cff808080(" .. L.PANEL_OFFLINE .. ")|r"
			end
			row.name:SetText(name)
			row.level:SetText(format(L.PANEL_LEVEL_SHORT, member.level and tostring(member.level) or L.PANEL_UNKNOWN_LEVEL))
		else
			row.name:SetText(i == 1 and L.PANEL_SOLO or "")
			row.level:SetText("")
		end
	end
	if #members == 1 then
		frame.MemberRows[2].name:SetText("|cff808080" .. L.PANEL_SOLO .. "|r")
	end
	if summary and summary.knownCount > 1 then
		frame.Spread:SetText(format(L.PANEL_LEVELS, summary.min, summary.max, summary.spread))
	elseif summary and summary.knownCount == 1 then
		frame.Spread:SetText(format(L.PANEL_LEVEL_SINGLE, summary.max))
	else
		frame.Spread:SetText("")
	end
end

local function UpdateVerdict(frame, state)
	local result = state.result
	local entry, isAuto = ns.GetSelectedEntry()
	if isAuto and not entry then
		frame.Dropdown:OverrideText(L.PANEL_AUTO_NONE)
	elseif entry then
		local text = format("%s (%d-%d)", entry.fullName or entry.name, entry.min, entry.max)
		frame.Dropdown:OverrideText(isAuto and format(L.PANEL_AUTO_PREFIX, text) or text)
	end
	local status = result and result.status or "unknown"
	frame.Verdict:SetText(ns.FormatVerdict(result))
	frame.Verdict:SetTextColor(ns.StatusColor(status))
	frame.Details:SetText(tconcat(ns.FormatDetails(result), "\n"))
	frame.ShareButton:SetEnabled(result ~= nil and result.entry ~= nil and status ~= "nolevels" and not ns.InCombat())
end

local function UpdateList(frame, state)
	-- Anchor the list header below whatever the details text needs.
	local bestHeader = frame.BestHeader
	bestHeader:ClearAllPoints()
	if frame.CombatNote:IsShown() then
		bestHeader:SetPoint("TOPLEFT", frame.CombatNote, "BOTTOMLEFT", 0, -8)
	else
		bestHeader:SetPoint("TOPLEFT", frame.Details, "BOTTOMLEFT", 0, -10)
	end
	local provider = CreateDataProvider(state.recommendations or {})
	frame.ScrollBox:SetDataProvider(provider)
	frame.EmptyText:SetShown(#(state.recommendations or {}) == 0)
end

function Panel:Update()
	local frame = self.frame
	if not frame then
		return
	end
	local state = ns.state
	self:SetCombat(state.inCombat)
	UpdateMembers(frame, state)
	UpdateVerdict(frame, state)
	UpdateList(frame, state)
end
