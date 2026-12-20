-- Tiny test harness: no dependencies, runs on Lua 5.1 / LuaJIT.
local H = { passed = 0, failed = 0, current = "?" }

local function describe(value)
	if type(value) == "string" then return string.format("%q", value) end
	return tostring(value)
end

function H.test(name, fn)
	H.current = name
	local ok, err = pcall(fn)
	if ok then
		H.passed = H.passed + 1
		print("  ok   " .. name)
	else
		H.failed = H.failed + 1
		print("  FAIL " .. name .. "\n       " .. tostring(err))
	end
end

function H.eq(actual, expected, label)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", label or "value", describe(expected), describe(actual)), 2)
	end
end

function H.near(actual, expected, label, eps)
	eps = eps or 1e-9
	if type(actual) ~= "number" or math.abs(actual - expected) > eps then
		error(string.format("%s: expected ~%s, got %s", label or "value", describe(expected), describe(actual)), 2)
	end
end

function H.truthy(value, label)
	if not value then
		error((label or "value") .. ": expected truthy, got " .. describe(value), 2)
	end
end

function H.falsy(value, label)
	if value then
		error((label or "value") .. ": expected falsy, got " .. describe(value), 2)
	end
end

function H.finish()
	print(string.format("\n%d passed, %d failed", H.passed, H.failed))
	if H.failed > 0 then
		os.exit(1)
	end
end

-- Repository root (tests/..), from this file's path.
function H.root()
	local source = debug.getinfo(1, "S").source:sub(2)
	local dir = source:match("^(.*)[/\\]tests[/\\]") or "."
	return dir
end

-- Addon folder that is copied into Interface/AddOns/.
function H.addon()
	return H.root() .. "/GreyedOut"
end

-- Load a file the way the WoW client does: chunk(addonName, ns).
function H.load(ns, relative)
	local path = H.addon() .. "/" .. relative:gsub("\\", "/")
	local chunk, err = loadfile(path)
	if not chunk then
		error("cannot load " .. path .. ": " .. tostring(err))
	end
	return chunk("GreyedOut", ns)
end

return H
