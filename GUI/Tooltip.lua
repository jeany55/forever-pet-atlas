---------------------------------------------------------------------------------------------
--  Tooltip: what PetAtlas knows of the beast under the mouse, added to its tooltip
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...
local L = LibStub("AceLocale-3.0"):GetLocale(private.ADDON_NAME)
local Utils = private.utils

--- The npc id of a unit, from its GUID ("Creature-0-4372-0-41-1512-00004B2A31")
--- @param unit string
--- @return number?
local function npcOf(unit)
  local guid = UnitGUID(unit)
  if type(guid) ~= "string" then
    return nil
  end
  local kind, id = string.match(guid, "^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  if kind == "Creature" or kind == "Pet" or kind == "Vehicle" then
    return tonumber(id)
  end
  return nil
end
private.utils.npcOf = npcOf

--- Adds PetAtlas' lines to a unit's tooltip
--- @param tooltip GameTooltip
local function addLines(tooltip)
  local settings = PetAtlas.db.profile
  if not settings.tooltip or PetAtlas:IsAsleep() or (settings.tooltipOnlyHunter and not private.Hunter.IsHunter()) then
    return
  end
  if tooltip ~= GameTooltip or not tooltip.GetUnit then
    return
  end
  local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
  if not ok or not unit or UnitIsPlayer(unit) then
    return
  end
  local okID, id = pcall(npcOf, unit)
  local creature = okID and private.Atlas.GetCreature(id)
  if not creature then
    return
  end

  local colors = private.constants.COLORS
  local data = private.Atlas.data
  local family = data.families[creature.family]
  local icon = Utils.iconText(private.constants.ICON_PATH .. family.icon, 14) .. " "
  if creature.untameable then
    tooltip:AddLine(icon .. Utils.color(L["tooltip_untameable"], colors.WARN))
    tooltip:Show()
    return
  end
  if settings.tooltipFamily then
    local level = private.Hunter.Level()
    local unitLevel = UnitLevel(unit) or 0
    local status = L["tooltip_tameable"]
    if private.Hunter.IsHunter() and (unitLevel > level or unitLevel < 0) then
      status = Utils.color(L["tooltip_too_high"], colors.WARN)
    end
    tooltip:AddDoubleLine(icon .. Utils.color(family.singular, colors.ADDON), status, 1, 1, 1, 0.67, 0.83, 0.45)
  end
  if settings.tooltipLook then
    local looks = {}
    for _, look in ipairs(creature.looks) do
      table.insert(looks, data.looks[look].name)
    end
    tooltip:AddLine(table.concat(looks, ", "), 0.75, 0.75, 0.75)
  end
  if settings.tooltipSpeed and creature.speed then
    local speed = string.format(L["attack_speed"], Utils.speedText(creature.speed))
    tooltip:AddLine(speed .. "  " .. Utils.color(table.concat(family.diet, ", "), colors.NOTE), 1, 1, 1)
  end
  if settings.tooltipTeaches then
    for _, taught in ipairs(creature.teaches or {}) do
      local ability = data.abilities[taught[1]]
      local label = Utils.iconText(private.constants.ICON_PATH .. ability.icon, 14) .. " " .. ability.name .. " " .. taught[2]
      if private.Hunter.IsNew(taught[1], taught[2]) then
        tooltip:AddDoubleLine(L["teaches"] .. " " .. label, Utils.color(L["new"], colors.NEW), 1, 1, 1)
      elseif private.Hunter.IsHunter() and private.Hunter.Knows(taught[1], taught[2]) then
        tooltip:AddDoubleLine(L["teaches"] .. " " .. label, Utils.color(L["known"], colors.KNOWN), 0.6, 0.6, 0.6)
      else
        tooltip:AddLine(L["teaches"] .. " " .. label, 1, 1, 1)
      end
    end
  end
  if PetAtlas.db.char.wishlist[creature.id] then
    tooltip:AddLine(Utils.color(L["tooltip_wishlist"], colors.NEW))
  end
  tooltip:Show()
end

--- Hooks unit tooltips, by whichever way this client has
function PetAtlas:SetupTooltips()
  local function safe(tooltip)
    local ok, problem = pcall(addLines, tooltip)
    if not ok and PetAtlas.db.profile.debug then
      PetAtlas:Print(problem)
    end
  end
  local hooked = false
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    hooked = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, safe)
  end
  if not hooked and GameTooltip:HasScript("OnTooltipSetUnit") then
    GameTooltip:HookScript("OnTooltipSetUnit", safe)
  end
end
