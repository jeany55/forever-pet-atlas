---------------------------------------------------------------------------------------------
--  Hunter: what this character is and knows. The ranks it can teach its pets are kept per
--  character, read from the Beast Training window whenever it's opened, and can be ticked
--  by hand in the Abilities tab.
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...

--- @class PetAtlasHunter
local Hunter = {}
private.Hunter = Hunter

--- @return boolean
function Hunter.IsHunter()
  local _, class = UnitClass("player")
  return class == "HUNTER"
end

--- @return number
function Hunter.Level()
  return UnitLevel("player") or 1
end

--- @return table<string, table<number, boolean>>
local function known()
  return PetAtlas.db.char.knownRanks
end

--- Whether this character can teach a rank of an ability to its pets
--- @param key string Key of the ability
--- @param rank number
--- @return boolean
function Hunter.Knows(key, rank)
  local ranks = known()[key]
  return ranks ~= nil and ranks[rank] == true
end

--- Whether any rank at all has been recorded for this character. Until one has, "new" would be
--- said of everything, so it's said of nothing.
--- @return boolean
function Hunter.HasRecords()
  return next(known()) ~= nil
end

--- Records that a rank is known, or that it isn't
--- @param key string
--- @param rank number
--- @param isKnown boolean
function Hunter.SetKnown(key, rank, isKnown)
  local all = known()
  if isKnown then
    all[key] = all[key] or {}
    all[key][rank] = true
  elseif all[key] then
    all[key][rank] = nil
    if next(all[key]) == nil then
      all[key] = nil
    end
  end
end

--- The highest rank of an ability this character knows, 0 when none
--- @param key string
--- @return number
function Hunter.HighestKnown(key)
  local highest = 0
  for rank in pairs(known()[key] or {}) do
    highest = math.max(highest, rank)
  end
  return highest
end

--- Whether a rank is worth pointing out as new: this is a hunter with records, who doesn't know it
--- @param key string
--- @param rank number
--- @return boolean
function Hunter.IsNew(key, rank)
  return Hunter.IsHunter() and Hunter.HasRecords() and not Hunter.Knows(key, rank)
end

--- How many different ranks, among those a list of creatures teach, are new to this character
--- @param ids number[] Npc ids
--- @return number
function Hunter.NewRanksAmong(ids)
  local seen, count = {}, 0
  for _, id in ipairs(ids) do
    local creature = private.Atlas.GetCreature(id)
    for _, taught in ipairs(creature and creature.teaches or {}) do
      local label = taught[1] .. taught[2]
      if not seen[label] and Hunter.IsNew(taught[1], taught[2]) then
        seen[label] = true
        count = count + 1
      end
    end
  end
  return count
end

--- Forgets every recorded rank of this character
function Hunter.ResetKnown()
  PetAtlas.db.char.knownRanks = {}
end

--- Reads the Beast Training window, which lists every rank the hunter can teach. It's a "craft"
--- window, as enchanting is: only a list with pet abilities in it is read, and only while open.
--- @return number? ranks How many ranks were read; nil when the open window isn't Beast Training
function Hunter.ScanBeastTraining()
  if not GetNumCrafts or not GetCraftInfo then
    return nil
  end
  local found = {}
  for index = 1, GetNumCrafts() do
    local name, rankText, kind = GetCraftInfo(index)
    local key = kind ~= "header" and private.Atlas.AbilityKey(name)
    if key then
      local rank = tonumber(string.match(rankText or "", "%d+")) or 1
      if private.Atlas.data.abilities[key].ranks[rank] then
        table.insert(found, { key, rank })
      end
    end
  end
  if #found == 0 then
    return nil
  end
  for _, entry in ipairs(found) do
    Hunter.SetKnown(entry[1], entry[2], true)
  end
  return #found
end
