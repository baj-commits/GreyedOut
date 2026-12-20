-- Greyed Out - settings page in Options > AddOns, using the modern Settings API
-- (Settings.RegisterVerticalLayoutCategory / RegisterAddOnSetting / CreateCheckbox /
-- CreateSlider, checked against Blizzard_Settings_Shared in the Forever 1.60.1 UI).
local _, ns = ...

local L, Rules = ns.L, ns.Rules

local Options = {}
ns.Options = Options

local function OnChanged()
	ns.ApplySettings()
end

local function AddCheckbox(category, key, variable, label, tooltip)
	local setting = Settings.RegisterAddOnSetting(category, variable, key, ns.db.settings,
		Settings.VarType.Boolean, label, ns.DEFAULTS.settings[key])
	setting:SetValueChangedCallback(OnChanged)
	Settings.CreateCheckbox(category, setting, tooltip)
	return setting
end

local function AddSlider(category, key, variable, label, tooltip, minValue, maxValue, step, formatter)
	local setting = Settings.RegisterAddOnSetting(category, variable, key, ns.db.settings,
		Settings.VarType.Number, label, ns.DEFAULTS.settings[key])
	setting:SetValueChangedCallback(OnChanged)
	local options = Settings.CreateSliderOptions(minValue, maxValue, step)
	if MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatter)
	end
	Settings.CreateSlider(category, setting, options, tooltip)
	return setting
end

function Options:Init()
	if self.category or not Settings or not Settings.RegisterVerticalLayoutCategory then
		return
	end
	local category = Settings.RegisterVerticalLayoutCategory(L.ADDON_TITLE)

	AddSlider(category, "threshold", "GREYEDOUT_THRESHOLD", L.OPT_THRESHOLD, L.OPT_THRESHOLD_TT,
		Rules.MIN_THRESHOLD, 20, 1, function(value)
			return string.format("%d", math.floor(value + 0.5))
		end)
	AddCheckbox(category, "showTooltip", "GREYEDOUT_TOOLTIP", L.OPT_TOOLTIP, L.OPT_TOOLTIP_TT)
	AddCheckbox(category, "autoShow", "GREYEDOUT_AUTOSHOW", L.OPT_AUTOSHOW, L.OPT_AUTOSHOW_TT)
	AddCheckbox(category, "lockPanel", "GREYEDOUT_LOCK", L.OPT_LOCK, L.OPT_LOCK_TT)
	AddSlider(category, "panelScale", "GREYEDOUT_SCALE", L.OPT_SCALE, L.OPT_SCALE_TT,
		0.6, 1.6, 0.05, function(value)
			return string.format("%d%%", math.floor(value * 100 + 0.5))
		end)
	AddCheckbox(category, "showMinimap", "GREYEDOUT_MINIMAP", L.OPT_MINIMAP, L.OPT_MINIMAP_TT)

	Settings.RegisterAddOnCategory(category)
	self.category = category
	ns.settingsCategory = category
end
