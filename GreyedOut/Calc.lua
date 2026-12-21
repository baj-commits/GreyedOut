-- Greyed Out - dungeon verdicts, per-member results and recommendations.
-- Pure Lua: no WoW API calls. Every "does X get XP from mob M" question goes
-- through Rules.MemberGetsXP; this file only adds it up over a dungeon's mobs.
--
-- Members come in as plain tables built by Core:
--   { name = "Thalor", level = 52, class = "WARRIOR", online = true, isPlayer = true }
-- level may be nil when the client does not know it yet.
local _, ns = ...
ns = ns or {}

local Rules = ns.Rules
local floor, abs, min = math.floor, math.abs, math.min

local Calc = {}
ns.Calc = Calc

Calc.MEANINGFUL_SHARE = 0.05   -- below this share of mobs, a member "gets no meaningful XP"
Calc.ELIGIBLE_BELOW_MIN = 3    -- consider a dungeon when the group's median level is >= min - 3
Calc.FALLBACK_COUNT = 3        -- if nothing gives everyone XP, still show the 3 closest fits
Calc.SKULL_LEVEL = 63          -- "??" mobs (UnitLevel -1): far above any player, never grey

local function KnownLevel(member)
	local level = member and member.level
	if type(level) == "number" and level >= 1 and level == floor(level) then
		return level
	end
	return nil
end

local function Options(opts)
	opts = opts or {}
	return {
		threshold = Rules.NormalizeThreshold(opts.threshold or Rules.GROUP_THRESHOLD_DEFAULT),
		comparison = opts.comparison or Rules.GROUP_COMPARISON,
		rule = opts.rule or Rules.RULE_DEFAULT,
		multiplier = opts.multiplier,
		hardcore = opts.hardcore and true or false,
		isRaid = opts.isRaid and true or false,
		playerTrivial = opts.playerTrivial,
		elite = opts.elite and true or false,
	}
end
Calc.Options = Options

-- Sort helper: highest level first, then name, so output is stable.
local function ByLevelDesc(a, b)
	local la, lb = KnownLevel(a) or -1, KnownLevel(b) or -1
	if la ~= lb then return la > lb end
	return tostring(a.name) < tostring(b.name)
end

