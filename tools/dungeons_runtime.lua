-- Flat list of selectable entries: dungeons without wings, plus every wing
-- (with a link back to its parent). Built once; Calc and the UI use this.
local entries, byKey = {}, {}
local byInstanceID, byName, wingByNpc = {}, {}, {}

-- Lower-case and drop spaces and ASCII punctuation. Bytes >= 128 (UTF-8
-- letters in deDE/frFR/ruRU/koKR/zhCN/zhTW names) are kept, so localized names
-- still match. No-break spaces and typographic apostrophes are folded first.
function Data.Normalize(text)
	if type(text) ~= "string" then return "" end
	text = text:gsub("\194\160", " "):gsub("\226\128\153", "'"):lower()
	text = text:gsub("^the ", "")
	return (text:gsub("[%s%p]", ""))
end

for _, dungeon in ipairs(Data.dungeons) do
	byKey[dungeon.key] = dungeon
	dungeon.fullName = dungeon.name
	for _, id in ipairs(dungeon.instanceIDs or {}) do
		byInstanceID[id] = dungeon
	end
	for _, list in ipairs({ { dungeon.name }, dungeon.aliases or {}, dungeon.names or {} }) do
		for _, name in ipairs(list) do
			local key = Data.Normalize(name)
			if key ~= "" and not byName[key] then
				byName[key] = dungeon
			end
		end
	end
	if dungeon.wings then
		for _, wing in ipairs(dungeon.wings) do
			wing.parent = dungeon
			wing.fullName = dungeon.name .. ": " .. wing.name
			wing.zone = dungeon.zone
			wing.access = dungeon.access
			wing.source = dungeon.source
			wing.isNew = dungeon.isNew
			byKey[wing.key] = wing
			entries[#entries + 1] = wing
			for _, mob in ipairs(wing.mobs or {}) do
				local key = Data.Normalize(mob.n)
				-- An NPC name that appears in two wings is no hint at all.
				if wingByNpc[key] == nil then
					wingByNpc[key] = wing
				elseif wingByNpc[key] ~= wing then
					wingByNpc[key] = false
				end
			end
		end
	else
		entries[#entries + 1] = dungeon
	end
end
table.sort(entries, function(a, b)
	if a.min ~= b.min then return a.min < b.min end
	if a.max ~= b.max then return a.max < b.max end
	return a.fullName < b.fullName
end)
Data.entries = entries
Data.byKey = byKey

-- Find a dungeon (parent, not wing) by its client instance name, any locale.
function Data.FindByInstanceName(instanceName)
	local wanted = Data.Normalize(instanceName)
	if wanted == "" then return nil end
	return byName[wanted]
end

-- Find a dungeon by instance ID: the verified Forever IDs first, then IDs the
-- addon learned in game (instanceID -> key).
function Data.FindByInstanceID(instanceID, learned)
	if type(instanceID) ~= "number" then return nil end
	if byInstanceID[instanceID] then
		return byInstanceID[instanceID]
	end
	if learned and learned[instanceID] and byKey[learned[instanceID]] then
		local entry = byKey[learned[instanceID]]
		return entry.parent or entry
	end
	return nil
end

-- Which wing of `dungeon` matches this client subzone text, if any.
-- learned: subzone (normalized) -> wing key, remembered from earlier hints.
function Data.WingFromSubzone(dungeon, subzone, learned)
	if not dungeon or not dungeon.wings then return nil end
	local wanted = Data.Normalize(subzone)
	if wanted == "" then return nil end
	if learned and learned[wanted] then
		local wing = byKey[learned[wanted]]
		if wing and wing.parent == dungeon then return wing end
	end
	for _, wing in ipairs(dungeon.wings) do
		if Data.Normalize(wing.name) == wanted then return wing end
		for _, hint in ipairs(wing.subzones or {}) do
			if Data.Normalize(hint) == wanted then return wing end
		end
	end
	return nil
end

-- Which wing an NPC name (boss or trash) belongs to, if it is unique to one wing.
function Data.WingFromNpc(dungeon, npcName)
	local wing = wingByNpc[Data.Normalize(npcName)]
	if wing and (not dungeon or wing.parent == dungeon) then
		return wing
	end
	return nil
end

local function Words(text)
	local words = {}
	for word in text:lower():gmatch("[%w']+") do
		words[#words + 1] = Data.Normalize(word)
	end
	return words
end

local function MatchesName(entry, query)
	if Data.Normalize(entry.fullName or entry.name) == query then return true end
	if Data.Normalize(entry.name) == query and not entry.parent then return true end
	for _, alias in ipairs(entry.aliases or {}) do
		if Data.Normalize(alias) == query then return true end
	end
	for _, short in ipairs(entry.short or {}) do
		if short == query then return true end
	end
	return false
end

-- Find an entry (dungeon or wing) from free text typed by the player.
-- Accepts full names, aliases, abbreviations ("rfc", "sm gy", "dme", "ubrs"),
-- and unique prefixes/substrings ("dead", "scholo").
function Data.Search(text)
	if type(text) ~= "string" then return nil end
	local query = Data.Normalize(text)
	if query == "" then return nil end

	-- 1. Exact name/alias/abbreviation of a wing or dungeon.
	for _, entry in ipairs(entries) do
		if MatchesName(entry, query) then return entry end
	end
	for _, dungeon in ipairs(Data.dungeons) do
		if MatchesName(dungeon, query) then return dungeon end
	end

	-- 2. "<dungeon> <wing>" such as "sm gy" or "dire maul east".
	local words = Words(text)
	if #words >= 2 then
		for _, dungeon in ipairs(Data.dungeons) do
			if dungeon.wings then
				for split = 1, #words - 1 do
					local head = table.concat(words, "", 1, split)
					local tail = table.concat(words, "", split + 1)
					if MatchesName(dungeon, head) then
						for _, wing in ipairs(dungeon.wings) do
							if Data.Normalize(wing.name) == tail then return wing end
							for _, short in ipairs(wing.short or {}) do
								if short == tail then return wing end
							end
						end
					end
				end
			end
		end
	end

	-- 3. Substring of a full name. One match wins; several wings of the same
	--    dungeon return that dungeon; anything else is ambiguous (nil).
	local matches = {}
	for _, entry in ipairs(entries) do
		if Data.Normalize(entry.fullName):find(query, 1, true) then
			matches[#matches + 1] = entry
		end
	end
	if #matches == 1 then
		return matches[1]
	end
	if #matches > 1 then
		local parent = matches[1].parent
		for _, entry in ipairs(matches) do
			if not parent or entry.parent ~= parent then
				return nil
			end
		end
		return parent
	end
	return nil
end

return Data
