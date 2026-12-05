---------------------------------------------------------------------------------------------
--  Maps: where things are. Which database zone the player stands in, the world map of a
--  zone, the spawn points of a creature (from creature notes, from Questie or its database
--  when one is installed, or from the PetAtlas_Spawns addon), pins on the world map and
--  TomTom waypoints.
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...
local L = LibStub("AceLocale-3.0"):GetLocale(private.ADDON_NAME)

--- @class PetAtlasMaps
local Maps = {}
private.Maps = Maps

--- @class PetAtlasSpawn
--- @field map number uiMapID
--- @field x number 0 to 100
--- @field y number 0 to 100

-- Most pins put on the map for one creature: a common beast has hundreds of spawn points
local MAX_PINS = 80
local PIN_SIZE = 14

local mapByName, zoneByPlainName
local pins, shownPins, pinned = {}, 0, nil
local hooked = false
local lastPinError
local saidHowToPlace = false
-- The digits of a packed coordinate in PetAtlas_Spawns: the same as in Tools/build_spawns.py
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local digitValue

--- A zone's name without the kind of instance it is: "Zul'Gurub (Raid)" → "zul'gurub"
--- @param zone string
--- @return string
local function plain(zone)
  return string.lower((string.gsub(zone, " %(%a+%)$", "")))
end

--- Reads the client's maps once: the uiMapID of each, by lower-cased name. Zones win over
--- the other kinds of map that share a name with one.
local function readMaps()
  mapByName = {}
  if not (C_Map and C_Map.GetMapChildrenInfo) then
    return
  end
  local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
  for _, root in ipairs({ 946, 947 }) do
    local ok, children = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
    if ok and children then
      for _, info in ipairs(children) do
        local name = info.name and string.lower(info.name)
        if name and (not mapByName[name] or info.mapType == zoneType) then
          mapByName[name] = info.mapID
        end
      end
    end
  end
end

--- The world map of a database zone
--- @param zone string?
--- @return number? uiMapID nil when the client has no map by that name (most instances)
function Maps.ZoneMapID(zone)
  if not zone then
    return nil
  end
  if not mapByName then
    readMaps()
  end
  return mapByName[plain(zone)]
end

--- Which database zone the player is in
--- @return string? zone nil when it's none of them
function Maps.CurrentZone()
  if not zoneByPlainName then
    zoneByPlainName = {}
    for _, zone in ipairs(private.Atlas.data.zones) do
      zoneByPlainName[plain(zone)] = zone
    end
  end
  local names = { GetRealZoneText and GetRealZoneText() or nil, GetZoneText and GetZoneText() or nil }
  for index = 1, 2 do
    local zone = names[index] and zoneByPlainName[string.lower(names[index])]
    if zone then
      return zone
    end
  end
  -- The map the player is on, then the maps it's part of
  local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  for _ = 1, 6 do
    local info = mapID and C_Map.GetMapInfo(mapID)
    if not info then
      break
    end
    local zone = info.name and zoneByPlainName[string.lower(info.name)]
    if zone then
      return zone
    end
    mapID = info.parentMapID
  end
  return nil
end

--- The spawn points of a table of them by area, as Questie keeps them: { [areaID] = { { x, y }, ... } }
--- @param byArea table
--- @param mapOf fun(area: number): number? The uiMapID an area is shown on
--- @return PetAtlasSpawn[]
local function spawnsByArea(byArea, mapOf)
  local spawns = {}
  for area, points in pairs(byArea) do
    local mapID = type(points) == "table" and mapOf(area)
    if type(mapID) == "number" and mapID > 0 then
      for _, point in ipairs(points) do
        local x, y = point[1], point[2]
        -- Questie's -1, -1 is somewhere inside an instance
        if type(x) == "number" and type(y) == "number" and x >= 0 and y >= 0 then
          table.insert(spawns, { map = mapID, x = x, y = y })
        end
      end
    end
  end
  return spawns
end

