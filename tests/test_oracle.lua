-- Differential tests: the addon's Rules.MemberGetsXP against the independent
-- oracle (tools/oracle/xp_oracle.py, a port of cmangos-classic + the Forever
-- hotfix layer, written without reading the addon).
--   lua5.1 tests/test_oracle.lua            vectors + full sweep (needs python3)
--   GREYEDOUT_SWEEP=0 lua5.1 tests/test_oracle.lua   vectors only
-- Zero mismatches are allowed: gets-XP must match exactly, and so must the XP
-- estimate (the Lua code mirrors the server's 32-bit float arithmetic).
local DIR = (debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or ".")
package.path = DIR .. "/?.lua;" .. package.path
local H = require("harness")
local J = require("json")
local test, eq, truthy = H.test, H.eq, H.truthy

local ns = {}
H.load(ns, "Rules.lua")
local Rules = ns.Rules
local ROOT = H.root()

local function Compare(levels, mob, elite, inDungeon, expected)
	local ctx = { elite = elite, inDungeon = inDungeon }
	for i, level in ipairs(levels) do
		local ok, reason, xp = Rules.MemberGetsXP(level, mob, levels, ctx)
		local want = expected[i]
		if ok ~= (want > 0) or xp ~= want then
			return string.format("party {%s} mob %d%s %s: member %d (L%d) got ok=%s xp=%s (%s), oracle %d",
				table.concat(levels, ","), mob, elite and " elite" or "", inDungeon and "dungeon" or "world",
				i, level, tostring(ok), tostring(xp), reason, want)
		end
	end
	return nil
end

print("Oracle vectors (research/oracle/test_vectors.json)")

local doc = J.readFile(ROOT .. "/tests/fixtures/oracle_vectors.json")
local vectorStats = { vectors = 0, members = 0 }

test("defaults match the oracle's assumptions", function()
	local d = doc.defaults
	eq(d.forever_dungeon_multiplier, Rules.DUNGEON_KILL_MULTIPLIER, "multiplier")
	eq(d.group_threshold, Rules.GROUP_THRESHOLD_DEFAULT, "threshold")
	eq(d.threshold_strict, Rules.GROUP_COMPARISON == "gt", "strict")
	eq(d.dungeon_elite_mult, Rules.ELITE_MULT_DUNGEON, "elite")
	eq(d.forever_rule, Rules.RULE_DEFAULT, "rule")
end)

test("every vector: gets_xp exact, XP exact", function()
	local bad = {}
	for _, v in ipairs(doc.vectors) do
		vectorStats.vectors = vectorStats.vectors + 1
		vectorStats.members = vectorStats.members + #v.member_levels
		local msg = Compare(v.member_levels, v.mob_level, v.elite, v.in_dungeon, v.expected_xp)
		if msg then bad[#bad + 1] = "#" .. v.id .. " " .. msg end
		for i, level in ipairs(v.member_levels) do
			local ok = Rules.MemberGetsXP(level, v.mob_level, v.member_levels, { elite = v.elite, inDungeon = v.in_dungeon })
			if ok ~= v.gets_xp[i] then
				bad[#bad + 1] = "#" .. v.id .. " gets_xp member " .. i
			end
		end
	end
	eq(vectorStats.vectors, doc.count, "vector count")
	eq(#bad, 0, "mismatches:\n  " .. table.concat(bad, "\n  ", 1, math.min(#bad, 20)))
end)

test("uncapped vectors match with applyCap = false", function()
	local bad = 0
	for _, v in ipairs(doc.vectors) do
		for i, level in ipairs(v.member_levels) do
			local _, _, xp = Rules.MemberGetsXP(level, v.mob_level, v.member_levels,
				{ elite = v.elite, inDungeon = v.in_dungeon, applyCap = false })
			if xp ~= v.expected_xp_uncapped[i] then bad = bad + 1 end
		end
	end
	eq(bad, 0, "uncapped mismatches")
end)

test("trivial flags and grey levels agree with the oracle", function()
	local bad = 0
	for _, v in ipairs(doc.vectors) do
		for i, level in ipairs(v.member_levels) do
			if Rules.IsGreyFor(level, v.mob_level) ~= v.trivial[i] then bad = bad + 1 end
		end
	end
	eq(bad, 0, "trivial mismatches")
end)

print(string.format("  (%d vectors, %d member results)", vectorStats.vectors, vectorStats.members))

local sweepEnv = os.getenv("GREYEDOUT_SWEEP")
if sweepEnv ~= "0" then
	print("Exhaustive sweep against tools/oracle/xp_oracle.py")
	test("solo 1-60, every pair, random 3-5 parties x mob 1-63 x elite x dungeon/world: zero mismatches", function()
		local parties = tonumber(sweepEnv) or 4000
		local cmd = string.format("python3 %q %d", ROOT .. "/tools/oracle/sweep.py", parties)
		local pipe = assert(io.popen(cmd, "r"))
		local cases, members, mismatches, first = 0, 0, 0, {}
		local bySize = {}
		for line in pipe:lines() do
			local ls, mob, elite, dun, xs = line:match("^([^;]+);(%d+);(%d);(%d);(.+)$")
			local levels, expected = {}, {}
			for n in ls:gmatch("%d+") do levels[#levels + 1] = tonumber(n) end
			for n in xs:gmatch("%d+") do expected[#expected + 1] = tonumber(n) end
			cases = cases + 1
			members = members + #levels
			bySize[#levels] = (bySize[#levels] or 0) + 1
			local msg = Compare(levels, tonumber(mob), elite == "1", dun == "1", expected)
			if msg then
				mismatches = mismatches + 1
				if #first < 20 then first[#first + 1] = msg end
			end
		end
		pipe:close()
		print(string.format("       %d cases (solo %d, pairs %d, 3-5 parties %d), %d member results, %d mismatches",
			cases, bySize[1] or 0, bySize[2] or 0, (bySize[3] or 0) + (bySize[4] or 0) + (bySize[5] or 0),
			members, mismatches))
		truthy(cases > 100000, "sweep produced " .. cases .. " cases (is python3 installed?)")
		eq(mismatches, 0, "mismatches:\n  " .. table.concat(first, "\n  "))
	end)
end

H.finish()
