-- Greyed Out - enUS strings (default locale).
-- To translate: copy this file to Locales/xxXX.lua, guard it with
-- `if GetLocale() ~= "xxXX" then return end`, and overwrite entries in ns.L.
local _, ns = ...

local L = setmetatable({}, {
	-- A missing key shows the key itself instead of raising an error.
	__index = function(_, key) return key end,
})
ns.L = L

L.ADDON_TITLE = "Greyed Out"
L.TAGLINE = "Know before you go: is your group about to get greyed out?"

-- Panel
L.PANEL_GROUP = "Group"
L.PANEL_DUNGEON = "Dungeon"
L.PANEL_BEST = "Best dungeons for this group"
L.PANEL_AUTO = "Auto (current instance)"
L.PANEL_AUTO_NONE = "Auto: pick a dungeon"
L.PANEL_AUTO_PREFIX = "Auto: %s"
L.PANEL_SHARE = "Share"
L.PANEL_OPTIONS = "Options"
L.PANEL_SOLO = "You are not in a group."
L.PANEL_LEVELS = "Levels %d-%d (spread %d)"
L.PANEL_LEVEL_SINGLE = "Level %d"
L.PANEL_OFFLINE = "offline"
L.PANEL_UNKNOWN_LEVEL = "??"
L.PANEL_COMBAT = "Paused in combat - updates after combat."
L.PANEL_NO_RECOMMEND = "No dungeon fits this group's levels."
L.PANEL_LEVEL_SHORT = "Lvl %s"
L.PANEL_RANGE = "%d-%d"
L.PANEL_XP_PCT = "%d%% XP"
L.PANEL_XP_PCT_EST = "~%d%% XP"
L.PANEL_NEW = "new"

-- Verdicts (shown in the panel and /greyed check).
L.VERDICT_OK = "All good: full XP for everyone"
L.VERDICT_PARTIAL = "Partial: %d%% of mobs give no XP"
L.VERDICT_GREYED = "Greyed out: %s (%d) is too high for this dungeon"
L.VERDICT_GREYED_MANY = "Greyed out: %s (%d) and %d more are too high for this dungeon"
L.VERDICT_UNKNOWN = "Pick a dungeon to see a verdict."
L.VERDICT_NO_LEVELS = "Party levels are not available yet."
L.VERDICT_ESTIMATE_SUFFIX = " (estimate)"
L.DETAIL_PARTIAL_WHO = "%s (%d) out-levels the lowest mobs by more than %d."
L.DETAIL_PARTIAL_WHO_MANY = "%s (%d) and %d more out-level the lowest mobs by more than %d."
L.DETAIL_MOBS = "Mobs %d-%d%s. Full XP while the highest level is %d or lower."
L.DETAIL_MOBS_EXACT = "Mobs %d-%d. Full XP while the highest level is %d or lower."
L.DETAIL_MOSTLY_GREY = "Mostly grey for %s: little personal XP for them here."
L.DETAIL_ESTIMATE = " (estimate)"
L.DETAIL_HC_LOCKOUT = "Hardcore: dungeons below 60 have a 24-hour lockout."
L.DETAIL_HC_SIXTY = "Hardcore: level 60s can't enter lower dungeons with players below 60."
L.DETAIL_RAID = "Raid group: party dungeon rules may not apply."

-- Share line (never names a player, to keep it neutral).
L.SHARE_PREFIX = "Greyed Out"
L.SHARE_OK = "full XP for everyone"
L.SHARE_PARTIAL = "about %d%% of mobs give no XP"
L.SHARE_GREYED = "no XP from mobs (highest level is more than %d above them)"
L.SHARE_FORMAT = "%s: %s (%d-%d) - %s. Group levels %s.%s"
L.SHARE_ESTIMATE = " Mob levels are estimated."
L.SHARE_NOT_GROUPED = "Not in a group, so nothing was posted. Verdict: %s"
L.SHARE_LOCKDOWN = "Chat is restricted right now (combat or an encounter). Nothing was posted."
L.SHARE_NO_DUNGEON = "Pick a dungeon first."

-- Tooltip
L.TOOLTIP_NO_XP = "No XP for group: %s is %d+ levels above"

-- Slash command output
L.SLASH_HELP = "Commands: /greyed (toggle panel), /greyed check <dungeon>, /greyed config, /greyed reset, /greyed where"
L.SLASH_CHECK_USAGE = "Usage: /greyed check <dungeon>, e.g. /greyed check deadmines or /greyed check sm gy"
L.SLASH_CHECK_NOTFOUND = "No dungeon matches \"%s\"."
L.SLASH_CHECK_RESULT = "%s (%d-%d): %s"
L.SLASH_RESET = "Panel position and scale reset."
L.SLASH_WHERE = "Instance: %s (type %s, instanceID %s). Greyed Out match: %s"
L.SLASH_WHERE_NONE = "none"
L.SLASH_GREY_DEBUG = "Your level %d: grey at mob level %d and below (%s)."
L.SLASH_GREY_OBSERVED = "read from the game"
L.SLASH_GREY_FORMULA = "formula"

-- Options
L.OPT_THRESHOLD = "Group XP cut-off (levels)"
L.OPT_THRESHOLD_TT = "A mob gives no XP to anyone in the party when any member is MORE than this many levels above it. Blizzard set this to 12 on Nov 14, 2026. Change it only if Blizzard changes the rule."
L.OPT_TOOLTIP = "Show the mob tooltip line"
L.OPT_TOOLTIP_TT = "Inside dungeons and out of combat, add \"No XP for group\" to the tooltip of a hostile mob that would give your party no XP."
L.OPT_LOCK = "Lock the panel"
L.OPT_LOCK_TT = "Stop the panel from being dragged."
L.OPT_SCALE = "Panel scale"
L.OPT_SCALE_TT = "Size of the Greyed Out panel."
L.OPT_AUTOSHOW = "Show the panel when joining a group"
L.OPT_AUTOSHOW_TT = "Open the panel automatically when you join a party."
L.OPT_MINIMAP = "Show the minimap button"
L.OPT_MINIMAP_TT = "Show a small button on the minimap. Greyed Out is also listed in the minimap's addon menu."

-- Minimap / compartment
L.MINIMAP_TT_CLICK = "Click: show or hide the panel"
L.MINIMAP_TT_RCLICK = "Right-click: options"
L.MINIMAP_TT_DRAG = "Drag: move this button"