--- Asks Questie where a creature is
--- @param id number Npc id
--- @return PetAtlasSpawn[]? spawns nil when Questie isn't there, or isn't as expected
local function questieSpawns(id)
  if type(QuestieLoader) ~= "table" or not QuestieLoader.ImportModule then
    return nil
  end
  local okDB, questieDB = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
  local okZones, zoneDB = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
  if not okDB or not okZones or type(questieDB) ~= "table" or type(zoneDB) ~= "table" or not questieDB.QueryNPCSingle then
    return nil
  end
  local ok, byArea = pcall(questieDB.QueryNPCSingle, id, "spawns")
  if not ok or type(byArea) ~= "table" then
    return nil
  end
  return spawnsByArea(byArea, function(area)
    local okMap, mapID = pcall(zoneDB.GetUiMapIdByAreaId, zoneDB, area)
    return okMap and mapID or nil
  end)
end

--- Asks QuestieDB where a creature is: the database Questie reads, which is an addon of its own
--- and can be installed without Questie. It has the spawn points by area, not the map of an
--- area: that's found by the area's name.
--- @param id number Npc id
--- @return PetAtlasSpawn[]? spawns nil when QuestieDB isn't there, or isn't as expected
local function questieDBSpawns(id)
  local npcs = type(LibQuestieDB) == "table" and LibQuestieDB.Npc
  if type(npcs) ~= "table" or type(npcs.spawns) ~= "function" or not (C_Map and C_Map.GetAreaInfo) then
    return nil
  end
  local ok, byArea = pcall(npcs.spawns, id)
  if not ok or type(byArea) ~= "table" then
    return nil
  end
  return spawnsByArea(byArea, function(area)
    local okName, name = pcall(C_Map.GetAreaInfo, area)
    return okName and type(name) == "string" and Maps.ZoneMapID(name) or nil
  end)
end

--- Spawn points of a creature in the PetAtlas_Spawns addon, when it's installed: points copied
--- from Questie's database, kept apart from PetAtlas because they're under Questie's licence.
--- points[<npc id>][<uiMapID>] is four characters a point: x then y, each a number of tenths in
--- two base 64 digits (see Tools/build_spawns.py, which writes them).
--- @param id number Npc id
--- @return PetAtlasSpawn[]
local function packagedSpawns(id)
  local spawns = {}
  local shipped = PetAtlasSpawns
  local byMap = type(shipped) == "table" and shipped.format == 1 and type(shipped.points) == "table" and shipped.points[id]
  if type(byMap) ~= "table" then
    return spawns
  end
  if not digitValue then
    digitValue = {}
    for index = 1, #DIGITS do
      digitValue[string.byte(DIGITS, index)] = index - 1
    end
  end
  -- Map by map in order, so a creature's pins are the same ones every time
  local maps = {}
  for mapID, packed in pairs(byMap) do
    if type(mapID) == "number" and type(packed) == "string" then
      table.insert(maps, mapID)
    end
  end
  table.sort(maps)
  for _, mapID in ipairs(maps) do
    local packed = byMap[mapID]
    for at = 1, #packed - 3, 4 do
      local x1, x2, y1, y2 = string.byte(packed, at, at + 3)
      x1, x2, y1, y2 = digitValue[x1], digitValue[x2], digitValue[y1], digitValue[y2]
      if x1 and x2 and y1 and y2 then
        local x, y = (x1 * 64 + x2) / 10, (y1 * 64 + y2) / 10
        if x <= 100 and y <= 100 then
          table.insert(spawns, { map = mapID, x = x, y = y })
        end
      end
    end
  end
  return spawns
end

--- Whether anything that knows spawn points is installed: Questie, QuestieDB or PetAtlas_Spawns
--- @return boolean
function Maps.HasSpawnSource()
  return type(PetAtlasSpawns) == "table" or type(QuestieLoader) == "table" or type(LibQuestieDB) == "table"
end

--- Where a creature is found: the places its notes name, else what Questie or its database
--- says when one is installed, else the points of PetAtlas_Spawns
--- @param creature PetAtlasCreature
--- @return PetAtlasSpawn[] spawns Empty when nothing says where
--- @return string? source "database", "questie" or "spawns"
function Maps.Spawns(creature)
  local spawns = {}
  local zoneMap = Maps.ZoneMapID(creature.zone)
  if creature.coords and zoneMap and not creature.zones then
    for _, point in ipairs(creature.coords) do
      table.insert(spawns, { map = zoneMap, x = point[1], y = point[2] })
    end
    return spawns, "database"
  end
  if PetAtlas.db.profile.useQuestie then
    spawns = questieSpawns(creature.id) or {}
    if #spawns == 0 then
      spawns = questieDBSpawns(creature.id) or {}
    end
    if #spawns > 0 then
      return spawns, "questie"
    end
  end
  spawns = packagedSpawns(creature.id)
  if #spawns > 0 then
    return spawns, "spawns"
  end
  return spawns, nil
