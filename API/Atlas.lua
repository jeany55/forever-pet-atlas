---------------------------------------------------------------------------------------------
--  Atlas: queries on the pet database. Plain Lua with nothing of the game client in it, so
--  the tests run it from the terminal.
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...

--- @class PetAtlasFamily
--- @field name string Name of the family, as listed in the database ("Bats")
--- @field singular string Name of one of them ("Bat")
--- @field icon string Icon file name, without its folder
--- @field role "offensive"|"defensive"|"general" What the family is best at
--- @field diet string[] What it eats
--- @field abilities string[] Keys of the active abilities it can be taught
--- @field passives string[] Keys of the passive abilities it can be taught

--- @class PetAtlasRank
--- @field level number Pet level needed
--- @field tp number Training points it costs
--- @field desc string What it does
--- @field teachers number[]? Npc ids of the creatures you learn it from by taming; nil when the trainer teaches it

--- @class PetAtlasAbility
--- @field name string
--- @field icon string Icon file name, without its folder
--- @field desc string
--- @field source "wild"|"trainer" Learned by taming creatures that know it, or from the pet trainer
--- @field families string[] Keys of the families that can learn it
--- @field ranks PetAtlasRank[]

--- @class PetAtlasLook
--- @field name string Full name of the look ("Brown Bat")
--- @field short string Its name among its family ("Brown")
--- @field family string Key of its family
--- @field group string The model it's a skin of ("Classic Bats")

--- @class PetAtlasCreature
--- @field id number Npc id (set by Atlas.Init)
--- @field name string
--- @field title string? The line under its name, without the angle brackets
--- @field family string Key of its family
--- @field looks string[] Keys of the looks it can have
--- @field min number? Lowest level; nil when unknown
--- @field max number? Highest level
--- @field location string Where it is, as described in the database ("Deathknell, Tirisfal Glades")
--- @field zone string The zone of that location ("Tirisfal Glades"), instances with their kind: "Zul'Gurub (Raid)"
--- @field zones string[]? All its zones, when it's found in more than one (zone is then the first)
--- @field instance string? "Dungeon", "Raid" or "Battleground" when it's in one
--- @field speed number? Attack speed, seconds between attacks
--- @field teaches table[]? Abilities it knows when tamed: { { key, rank }, ... }
--- @field notes string? Notes about finding or taming it
--- @field coords number[][]? Map coordinates named in the notes: { { x, y }, ... }
--- @field rare boolean?
--- @field elite boolean?
--- @field boss boolean? A boss: its level shows as a skull
--- @field spawned boolean? Brought into the world by a quest or another trigger
--- @field untameable boolean? Listed in the database, but can't be tamed

--- @class PetAtlasData
--- @field families table<string, PetAtlasFamily>
--- @field familyOrder string[]
--- @field abilities table<string, PetAtlasAbility>
--- @field abilityOrder string[]
--- @field looks table<string, PetAtlasLook>
--- @field lookOrder string[]
--- @field creatures table<number, PetAtlasCreature>
--- @field zones string[]

--- @class PetAtlasFilter
--- @field text string? Words that must all be found in the creature's name, look, family, place or abilities
--- @field family string? Key of a family
--- @field zone string? A zone, as in PetAtlasData.zones
--- @field ability string? Key of an ability the creature teaches
--- @field rank number? With ability: that rank only
--- @field speed number? Attack speed
--- @field diet string? A food its family eats
--- @field minLevel number? Leaves out creatures all below this level
--- @field maxLevel number? Leaves out creatures all above this level
--- @field rare boolean? Rares only
--- @field noInstances boolean? Leaves out creatures of dungeons, raids and battlegrounds
--- @field ids table<number, boolean>? Only these npc ids (the wishlist)
--- @field newTo (fun(key: string, rank: number): boolean)? Only creatures teaching a rank this says is known not

--- @class PetAtlasAtlas
local Atlas = {}
private.Atlas = Atlas

--- @type PetAtlasData
local data
local byZone, byLook, haystacks, abilityByName, familyBySingular, lookRank

--- Order of two creatures in a list: by level, then by name
local function byLevel(a, b)
  local creatures = data.creatures
  local one, other = creatures[a], creatures[b]
  local oneLevel, otherLevel = one.min or 999, other.min or 999
  if oneLevel ~= otherLevel then
    return oneLevel < otherLevel
  end
  if one.name ~= other.name then
    return one.name < other.name
  end
  return a < b
end

