local _, ns = ...

-- The data is keyed by the English zone names, but the game gives the zone names in its own
-- language. This table gives the English name from the map ID, so the data is found on a client
-- in any language. A map not in the table uses the name the game gives, which is right on an
-- English client. The same file is in Mini Tweaker, Flight Hub and Pet Map.
local ENGLISH_ZONE_NAMES = {
    [1411] = "Durotar", [1412] = "Mulgore", [1413] = "The Barrens", [1414] = "Kalimdor",
    [1415] = "Eastern Kingdoms", [1416] = "Alterac Mountains", [1417] = "Arathi Highlands",
    [1418] = "Badlands", [1419] = "Blasted Lands", [1420] = "Tirisfal Glades",
    [1421] = "Silverpine Forest", [1422] = "Western Plaguelands", [1423] = "Eastern Plaguelands",
    [1424] = "Hillsbrad Foothills", [1425] = "The Hinterlands", [1426] = "Dun Morogh",
    [1427] = "Searing Gorge", [1428] = "Burning Steppes", [1429] = "Elwynn Forest",
    [1430] = "Deadwind Pass", [1431] = "Duskwood", [1432] = "Loch Modan",
    [1433] = "Redridge Mountains", [1434] = "Stranglethorn Vale", [1435] = "Swamp of Sorrows",
    [1436] = "Westfall", [1437] = "Wetlands", [1438] = "Teldrassil", [1439] = "Darkshore",
    [1440] = "Ashenvale", [1441] = "Thousand Needles", [1442] = "Stonetalon Mountains",
    [1443] = "Desolace", [1444] = "Feralas", [1445] = "Dustwallow Marsh", [1446] = "Tanaris",
    [1447] = "Azshara", [1448] = "Felwood", [1449] = "Un'Goro Crater", [1450] = "Moonglade",
    [1451] = "Silithus", [1452] = "Winterspring", [1453] = "Stormwind City", [1454] = "Orgrimmar",
    [1455] = "Ironforge", [1456] = "Thunder Bluff", [1457] = "Darnassus", [1458] = "Undercity",
    [1459] = "Alterac Valley", [1460] = "Warsong Gulch", [1461] = "Arathi Basin",
    -- WoW Forever's own maps.
    [2482] = "Mount Hyjal", [2521] = "Zephras Isle", [2524] = "Darkspear Islands",
    [2548] = "Riverglades", [2652] = "Shen'dralas",
}

-- The English name of the zone a map shows, or nil when the game does not know the map.
function ns.EnglishZoneName(mapID)
    local english = mapID and ENGLISH_ZONE_NAMES[mapID]
    if english then
        return english
    end
    local info = mapID and C_Map.GetMapInfo(mapID)
    return info and info.name
end

-- The map ID of each English zone name in the table, made when first needed.
local mapIDsByEnglishName

-- The name the game gives a zone in its own language, from its English name in the data.
-- A zone not in the table keeps the English name.
function ns.LocalZoneName(englishName)
    if not mapIDsByEnglishName then
        mapIDsByEnglishName = {}
        for mapID, name in pairs(ENGLISH_ZONE_NAMES) do
            mapIDsByEnglishName[name] = mapID
        end
    end
    local mapID = englishName and mapIDsByEnglishName[englishName]
    local info = mapID and C_Map.GetMapInfo(mapID)
    return info and info.name or englishName
end