end

--- Whether anything says where a creature is, or at least which map its zone has
--- @param creature PetAtlasCreature
--- @return boolean
function Maps.CanLocate(creature)
  return Maps.ZoneMapID(creature.zone) ~= nil or #Maps.Spawns(creature) > 0
end

--- The map most of a list of spawn points are on
--- @param spawns PetAtlasSpawn[]
--- @param prefer number? A map that wins when it has any
--- @return number? uiMapID
local function busiestMap(spawns, prefer)
  local counts, best = {}, nil
  for _, spawn in ipairs(spawns) do
    counts[spawn.map] = (counts[spawn.map] or 0) + 1
    if not best or counts[spawn.map] > counts[best] then
      best = spawn.map
    end
  end
  if prefer and counts[prefer] then
    return prefer
  end
  return best
end

--- The frame the world map's pins sit on
--- @return Frame?
local function canvas()
  if not WorldMapFrame then
    return nil
  end
  if type(WorldMapFrame.GetCanvas) == "function" then
    local ok, frame = pcall(WorldMapFrame.GetCanvas, WorldMapFrame)
    if ok and frame then
      return frame
    end
  end
  return WorldMapFrame.ScrollContainer and (WorldMapFrame.ScrollContainer.Child or WorldMapFrame.ScrollContainer) or nil
end

--- A frame level above everything else on the map canvas: its art and its own pins sit
--- thousands of levels above the canvas itself, and would cover ours
--- @param parent Frame
--- @return number
local function topLevel(parent)
  local highest = parent:GetFrameLevel()
  for _, child in ipairs({ parent:GetChildren() }) do
    if not child.isPetAtlasPin and child:GetFrameLevel() > highest then
      highest = child:GetFrameLevel()
    end
  end
  return math.min(highest + 10, 9990)
end

--- Shows the pins of the map the world map is on, hides the others, and keeps them on top
local function refreshPins()
  local shown = WorldMapFrame and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  local level = shownPins > 0 and topLevel(pins[1]:GetParent())
  for index = 1, shownPins do
    pins[index]:SetFrameLevel(level)
    pins[index]:SetShown(pins[index].spawn.map == shown)
  end
end

local function hookMap()
  if hooked or not WorldMapFrame then
    return
  end
  hooked = true
  if type(WorldMapFrame.OnMapChanged) == "function" then
    pcall(hooksecurefunc, WorldMapFrame, "OnMapChanged", refreshPins)
  end
  WorldMapFrame:HookScript("OnShow", refreshPins)
end

