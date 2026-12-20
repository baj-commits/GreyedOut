-- Greyed Out - verdict and recommendation maths.
-- Pure Lua: no WoW API calls. Members come in as plain tables built by Core:
--   { name = "Thalor", level = 52, class = "WARRIOR", online = true, unit = "party1" }
-- level may be nil when the client does not know it yet.
local _, ns = ...
ns = ns or {}

local Rules = ns.Rules
local floor, abs, max, min = math.floor, math.abs, math.max, math.min

local Calc = {}
ns.Calc = Calc

Calc.MOSTLY_GREY_SHARE = 0.5   -- flag a member when at least half the dungeon is grey for them
Calc.ELIGIBLE_BELOW_MIN = 3    -- recommend a dungeon when the group's median level is >= min - 3
Calc.FALLBACK_COUNT = 3        -- if nothing gives XP, still show the 3 closest fits

local function KnownLevel(member)
	local level = member and member.level
	if type(level) == "number" and level >= 1 and level == floor(level) then
		return level
	end
	return nil
end
Calc.KnownLevel = KnownLevel

local function Options(opts)
	opts = opts or {}
	return {
		threshold = Rules.NormalizeThreshold(opts.threshold or Rules.GROUP_THRESHOLD_DEFAULT),
		comparison = opts.comparison or Rules.GROUP_COMPARISON,
		hardcore = opts.hardcore and true or false,
		isRaid = opts.isRaid and true or false,
	}
end

-- Sort helper: highest level first, then name, so output is stable.
local function ByLevelDesc(a, b)
	local la, lb = KnownLevel(a) or -1, KnownLevel(b) or -1
	if la ~= lb then return la > lb end
	return tostring(a.name) < tostring(b.name)
end

