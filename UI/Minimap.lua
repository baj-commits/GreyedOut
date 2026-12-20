-- Greyed Out - optional minimap button (no libraries) and an entry in the
-- minimap's addon menu (AddonCompartmentFrame, present in the Forever UI).
local _, ns = ...

local L = ns.L
local math_rad, math_deg, math_cos, math_sin, math_atan2 = math.rad, math.deg, math.cos, math.sin, math.atan2

local Minimap_ = {}
ns.Minimap = Minimap_

local ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"
ns.ICON = ICON

local function OnClick(button)
	if button == "RightButton" then
		ns.OpenOptions()
	else
		ns.TogglePanel()
	end
end

local function ShowTooltip(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
	GameTooltip_SetTitle(GameTooltip, L.ADDON_TITLE)
	GameTooltip_AddNormalLine(GameTooltip, L.TAGLINE, true)
	GameTooltip_AddHighlightLine(GameTooltip, L.MINIMAP_TT_CLICK)
	GameTooltip_AddHighlightLine(GameTooltip, L.MINIMAP_TT_RCLICK)
	if owner == Minimap_.button then
		GameTooltip_AddHighlightLine(GameTooltip, L.MINIMAP_TT_DRAG)
	end
	GameTooltip:Show()
end

function Minimap_:UpdatePosition()
	local button = self.button
	if not button then
		return
	end
	local angle = math_rad(ns.db.minimap.angle or 200)
	local radius = (Minimap:GetWidth() / 2) + 10
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math_cos(angle) * radius, math_sin(angle) * radius)
end

local function OnDragUpdate()
	local mx, my = Minimap:GetCenter()
	local cx, cy = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	cx, cy = cx / scale, cy / scale
	ns.db.minimap.angle = math_deg(math_atan2(cy - my, cx - mx)) % 360
	Minimap_:UpdatePosition()
end

local function CreateButton()
	local button = CreateFrame("Button", nil, Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local background = button:CreateTexture(nil, "BACKGROUND")
	background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	background:SetSize(20, 20)
	background:SetPoint("TOPLEFT", 7, -5)

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetSize(17, 17)
	icon:SetPoint("TOPLEFT", 7, -6)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")

	button:SetScript("OnClick", function(_, mouseButton)
		OnClick(mouseButton)
	end)
	button:SetScript("OnEnter", ShowTooltip)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", OnDragUpdate)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	return button
end

local function RegisterCompartment()
	if not AddonCompartmentFrame or not AddonCompartmentFrame.RegisterAddon then
		return
	end
	AddonCompartmentFrame:RegisterAddon({
		text = L.ADDON_TITLE,
		icon = ICON,
		notCheckable = true,
		func = function(_, menuInputData)
			OnClick(menuInputData and menuInputData.buttonName)
		end,
		funcOnEnter = function(owner)
			ShowTooltip(owner)
		end,
		funcOnLeave = function()
			GameTooltip_Hide()
		end,
	})
end

function Minimap_:Init()
	if self.initialized then
		return
	end
	self.initialized = true
	RegisterCompartment()
	self:Update()
end

function Minimap_:Update()
	if not Minimap or not ns.db then
		return
	end
	if ns.db.settings.showMinimap then
		if not self.button then
			self.button = CreateButton()
		end
		self:UpdatePosition()
		self.button:Show()
	elseif self.button then
		self.button:Hide()
	end
end
