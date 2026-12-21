-- Zones: which outdoor zones border which, so the group finder can hide players who are many
-- zones away. A listing's player carries the name of the zone they stand in (areaName); this file
-- turns names into map IDs through the game (any language) and counts the steps between zones.
-- Boats, zeppelins and the Deeprun Tram count as a border. Unknown zones never hide anything.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")

local Zones = {}
ns.Zones = Zones

local KALIMDOR, EASTERN = 1, 0

-- [map ID] = { continent, { neighbours } }
local MAP = {
	-- Kalimdor
	[1411] = { KALIMDOR, { 1454, 1413 } }, -- Durotar
	[1454] = { KALIMDOR, { 1411, 1413 } }, -- Orgrimmar
	[1413] = { KALIMDOR, { 1411, 1454, 1412, 1440, 1442, 1441, 1445 } }, -- The Barrens
	[1412] = { KALIMDOR, { 1413, 1456 } }, -- Mulgore
	[1456] = { KALIMDOR, { 1412 } }, -- Thunder Bluff
	[1442] = { KALIMDOR, { 1413, 1440, 1443 } }, -- Stonetalon Mountains
	[1443] = { KALIMDOR, { 1442, 1444 } }, -- Desolace
	[1444] = { KALIMDOR, { 1443, 1441 } }, -- Feralas
	[1441] = { KALIMDOR, { 1413, 1444, 1446 } }, -- Thousand Needles
	[1445] = { KALIMDOR, { 1413 } }, -- Dustwallow Marsh
	[1446] = { KALIMDOR, { 1441, 1449 } }, -- Tanaris
	[1449] = { KALIMDOR, { 1446, 1451 } }, -- Un'Goro Crater
	[1451] = { KALIMDOR, { 1449 } }, -- Silithus
	[1440] = { KALIMDOR, { 1413, 1442, 1439, 1448, 1447 } }, -- Ashenvale
	[1447] = { KALIMDOR, { 1440 } }, -- Azshara
	[1439] = { KALIMDOR, { 1440, 1438 } }, -- Darkshore
	[1438] = { KALIMDOR, { 1439, 1457 } }, -- Teldrassil
	[1457] = { KALIMDOR, { 1438 } }, -- Darnassus
	[1448] = { KALIMDOR, { 1440, 1452, 1450 } }, -- Felwood
	[1450] = { KALIMDOR, { 1448, 1452 } }, -- Moonglade
	[1452] = { KALIMDOR, { 1448, 1450 } }, -- Winterspring
	-- Eastern Kingdoms
	[1420] = { EASTERN, { 1458, 1421, 1422 } }, -- Tirisfal Glades
	[1458] = { EASTERN, { 1420 } }, -- Undercity
	[1421] = { EASTERN, { 1420, 1424 } }, -- Silverpine Forest
	[1424] = { EASTERN, { 1421, 1416, 1417, 1425 } }, -- Hillsbrad Foothills
	[1416] = { EASTERN, { 1424 } }, -- Alterac Mountains
	[1425] = { EASTERN, { 1424 } }, -- The Hinterlands
	[1422] = { EASTERN, { 1420, 1423 } }, -- Western Plaguelands
	[1423] = { EASTERN, { 1422 } }, -- Eastern Plaguelands
	[1417] = { EASTERN, { 1424, 1437 } }, -- Arathi Highlands
	[1437] = { EASTERN, { 1417, 1426, 1432 } }, -- Wetlands
	[1426] = { EASTERN, { 1455, 1437, 1432 } }, -- Dun Morogh
	[1455] = { EASTERN, { 1426, 1453 } }, -- Ironforge (tram to Stormwind)
	[1432] = { EASTERN, { 1426, 1437, 1418 } }, -- Loch Modan
	[1418] = { EASTERN, { 1432, 1427 } }, -- Badlands
	[1427] = { EASTERN, { 1418, 1428 } }, -- Searing Gorge
	[1428] = { EASTERN, { 1427, 1433 } }, -- Burning Steppes
	[1433] = { EASTERN, { 1428, 1429, 1431 } }, -- Redridge Mountains
	[1429] = { EASTERN, { 1453, 1436, 1433, 1431 } }, -- Elwynn Forest
	[1453] = { EASTERN, { 1429, 1455 } }, -- Stormwind City
	[1436] = { EASTERN, { 1429, 1431 } }, -- Westfall
	[1431] = { EASTERN, { 1429, 1436, 1433, 1430, 1434 } }, -- Duskwood
	[1430] = { EASTERN, { 1431, 1435 } }, -- Deadwind Pass
	[1435] = { EASTERN, { 1430, 1419 } }, -- Swamp of Sorrows
	[1419] = { EASTERN, { 1435 } }, -- Blasted Lands
	[1434] = { EASTERN, { 1431 } }, -- Stranglethorn Vale
}
Zones.MAP = MAP