--- Text a search's words are looked for in
--- @param creature PetAtlasCreature
--- @return string
local function haystack(creature)
  local family = data.families[creature.family]
  local parts = { creature.name, creature.title or "", creature.location, family.name, family.singular, family.role }
  for _, look in ipairs(creature.looks) do
    table.insert(parts, data.looks[look].name)
  end
  for _, taught in ipairs(creature.teaches or {}) do
    table.insert(parts, data.abilities[taught[1]].name .. " " .. taught[2])
  end
  if creature.speed then
    table.insert(parts, string.format("%.1f", creature.speed))
  end
  if creature.rare then
    table.insert(parts, "rare")
  end
  if creature.boss then
    table.insert(parts, "boss")
  end
  if creature.elite then
    table.insert(parts, "elite")
  end
  if creature.spawned then
    table.insert(parts, "spawned")
  end
  return string.lower(table.concat(parts, " \n "))
end

--- Reads the database and builds what the queries need. Call once, before anything else.
--- @param database PetAtlasData
function Atlas.Init(database)
  data = database
  Atlas.data = database
  byZone, byLook, haystacks, abilityByName, familyBySingular, lookRank = {}, {}, {}, {}, {}, {}

  for index, look in ipairs(data.lookOrder) do
    lookRank[look] = index
    byLook[look] = {}
  end
  for id, creature in pairs(data.creatures) do
    creature.id = id
    if not creature.untameable then
      for _, zone in ipairs(creature.zones or { creature.zone }) do
        byZone[zone] = byZone[zone] or {}
        table.insert(byZone[zone], id)
      end
    end
    for _, look in ipairs(creature.looks) do
      table.insert(byLook[look], id)
    end
    haystacks[id] = haystack(creature)
  end
  for _, list in pairs(byZone) do
    table.sort(list, byLevel)
  end
  for _, list in pairs(byLook) do
    table.sort(list, byLevel)
  end
  for key, ability in pairs(data.abilities) do
    abilityByName[string.lower(ability.name)] = key
  end
  for key, family in pairs(data.families) do
    familyBySingular[string.lower(family.singular)] = key
    familyBySingular[string.lower(family.name)] = key
  end
end

--- @param id number? Npc id
--- @return PetAtlasCreature?
function Atlas.GetCreature(id)
  return id and data.creatures[id] or nil
end

--- The key of an ability, from its name as the game shows it ("Bite")
--- @param name string?
--- @return string?
function Atlas.AbilityKey(name)
  return name and abilityByName[string.lower(name)] or nil
end

--- The key of a family, from its name as the game shows it ("Bat") or in its plural form ("Bats")
--- @param name string?
--- @return string?
function Atlas.FamilyKey(name)
  return name and familyBySingular[string.lower(name)] or nil
end

--- Tameable creatures of a zone, lowest level first
--- @param zone string?
--- @return number[] ids
function Atlas.CreaturesInZone(zone)
  return zone and byZone[zone] or {}
end

--- Creatures that have a look, lowest level first
--- @param look string
--- @return number[] ids
function Atlas.CreaturesOfLook(look)
  return byLook[look] or {}
end

--- Creatures you learn a rank of an ability from by taming them, lowest level first
--- @param key string Key of the ability
--- @param rank number
--- @return number[] ids
function Atlas.TeachersOf(key, rank)
  local ability = data.abilities[key]
  local entry = ability and ability.ranks[rank]
  local teachers = {}
  for _, id in ipairs(entry and entry.teachers or {}) do
    if data.creatures[id] then
      table.insert(teachers, id)
    end
  end
  table.sort(teachers, byLevel)
  return teachers
end

--- Whether a creature is found in a zone
--- @param creature PetAtlasCreature
--- @param zone string
--- @return boolean
function Atlas.IsInZone(creature, zone)
  if creature.zone == zone then
    return true
  end
  for _, other in ipairs(creature.zones or {}) do
    if other == zone then
      return true
    end
  end
  return false
end

--- Whether a creature teaches an ability, at a rank or at any
--- @param creature PetAtlasCreature
--- @param key string
--- @param rank number?
--- @return boolean
function Atlas.Teaches(creature, key, rank)
  for _, taught in ipairs(creature.teaches or {}) do
    if taught[1] == key and (not rank or taught[2] == rank) then
      return true
    end
  end
  return false
end

--- The ranks a creature teaches that aren't known yet
--- @param creature PetAtlasCreature
--- @param knows fun(key: string, rank: number): boolean
--- @return table[] taught { { key, rank }, ... }
function Atlas.NewRanks(creature, knows)
  local new = {}
  for _, taught in ipairs(creature.teaches or {}) do
    if not knows(taught[1], taught[2]) then
      table.insert(new, taught)
    end
  end
  return new
