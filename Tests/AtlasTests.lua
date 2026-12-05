-- The database and the queries on it
local suite, T = ...
local Tests = suite("Atlas")

function Tests.DataIsWhole()
  local private = T.start()
  local data = private.data
  T.equal(18, #data.familyOrder, "families")
  T.equal(159, #data.lookOrder, "looks")
  for _, key in ipairs(data.familyOrder) do
    local family = data.families[key]
    T.truthy(family and family.name and family.singular and family.icon and family.role, "family " .. key)
    T.truthy(#family.diet > 0, "diet of " .. key)
    for _, ability in ipairs(family.abilities) do
      T.truthy(data.abilities[ability], "ability " .. ability .. " of " .. key)
    end
  end
  for _, key in ipairs(data.lookOrder) do
    T.truthy(data.families[data.looks[key].family], "family of look " .. key)
    T.truthy(#private.Atlas.CreaturesOfLook(key) > 0, "creatures of look " .. key)
  end
  local zones = {}
  for _, zone in ipairs(data.zones) do
    zones[zone] = true
  end
  for id, creature in pairs(data.creatures) do
    T.truthy(data.families[creature.family], "family of " .. id)
    T.truthy(zones[creature.zone], "zone of " .. id .. ": " .. creature.zone)
    T.truthy(#creature.looks > 0, "looks of " .. id)
    for _, look in ipairs(creature.looks) do
      T.truthy(data.looks[look], "look " .. look .. " of " .. id)
    end
    for _, taught in ipairs(creature.teaches or {}) do
      T.truthy(data.abilities[taught[1]].ranks[taught[2]], "rank taught by " .. id)
    end
  end
  for key, ability in pairs(data.abilities) do
    T.truthy(#ability.ranks > 0, "ranks of " .. key)
    for rank, entry in ipairs(ability.ranks) do
      T.truthy(entry.level and entry.tp and entry.desc, "rank " .. rank .. " of " .. key)
      T.equal(ability.source == "wild", entry.teachers ~= nil, "teachers of " .. key .. " " .. rank)
    end
  end
end

function Tests.SearchWithoutFilterFindsEverything()
  local private = T.start()
  local results, count = private.Atlas.Search({})
  T.equal(159, #results, "looks")
  T.equal(661, count, "creatures")
  T.equal("batskinbrown", results[1].look, "first look")
  T.equal(1512, results[1].creatures[1], "lowest level first")
end

function Tests.SearchByFamilyZoneAndText()
  local private = T.start()
  local Atlas = private.Atlas
  for _, result in ipairs(Atlas.Search({ family = "bat" })) do
    T.equal("bat", private.data.looks[result.look].family, "family")
  end
  local results, count = Atlas.Search({ text = "  Greater   DUSKBAT " })
  T.equal(1, count, "greater duskbat")
  T.equal(1553, results[1].creatures[1])
  local _, bats = Atlas.Search({ text = "bat", zone = "Tirisfal Glades", family = "bat" })
  T.truthy(bats >= 3, "bats of Tirisfal Glades")
  local _, none = Atlas.Search({ text = "duskbat stranglethorn" })
  T.equal(0, none, "every word must be found")
end

function Tests.CreatureOfTwoZonesIsInBoth()
  local private = T.start()
  for _, zone in ipairs({ "Westfall", "Redridge Mountains" }) do
    local found = false
    for _, id in ipairs(private.Atlas.CreaturesInZone(zone)) do
      found = found or id == 547
    end
    T.truthy(found, "Great Goretusk in " .. zone)
    local _, count = private.Atlas.Search({ zone = zone, text = "great goretusk" })
    T.equal(1, count, "search in " .. zone)
  end
end

function Tests.SearchByAbilityRankSpeedAndLevel()
  local private = T.start()
  local Atlas = private.Atlas
  local _, cower = Atlas.Search({ ability = "cower", rank = 1 })
  T.equal(#Atlas.TeachersOf("cower", 1), cower, "teachers of Cower 1")
  local _, any = Atlas.Search({ ability = "cower" })
  T.truthy(any > cower, "any rank finds more")
  for _, result in ipairs(Atlas.Search({ speed = 1 })) do
    for _, id in ipairs(result.creatures) do
      T.equal(1, Atlas.GetCreature(id).speed, "speed")
    end
  end
  for _, result in ipairs(Atlas.Search({ minLevel = 10, maxLevel = 12 })) do
    for _, id in ipairs(result.creatures) do
      local creature = Atlas.GetCreature(id)
      T.truthy(creature.min <= 12 and creature.max >= 10, creature.name .. " overlaps 10-12")
    end
  end
  for _, result in ipairs(Atlas.Search({ rare = true, noInstances = true })) do
    for _, id in ipairs(result.creatures) do
      local creature = Atlas.GetCreature(id)
      T.truthy(creature.rare and not creature.instance, creature.name .. " is an outdoor rare")
    end
  end
  for _, result in ipairs(Atlas.Search({ diet = "Fungus" })) do
    local family = private.data.families[private.data.looks[result.look].family]
    T.contains(table.concat(family.diet, ","), "Fungus", "diet")
  end
end

function Tests.SearchByWishlistAndNewRanks()
  local private = T.start()
  local Atlas = private.Atlas
  local _, wished = Atlas.Search({ ids = { [1553] = true, [1512] = true } })
  T.equal(2, wished, "wishlist")
  local _, taught = Atlas.Search({ newTo = function()
    return false
  end })
  local _, none = Atlas.Search({ newTo = function()
    return true
  end })
  T.truthy(taught > 300, "creatures that teach something")
  T.equal(0, none, "nothing is new to who knows it all")
end

function Tests.FamilyCountsIgnoreTheFamilyFiltered()
  local private = T.start()
  local counts, total = private.Atlas.FamilyCounts({})
  T.equal(159, total)
  T.equal(13, counts.bear)
  local filter = { family = "bear", text = "lupos" }
  counts, total = private.Atlas.FamilyCounts(filter)
  T.equal(1, total)
  T.equal(1, counts.wolf)
  T.equal(nil, counts.bear)
  T.equal("bear", filter.family, "the filter is left as it was")
end

function Tests.TeachersComeLowestLevelFirst()
  local private = T.start()
  local teachers = private.Atlas.TeachersOf("bite", 1)
  T.truthy(#teachers > 5, "teachers of Bite 1")
  for index = 2, #teachers do
    local before, after = private.Atlas.GetCreature(teachers[index - 1]), private.Atlas.GetCreature(teachers[index])
    T.truthy((before.min or 999) <= (after.min or 999), "order")
  end
  T.equal(0, #private.Atlas.TeachersOf("growl", 1), "the trainer's abilities have no teachers")
  T.equal(0, #private.Atlas.TeachersOf("nothing", 1), "an unknown ability has none")
end

function Tests.NamesGiveKeys()
  local private = T.start()
  T.equal("bite", private.Atlas.AbilityKey("Bite"))
  T.equal("sonicblast", private.Atlas.AbilityKey("sonic blast"))
  T.equal(nil, private.Atlas.AbilityKey("Enchant Bracer"))
  T.equal("bat", private.Atlas.FamilyKey("Bat"))
  T.equal("birdofprey", private.Atlas.FamilyKey("Birds of Prey"))
  T.truthy(#private.Atlas.Zones() > 40, "zones")
  T.truthy(#private.Atlas.Speeds() > 5, "speeds")
  T.truthy(#private.Atlas.Diets() >= 6, "diets")
end
