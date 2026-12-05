-- The window, the tooltips, the map: the whole addon driven as a player would
local suite, T, Fake = ...
local Tests = suite("Window")

--- The look cards on screen
local function cards()
  return Fake.Visible("Button", function(frame)
    return frame.model ~= nil and frame.family ~= nil
  end)
end

--- The rows on screen whose name has a text in it
local function rows(text)
  return Fake.Visible("Button", function(frame)
    return frame.selected ~= nil and frame.name ~= nil and frame.model == nil and frame.name.text:find(text, 1, true) ~= nil
  end)
end

--- The text of the first visible font string, among a frame's fields, that has a text in it
local function shownText(part)
  for _, frame in ipairs(Fake.frames) do
    if frame:IsVisible() then
      for _, field in pairs(frame) do
        if type(field) == "table" and field.kind == "FontString" and field.shown and field.text:find(part, 1, true) then
          return field.text
        end
      end
    end
  end
  return nil
end

local function open(private, command)
  PetAtlas:HandleSlashCommand(command or "")
  Fake.Update(0.05, 20)
  return private.PetsTab
end

function Tests.OpensOnAGridOfLooks()
  local private = T.start()
  open(private)
  T.truthy(PetAtlasFrame:IsShown(), "window")
  T.equal(12, #cards(), "cards")
  T.truthy(shownText("Page 1 of 14"), "pages")
  T.truthy(shownText("159 looks, 661 creatures"), "total")
  -- Every card asked for its model, and the display ids the client answered are kept
  for _, card in ipairs(cards()) do
    T.truthy(card.model:GetModelFileID(), "model of " .. card.name.text)
    T.falsy(card.placeholder.shown, "placeholder of " .. card.name.text)
  end
  T.equal(101512, PetAtlas.db.global.displayIDs[1512], "display id kept")
  -- The first look is selected, with its creatures listed
  T.truthy(shownText("Brown Bat"), "selected look")
  T.equal(1, #rows("Duskbat") > 0 and 1 or 0, "creature rows")
  PetAtlas:HandleSlashCommand("")
  T.falsy(PetAtlasFrame:IsShown(), "closed again")
end

function Tests.KnownDisplayIdsNeedNoAsking()
  local private = T.start()
  open(private)
  local asked = Fake.modelRequests
  T.truthy(asked >= 12, "asked the server")
  PetAtlasFrame:Hide()
  open(private)
  T.equal(asked, Fake.modelRequests, "not asked again")
  T.truthy(cards()[1].model:GetModelFileID(), "model is back")
end

function Tests.ACreatureTheClientHasNotMetIsAskedForAgain()
  local private = T.start()
  Fake.unmet = { [1512] = true }
  open(private)
  local first = cards()[1]
  T.truthy(first.placeholder.shown, "nothing at the first asking")
  T.falsy(cards()[2].placeholder.shown, "the others load at once")
  Fake.Update(0.5, 6)
  T.falsy(first.placeholder.shown, "there after asking again")
  T.equal(101512, first.model:GetDisplayInfo(), "its own model")
  T.equal(101512, PetAtlas.db.global.displayIDs[1512], "kept")
end

function Tests.AnotherCreatureOfTheLookStandsIn()
  local private = T.start()
  -- The server never says what a Duskbat looks like: a Mangy Duskbat has the same look
  Fake.noModel = { [1512] = true }
  open(private)
  Fake.Update(0.5, 20)
  local first = cards()[1]
  T.falsy(first.placeholder.shown, "a model is shown")
  T.equal(101513, first.model:GetDisplayInfo(), "the Mangy Duskbat's")
  T.equal(nil, PetAtlas.db.global.displayIDs[1512], "not kept as the Duskbat's")
  -- The next time, the card shows the stand-in at once rather than wait for the Duskbat again
  PetAtlasFrame:Hide()
  PetAtlas:HandleSlashCommand("")
  Fake.Update(0.05, 3)
  T.equal(101513, cards()[1].model:GetDisplayInfo(), "at once")
end

function Tests.AModelThatNeverComesKeepsItsIcon()
  local private = T.start()
  Fake.noModel = {}
  for _, id in ipairs(private.Atlas.CreaturesOfLook("batskinbrown")) do
    Fake.noModel[id] = true
  end
  open(private)
  Fake.Update(0.5, 80)
  local first = cards()[1]
  T.truthy(first.placeholder.shown, "placeholder stays")
  T.equal(nil, first.model:GetModelFileID(), "no model")
  T.falsy(cards()[2].placeholder.shown, "the others load")
  -- And it's done asking
  local asked = Fake.modelRequests
  Fake.Update(0.5, 20)
  T.equal(asked, Fake.modelRequests, "gives up")
end

function Tests.FamilyCountsFollowTheFilters()
  local private = T.start()
  open(private)
  local function count(family)
    return rows(family)[1].count.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  end
  T.equal("13", count("Bears"), "all the bears")
  T.equal("159", count("All families"), "all the looks")
  local search = Fake.Visible("EditBox")[1]
  search:Type("lupos")
  T.equal("1", count("Wolves"), "one wolf")
  T.equal("", count("Bears"), "no bear")
  T.equal("1", count("All families"))
  -- A family that has nothing under the filters says where there is something
  rows("Bears")[1]:Click()
  T.equal(0, #cards(), "no bear is called Lupos")
  T.truthy(shownText("No Bears match these filters"), "says so")
  T.equal("1", count("Wolves"), "the wolf is still counted")
  rows("Wolves")[1]:Click()
  T.equal(1, #cards(), "there it is")
  search:Type("no such beast")
  T.truthy(shownText("No pet matches these filters."), "nothing anywhere")
end

function Tests.PagingAndSelecting()
  local private = T.start()
  open(private)
  Fake.ButtonNamed(">"):Click()
  T.truthy(shownText("Page 2 of 14"), "next page")
  local card = cards()[3]
  card:Click()
  T.truthy(card.border.shown, "card is marked")
  T.truthy(shownText(private.data.looks[card.result.look].name), "its look is shown")
  Fake.ButtonNamed("<"):Click()
  T.truthy(shownText("Page 1 of 14"), "back")
  T.falsy(Fake.ButtonNamed("<"):IsEnabled(), "no page before the first")
  -- The wheel pages too
  local grid = cards()[1]:GetParent()
  Fake.Fire(grid, "OnMouseWheel", -1)
  T.truthy(shownText("Page 2 of 14"), "wheel")
end

function Tests.FiltersNarrowTheGrid()
  local private = T.start()
  open(private)
  rows("Wolves")[1]:Click()
  for _, card in ipairs(cards()) do
    T.equal("wolf", private.data.looks[card.result.look].family, "family filter")
  end
  -- Typing searches
  local search = Fake.Visible("EditBox")[1]
  search:Type("lupos")
  T.equal(1, #cards(), "search")
  T.truthy(shownText("1 looks, 1 creatures"), "total")
  search:Type("no such beast")
  T.equal(0, #cards(), "nothing found")
  T.truthy(shownText("No pet matches"), "says so")
  Fake.ButtonNamed("Reset"):Click()
  T.equal(12, #cards(), "reset")
  T.equal("", search:GetText(), "search emptied")
end

function Tests.PickersChooseFromAList()
  local private = T.start()
  open(private)
  local zone = Fake.Visible("Button", function(frame)
    return frame.onSelect ~= nil and frame.label.text == "Any zone"
  end)[1]
  zone:Click()
  local function choices(text)
    return Fake.Visible("Button", function(frame)
      return frame.text ~= nil and frame.text.kind == "FontString" and (not text or frame.text.text == text)
    end)
  end
  T.equal(16, #choices(), "the list is open")
  -- Tirisfal Glades is far down a list of some sixty zones: the wheel gets there
  local list = choices()[1]:GetParent()
  for _ = 1, 40 do
    if choices("Tirisfal Glades")[1] then
      break
    end
    Fake.Fire(list, "OnMouseWheel", -1)
  end
  local choice = choices("Tirisfal Glades")[1]
  T.truthy(choice, "scrolled to")
  choice:Click()
  T.equal("Tirisfal Glades", zone.label.text, "picker shows the choice")
  T.equal(0, #choices(), "the list closed")
  -- Opened again, it's scrolled to what's chosen; a click elsewhere closes it
  zone:Click()
  T.truthy(choices("Tirisfal Glades")[1], "opens on the choice")
  Fake.Visible("Button", function(frame)
    return frame.parent == UIParent and frame.label.text == "" and frame.onSelect == nil and frame.width == 0
  end)[1]:Click()
  T.equal(0, #choices(), "closed by a click elsewhere")
  for _, card in ipairs(cards()) do
    for _, id in ipairs(card.result.creatures) do
      T.equal("Tirisfal Glades", private.Atlas.GetCreature(id).zone, "zone filter")
    end
  end
  -- An ability, then one of its ranks
  local ability = Fake.Visible("Button", function(frame)
    return frame.onSelect ~= nil and frame.label.text == "Teaches anything"
  end)[1]
  ability.onSelect("cower")
  local rank = Fake.Visible("Button", function(frame)
    return frame.onSelect ~= nil and frame.label.text == "Any rank"
  end)[1]
  T.truthy(rank:IsEnabled(), "rank can be chosen")
  rank:Click()
  T.truthy(Fake.Visible("Button", function(frame)
    return frame.text ~= nil and frame.text.kind == "FontString" and frame.text.text:find("Rank 1", 1, true) ~= nil
  end)[1], "ranks listed")
end

function Tests.CheckBoxesFilter()
  local private = T.start({ class = "HUNTER", level = 10, zone = "Tirisfal Glades" })
  open(private)
  local function check(label)
    return Fake.Visible("CheckButton", function(frame)
      return frame.Text and frame.Text.text == label
    end)[1]
  end
  check("I can tame"):Click()
  for _, card in ipairs(cards()) do
    for _, id in ipairs(card.result.creatures) do
      T.truthy(private.Atlas.GetCreature(id).min <= 10, "can tame")
    end
  end
  check("I can tame"):Click()
  check("Rare"):Click()
  check("Outdoors"):Click()
  for _, card in ipairs(cards()) do
    for _, id in ipairs(card.result.creatures) do
      local creature = private.Atlas.GetCreature(id)
      T.truthy(creature.rare and not creature.instance, "outdoor rare")
    end
  end
  Fake.ButtonNamed("Reset"):Click()
  check("Wishlist"):Click()
  T.equal(0, #cards(), "empty wishlist")
  check("Wishlist"):Click()
  -- Starring the selected creature puts it on the wishlist
  local star = Fake.Visible("Button", function(frame)
    return frame.SetOn ~= nil and frame.icon.texture == "Interface\\Icons\\INV_Misc_Note_01"
  end)[1]
  star:Click()
  T.truthy(PetAtlas.db.char.wishlist[1512], "starred")
  check("Wishlist"):Click()
  T.equal(1, #cards(), "wishlist of one")
  check("New ranks"):Click()
  T.equal(0, #cards(), "a Duskbat teaches nothing")
end

function Tests.HereShowsTheZone()
  local private = T.start()
  open(private, "here")
  T.truthy(shownText("Tirisfal Glades"), "zone picker")
  for _, card in ipairs(cards()) do
    for _, id in ipairs(card.result.creatures) do
      T.equal("Tirisfal Glades", private.Atlas.GetCreature(id).zone)
    end
  end
  Fake.player.zone = "Somewhere Else"
  rawset(_G, "C_Map", nil)
  T.equal(nil, private.Maps.CurrentZone(), "a zone with nothing in it")
  PetAtlas:HandleSlashCommand("here")
  T.contains(Fake.printed[#Fake.printed], "Nothing is known", "says so")
end

function Tests.SlashCommandSearches()
  local private = T.start()
  open(private, "cat 1.3 stranglethorn")
  T.truthy(#cards() > 0, "found")
  for _, card in ipairs(cards()) do
    for _, id in ipairs(card.result.creatures) do
      local creature = private.Atlas.GetCreature(id)
      T.equal("cat", creature.family)
      T.equal(1.3, creature.speed)
      T.equal("Stranglethorn Vale", creature.zone)
    end
  end
  PetAtlas:HandleSlashCommand("help")
  PetAtlas:HandleSlashCommand("options")
  T.equal(42, Fake.openedOptions, "options opened")
end

function Tests.AbilitiesTabAndKnownRanks()
  local private = T.start()
  open(private, "abilities")
  T.truthy(shownText("Learned by"), "abilities tab")
  rows("Bite")[1]:Click()
  T.truthy(shownText("Bite 1"), "first rank selected")
  -- Ticking a rank as known
  local known = Fake.Visible("CheckButton")[1]
  known:Click()
  T.truthy(private.Hunter.Knows("bite", 1), "ticked")
  T.truthy(shownText("1 ability ranks known") == nil, "status waits for a refresh")
  known:Click()
  T.falsy(private.Hunter.Knows("bite", 1), "unticked")
  -- A teacher leads to the Pets tab, on that creature
  local teacher = Fake.Visible("Button", function(frame)
    return frame.place ~= nil and frame.family ~= nil and frame.level ~= nil and frame.model == nil
  end)[1]
  local id = teacher.item
  teacher:Click()
  Fake.Update(0.05, 5)
  T.truthy(#cards() > 0, "pets tab")
  T.truthy(shownText(private.Atlas.GetCreature(id).name), "creature shown")
  -- And the button to browse a rank's teachers
  PetAtlas:HandleSlashCommand("abilities")
  Fake.ButtonNamed("Browse these pets"):Click()
  for _, card in ipairs(cards()) do
    for _, creature in ipairs(card.result.creatures) do
      T.truthy(private.Atlas.Teaches(private.Atlas.GetCreature(creature), "bite", 1), "teaches Bite 1")
    end
  end
  -- An ability icon of a family opens it in the Abilities tab
  local icon = Fake.Visible("Button", function(frame)
    return frame.key ~= nil and frame.SetOn ~= nil
  end)[1]
  icon:Click()
  T.truthy(shownText("Learned by"), "back on abilities")
end

function Tests.BeastTrainingIsRead()
  local private = T.start()
  T.falsy(private.Hunter.HasRecords(), "nothing known at first")
  T.falsy(private.Hunter.IsNew("bite", 3), "so nothing is called new")
  Fake.crafts = {
    { "Bite", "Rank 1", "used" },
    { "Bite", "Rank 2", "used" },
    { "Growl", "Rank 1", "used" },
    { "Great Stamina", "", "used" },
    { "Not an ability", "Rank 9", "used" },
  }
  PetAtlas.events.CRAFT_SHOW()
  T.truthy(private.Hunter.Knows("bite", 2), "Bite 2")
  T.truthy(private.Hunter.Knows("greatstamina", 1), "a rank without a number is the first")
  T.equal(2, private.Hunter.HighestKnown("bite"))
  T.truthy(private.Hunter.IsNew("bite", 3), "Bite 3 is new now")
  T.contains(Fake.printed[#Fake.printed], "4 ability ranks", "said once")
  local said = #Fake.printed
  PetAtlas.events.CRAFT_UPDATE()
  T.equal(said, #Fake.printed, "not said again")
  -- Enchanting is a craft window too: nothing in it is an ability
  Fake.crafts = { { "Enchant Bracer - Minor Health", "", "optimal" } }
  T.equal(nil, private.Hunter.ScanBeastTraining(), "enchanting isn't read")
  private.Hunter.ResetKnown()
  T.falsy(private.Hunter.HasRecords(), "forgotten")
end

function Tests.TooltipOfABeast()
  local private = T.start()
  private.Hunter.SetKnown("bite", 1, true)
  Fake.unit = { name = "Greater Duskbat", guid = "Creature-0-4372-0-41-1553-00004B2A31", level = 6 }
  GameTooltip.lines = {}
  Fake.Fire(GameTooltip, "OnTooltipSetUnit")
  local text = table.concat(GameTooltip.lines, "\n")
  T.contains(text, "Bat", "family")
  T.contains(text, "Tameable", "tameable")
  T.contains(text, "Brown Bat", "look")
  T.contains(text, "Attack speed 2.0", "speed")
  T.contains(text, "Cower 1", "teaches")
  T.contains(text, "New", "new rank")
  -- Too high for a level 30 hunter
  Fake.unit = { name = "Bloodseeker Bat", guid = "Creature-0-1-309-1-11368-0000000001", level = 60 }
  GameTooltip.lines = {}
  Fake.Fire(GameTooltip, "OnTooltipSetUnit")
  T.contains(table.concat(GameTooltip.lines, "\n"), "Too high level")
  -- Not a beast PetAtlas knows, a player, tooltips off: nothing is added
  for _, guid in ipairs({ "Creature-0-1-0-1-999999-0000000001", "Player-1-00000001", "GameObject-0-1-0-1-1553-01" }) do
    Fake.unit = { name = "Other", guid = guid, level = 5 }
    GameTooltip.lines = {}
    Fake.Fire(GameTooltip, "OnTooltipSetUnit")
    T.equal(0, #GameTooltip.lines, guid)
  end
  PetAtlas.db.profile.tooltip = false
  Fake.unit = { name = "Greater Duskbat", guid = "Creature-0-4372-0-41-1553-00004B2A31", level = 6 }
  Fake.Fire(GameTooltip, "OnTooltipSetUnit")
  T.equal(0, #GameTooltip.lines, "tooltips off")
end

function Tests.MapPinsAndWaypoints()
  local private = T.start()
  local plaguebat = private.Atlas.GetCreature(272342)
  T.truthy(private.Maps.ShowOnMap(plaguebat), "shown on the map")
  T.truthy(WorldMapFrame:IsShown(), "map open")
  T.equal(1423, WorldMapFrame:GetMapID(), "on Eastern Plaguelands")
  local function pins()
    return Fake.Visible("Button", function(frame)
      return frame.spawn ~= nil
    end)
  end
  T.equal(5, #pins(), "one pin a place in the notes")
  T.truthy(pins()[1]:GetFrameLevel() > 2920, "above the map's art")
  T.contains(Fake.printed[#Fake.printed], "5 places", "says so")
  -- Pins are of their map only
  WorldMapFrame:SetMapID(1420)
  T.equal(0, #pins(), "none on another map")
  WorldMapFrame:SetMapID(1423)
  T.equal(5, #pins(), "back")
  -- Without TomTom a waypoint is refused; with it, it's set on the place
  T.falsy(private.Maps.Waypoint(plaguebat), "no TomTom")
  rawset(_G, "TomTom", {
    AddWaypoint = function(_, map, x, y, options)
      table.insert(Fake.waypoints, { map = map, x = x, y = y, title = options.title })
    end,
  })
  T.truthy(private.Maps.Waypoint(plaguebat), "waypoint")
  T.equal(1423, Fake.waypoints[1].map)
  T.contains(Fake.waypoints[1].title, "Gargantuan Plaguebat")
  pins()[2]:Click("LeftButton")
  T.equal(2, #Fake.waypoints, "a pin sets one too")
  Fake.Fire(pins()[1], "OnEnter")
  pins()[1]:Click("RightButton")
  T.equal(0, #pins(), "cleared")
  -- A creature nothing places exactly: the map opens on its zone, without pins
  local duskbat = private.Atlas.GetCreature(1512)
  T.truthy(private.Maps.ShowOnMap(duskbat), "zone shown")
  T.equal(1420, WorldMapFrame:GetMapID(), "the zone's own map, not the cave of the same name")
  T.equal(0, #pins())
  -- One in a dungeon has no world map
  T.falsy(private.Maps.ShowOnMap(private.Atlas.GetCreature(11368)), "no map for Zul'Gurub")
  Fake.player.combat = true
  T.falsy(private.Maps.ShowOnMap(duskbat), "not in combat")
end

function Tests.QuestieSaysWhereWhenItIsThere()
  local private = T.start()
  local modules = {
    QuestieDB = {
      QueryNPCSingle = function(id, field)
        T.equal("spawns", field)
        if id == 1512 then
          return { [85] = { { 30.5, 60.1 }, { 32, 61 }, { -1, -1 } }, [9999] = { { 1, 1 } } }
        end
      end,
    },
    ZoneDB = {
      GetUiMapIdByAreaId = function(_, area)
        return ({ [85] = 1420 })[area]
      end,
    },
  }
  rawset(_G, "QuestieLoader", {
    ImportModule = function(_, name)
      return modules[name]
    end,
  })
  local duskbat = private.Atlas.GetCreature(1512)
  local spawns, source = private.Maps.Spawns(duskbat)
  T.equal(2, #spawns, "two real places")
  T.equal("questie", source)
  T.truthy(private.Maps.ShowOnMap(duskbat))
  T.contains(Fake.printed[#Fake.printed], "Questie", "says where from")
  PetAtlas.db.profile.useQuestie = false
  T.equal(0, #private.Maps.Spawns(duskbat), "not asked when turned off")
  -- A Questie that isn't what's expected is no reason to fail
  PetAtlas.db.profile.useQuestie = true
  rawset(_G, "QuestieLoader", { ImportModule = function()
    error("not loaded yet")
  end })
  T.equal(0, #private.Maps.Spawns(duskbat), "a broken Questie")
end

function Tests.QuestieDBOnItsOwnSaysWhere()
  local private = T.start()
  rawset(_G, "LibQuestieDB", {
    Npc = {
      spawns = function(id)
        if id == 1512 then
          -- Tirisfal Glades, a point inside an instance, and an area the client has no map of
          return { [85] = { { 30.5, 60.1 }, { 32, 61 } }, [209] = { { -1, -1 } }, [9999] = { { 1, 1 } } }
        end
      end,
    },
  })
  C_Map.GetAreaInfo = function(area)
    return ({ [85] = "Tirisfal Glades", [209] = "Shadowfang Keep" })[area]
  end
  local duskbat = private.Atlas.GetCreature(1512)
  local spawns, source = private.Maps.Spawns(duskbat)
  T.equal(2, #spawns, "two real places")
  T.equal(1420, spawns[1].map, "the zone's map, found by the area's name")
  T.equal("questie", source)
  PetAtlas.db.profile.useQuestie = false
  T.equal(0, #private.Maps.Spawns(duskbat), "not asked when turned off")
  PetAtlas.db.profile.useQuestie = true
  rawset(_G, "LibQuestieDB", { Npc = { spawns = function()
    error("not ready")
  end } })
  T.equal(0, #private.Maps.Spawns(duskbat), "a broken QuestieDB")
  rawset(_G, "LibQuestieDB", { Npc = {} })
  T.equal(0, #private.Maps.Spawns(duskbat), "a QuestieDB of another shape")
end

function Tests.SpawnsAddonSaysWhereWithoutQuestie()
  local private = T.start()
  local duskbat = private.Atlas.GetCreature(1512)
  T.truthy(private.Maps.ShowOnMap(duskbat))
  T.contains(Fake.printed[#Fake.printed], "PetAtlas_Spawns", "says what would place it")
  local said = #Fake.printed
  T.truthy(private.Maps.ShowOnMap(duskbat))
  T.equal(said + 1, #Fake.printed, "said once")
  -- 30.5, 60.1 and 100, 0 in Tirisfal Glades, 32, 61 in Eastern Plaguelands; then things that aren't points
  rawset(_G, "PetAtlasSpawns", {
    format = 1,
    points = { [1512] = { [1423] = "509X", [1420] = "4n9PFe00", bad = "4n9P", [1500] = 12 }, [272342] = { [1420] = "4n9P" } },
  })
  local spawns, source = private.Maps.Spawns(duskbat)
  T.equal("spawns", source)
  T.equal(3, #spawns)
  T.equal(1420, spawns[1].map, "maps in order")
  T.equal(30.5, spawns[1].x)
  T.equal(60.1, spawns[1].y)
  T.equal(100, spawns[2].x)
  T.equal(0, spawns[2].y)
  T.equal(1423, spawns[3].map)
  T.equal(32, spawns[3].x)
  T.truthy(private.Maps.ShowOnMap(duskbat))
  T.equal(1420, WorldMapFrame:GetMapID(), "on its zone")
  T.contains(Fake.printed[#Fake.printed], "3 places", "the pins of both maps")
  T.contains(Fake.printed[#Fake.printed], "PetAtlas_Spawns", "says where from")
  -- Places named in the notes are still the ones believed
  local _, noted = private.Maps.Spawns(private.Atlas.GetCreature(272342))
  T.equal("database", noted)
  -- An installed Questie is asked first, unless that's turned off
  rawset(_G, "LibQuestieDB", { Npc = { spawns = function()
    return { [85] = { { 10, 10 } } }
  end } })
  C_Map.GetAreaInfo = function()
    return "Tirisfal Glades"
  end
  spawns, source = private.Maps.Spawns(duskbat)
  T.equal("questie", source)
  T.equal(1, #spawns)
  PetAtlas.db.profile.useQuestie = false
  spawns, source = private.Maps.Spawns(duskbat)
  T.equal("spawns", source)
  T.equal(3, #spawns)
  -- Damaged or of a later format: nothing, not an error
  rawset(_G, "PetAtlasSpawns", { format = 1, points = { [1512] = { [1420] = "4n9P!!!!4n9" } } })
  T.equal(1, #private.Maps.Spawns(duskbat), "only what reads as a point")
  rawset(_G, "PetAtlasSpawns", { format = 2, points = { [1512] = { [1420] = "4n9P" } } })
  T.equal(0, #private.Maps.Spawns(duskbat), "a format this version doesn't read")
end

function Tests.ShippedSpawnsRead()
  local private = T.start()
  assert(loadfile(T.root .. "/PetAtlas_Spawns/Spawns.lua"))()
  PetAtlas.db.profile.useQuestie = false
  T.equal(1, PetAtlasSpawns.format)
  T.contains(PetAtlasSpawns.source, "QuestieDB")
  local creatures, points = 0, 0
  for id, byMap in pairs(PetAtlasSpawns.points) do
    local creature = private.Atlas.GetCreature(id)
    T.truthy(creature, "creature " .. id .. " is in the database")
    local length = 0
    for _, packed in pairs(byMap) do
      T.equal(0, #packed % 4, "whole points for " .. id)
      length = length + #packed / 4
    end
    T.truthy(length > 0 and length <= 80, "1 to 80 points for " .. id)
    creatures, points = creatures + 1, points + length
  end
  T.truthy(creatures > 500, "most creatures are placed")
  -- Every packed point reads back
  local read = 0
  for id in pairs(PetAtlasSpawns.points) do
    -- Without the places its notes name, which would be believed first
    local spawns = private.Maps.Spawns(setmetatable({ coords = false }, { __index = private.Atlas.GetCreature(id) }))
    read = read + #spawns
  end
  T.equal(points, read, "every point reads back")
  -- Forest Spiders are in Elwynn Forest, all over its middle
  local spiders, source = private.Maps.Spawns(private.Atlas.GetCreature(30))
  T.equal("spawns", source)
  T.truthy(#spiders >= 10, "Forest Spiders")
  for _, spawn in ipairs(spiders) do
    T.equal(1429, spawn.map)
    T.truthy(spawn.x > 15 and spawn.x < 95 and spawn.y > 30 and spawn.y < 95, "inside Elwynn Forest")
  end
end

function Tests.MinimapButton()
  local private = T.start()
  private.Hunter.SetKnown("bite", 1, true)
  local tooltip = Fake.CreateFrame("GameTooltip")
  tooltip:SetOwner(UIParent)
  Fake.launcher.OnTooltipShow(tooltip)
  local text = table.concat(tooltip.lines, "\n")
  T.contains(text, "tameable creatures in Tirisfal Glades")
  T.contains(text, "ability ranks to learn here")
  Fake.launcher.OnClick(nil, "LeftButton")
  T.truthy(PetAtlasFrame:IsShown(), "left click opens")
  Fake.launcher.OnClick(nil, "RightButton")
  T.equal(42, Fake.openedOptions, "right click opens the options")
end

function Tests.OptionsReadAndWrite()
  local private = T.start()
  open(private)
  local function walk(options)
    for _, option in pairs(options.args or {}) do
      if option.type == "group" then
        walk(option)
      elseif option.get then
        local value = option.get()
        option.set(nil, value)
        T.truthy(option.name and option.name ~= "", "name")
      elseif option.func then
        option.func()
      end
      if type(option.disabled) == "function" then
        option.disabled()
      end
    end
  end
  walk(Fake.options.PetAtlas)
  PetAtlas.db.profile.showMinimap = false
  PetAtlas:RefreshMinimapIcon()
  PetAtlas:RefreshProfile()
end

function Tests.NotAHunter()
  local private = T.start({ class = "MAGE", level = 12, zone = "Tirisfal Glades" })
  open(private)
  T.truthy(shownText("isn't a hunter"), "says so")
  T.equal(12, #cards())
  PetAtlas:HandleSlashCommand("abilities")
  T.equal(0, #Fake.Visible("CheckButton"), "no ranks to tick")
  Fake.unit = { name = "Greater Duskbat", guid = "Creature-0-4372-0-41-1553-00004B2A31", level = 6 }
  GameTooltip.lines = {}
  Fake.Fire(GameTooltip, "OnTooltipSetUnit")
  T.truthy(#GameTooltip.lines > 0, "tooltips still say what a beast is")
  PetAtlas.db.profile.tooltipOnlyHunter = true
  GameTooltip.lines = {}
  Fake.Fire(GameTooltip, "OnTooltipSetUnit")
  T.equal(0, #GameTooltip.lines, "unless asked not to")
end

--- A beast's tooltip, as PetAtlas leaves it
local function duskbatTooltip()
  Fake.unit = { name = "Greater Duskbat", guid = "Creature-0-4372-0-41-1553-00004B2A31", level = 6 }
  GameTooltip.lines = {}
  Fake.Fire(GameTooltip, "OnTooltipSetUnit")
  return #GameTooltip.lines
end

function Tests.ForHuntersOnlyAsleepFromLogin()
  Fake.Install({ class = "MAGE", level = 12, zone = "Tirisfal Glades" })
  local private = Fake.LoadAddon(T.root)
  private.default_settings.profile.onlyHunters = true
  PetAtlas:OnInitialize()
  T.equal(nil, Fake.launcher, "no launcher")
  T.falsy(Fake.minimapButton, "minimap button")
  T.equal(0, duskbatTooltip(), "nothing in tooltips")
  for _, command in ipairs({ "", "here", "abilities", "wolf" }) do
    local said = #Fake.printed
    open(private, command)
    T.equal(nil, PetAtlasFrame, "/pets " .. command .. " opens nothing")
    T.equal(said + 1, #Fake.printed, "/pets " .. command .. " says why")
    T.contains(Fake.printed[#Fake.printed], "aren't hunters")
  end
  local options = Fake.options.PetAtlas.args
  T.truthy(options.open.disabled(), "the options' button to open the window is off")
  open(private, "options")
  T.equal(42, Fake.openedOptions, "the options still open")

  -- Woken up from the options
  options.onlyHunters.set(nil, false)
  T.truthy(Fake.launcher, "launcher")
  T.truthy(Fake.minimapButton, "minimap button")
  T.falsy(options.open.disabled(), "the options' button")
  T.truthy(duskbatTooltip() > 0, "tooltips")
  open(private)
  T.truthy(PetAtlasFrame:IsShown(), "/pets opens")
end

function Tests.ForHuntersOnlyPutToSleep()
  local private = T.start({ class = "MAGE", level = 12, zone = "Tirisfal Glades" })
  local options = Fake.options.PetAtlas.args
  T.falsy(options.onlyHunters.get(), "off unless asked")
  open(private)
  private.Maps.ShowOnMap(private.Atlas.GetCreature(1553))
  T.truthy(Fake.minimapButton, "minimap button")
  options.onlyHunters.set(nil, true)
  T.truthy(options.onlyHunters.get())
  T.falsy(PetAtlasFrame:IsShown(), "the window closes")
  T.falsy(Fake.minimapButton, "the minimap button goes")
  T.equal(0, duskbatTooltip(), "nothing in tooltips")
  -- A launcher made earlier can't be taken back from the bar it's on: its clicks say why nothing opens
  Fake.launcher.OnClick(nil, "LeftButton")
  T.falsy(PetAtlasFrame:IsShown(), "a click opens nothing")
  T.contains(Fake.printed[#Fake.printed], "aren't hunters")
  Fake.launcher.OnClick(nil, "RightButton")
  T.equal(42, Fake.openedOptions, "right click still opens the options")
  -- The minimap button stays away whatever else is set
  options.window.args.showMinimap.set(nil, true)
  PetAtlas:RefreshProfile()
  T.falsy(Fake.minimapButton, "the minimap button stays away")
end

function Tests.ForHuntersOnlyChangesNothingForAHunter()
  local private = T.start()
  Fake.options.PetAtlas.args.onlyHunters.set(nil, true)
  T.falsy(PetAtlas:IsAsleep())
  T.truthy(Fake.minimapButton, "minimap button")
  T.truthy(duskbatTooltip() > 0, "tooltips")
  open(private)
  T.truthy(PetAtlasFrame:IsShown(), "/pets opens")
  T.equal(12, #cards())
end

function Tests.AClientWithoutTheCraftEventsStillLoads()
  Fake.Install()
  Fake.unknownEvents = { CRAFT_SHOW = true, CRAFT_UPDATE = true }
  local private = Fake.LoadAddon((arg[0]:match("^(.*)/Tests/[^/]+$") or "."))
  PetAtlas:OnInitialize()
  T.truthy(PetAtlas.events.PLAYER_LEVEL_UP, "the other events are there")
  rawset(_G, "GetNumCrafts", nil)
  T.equal(nil, private.Hunter.ScanBeastTraining(), "no craft window to read")
end

function Tests.EveryCreatureAndAbilityCanBeShown()
  local private = T.start()
  open(private)
  -- Every page of every family, and every row's tooltip
  for _ = 1, 14 do
    for _, card in ipairs(cards()) do
      card:Click()
      Fake.Fire(card, "OnEnter")
      for _, row in ipairs(Fake.Visible("Button", function(frame)
        return frame.place ~= nil and frame.teaches ~= nil
      end)) do
        row:Click()
        Fake.Fire(row, "OnEnter")
      end
    end
    Fake.Update(0.05, 2)
    local next = Fake.ButtonNamed(">")
    if next:IsEnabled() then
      next:Click()
    end
  end
  for id in pairs(private.data.creatures) do
    if not private.data.creatures[id].untameable then
      private.MainFrame.ShowCreature(id)
      T.truthy(shownText(private.data.creatures[id].name), "creature " .. id)
    end
  end
  for _, key in ipairs(private.data.abilityOrder) do
    for rank in ipairs(private.data.abilities[key].ranks) do
      private.MainFrame.ShowAbility(key, rank)
    end
  end
end