-- Level summary of the group.
function Calc.Summarize(members)
	local summary = { count = 0, knownCount = 0, sorted = {} }
	local total = 0
	for _, member in ipairs(members or {}) do
		summary.count = summary.count + 1
		local level = KnownLevel(member)
		if level then
			summary.knownCount = summary.knownCount + 1
			summary.sorted[#summary.sorted + 1] = member
			total = total + level
			if not summary.min or level < summary.min then summary.min = level end
			if not summary.max or level > summary.max then summary.max = level end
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

-- Mob level band of an entry: per-mob data first, else mobMin/mobMax.
function Calc.MobBand(entry)
	if entry.mobs and #entry.mobs > 0 then
		local lo, hi
		for _, mob in ipairs(entry.mobs) do
			lo = lo and min(lo, mob.level) or mob.level
			hi = hi and max(hi, mob.level) or mob.level
		end
		return lo, hi, false
	end
	return entry.mobMin, entry.mobMax, entry.estimated and true or false
end

-- Share (0..1) of an entry's mobs whose level is <= `level`.
-- Exact data: weighted by count. Band: mob levels spread evenly across the band.
function Calc.ShareAtOrBelow(entry, level)
	if entry.mobs and #entry.mobs > 0 then
		local total, below = 0, 0
		for _, mob in ipairs(entry.mobs) do
			local count = mob.count or 1
			total = total + count
			if mob.level <= level then
				below = below + count
			end
		end
		if total == 0 then return 0 end
		return below / total
	end
	local lo, hi = entry.mobMin, entry.mobMax
	if not lo or not hi or hi < lo then return 0 end
	local size = hi - lo + 1
	local n = level - lo + 1
	if n <= 0 then return 0 end
	if n >= size then return 1 end
	return n / size
end

-- Full verdict for one dungeon or wing.
-- status: "unknown" (no entry), "nolevels", "ok", "partial", "greyed".
function Calc.EvaluateDungeon(entry, members, opts)
	opts = Options(opts)
	local summary = Calc.Summarize(members)
	local result = {
		entry = entry,
		summary = summary,
		threshold = opts.threshold,
		comparison = opts.comparison,
		culprits = {},
		fullCulprits = {},
		mostlyGrey = {},
		personal = {},
		notes = {},
	}
	if not entry then
		result.status = "unknown"
		return result
	end
	local lo, hi, estimated = Calc.MobBand(entry)
	result.mobMin, result.mobMax, result.estimated = lo, hi, estimated
	if summary.knownCount == 0 then
		result.status = "nolevels"
		return result
	end

	local highest = summary.max
	local cutoff = Rules.GroupCutoff(highest, opts.threshold, opts.comparison)
	local noXP = Calc.ShareAtOrBelow(entry, cutoff)
	result.cutoff = cutoff
	result.noXPShare = noXP
	result.xpShare = 1 - noXP
	result.fullXPMaxHighest = Rules.MaxSafeHighestLevel(lo, opts.threshold, opts.comparison)

	if noXP <= 0 then
		result.status = "ok"
	elseif noXP >= 1 then
		result.status = "greyed"
	else
		result.status = "partial"
	end

	-- Members who, on their own, make at least one mob worthless for everyone
	-- (culprits), and those who on their own make every mob worthless
	-- (fullCulprits). Both lists are sorted highest level first.
	for _, member in ipairs(summary.sorted) do
		local memberCutoff = Rules.GroupCutoff(KnownLevel(member), opts.threshold, opts.comparison)
		if memberCutoff >= lo then
			result.culprits[#result.culprits + 1] = member
			if memberCutoff >= hi then
				result.fullCulprits[#result.fullCulprits + 1] = member
			end
		end
	end

	-- Individual grey rule: what each member personally still gets XP from.
	local personalTotal = 0
	for _, member in ipairs(summary.sorted) do
		local level = KnownLevel(member)
		local gray = Rules.GrayLevel(level)
		local greyShare = Calc.ShareAtOrBelow(entry, gray)
		local xpShare = 1 - Calc.ShareAtOrBelow(entry, max(cutoff, gray))
		result.personal[#result.personal + 1] = {
			member = member,
			grayLevel = gray,
			greyShare = greyShare,
			xpShare = xpShare,
		}
		personalTotal = personalTotal + xpShare
		if greyShare >= Calc.MOSTLY_GREY_SHARE and result.status ~= "greyed" then
			result.mostlyGrey[#result.mostlyGrey + 1] = member
		end
	end
	result.personalShare = personalTotal / summary.knownCount

	-- Hardcore notes (WoW Forever Hardcore ruleset, from Feb 4, 2027).
	if opts.hardcore then
		if summary.min < Rules.MAX_LEVEL then
			result.notes[#result.notes + 1] = "HC_LOCKOUT"
		end
		if highest >= Rules.MAX_LEVEL and summary.min < Rules.MAX_LEVEL and entry.min < Rules.MAX_LEVEL then
			result.notes[#result.notes + 1] = "HC_SIXTY"
		end
	end
	if opts.isRaid then
		result.notes[#result.notes + 1] = "RAID"
	end
	return result
end

-- Tooltip check for one mob: returns the highest member that stops the party
-- getting XP from a mob of this level, or nil. Also returns the minimum gap.
function Calc.EvaluateMob(mobLevel, members, opts)
	opts = Options(opts)
	if type(mobLevel) ~= "number" or mobLevel < 1 then
		return nil
	end
	-- Only the highest member matters: if they do not trigger it, nobody does.
	local top = Calc.Summarize(members).highest
	if top and Rules.GroupNullifies(KnownLevel(top), mobLevel, opts.threshold, opts.comparison) then
		return top, Rules.MinNullifyingGap(opts.threshold, opts.comparison)
	end
	return nil
end

local function Bucket(share)
	-- Round to 5% so small differences do not beat a much better level fit.
	return floor((share or 0) * 20 + 0.5)
end

-- Rank entries for this group. Returns a list of results (see EvaluateDungeon),
-- each with .fit (distance between the group's median level and the entry
-- midpoint). The median is used so one high-level member does not make the
-- group look higher than it is.
function Calc.Recommend(entries, members, opts)
	local summary = Calc.Summarize(members)
	local list = {}
	if summary.knownCount == 0 then
		return list
	end
	local level = summary.median
	for _, entry in ipairs(entries or {}) do
		if level >= entry.min - Calc.ELIGIBLE_BELOW_MIN then
			local result = Calc.EvaluateDungeon(entry, members, opts)
			result.fit = abs(level - (entry.min + entry.max) / 2)
			list[#list + 1] = result
		end
	end

	local function Compare(a, b)
		local xa, xb = Bucket(a.xpShare), Bucket(b.xpShare)
		if xa ~= xb then return xa > xb end
		local pa, pb = Bucket(a.personalShare), Bucket(b.personalShare)
		if pa ~= pb then return pa > pb end
		if a.fit ~= b.fit then return a.fit < b.fit end
		return a.entry.fullName < b.entry.fullName
	end

	local useful = {}
	for _, result in ipairs(list) do
		if result.xpShare > 0 then
			useful[#useful + 1] = result
		end
	end
	if #useful > 0 then
		table.sort(useful, Compare)
		return useful
	end

	-- Nothing gives XP: show the closest fits so the player sees why.
	table.sort(list, function(a, b)
		if a.fit ~= b.fit then return a.fit < b.fit end
		return a.entry.fullName < b.entry.fullName
	end)
	local fallback = {}
	for i = 1, min(Calc.FALLBACK_COUNT, #list) do
		fallback[i] = list[i]
	end
	return fallback
end

-- Percent for display. Partial verdicts never show 0% or 100%.
function Calc.Percent(share, status)
	local pct = floor((share or 0) * 100 + 0.5)
	if status == "partial" then
		if pct < 1 then pct = 1 end
		if pct > 99 then pct = 99 end
	end
	return pct
end

return Calc