end

--- Whether a creature passes a filter
--- @param creature PetAtlasCreature
--- @param filter PetAtlasFilter
--- @param words string[] The filter's text, split in lower-cased words
--- @return boolean
local function matches(creature, filter, words)
  if creature.untameable then
    return false
  end
  if filter.ids and not filter.ids[creature.id] then
    return false
  end
  if filter.family and creature.family ~= filter.family then
    return false
  end
  if filter.zone and not Atlas.IsInZone(creature, filter.zone) then
    return false
  end
  if filter.noInstances and creature.instance then
    return false
  end
  if filter.rare and not creature.rare then
    return false
  end
  if filter.speed and creature.speed ~= filter.speed then
    return false
  end
  if filter.minLevel and (creature.max or creature.min or 0) < filter.minLevel then
    return false
  end
  if filter.maxLevel and (creature.min or 999) > filter.maxLevel then
    return false
  end
  if filter.ability and not Atlas.Teaches(creature, filter.ability, filter.rank) then
    return false
  end
  if filter.diet then
    local eats = false
    for _, food in ipairs(data.families[creature.family].diet) do
      eats = eats or food == filter.diet
    end
    if not eats then
      return false
    end
  end
  if filter.newTo then
    local new = false
    for _, taught in ipairs(creature.teaches or {}) do
      new = new or not filter.newTo(taught[1], taught[2])
    end
    if not new then
      return false
    end
  end
  local text = haystacks[creature.id]
  for _, word in ipairs(words) do
    if not string.find(text, word, 1, true) then
      return false
    end
  end
  return true
end

--- @class PetAtlasResult
--- @field look string Key of a look
--- @field creatures number[] Npc ids of the creatures with that look that pass the filter, lowest level first

--- Finds the creatures that pass a filter, grouped by look, in the order of the families and
--- of their looks.
--- @param filter PetAtlasFilter
--- @return PetAtlasResult[] results
--- @return number creatures How many different creatures were found
function Atlas.Search(filter)
  local words = {}
  for word in string.gmatch(string.lower(filter.text or ""), "%S+") do
    table.insert(words, word)
  end

  local results, found, count = {}, {}, 0
  for _, look in ipairs(data.lookOrder) do
    local family = data.looks[look].family
    if not filter.family or family == filter.family then
      local creatures = {}
      for _, id in ipairs(byLook[look]) do
        if matches(data.creatures[id], filter, words) then
          table.insert(creatures, id)
          if not found[id] then
            found[id] = true
            count = count + 1
          end
        end
      end
      if #creatures > 0 then
        table.insert(results, { look = look, creatures = creatures })
      end
    end
  end
  return results, count
end

--- How many looks each family has that pass a filter, whatever family the filter itself asks for:
--- what choosing each family would show
--- @param filter PetAtlasFilter
--- @return table<string, number> counts By family key; a family with none isn't in it
--- @return number total
function Atlas.FamilyCounts(filter)
  local family = filter.family
  filter.family = nil
  local results = Atlas.Search(filter)
  filter.family = family
  local counts = {}
  for _, result in ipairs(results) do
    local key = data.looks[result.look].family
    counts[key] = (counts[key] or 0) + 1
  end
  return counts, #results
end

--- The foods any family eats, in alphabetical order
--- @return string[]
function Atlas.Diets()
  local seen, diets = {}, {}
  for _, family in pairs(data.families) do
    for _, food in ipairs(family.diet) do
      if not seen[food] then
        seen[food] = true
        table.insert(diets, food)
      end
    end
  end
  table.sort(diets)
  return diets
end

--- The attack speeds any tameable creature has, fastest first
--- @return number[]
function Atlas.Speeds()
  local seen, speeds = {}, {}
  for _, creature in pairs(data.creatures) do
    if creature.speed and not creature.untameable and not seen[creature.speed] then
      seen[creature.speed] = true
      table.insert(speeds, creature.speed)
    end
  end
  table.sort(speeds)
  return speeds
end

--- The zones that have something to tame, in alphabetical order
--- @return string[]
function Atlas.Zones()
  local zones = {}
  for _, zone in ipairs(data.zones) do
    if byZone[zone] then
      table.insert(zones, zone)
    end
  end
  return zones
end

--- Position of a look among all looks, for sorting
--- @param look string
--- @return number
function Atlas.LookRank(look)
  return lookRank[look] or 0
end
