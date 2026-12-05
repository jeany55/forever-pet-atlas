--- @type nil, PetAtlasPrivate
local _, private = ...

--- @class PetAtlasUtils
local Utils = {}

--- Wraps text in a colour
--- @param text string|number
--- @param hex string "rrggbb"
--- @return string
function Utils.color(text, hex)
  return "|cff" .. hex .. tostring(text) .. "|r"
end

--- A string with its leading and trailing spaces removed (strtrim, for where the client isn't there)
--- @param text string
--- @return string
function Utils.trim(text)
  return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

--- Lower-cased words of a search, in the order typed
--- @param text string?
--- @return string[]
function Utils.words(text)
  local words = {}
  for word in string.gmatch(string.lower(text or ""), "%S+") do
    table.insert(words, word)
  end
  return words
end

--- An attack speed as shown: 2 → "2.0"
--- @param speed number?
--- @return string
function Utils.speedText(speed)
  if not speed then
    return "?"
  end
  return string.format("%.1f", speed)
end

--- A level range as shown: "12", "12-14", or "?" when it isn't known
--- @param min number?
--- @param max number?
--- @return string
function Utils.levelText(min, max)
  if not min then
    return "?"
  end
  if not max or max == min then
    return tostring(min)
  end
  return min .. "-" .. max
end

--- The texture markup of an icon, to put in a line of text
--- @param texture string
--- @param size number?
--- @return string
function Utils.iconText(texture, size)
  return "|T" .. texture .. ":" .. (size or 0) .. "|t"
end

--- A shallow copy of a list
--- @generic T
--- @param list T[]
--- @return T[]
function Utils.copyList(list)
  local copy = {}
  for index, value in ipairs(list) do
    copy[index] = value
  end
  return copy
end

--- Number of keys of a table
--- @param map table
--- @return number
function Utils.count(map)
  local count = 0
  for _ in pairs(map) do
    count = count + 1
  end
  return count
end

private.utils = Utils
