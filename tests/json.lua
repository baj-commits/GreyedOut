-- Minimal JSON decoder for the tests (objects, arrays, strings, numbers,
-- true/false/null). Not shipped. null decodes to the JSON_NULL sentinel.
local J = {}
J.null = setmetatable({}, { __tostring = function() return "null" end })

local byte, sub, find = string.byte, string.sub, string.find

local function decodeError(str, pos, msg)
	error(string.format("JSON error at %d: %s (near %q)", pos, msg, sub(str, pos, pos + 20)), 0)
end

local function skip(str, pos)
	local _, e = find(str, "^[ \n\r\t]*", pos)
	return e + 1
end

local parseValue

local ESC = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local function utf8(cp)
	if cp < 0x80 then return string.char(cp) end
	if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
	if cp < 0x10000 then
		return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
	end
	return string.char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64,
		0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local function parseString(str, pos)
	local out, i = {}, pos + 1
	while true do
		local s, e = find(str, '["\\]', i)
		if not s then decodeError(str, pos, "unterminated string") end
		out[#out + 1] = sub(str, i, s - 1)
		if sub(str, s, s) == '"' then
			return table.concat(out), e + 1
		end
		local c = sub(str, s + 1, s + 1)
		if c == "u" then
			local cp = tonumber(sub(str, s + 2, s + 5), 16)
			if cp >= 0xD800 and cp <= 0xDBFF and sub(str, s + 6, s + 7) == "\\u" then
				local lo = tonumber(sub(str, s + 8, s + 11), 16)
				cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00)
				i = s + 12
			else
				i = s + 6
			end
			out[#out + 1] = utf8(cp)
		else
			out[#out + 1] = ESC[c] or decodeError(str, s, "bad escape")
			i = s + 2
		end
	end
end

function parseValue(str, pos)
	pos = skip(str, pos)
	local c = byte(str, pos)
	if c == 123 then -- {
		local obj = {}
		pos = skip(str, pos + 1)
		if byte(str, pos) == 125 then return obj, pos + 1 end
		while true do
			local key
			key, pos = parseString(str, skip(str, pos))
			pos = skip(str, pos)
			if byte(str, pos) ~= 58 then decodeError(str, pos, "expected :") end
			obj[key], pos = parseValue(str, pos + 1)
			pos = skip(str, pos)
			local d = byte(str, pos)
			if d == 125 then return obj, pos + 1 end
			if d ~= 44 then decodeError(str, pos, "expected , or }") end
			pos = pos + 1
		end
	elseif c == 91 then -- [
		local arr = {}
		pos = skip(str, pos + 1)
		if byte(str, pos) == 93 then return arr, pos + 1 end
		while true do
			arr[#arr + 1], pos = parseValue(str, pos)
			pos = skip(str, pos)
			local d = byte(str, pos)
			if d == 93 then return arr, pos + 1 end
			if d ~= 44 then decodeError(str, pos, "expected , or ]") end
			pos = pos + 1
		end
	elseif c == 34 then
		return parseString(str, pos)
	elseif sub(str, pos, pos + 3) == "true" then
		return true, pos + 4
	elseif sub(str, pos, pos + 4) == "false" then
		return false, pos + 5
	elseif sub(str, pos, pos + 3) == "null" then
		return J.null, pos + 4
	end
	local s, e = find(str, "^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
	if not s then decodeError(str, pos, "unexpected character") end
	return tonumber(sub(str, s, e)), e + 1
end

function J.decode(str)
	local value = parseValue(str, 1)
	return value
end

function J.readFile(path)
	local f = assert(io.open(path, "rb"))
	local text = f:read("*a")
	f:close()
	return J.decode(text)
end

return J