--- @param index number
--- @param parent Frame
--- @return Button
local function getPin(index, parent)
  local pin = pins[index]
  if pin then
    return pin
  end
  pin = CreateFrame("Button", nil, parent)
  pin.isPetAtlasPin = true
  pin:SetSize(PIN_SIZE, PIN_SIZE)
  pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local border = pin:CreateTexture(nil, "BACKGROUND")
  border:SetPoint("TOPLEFT", -1, 1)
  border:SetPoint("BOTTOMRIGHT", 1, -1)
  border:SetColorTexture(0, 0, 0, 1)
  pin.icon = pin:CreateTexture(nil, "ARTWORK")
  pin.icon:SetAllPoints()
  pin.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  pin:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(pinned.name)
    GameTooltip:AddLine(string.format("%.1f, %.1f", self.spawn.x, self.spawn.y), 1, 1, 1)
    if TomTom and TomTom.AddWaypoint then
      GameTooltip:AddLine(L["pin_hint_waypoint"], 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine(L["pin_hint_clear"], 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  pin:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  pin:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
      Maps.ClearPins()
    else
      Maps.WaypointTo(pinned, self.spawn)
    end
  end)
  pins[index] = pin
  return pin
end

--- Removes the pins from the world map
function Maps.ClearPins()
  for index = 1, shownPins do
    pins[index]:Hide()
  end
  shownPins, pinned = 0, nil
end

--- Pins a creature's spawn points on the world map, in place of what was pinned before
--- @param creature PetAtlasCreature
--- @param spawns PetAtlasSpawn[]
local function setPins(creature, spawns)
  Maps.ClearPins()
  local parent = canvas()
  if not parent or #spawns == 0 then
    return
  end
  hookMap()
  pinned = creature
  local family = private.Atlas.data.families[creature.family]
  -- Too many to show them all: every few, evenly
  local step = math.max(1, math.ceil(#spawns / MAX_PINS))
  local width, height = parent:GetWidth(), parent:GetHeight()
  for index = 1, #spawns, step do
    shownPins = shownPins + 1
    local pin = getPin(shownPins, parent)
    pin.spawn = spawns[index]
    pin.icon:SetTexture(private.constants.ICON_PATH .. family.icon)
    pin:ClearAllPoints()
    pin:SetPoint("CENTER", parent, "TOPLEFT", width * pin.spawn.x / 100, -height * pin.spawn.y / 100)
  end
  refreshPins()
end

--- Opens the world map on a creature's zone, with its spawn points pinned when they're known
--- @param creature PetAtlasCreature
--- @return boolean shown false when the client has no map for it
function Maps.ShowOnMap(creature)
  local spawns, source = Maps.Spawns(creature)
  local mapID = busiestMap(spawns, Maps.ZoneMapID(creature.zone)) or Maps.ZoneMapID(creature.zone)
  if not mapID or not WorldMapFrame then
    PetAtlas:Print(string.format(L["map_none"], creature.name, creature.location))
    return false
  end
  if InCombatLockdown and InCombatLockdown() then
    PetAtlas:Print(L["map_combat"])
    return false
  end
  if not WorldMapFrame:IsShown() then
    if ToggleWorldMap then
      pcall(ToggleWorldMap)
    else
      pcall(ShowUIPanel, WorldMapFrame)
    end
  end
  if WorldMapFrame.Raise then
    WorldMapFrame:Raise()
  end
  if WorldMapFrame.SetMapID then
    pcall(WorldMapFrame.SetMapID, WorldMapFrame, mapID)
  end
  local okPins, pinError = pcall(setPins, creature, spawns)
  lastPinError = not okPins and tostring(pinError) or nil
  if lastPinError then
    PetAtlas:Print("Pins failed: " .. lastPinError:sub(1, 200))
  end
  if #spawns == 0 then
    PetAtlas:Print(string.format(L["map_no_spawns"], creature.name, creature.location))
    -- Said once: what to install to have the places
    if not saidHowToPlace and not Maps.HasSpawnSource() then
      saidHowToPlace = true
      PetAtlas:Print(L["map_spawns_hint"])
    end
  elseif source == "questie" then
    PetAtlas:Print(string.format(L["map_pinned_questie"], creature.name, shownPins))
  elseif source == "spawns" then
    PetAtlas:Print(string.format(L["map_pinned_spawns"], creature.name, shownPins))
  else
    PetAtlas:Print(string.format(L["map_pinned"], creature.name, shownPins))
  end
  return true
end

--- Sets a TomTom waypoint on a spawn point
--- @param creature PetAtlasCreature
--- @param spawn PetAtlasSpawn
--- @return boolean set
function Maps.WaypointTo(creature, spawn)
  if not (TomTom and TomTom.AddWaypoint) then
    return false
  end
  local ok = pcall(TomTom.AddWaypoint, TomTom, spawn.map, spawn.x / 100, spawn.y / 100, {
    title = creature.name .. " (" .. private.utils.levelText(creature.min, creature.max) .. ")",
    from = private.ADDON_NAME,
  })
  return ok
end

--- Sets a TomTom waypoint on the spawn point of a creature nearest to the player: nearest on
--- the player's own map, else the first one known
--- @param creature PetAtlasCreature
--- @return boolean set false when TomTom isn't there or nothing says where the creature is
function Maps.Waypoint(creature)
  if not (TomTom and TomTom.AddWaypoint) then
    PetAtlas:Print(L["waypoint_no_tomtom"])
    return false
  end
  local spawns = Maps.Spawns(creature)
  if #spawns == 0 then
    PetAtlas:Print(string.format(L["map_no_spawns"], creature.name, creature.location))
    return false
  end
  local best = spawns[1]
  local mapID = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local position = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
  if position then
    local px, py = position.x * 100, position.y * 100
    local bestDistance
    for _, spawn in ipairs(spawns) do
      if spawn.map == mapID then
        local distance = (spawn.x - px) ^ 2 + (spawn.y - py) ^ 2
        if not bestDistance or distance < bestDistance then
          best, bestDistance = spawn, distance
        end
      end
    end
  end
  if Maps.WaypointTo(creature, best) then
    PetAtlas:Print(string.format(L["waypoint_set"], creature.name, best.x, best.y))
    return true
  end
  return false
end

--- Where the pins are, for finding why they can't be seen: printed and saved in
--- PetAtlasDB.global.mapDebug (read after a /reload)
function Maps.Debug()
  local function frameInfo(frame)
    if not frame then
      return "nil"
    end
    local left, top = frame:GetLeft(), frame:GetTop()
    return string.format(
      "%s shown=%s visible=%s strata=%s level=%s size=%.1fx%.1f scale=%.3f effScale=%.3f left=%s top=%s alpha=%.2f",
      tostring(frame.GetName and frame:GetName()),
      tostring(frame:IsShown()),
      tostring(frame:IsVisible()),
      tostring(frame:GetFrameStrata()),
      tostring(frame:GetFrameLevel()),
      frame:GetWidth() or -1,
      frame:GetHeight() or -1,
      frame:GetScale() or -1,
      frame:GetEffectiveScale() or -1,
      left and string.format("%.1f", left) or "nil",
      top and string.format("%.1f", top) or "nil",
      frame:GetEffectiveAlpha() or -1
    )
  end
  local lines = {}
  local function add(text)
    table.insert(lines, text)
  end
  add("pinned=" .. tostring(pinned and pinned.name) .. " shownPins=" .. shownPins .. " created=" .. #pins)
  add("lastPinError=" .. tostring(lastPinError))
  add("map shown mapID=" .. tostring(WorldMapFrame and WorldMapFrame:GetMapID()))
  add("WorldMapFrame: " .. frameInfo(WorldMapFrame))
  if WorldMapFrame and WorldMapFrame.ScrollContainer then
    add("ScrollContainer: " .. frameInfo(WorldMapFrame.ScrollContainer))
  end
  local parent = canvas()
  add("canvas: " .. frameInfo(parent) .. " isScrollChild=" .. tostring(WorldMapFrame and WorldMapFrame.ScrollContainer and parent == WorldMapFrame.ScrollContainer.Child))
  if WorldMapFrame and WorldMapFrame.GetCanvasScale then
    add("canvasScale=" .. tostring(WorldMapFrame:GetCanvasScale()))
  end
  for index = 1, math.min(#pins, 8) do
    local pin = pins[index]
    local spawn = pin.spawn
    local x, y = pin:GetCenter()
    add(string.format(
      "pin%d map=%s at %.1f,%.1f center=%s,%s parentIsCanvas=%s tex=%s icon: %s",
      index,
      tostring(spawn and spawn.map),
      spawn and spawn.x or -1,
      spawn and spawn.y or -1,
      x and string.format("%.1f", x) or "nil",
      y and string.format("%.1f", y) or "nil",
      tostring(pin:GetParent() == parent),
      tostring(pin.icon:GetTexture()),
      frameInfo(pin) .. " iconShown=" .. tostring(pin.icon:IsShown())
    ))
  end
  if parent then
    local counts, top = {}, nil
    for _, child in ipairs({ parent:GetChildren() }) do
      local strata = child:GetFrameStrata()
      counts[strata] = (counts[strata] or 0) + 1
      if child:IsVisible() and (not top or child:GetFrameLevel() > top:GetFrameLevel()) then
        top = child
      end
    end
    local text = "canvas children:"
    for strata, count in pairs(counts) do
      text = text .. " " .. strata .. "=" .. count
    end
    add(text)
    add("highest visible child: " .. frameInfo(top))
  end
  add("UIParent effScale=" .. tostring(UIParent:GetEffectiveScale()) .. " screen=" .. tostring(GetScreenWidth()) .. "x" .. tostring(GetScreenHeight()))
  for _, line in ipairs(lines) do
    print("|cffabd473PetAtlas map:|r " .. line)
  end
  PetAtlas.db.global.mapDebug = lines
end