-- Level summary of the group.
function Calc.Summarize(members)
	local summary = { count = 0, knownCount = 0, unknownCount = 0, offlineCount = 0, sorted = {} }
	local total = 0
	for _, member in ipairs(members or {}) do
		summary.count = summary.count + 1
		if member.online == false then
			summary.offlineCount = summary.offlineCount + 1
		end
		local level = KnownLevel(member)
		if level then
			summary.knownCount = summary.knownCount + 1
			summary.sorted[#summary.sorted + 1] = member
			total = total + level
			if not summary.min or level < summary.min then summary.min = level end
			if not summary.max or level > summary.max then summary.max = level end
		else
			summary.unknownCount = summary.unknownCount + 1
		end
	end
	table.sort(summary.sorted, ByLevelDesc)
	if summary.knownCount > 0 then
		summary.spread = summary.max - summary.min
		summary.avg = total / summary.knownCount
		summary.highest = summary.sorted[1]
		-- Median resists one high-level member skewing the group's "real" level.
		local n = summary.knownCount
		local sorted = summary.sorted -- highest first
		if n % 2 == 1 then
			summary.median = KnownLevel(sorted[(n + 1) / 2])
		else
			summary.median = (KnownLevel(sorted[n / 2]) + KnownLevel(sorted[n / 2 + 1])) / 2
		end
	end
	return summary
end

---------------------------------------------------------------------------
-- Mob distribution of an entry
---------------------------------------------------------------------------
local function EstimateBand(entry)
	local Data = ns.Data
	if Data and Data.EstimateMobBand then
		return Data.EstimateMobBand(entry.min, entry.max)
	end
	return math.max(1, entry.min - 3), entry.max
end

-- Returns a list of units { level, weight, elite, boss } and whether it is an
-- estimate. Real data: every NPC type counts once (or `count` times when the
-- data has spawn counts), spread evenly over its level range, because spawn
-- counts are not published. No data: one unit per level of the estimated band.
function Calc.MobUnits(entry)
	local units = {}
	if entry.mobs and #entry.mobs > 0 then
		for _, mob in ipairs(entry.mobs) do
			local lo = mob.lo or mob.level
			local hi = mob.hi or mob.level or lo
			if type(lo) == "number" and type(hi) == "number" and hi >= lo then
				local weight = (mob.count or 1) / (hi - lo + 1)
				for level = lo, hi do
					units[#units + 1] = { level = level, weight = weight, elite = mob.elite and true or false,
						boss = mob.boss and true or false }
				end
			end
		end
		if #units > 0 then
			return units, false
		end
	end
	local lo, hi = entry.mobMin, entry.mobMax
	if (not lo or not hi) and entry.min and entry.max then
		lo, hi = EstimateBand(entry)
	end
	if not lo or not hi or hi < lo then
		return units, true
	end
	for level = lo, hi do
		units[#units + 1] = { level = level, weight = 1, elite = false, boss = false }
	end
	return units, true
end

-- Lowest and highest mob level of an entry, and whether it is an estimate.
function Calc.MobBand(entry)
	local units, estimated = Calc.MobUnits(entry)
	local lo, hi
	for _, unit in ipairs(units) do
		if not lo or unit.level < lo then lo = unit.level end
		if not hi or unit.level > hi then hi = unit.level end
	end
	return lo, hi, estimated
end

-- Share (0..1) of an entry's mobs whose level is <= `level`.
function Calc.ShareAtOrBelow(entry, level)
	local units = Calc.MobUnits(entry)
	local total, below = 0, 0
	for _, unit in ipairs(units) do
		total = total + unit.weight
		if unit.level <= level then
			below = below + unit.weight
		end
	end
	if total == 0 then return 0 end
	return below / total
end

---------------------------------------------------------------------------
-- Per-member evaluation over a dungeon
---------------------------------------------------------------------------
-- Levels that count for the party rules (everyone known, offline included: the
-- conservative choice) and for the XP split (members who are online).
local function PartyLevels(summary)
	local rulesLevels, splitLevels = {}, {}
	for _, member in ipairs(summary.sorted) do
		local level = KnownLevel(member)
		rulesLevels[#rulesLevels + 1] = level
		if member.online ~= false then
			splitLevels[#splitLevels + 1] = level
		end
	end
	return rulesLevels, splitLevels
end

local function MemberContext(member, opts, splitLevels, elite)
	local gray
	if member.isPlayer then
		local g, fromClient = Rules.GrayLevel(KnownLevel(member), true)
		if fromClient then gray = g end
	end
	return {
		inDungeon = true,
		elite = elite,
		rule = opts.rule,
		threshold = opts.threshold,
		comparison = opts.comparison,
		multiplier = opts.multiplier,
		memberGray = gray,
		splitLevels = #splitLevels > 0 and splitLevels or nil,
	}
end

-- One member against every mob unit of the dungeon.
local function EvaluateMember(member, units, rulesLevels, splitLevels, opts)
	local level = KnownLevel(member)
	local rec = {
		member = member,
		level = level,
		isPlayer = member.isPlayer and true or false,
		online = member.online ~= false,
		grayLevel = Rules.GrayLevel(level, member.isPlayer),
		xpShare = 0, greyShare = 0, gapShare = 0, highestShare = 0, roundShare = 0,
		bossShare = 0, trashShare = 0,
		reasonShares = {},
	}
	local total, bossTotal, trashTotal = 0, 0, 0
	local bossXP, trashXP = 0, 0
	local sumNormal, sumElite, sumWeight = 0, 0, 0
	local normalCtx = MemberContext(member, opts, splitLevels, false)
	local eliteCtx = MemberContext(member, opts, splitLevels, true)
	for _, unit in ipairs(units) do
		local weight = unit.weight
		total = total + weight
		if unit.boss then bossTotal = bossTotal + weight else trashTotal = trashTotal + weight end
		local ok, reason, xp = Rules.MemberGetsXP(level, unit.level, rulesLevels, normalCtx)
		if ok then
			local _, _, eliteXP = Rules.MemberGetsXP(level, unit.level, rulesLevels, eliteCtx)
			rec.xpShare = rec.xpShare + weight
			if unit.boss then bossXP = bossXP + weight else trashXP = trashXP + weight end
			sumNormal = sumNormal + xp * weight
			sumElite = sumElite + eliteXP * weight
			sumWeight = sumWeight + weight
		else
			rec.reasonShares[reason] = (rec.reasonShares[reason] or 0) + weight
		end
	end
	if total > 0 then
		rec.xpShare = rec.xpShare / total
		for reason, share in pairs(rec.reasonShares) do
			rec.reasonShares[reason] = share / total
		end
	end
	rec.greyShare = rec.reasonShares.grey_personal or 0
	rec.gapShare = rec.reasonShares.group_gap or 0
	rec.highestShare = rec.reasonShares.grey_highest or 0
	rec.roundShare = rec.reasonShares.rounds_to_zero or 0
	rec.capped = (rec.reasonShares.max_level or 0) > 0
	rec.bossShare = bossTotal > 0 and bossXP / bossTotal or 0
	rec.trashShare = trashTotal > 0 and trashXP / trashTotal or 0
	rec.hasBosses, rec.hasTrash = bossTotal > 0, trashTotal > 0
	rec.bossesOnly = rec.xpShare > 0 and trashXP == 0 and bossXP > 0
	if sumWeight > 0 then
		rec.xpNormal = floor(sumNormal / sumWeight + 0.5)
		rec.xpElite = floor(sumElite / sumWeight + 0.5)
	end
	-- The main reason this member loses XP (largest share), for the text.
	local best, bestShare = nil, 0
	for _, reason in ipairs(Rules.REASONS) do
		local share = rec.reasonShares[reason] or 0
		if share > bestShare then best, bestShare = reason, share end
	end
	rec.reason = best or "ok"
	rec.levelling = rec.online and not rec.capped
	return rec
end

-- Full verdict for one dungeon or wing.
-- status: "unknown" (no entry), "nodata" (no mob levels), "nolevels",
--         "ok" (everyone gets XP from every mob), "partial", "greyed"
--         (nobody who can still level gets meaningful XP).
function Calc.EvaluateDungeon(entry, members, opts)
	opts = Options(opts)
	local summary = Calc.Summarize(members)
	local result = {
		entry = entry,
		summary = summary,
		threshold = opts.threshold,
		comparison = opts.comparison,
		minGap = Rules.MinNullifyingGap(opts.threshold, opts.comparison),
		culprits = {},
		fullCulprits = {},
		greyLosers = {},
		mostlyGrey = {},
		personal = {},
		notes = {},
	}
	if not entry then
		result.status = "unknown"
		return result
	end

	-- A dungeon with wings is never evaluated as one band: use the wing that
	-- fits the party best and ask the player to pick theirs.
	if entry.wings and #entry.wings > 0 then
		local best = Calc.BestWing(entry, members, opts)
		result = Calc.EvaluateDungeon(best, members, opts)
		result.parent = entry
		result.wingGuess = best
		table.insert(result.notes, 1, "PICK_WING")
		return result
	end

	local units, estimated = Calc.MobUnits(entry)
	local lo, hi = Calc.MobBand(entry)
	result.mobMin, result.mobMax, result.estimated = lo, hi, estimated
	if #units == 0 then
		result.status = "nodata"
		return result
	end
	if summary.knownCount == 0 then
		result.status = "nolevels"
		return result
	end

	local rulesLevels, splitLevels = PartyLevels(summary)
	local highest = summary.max
	result.cutoff = Rules.GroupCutoff(highest, opts.threshold, opts.comparison)
	result.groupNoXPShare = opts.rule == "nov14_12level" and Calc.ShareAtOrBelow(entry, result.cutoff) or 0
	result.fullXPMaxHighest = Rules.FullXPMaxHighest(lo, opts.threshold, opts.comparison)

	-- Each member against every mob.
	local levelling = {}
	local sumShare = 0
	-- Members of the same level (and grey source) get the same result: work it
	-- out once per distinct level, then copy it for the others.
	local memo = {}
	for _, member in ipairs(summary.sorted) do
		local level = KnownLevel(member)
		local gray, fromClient = Rules.GrayLevel(level, member.isPlayer)
		local key = level .. ":" .. (fromClient and gray or "t")
		local rec
		if memo[key] then
			rec = {}
			for k, v in pairs(memo[key]) do rec[k] = v end
			rec.member, rec.isPlayer = member, member.isPlayer and true or false
			rec.online = member.online ~= false
			rec.levelling = rec.online and not rec.capped
		else
			rec = EvaluateMember(member, units, rulesLevels, splitLevels, opts)
			memo[key] = rec
		end
		result.personal[#result.personal + 1] = rec
		if rec.levelling then
			levelling[#levelling + 1] = rec
			sumShare = sumShare + rec.xpShare
		end
		if rec.greyShare > 0 then
			result.greyLosers[#result.greyLosers + 1] = rec
			if rec.greyShare >= 0.5 then
				result.mostlyGrey[#result.mostlyGrey + 1] = member
			end
		end
	end
	result.levelling = levelling

	-- Who triggers the 12-level rule (for anyone), highest first.
	if opts.rule == "nov14_12level" then
		for _, member in ipairs(summary.sorted) do
			local level = KnownLevel(member)
			if Rules.GroupNullifies(level, lo, opts.threshold, opts.comparison) then
				result.culprits[#result.culprits + 1] = member
				if Rules.GroupNullifies(level, hi, opts.threshold, opts.comparison) then
					result.fullCulprits[#result.fullCulprits + 1] = member
				end
			end
		end
	end

	-- Party status from what each member who can still level actually gets.
	if #levelling == 0 then
		result.xpShare, result.personalShare = 0, 0
		result.status = "greyed"
		-- "Everyone is 60" only when it is true; otherwise the members who could
		-- still level are offline.
		local capped = 0
		for _, rec in ipairs(result.personal) do
			if rec.capped then capped = capped + 1 end
		end
		if capped == #result.personal and summary.unknownCount == 0 then
			result.allCapped = true
		else
			result.noneOnline = true
		end
	else
		local worst, best = 1, 0
		for _, rec in ipairs(levelling) do
			if rec.xpShare < worst then worst = rec.xpShare end
			if rec.xpShare > best then best = rec.xpShare end
		end
		result.xpShare = worst                       -- the worst-off member's share
		result.bestShare = best
		result.personalShare = sumShare / #levelling -- mean share
		if worst >= 1 then
			-- Green needs every level known: an unknown member could be anyone.
			if summary.unknownCount > 0 then
				result.status = "partial"
				result.uncertain = true
			else
				result.status = "ok"
			end
		elseif best < Calc.MEANINGFUL_SHARE then
			result.status = "greyed"
		else
			result.status = "partial"
		end
	end
	result.noXPShare = 1 - result.xpShare
	result.worstNoXPShare = result.noXPShare

	-- Notes.
	if summary.unknownCount > 0 then
		result.notes[#result.notes + 1] = "UNKNOWN_LEVELS"
	end
	if entry.unknownBosses and #entry.unknownBosses > 0 then
		result.notes[#result.notes + 1] = "UNKNOWN_BOSSES"
	end
	for _, member in ipairs(result.culprits) do
		if member.online == false then
			result.notes[#result.notes + 1] = "OFFLINE_CULPRIT"
			result.offlineCulprit = member
			break
		end
	end
	for _, rec in ipairs(result.personal) do
		if rec.capped then
			result.notes[#result.notes + 1] = "MAX_LEVEL"
			break
		end
	end
	if opts.hardcore then
		if summary.min < Rules.MAX_LEVEL then
			result.notes[#result.notes + 1] = "HC_LOCKOUT"
		end
		if highest >= Rules.MAX_LEVEL and summary.min < Rules.MAX_LEVEL and (entry.min or 0) < Rules.MAX_LEVEL then
			result.notes[#result.notes + 1] = "HC_SIXTY"
		end
	end
	if opts.isRaid then
		result.notes[#result.notes + 1] = "RAID"
	end
	return result
end

function Calc.HasNote(result, note)
	for _, n in ipairs(result and result.notes or {}) do
		if n == note then return true end
	end
	return false
end

local function Bucket(share)
	-- Round to 5% so small differences do not beat a much better level fit.
	return floor((share or 0) * 20 + 0.5)
end

local function Fit(level, entry)
	return abs(level - (entry.min + entry.max) / 2)
end

-- Better result first: worst member's share, then mean share, then level fit.
local function Better(a, b)
	local xa, xb = Bucket(a.xpShare), Bucket(b.xpShare)
	if xa ~= xb then return xa > xb end
	local pa, pb = Bucket(a.personalShare), Bucket(b.personalShare)
	if pa ~= pb then return pa > pb end
	if a.fit ~= b.fit then return a.fit < b.fit end
	return a.entry.fullName < b.entry.fullName
end

-- The wing of a winged dungeon that fits the party best (used until the
-- player picks one or the addon recognises where they are).
function Calc.BestWing(entry, members, opts)
	local summary = Calc.Summarize(members)
	local best
	for _, wing in ipairs(entry.wings) do
		local r = Calc.EvaluateDungeon(wing, members, opts)
		r.xpShare = r.xpShare or 0
		r.personalShare = r.personalShare or 0
		r.fit = summary.median and Fit(summary.median, wing) or 0
		if not best or Better(r, best) then
			best = r
		end
	end
	return best.entry
end

---------------------------------------------------------------------------
-- Mob tooltip
---------------------------------------------------------------------------
-- Who in the party gets no XP from one mob, and why. Returns nil when every
-- member who can still level gets XP, else a table:
--   { mobLevel, losers = { { member, reason } ... }, everyone = bool,
--     culprit = member (group rule), gap = minimum gap, player = rec or nil }
-- Members at max level are left out (they never get XP anywhere).
function Calc.EvaluateMob(mobLevel, members, opts)
	opts = Options(opts)
	if type(mobLevel) ~= "number" then
		return nil
	end
	if mobLevel < 1 then
		mobLevel = Calc.SKULL_LEVEL -- "??": never grey, never 12 below anyone
	end
	local summary = Calc.Summarize(members)
	if summary.knownCount == 0 then
		return nil
	end
	local rulesLevels, splitLevels = PartyLevels(summary)
	local info = { mobLevel = mobLevel, losers = {}, gap = Rules.MinNullifyingGap(opts.threshold, opts.comparison) }
	local levellingCount = 0
	for _, member in ipairs(summary.sorted) do
		local level = KnownLevel(member)
		local ctx = MemberContext(member, opts, splitLevels, opts.elite)
		local ok, reason, xp = Rules.MemberGetsXP(level, mobLevel, rulesLevels, ctx)
		if member.isPlayer and ok and opts.playerTrivial == true then
			-- The client itself colours this mob grey for you.
			ok, reason, xp = false, "grey_personal", 0
		end
		if reason ~= "max_level" and member.online ~= false then
			levellingCount = levellingCount + 1
			local entry = { member = member, reason = reason, xp = xp, ok = ok }
			if member.isPlayer then info.player = entry end
			if not ok then
				info.losers[#info.losers + 1] = entry
				if reason == "group_gap" then
					info.culprit = summary.highest
				end
			end
		end
	end
	if #info.losers == 0 then
		return nil
	end
	info.everyone = #info.losers == levellingCount
	return info
end

---------------------------------------------------------------------------
-- Recommendations
---------------------------------------------------------------------------
Calc.MAX_RECOMMEND = 10        -- rows in "Best dungeons for this group"

-- Rank entries for this group. Returns a list of results (see EvaluateDungeon),
-- each with .fit (distance between the group's median level and the entry
-- midpoint). A dungeon is only recommended when EVERY member who can still
-- level gets XP from part of it, and never when the group gets no meaningful
-- XP (red). The ranking key is the worst-off member's share, then the mean
-- share, then the level fit. At most MAX_RECOMMEND rows.
--
-- When no dungeon qualifies, the list is empty and list.none = true, and
-- list.blocked holds the closest-fitting dungeons (results with .fallback =
-- true) so the panel can say who blocks each one. They are never shown as
-- recommendations.
function Calc.Recommend(entries, members, opts)
	local summary = Calc.Summarize(members)
	local list = {}
	if summary.knownCount == 0 then
		return list
	end
	local level = summary.median
	local candidates = {}
	for _, entry in ipairs(entries or {}) do
		if level >= entry.min - Calc.ELIGIBLE_BELOW_MIN then
			local result = Calc.EvaluateDungeon(entry, members, opts)
			if result.status ~= "nodata" and result.status ~= "nolevels" then
				result.fit = Fit(level, entry)
				candidates[#candidates + 1] = result
			end
		end
	end

	for _, result in ipairs(candidates) do
		if result.xpShare > 0 and result.status ~= "greyed" then
			list[#list + 1] = result
		end
	end
	if #list > 0 then
		table.sort(list, Better)
		for i = #list, Calc.MAX_RECOMMEND + 1, -1 do
			list[i] = nil
		end
		return list
	end

	-- Nothing gives everyone XP: keep the closest fits only to explain why.
	table.sort(candidates, function(a, b)
		if a.fit ~= b.fit then return a.fit < b.fit end
		return a.entry.fullName < b.entry.fullName
	end)
	list.none = true
	list.blocked = {}
	for i = 1, min(Calc.FALLBACK_COUNT, #candidates) do
		candidates[i].fallback = true
		list.blocked[i] = candidates[i]
	end
	return list
end

-- Members who get no XP at all from a result (who "blocks" it), worst first.
function Calc.Blockers(result)
	local out = {}
	for _, rec in ipairs(result and result.levelling or {}) do
		if rec.xpShare <= 0 then
			out[#out + 1] = rec
		end
	end
	return out
end

-- Percent for display. Partial verdicts never show 0% or 100%.
-- Percent for display: 0 only for nothing, 100 only for everything, so a
-- partial share never shows as 0% or 100% (status is kept for old callers).
function Calc.Percent(share, status) -- luacheck: no unused args
	share = share or 0
	if share <= 0 then
		return 0
	end
	if share >= 1 then
		return 100
	end
	local pct = floor(share * 100 + 0.5)
	if pct < 1 then pct = 1 end
	if pct > 99 then pct = 99 end
	return pct
end

return Calc