-- Settings steps for "how far": index into this list (db.zoneRange).
-- -1 any distance, 0 same zone, 1 to 3 zones away, 99 anywhere on the same continent.
Zones.RANGES = { -1, 0, 1, 2, 3, 99 }

local byName -- zone name in the game's language -> map ID

local function Names()
	if byName then
		return byName
	end
	byName = {}
	if type(C_Map) == "table" and type(C_Map.GetMapInfo) == "function" then
		for id in pairs(MAP) do
			local ok, info = pcall(C_Map.GetMapInfo, id)
			if ok and type(info) == "table" and type(info.name) == "string" and not Kit.IsSecret(info.name) then
				byName[info.name:lower()] = id
			end
		end
	end
	return byName
end

-- The map ID of a zone name, or nil when it is not an outdoor zone we know.
function Zones.ByName(name)
	if type(name) ~= "string" or Kit.IsSecret(name) or name == "" then
		return nil
	end
	return Names()[name:lower()]
end

-- The zone the player stands in, or nil (inside a dungeon, or a zone we don't know).
function Zones.Player()
	if type(C_Map) == "table" and type(C_Map.GetBestMapForUnit) == "function" then
		local ok, id = pcall(C_Map.GetBestMapForUnit, "player")
		local guard = 0
		while ok and type(id) == "number" and guard < 6 do
			if MAP[id] then
				return id
			end
			local fine, info = pcall(C_Map.GetMapInfo, id)
			id = fine and type(info) == "table" and info.parentMapID or nil
			guard = guard + 1
		end
	end
	if type(GetRealZoneText) == "function" then
		local ok, name = pcall(GetRealZoneText)
		return ok and Zones.ByName(name) or nil
	end
	return nil
end

-- Steps from one zone to the other: 0 the same zone, 1 a neighbour, ... math.huge on another
-- continent, nil when either is unknown.
function Zones.Steps(from, to)
	if not MAP[from] or not MAP[to] then
		return nil
	end
	if from == to then
		return 0
	end
	if MAP[from][1] ~= MAP[to][1] then
		return math.huge
	end
	local seen, queue, head = { [from] = 0 }, { from }, 1
	while queue[head] do
		local at = queue[head]
		head = head + 1
		for _, n in ipairs(MAP[at][2]) do
			if seen[n] == nil then
				seen[n] = seen[at] + 1
				if n == to then
					return seen[n]
				end
				queue[#queue + 1] = n
			end
		end
	end
	return math.huge
end

-- True when a player standing in areaName is further away than the chosen range allows.
-- Unknown zones (dungeons, cities we don't list, the player inside an instance) never hide.
function Zones.TooFar(areaName, range, here)
	if type(range) ~= "number" or range < 0 then
		return false
	end
	local there = Zones.ByName(areaName)
	here = here or Zones.Player()
	local steps = there and here and Zones.Steps(here, there)
	if not steps then
		return false
	end
	if range >= 99 then
		return steps == math.huge
	end
	return steps > range
end
