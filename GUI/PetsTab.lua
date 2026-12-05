---------------------------------------------------------------------------------------------
--  Pets tab: families on the left, filters on top, the looks that pass them as a grid of 3D
--  models, and on the right the chosen look with the creatures you can tame to get it.
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...
local L = LibStub("AceLocale-3.0"):GetLocale(private.ADDON_NAME)
local Widgets, Utils = private.widgets, private.utils

local PetsTab = {}
private.PetsTab = PetsTab

local RAIL_WIDTH = 172
local COLUMNS, ROWS = 4, 3
local CARD_WIDTH, CARD_HEIGHT, GAP = 120, 138, 6
local GRID_WIDTH = COLUMNS * CARD_WIDTH + (COLUMNS - 1) * GAP
local GRID_HEIGHT = ROWS * CARD_HEIGHT + (ROWS - 1) * GAP
local DETAIL_WIDTH = 296
local FILTER_HEIGHT = 56
local STAR = "Interface\\Icons\\INV_Misc_Note_01"

local panel
--- @type PetAtlasFilter
local filter = {}
-- What the filter boxes say, which the filter is made from
local state = { canTame = false, newOnly = false, wishlist = false }
--- @type PetAtlasResult[]
local results = {}
local page, selectedLook, selectedCreature = 1, nil, nil
-- Looks each family has under the filters, and in all
local familyCounts, familyTotal = {}, 0

local colors = private.constants.COLORS

--- A creature's name, coloured by how special it is
--- @param creature PetAtlasCreature
--- @return string
local function coloredName(creature)
  if creature.rare then
    return Utils.color(creature.name, colors.RARE)
  elseif creature.elite or creature.boss then
    return Utils.color(creature.name, colors.ELITE)
  end
  return creature.name
end
PetsTab.ColoredName = coloredName

--- What a creature teaches, as text: new ranks in green, known ones grey
--- @param creature PetAtlasCreature
--- @return string
local function teachesText(creature)
  local parts = {}
  for _, taught in ipairs(creature.teaches or {}) do
    local label = private.Atlas.data.abilities[taught[1]].name .. " " .. taught[2]
    if private.Hunter.IsNew(taught[1], taught[2]) then
      label = Utils.color(label, colors.NEW)
    elseif private.Hunter.IsHunter() and private.Hunter.Knows(taught[1], taught[2]) then
      label = Utils.color(label, colors.KNOWN)
    end
    table.insert(parts, label)
  end
  return table.concat(parts, ", ")
end
PetsTab.TeachesText = teachesText

--- A creature's level as shown, with what kind of creature it is
--- @param creature PetAtlasCreature
--- @return string
local function levelText(creature)
  if creature.boss then
    return L["level_boss"]
  end
  local text = Utils.levelText(creature.min, creature.max)
  if creature.elite then
    text = text .. "+"
  end
  return text
end
PetsTab.LevelText = levelText

---------------------------------------------------------------------------------------------
-- The filter
---------------------------------------------------------------------------------------------

--- Makes the filter from what the boxes say
local function buildFilter()
  filter.text = state.text
  filter.family = state.family
  filter.zone = state.zone
  filter.ability = state.ability
  filter.rank = state.ability and state.rank or nil
  filter.speed = state.speed
  filter.diet = state.diet
  filter.rare = state.rare or nil
  filter.noInstances = state.outdoors or nil
  filter.minLevel = state.minLevel
  filter.maxLevel = state.maxLevel
  if state.canTame then
    local level = private.Hunter.Level()
    filter.maxLevel = math.min(filter.maxLevel or level, level)
  end
  filter.ids = state.wishlist and PetAtlas.db.char.wishlist or nil
  filter.newTo = state.newOnly and private.Hunter.Knows or nil
end

--- Puts what the state says in the boxes
local function showState()
  local bar = panel.filters
  panel.search:SetText(state.text or "")
  bar.zone:SetValue(state.zone, state.zone or L["any_zone"])
  bar.ability:SetValue(state.ability, state.ability and private.Atlas.data.abilities[state.ability].name or L["any_ability"])
  bar.rank:SetValue(state.rank, state.rank and string.format(L["rank_n"], state.rank) or L["any_rank"])
  bar.rank:SetEnabled(state.ability ~= nil)
  bar.rank:SetAlpha(state.ability and 1 or 0.4)
  bar.speed:SetValue(state.speed, state.speed and string.format(L["speed_n"], Utils.speedText(state.speed)) or L["any_speed"])
  bar.diet:SetValue(state.diet, state.diet or L["any_diet"])
  bar.minLevel:SetText(state.minLevel and tostring(state.minLevel) or "")
  bar.maxLevel:SetText(state.maxLevel and tostring(state.maxLevel) or "")
  bar.canTame:SetChecked(state.canTame)
  bar.newOnly:SetChecked(state.newOnly)
  bar.rare:SetChecked(state.rare and true or false)
  bar.outdoors:SetChecked(state.outdoors and true or false)
  bar.wishlist:SetChecked(state.wishlist)
end

--- Empties every filter
local function resetState()
  for key in pairs(state) do
    state[key] = nil
  end
  state.canTame, state.newOnly, state.wishlist = false, false, false
end

---------------------------------------------------------------------------------------------
-- The detail panel: one look, and its creatures
---------------------------------------------------------------------------------------------

--- @return PetAtlasResult?
local function selectedResult()
  for _, result in ipairs(results) do
    if result.look == selectedLook then
      return result
    end
  end
  return nil
end

--- Shows the notes and the buttons for the selected creature
local function showCreature()
  local detail = panel.detail
  local creature = private.Atlas.GetCreature(selectedCreature)
  detail.map:SetEnabled(creature ~= nil)
  detail.waypoint:SetEnabled(creature ~= nil)
  detail.star:SetShown(creature ~= nil)
  if not creature then
    detail.notes:SetText("")
    return
  end
  detail.star:SetOn(PetAtlas.db.char.wishlist[creature.id] == true)

  local lines = {}
  local flags = {}
  if creature.title then
    table.insert(flags, "<" .. creature.title .. ">")
  end
  if creature.rare then
    table.insert(flags, Utils.color(L["flag_rare"], colors.RARE))
  end
  if creature.elite then
    table.insert(flags, Utils.color(L["flag_elite"], colors.ELITE))
  end
  if creature.boss then
    table.insert(flags, Utils.color(L["flag_boss"], colors.ELITE))
  end
  if creature.spawned then
    table.insert(flags, Utils.color(L["flag_spawned"], colors.WARN))
  end
  if creature.speed then
    table.insert(flags, string.format(L["attack_speed"], Utils.speedText(creature.speed)))
  end
  if #flags > 0 then
    table.insert(lines, table.concat(flags, "  "))
  end
  if creature.notes then
    table.insert(lines, Utils.color(creature.notes, colors.NOTE))
  end
  detail.notes:SetText(table.concat(lines, "\n"))
  detail.notesFull = creature.notes
end

--- The creatures whose model can be shown for a look: those given first, then the others that
--- have the look, which stand in when the server doesn't say what the first look like
--- @param first number[] Npc ids
--- @param look string
--- @return number[]
local function modelCandidates(first, look)
  local candidates, seen = {}, {}
  for _, list in ipairs({ first, private.Atlas.CreaturesOfLook(look) }) do
    for _, id in ipairs(list) do
      if not seen[id] then
        seen[id] = true
        table.insert(candidates, id)
      end
    end
  end
  return candidates
end

--- Shows the selected creature in the big model
local function showModel()
  local detail = panel.detail
  if not selectedCreature or not selectedLook then
    private.Models.Clear(detail.model)
    return
  end
  detail.placeholder:Show()
  private.Models.ResetView(detail.model)
  private.Models.Show(detail.model, modelCandidates({ selectedCreature }, selectedLook), function(loaded)
    detail.placeholder:SetShown(not loaded)
    if loaded then
      private.Models.ResetView(detail.model)
    end
  end)
end

--- Selects a creature of the look that's shown
--- @param id number?
local function selectCreature(id)
  local changed = id ~= selectedCreature
  selectedCreature = id
  panel.detail.list:Refresh()
  showCreature()
  if changed then
    showModel()
  end
end

--- Shows the selected look in the detail panel
local function showDetail()
  local detail = panel.detail
  local result = selectedResult()
  detail:SetShown(result ~= nil)
  panel.empty:SetShown(result == nil)
  if not result then
    selectedCreature = nil
    private.Models.Clear(detail.model)
    return
  end
  local look = private.Atlas.data.looks[result.look]
  local family = private.Atlas.data.families[look.family]
  detail.name:SetText(look.name)
  detail.family:SetText(
    Utils.color(family.name, private.constants.ROLE_COLORS[family.role] or colors.WHITE)
      .. "  "
      .. Utils.color(L["role_" .. family.role], colors.NOTE)
      .. "\n"
      .. Utils.color(L["diet"] .. ": ", colors.NOTE)
      .. table.concat(family.diet, ", ")
  )
  detail.placeholder:SetTexture(private.constants.ICON_PATH .. family.icon)
  for index, button in ipairs(detail.abilities) do
    local key = family.abilities[index]
    button.key = key
    button:SetShown(key ~= nil)
    if key then
      button.icon:SetTexture(private.constants.ICON_PATH .. private.Atlas.data.abilities[key].icon)
    end
  end

  local keep = false
  for _, id in ipairs(result.creatures) do
    keep = keep or id == selectedCreature
  end
  local previous = selectedCreature
  if not keep then
    selectedCreature = result.creatures[1]
  end
  local counted = #result.creatures == 1 and L["creature_count_one"] or L["creature_count"]
  detail.count:SetText(string.format(counted, #result.creatures))
  detail.list:SetItems(result.creatures, keep)
  showCreature()
  if selectedCreature ~= previous or not keep then
    showModel()
  end
end

--- @param parent Frame
--- @return Frame
local function createDetail(parent)
  local detail = Widgets.Panel(parent)
  detail:SetSize(DETAIL_WIDTH, FILTER_HEIGHT + GRID_HEIGHT + 30)
  local inner = DETAIL_WIDTH - 16

  detail.name = Widgets.Text(detail, "GameFontNormalLarge")
  detail.name:SetPoint("TOPLEFT", 10, -9)
  detail.name:SetWidth(inner)
  detail.family = Widgets.Text(detail)
  detail.family:SetPoint("TOPLEFT", 10, -29)
  detail.family:SetWidth(inner)
  detail.family:SetWordWrap(true)
  detail.family:SetSpacing(2)

  -- What the family can be taught, as icons: more about each in the Abilities tab
  detail.abilities = {}
  for index = 1, 8 do
    local button = Widgets.IconButton(detail, 20, private.constants.UNKNOWN_ICON, function(self)
      private.MainFrame.ShowAbility(self.key)
    end)
    button:SetPoint("TOPRIGHT", -10 - (index - 1) * 22, -60)
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    Widgets.Tooltip(button, function()
      return button.key and private.Atlas.data.abilities[button.key].name
    end, function()
      local ability = button.key and private.Atlas.data.abilities[button.key]
      return ability and ability.desc .. "\n\n" .. Utils.color(L["hint_open_ability"], colors.NOTE)
    end)
    detail.abilities[index] = button
  end
  local can = Widgets.Text(detail)
  can:SetPoint("TOPLEFT", 10, -64)
  can:SetText(Utils.color(L["can_learn"], colors.NOTE))

  local stage = Widgets.Panel(detail)
  stage:SetPoint("TOPLEFT", 8, -84)
  stage:SetSize(inner, 160)
  stage:SetBackdropColor(0.09, 0.09, 0.11, 0.9)
  detail.placeholder = stage:CreateTexture(nil, "ARTWORK")
  detail.placeholder:SetSize(56, 56)
  detail.placeholder:SetPoint("CENTER")
  detail.placeholder:SetAlpha(0.25)
  detail.placeholder:SetDesaturated(true)
  detail.model = CreateFrame("PlayerModel", nil, stage)
  detail.model:SetPoint("TOPLEFT", 4, -4)
  detail.model:SetPoint("BOTTOMRIGHT", -4, 4)
  detail.model.petAtlasSpin = true
  private.Models.MakeInteractive(detail.model)

  detail.count = Widgets.Text(detail, "GameFontNormalSmall")
  detail.count:SetPoint("TOPLEFT", 10, -249)

  detail.list = Widgets.List(detail, inner, 5 * 34, 34, function(list, width)
    local row = Widgets.Row(list)
    row.name = Widgets.Text(row, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 4, -3)
    row.name:SetWidth(width - 56)
    row.level = Widgets.Text(row, "GameFontHighlight", "RIGHT")
    row.level:SetPoint("TOPRIGHT", -4, -3)
    row.place = Widgets.Text(row)
    row.place:SetPoint("BOTTOMLEFT", 4, 4)
    row.place:SetWidth(width - 8)
    row.teaches = Widgets.Text(row, nil, "RIGHT")
    row.teaches:SetPoint("BOTTOMRIGHT", -4, 4)
    row:SetScript("OnClick", function(self, button)
      selectCreature(self.item)
      if button == "RightButton" then
        private.Maps.ShowOnMap(private.Atlas.GetCreature(self.item))
      end
    end)
    row:SetScript("OnEnter", function(self)
      PetsTab.CreatureTooltip(self, private.Atlas.GetCreature(self.item))
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    return row
  end, function(row, id)
    local creature = private.Atlas.GetCreature(id)
    local starred = PetAtlas.db.char.wishlist[id] and Utils.iconText(STAR, 12) .. " " or ""
    row.name:SetText(starred .. coloredName(creature))
    row.level:SetText(levelText(creature))
    row.teaches:SetText(teachesText(creature))
    row.place:SetWidth(math.max(60, row:GetWidth() - 12 - row.teaches:GetStringWidth()))
    row.place:SetText(Utils.color(creature.location, colors.NOTE))
    row:SetSelected(id == selectedCreature)
  end)
  detail.list:SetPoint("TOPLEFT", 8, -264)

  detail.notes = Widgets.Text(detail)
  detail.notes:SetPoint("TOPLEFT", 10, -440)
  detail.notes:SetSize(inner - 4, 40)
  detail.notes:SetWordWrap(true)
  detail.notes:SetSpacing(2)
  local notesHover = CreateFrame("Frame", nil, detail)
  notesHover:SetAllPoints(detail.notes)
  notesHover:EnableMouse(true)
  Widgets.Tooltip(notesHover, function()
    local creature = detail.notesFull and private.Atlas.GetCreature(selectedCreature)
    return creature and creature.name
  end, function()
    return detail.notesFull
  end)

  detail.map = Widgets.Button(detail, L["button_map"], 104, function()
    private.Maps.ShowOnMap(private.Atlas.GetCreature(selectedCreature))
  end)
  detail.map:SetPoint("BOTTOMLEFT", 8, 8)
  Widgets.Tooltip(detail.map, L["button_map"], L["button_map_tip"])
  detail.waypoint = Widgets.Button(detail, L["button_waypoint"], 104, function()
    private.Maps.Waypoint(private.Atlas.GetCreature(selectedCreature))
  end)
  detail.waypoint:SetPoint("LEFT", detail.map, "RIGHT", 4, 0)
  Widgets.Tooltip(detail.waypoint, L["button_waypoint"], L["button_waypoint_tip"])
  detail.star = Widgets.IconButton(detail, 22, STAR, function()
    local wishlist = PetAtlas.db.char.wishlist
    wishlist[selectedCreature] = not wishlist[selectedCreature] or nil
    if state.wishlist then
      PetsTab.Update()
    else
      detail.list:Refresh()
      showCreature()
    end
  end)
  detail.star:SetPoint("BOTTOMRIGHT", -10, 8)
  Widgets.Tooltip(detail.star, L["wishlist"], L["wishlist_tip"])
  return detail
end

--- The tooltip of a creature in a list: all that's known of it
--- @param owner Frame
--- @param creature PetAtlasCreature
function PetsTab.CreatureTooltip(owner, creature)
  local data = private.Atlas.data
  local family = data.families[creature.family]
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddDoubleLine(coloredName(creature), levelText(creature), 1, 1, 1, 1, 1, 1)
  if creature.title then
    GameTooltip:AddLine("<" .. creature.title .. ">", 0.8, 0.8, 0.8)
  end
  GameTooltip:AddDoubleLine(family.singular, creature.location, 0.67, 0.83, 0.45, 1, 1, 1)
  local looks = {}
  for _, look in ipairs(creature.looks) do
    table.insert(looks, data.looks[look].name)
  end
  GameTooltip:AddLine(table.concat(looks, ", "), 0.8, 0.8, 0.8, true)
  if creature.speed then
    GameTooltip:AddLine(string.format(L["attack_speed"], Utils.speedText(creature.speed)), 1, 1, 1)
  end
  if creature.teaches then
    GameTooltip:AddLine(L["teaches"] .. ": " .. teachesText(creature), 1, 1, 1, true)
  end
  if creature.notes then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(creature.notes, 0.7, 0.7, 0.7, true)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L["hint_row_map"], 0.5, 0.8, 0.5)
  GameTooltip:Show()
end

---------------------------------------------------------------------------------------------
-- The grid of looks
---------------------------------------------------------------------------------------------

--- @return number
local function pageCount()
  return math.max(1, math.ceil(#results / (COLUMNS * ROWS)))
end

--- Selects a look, and shows it in the detail panel
--- @param look string?
local function selectLook(look)
  selectedLook = look
  for _, card in ipairs(panel.cards) do
    card.border:SetShown(card.result ~= nil and card.result.look == look)
  end
  showDetail()
end

--- Shows the page of looks the grid is on
local function showPage()
  page = math.max(1, math.min(page, pageCount()))
  local first = (page - 1) * COLUMNS * ROWS
  for index, card in ipairs(panel.cards) do
    local result = results[first + index]
    local changed = (result and result.look .. ":" .. result.creatures[1]) ~= card.shown
    card.result = result
    card:SetShown(result ~= nil)
    if not result then
      card.shown = nil
      private.Models.Clear(card.model)
    else
      local look = private.Atlas.data.looks[result.look]
      local family = private.Atlas.data.families[look.family]
      card.name:SetText(look.short ~= "" and look.short or look.name)
      card.family:SetText(Utils.color(family.singular, private.constants.ROLE_COLORS[family.role] or colors.WHITE))
      card.count:SetText(#result.creatures)
      card.border:SetShown(result.look == selectedLook)
      local new = private.Hunter.IsHunter() and private.Hunter.NewRanksAmong(result.creatures) or 0
      card.new:SetShown(new > 0)
      if changed then
        card.shown = result.look .. ":" .. result.creatures[1]
        card.placeholder:SetTexture(private.constants.ICON_PATH .. family.icon)
        card.placeholder:Show()
        private.Models.Show(card.model, modelCandidates(result.creatures, result.look), function(loaded)
          card.placeholder:SetShown(not loaded)
          if loaded then
            card.model:SetFacing(0.5)
          end
        end, true)
      end
    end
  end
  panel.pageText:SetText(string.format(L["page_n_of"], page, pageCount()))
  panel.previous:SetEnabled(page > 1)
  panel.next:SetEnabled(page < pageCount())
end

--- @param parent Frame
--- @param index number
--- @return Button
local function createCard(parent, index)
  local card = Widgets.Row(parent)
  card:SetSize(CARD_WIDTH, CARD_HEIGHT)
  local column, row = (index - 1) % COLUMNS, math.floor((index - 1) / COLUMNS)
  card:SetPoint("TOPLEFT", column * (CARD_WIDTH + GAP), -row * (CARD_HEIGHT + GAP))

  local back = card:CreateTexture(nil, "BACKGROUND", nil, -2)
  back:SetAllPoints()
  back:SetColorTexture(0.09, 0.09, 0.11, 0.9)
  card.border = Widgets.Panel(card)
  card.border:SetAllPoints()
  card.border:SetBackdropColor(0, 0, 0, 0)
  card.border:SetBackdropBorderColor(0.67, 0.83, 0.45, 1)
  card.border:Hide()

  card.placeholder = card:CreateTexture(nil, "ARTWORK")
  card.placeholder:SetSize(40, 40)
  card.placeholder:SetPoint("CENTER", 0, 14)
  card.placeholder:SetAlpha(0.25)
  card.placeholder:SetDesaturated(true)
  card.model = CreateFrame("PlayerModel", nil, card)
  card.model:SetPoint("TOPLEFT", 3, -3)
  card.model:SetPoint("BOTTOMRIGHT", -3, 32)
  card.model:EnableMouse(false)

  card.name = Widgets.Text(card, "GameFontHighlightSmall", "CENTER")
  card.name:SetPoint("BOTTOMLEFT", 3, 17)
  card.name:SetPoint("BOTTOMRIGHT", -3, 17)
  card.family = Widgets.Text(card, "GameFontHighlightSmall", "CENTER")
  card.family:SetPoint("BOTTOMLEFT", 3, 4)
  card.family:SetPoint("BOTTOMRIGHT", -3, 4)
  -- Over the model, which is a frame of its own
  local overlay = CreateFrame("Frame", nil, card)
  overlay:SetAllPoints()
  overlay:SetFrameLevel(card.model:GetFrameLevel() + 2)
  card.count = Widgets.Text(overlay, "GameFontNormalSmall", "RIGHT")
  card.count:SetPoint("TOPRIGHT", -5, -5)
  card.new = Widgets.Text(overlay, "GameFontNormalSmall")
  card.new:SetPoint("TOPLEFT", 5, -5)
  card.new:SetText(Utils.color(L["new"], colors.NEW))

  card:SetScript("OnClick", function(self)
    PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
    selectLook(self.result.look)
  end)
  card:SetScript("OnEnter", function(self)
    local look = private.Atlas.data.looks[self.result.look]
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(look.name)
    GameTooltip:AddLine(look.group, 0.8, 0.8, 0.8)
    for index, id in ipairs(self.result.creatures) do
      if index > 12 then
        GameTooltip:AddLine(string.format(L["and_n_more"], #self.result.creatures - 12), 0.7, 0.7, 0.7)
        break
      end
      local creature = private.Atlas.GetCreature(id)
      local name = coloredName(creature) .. "  " .. Utils.color(levelText(creature), colors.NOTE)
      GameTooltip:AddDoubleLine(name, creature.zone, 1, 1, 1, 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
  end)
  card:SetScript("OnLeave", function()
    GameTooltip:Hide()
  end)
  return card
end

---------------------------------------------------------------------------------------------
-- The filters
---------------------------------------------------------------------------------------------

--- A whole number typed in a box, or nil
--- @param text string
--- @return number?
local function typedLevel(text)
  local level = tonumber(text)
  return level and level > 0 and math.floor(level) or nil
end

--- @param parent Frame
--- @return Frame
local function createFilters(parent)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetSize(GRID_WIDTH + GAP + DETAIL_WIDTH, FILTER_HEIGHT)
  local data = private.Atlas.data

  bar.zone = Widgets.Picker(bar, 168, function()
    local items = { { value = nil, text = L["any_zone"] } }
    for _, zone in ipairs(private.Atlas.Zones()) do
      table.insert(items, { value = zone, text = zone })
    end
    return items
  end, function(zone)
    state.zone = zone
    PetsTab.Update()
  end)
  bar.zone:SetPoint("TOPLEFT", 0, 0)

  bar.ability = Widgets.Picker(bar, 150, function()
    local items = { { value = nil, text = L["any_ability"] } }
    for _, key in ipairs(data.abilityOrder) do
      local ability = data.abilities[key]
      if ability.source == "wild" and #ability.families > 0 then
        table.insert(items, { value = key, text = ability.name, icon = private.constants.ICON_PATH .. ability.icon })
      end
    end
    return items
  end, function(key)
    state.ability, state.rank = key, nil
    showState()
    PetsTab.Update()
  end)
  bar.ability:SetPoint("LEFT", bar.zone, "RIGHT", 4, 0)

  bar.rank = Widgets.Picker(bar, 84, function()
    local items = { { value = nil, text = L["any_rank"] } }
    for rank in ipairs(state.ability and data.abilities[state.ability].ranks or {}) do
      local label = string.format(L["rank_n"], rank)
      if private.Hunter.IsNew(state.ability, rank) then
        label = Utils.color(label, colors.NEW)
      end
      table.insert(items, { value = rank, text = label })
    end
    return items
  end, function(rank)
    state.rank = rank
    PetsTab.Update()
  end)
  bar.rank:SetPoint("LEFT", bar.ability, "RIGHT", 4, 0)

  bar.speed = Widgets.Picker(bar, 104, function()
    local items = { { value = nil, text = L["any_speed"] } }
    for _, speed in ipairs(private.Atlas.Speeds()) do
      table.insert(items, { value = speed, text = string.format(L["speed_n"], Utils.speedText(speed)) })
    end
    return items
  end, function(speed)
    state.speed = speed
    PetsTab.Update()
  end)
  bar.speed:SetPoint("LEFT", bar.rank, "RIGHT", 4, 0)

  bar.diet = Widgets.Picker(bar, 96, function()
    local items = { { value = nil, text = L["any_diet"] } }
    for _, food in ipairs(private.Atlas.Diets()) do
      table.insert(items, { value = food, text = food })
    end
    return items
  end, function(food)
    state.diet = food
    PetsTab.Update()
  end)
  bar.diet:SetPoint("LEFT", bar.speed, "RIGHT", 4, 0)

  bar.here = Widgets.Button(bar, L["button_here"], 74, function()
    local zone = private.Maps.CurrentZone()
    if zone then
      PetsTab.ShowZone(zone)
    else
      PetAtlas:Print(L["here_unknown"])
    end
  end)
  bar.here:SetPoint("TOPRIGHT", -78, 0)
  Widgets.Tooltip(bar.here, L["button_here"], L["button_here_tip"])
  bar.reset = Widgets.Button(bar, L["button_reset"], 74, function()
    resetState()
    showState()
    PetsTab.Update()
  end)
  bar.reset:SetPoint("TOPRIGHT", 0, 0)

  -- Second row
  local levels = Widgets.Text(bar)
  levels:SetPoint("TOPLEFT", 2, -34)
  levels:SetText(L["level"])
  bar.minLevel = Widgets.EditBox(bar, 28, function(text)
    state.minLevel = typedLevel(text)
    PetsTab.Update()
  end)
  bar.minLevel:SetPoint("LEFT", levels, "RIGHT", 10, 0)
  bar.minLevel:SetNumeric(true)
  bar.minLevel:SetMaxLetters(2)
  local dash = Widgets.Text(bar)
  dash:SetPoint("LEFT", bar.minLevel, "RIGHT", 4, 0)
  dash:SetText("-")
  bar.maxLevel = Widgets.EditBox(bar, 28, function(text)
    state.maxLevel = typedLevel(text)
    PetsTab.Update()
  end)
  bar.maxLevel:SetPoint("LEFT", dash, "RIGHT", 9, 0)
  bar.maxLevel:SetNumeric(true)
  bar.maxLevel:SetMaxLetters(2)

  -- Each check box goes after the label of the one before it
  local function check(key, label, tip, after)
    local box = Widgets.Check(bar, label, function(checked)
      state[key] = checked
      PetsTab.Update()
    end)
    box:SetPoint("LEFT", after, "RIGHT", after.Text and after.Text:GetStringWidth() + 10 or 12, 0)
    Widgets.Tooltip(box, label, tip)
    bar[key] = box
    return box
  end
  local canTame = check("canTame", L["filter_can_tame"], L["filter_can_tame_tip"], bar.maxLevel)
  local newOnly = check("newOnly", L["filter_new"], L["filter_new_tip"], canTame)
  local rare = check("rare", L["filter_rare"], L["filter_rare_tip"], newOnly)
  local outdoors = check("outdoors", L["filter_outdoors"], L["filter_outdoors_tip"], rare)
  check("wishlist", L["filter_wishlist"], L["filter_wishlist_tip"], outdoors)
  return bar
end

---------------------------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------------------------

--- Makes the tab's frames. Called once, when the tab is first shown.
--- @param parent Frame
--- @return Frame
function PetsTab.Create(parent)
  panel = CreateFrame("Frame", nil, parent)
  panel:SetAllPoints()
  local data = private.Atlas.data

  -- Left: search and families
  panel.search = Widgets.EditBox(panel, RAIL_WIDTH - 10, function(text)
    state.text = Utils.trim(text) ~= "" and text or nil
    PetsTab.Update()
  end)
  panel.search:SetPoint("TOPLEFT", 8, -1)
  local hint = Widgets.Text(panel.search)
  hint:SetPoint("LEFT", 2, 0)
  hint:SetText(Utils.color(L["search_hint"], colors.KNOWN))
  panel.search:HookScript("OnTextChanged", function(self)
    hint:SetShown(self:GetText() == "")
  end)
  Widgets.Tooltip(panel.search, L["search"], L["search_tip"])

  local families = { false }
  for _, key in ipairs(data.familyOrder) do
    table.insert(families, key)
  end
  panel.families = Widgets.List(panel, RAIL_WIDTH, 19 * 24, 24, function(list, width)
    local row = Widgets.Row(list)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 3, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = Widgets.Text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", 28, 0)
    row.count = Widgets.Text(row, nil, "RIGHT")
    row.count:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnClick", function(self)
      PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
      state.family = self.item or nil
      PetsTab.Update()
    end)
    return row
  end, function(row, key)
    -- The number is what choosing the family shows, with the filters as they are: one with
    -- nothing to show is dimmed
    local family = key and data.families[key]
    local count = family and (familyCounts[key] or 0) or familyTotal
    row.icon:SetTexture(family and private.constants.ICON_PATH .. family.icon or private.constants.ADDON_ICON)
    row.icon:SetDesaturated(count == 0)
    row.icon:SetAlpha(count == 0 and 0.5 or 1)
    row.name:SetText(Utils.color(family and family.name or L["all_families"], count == 0 and colors.KNOWN or colors.WHITE))
    row.count:SetText(count > 0 and Utils.color(count, colors.KNOWN) or "")
    row:SetSelected((key or nil) == state.family)
  end)
  panel.families:SetPoint("TOPLEFT", 2, -28)
  panel.families:SetItems(families)

  -- Top: filters
  panel.filters = createFilters(panel)
  panel.filters:SetPoint("TOPLEFT", RAIL_WIDTH + 10, 0)

  -- Middle: the looks
  local grid = CreateFrame("Frame", nil, panel)
  grid:SetSize(GRID_WIDTH, GRID_HEIGHT)
  grid:SetPoint("TOPLEFT", RAIL_WIDTH + 10, -FILTER_HEIGHT)
  grid:EnableMouseWheel(true)
  grid:SetScript("OnMouseWheel", function(_, delta)
    local to = math.max(1, math.min(page - delta, pageCount()))
    if to ~= page then
      page = to
      showPage()
    end
  end)
  panel.cards = {}
  for index = 1, COLUMNS * ROWS do
    panel.cards[index] = createCard(grid, index)
  end
  panel.none = Widgets.Text(grid, "GameFontDisable", "CENTER")
  panel.none:SetPoint("CENTER")
  panel.none:SetWidth(GRID_WIDTH - 60)
  panel.none:SetWordWrap(true)
  panel.none:SetText(L["no_results"])

  panel.previous = Widgets.Button(panel, "<", 28, function()
    page = page - 1
    showPage()
  end)
  panel.previous:SetPoint("TOPLEFT", grid, "BOTTOMLEFT", 0, -6)
  panel.next = Widgets.Button(panel, ">", 28, function()
    page = page + 1
    showPage()
  end)
  panel.next:SetPoint("LEFT", panel.previous, "RIGHT", 96, 0)
  panel.pageText = Widgets.Text(panel, "GameFontHighlightSmall", "CENTER")
  panel.pageText:SetPoint("LEFT", panel.previous, "RIGHT", 0, 0)
  panel.pageText:SetPoint("RIGHT", panel.next, "LEFT", 0, 0)
  panel.total = Widgets.Text(panel, "GameFontHighlightSmall", "RIGHT")
  panel.total:SetPoint("TOPRIGHT", grid, "BOTTOMRIGHT", -2, -11)

  -- Right: the chosen look
  panel.detail = createDetail(panel)
  panel.detail:SetPoint("TOPLEFT", grid, "TOPRIGHT", GAP, 0)
  panel.empty = Widgets.Panel(panel)
  panel.empty:SetAllPoints(panel.detail)
  panel.empty:Hide()

  panel:SetScript("OnHide", function()
    -- Nothing is waited for while the tab can't be seen
    for _, card in ipairs(panel.cards) do
      private.Models.Clear(card.model)
      card.shown = nil
    end
    private.Models.Clear(panel.detail.model)
  end)
  panel:SetScript("OnShow", function()
    PetsTab.Update()
    showModel()
  end)
  showState()
  -- A tab made while the window is open isn't told it's shown: it fills itself
  PetsTab.Update()
  return panel
end

--- Searches again with the filters as they are, and shows what's found
function PetsTab.Update()
  if not panel then
    return
  end
  buildFilter()
  local count
  results, count = private.Atlas.Search(filter)
  familyCounts, familyTotal = private.Atlas.FamilyCounts(filter)
  panel.families:Refresh()
  panel.none:SetShown(#results == 0)
  if #results == 0 and state.family and familyTotal > 0 then
    -- The filters find something, only not in this family
    local family = private.Atlas.data.families[state.family].name
    panel.none:SetText(string.format(L["no_results_family"], family, familyTotal))
  else
    panel.none:SetText(L["no_results"])
  end
  panel.total:SetText(string.format(L["total_found"], #results, count))

  -- The look that was selected stays so when it's still there, and its page is shown
  local found
  for index, result in ipairs(results) do
    if result.look == selectedLook then
      found = index
      break
    end
  end
  if found then
    page = math.ceil(found / (COLUMNS * ROWS))
  else
    page = 1
    selectedLook = results[1] and results[1].look or nil
  end
  showPage()
  showDetail()
end

--- Shows what can be tamed in a zone
--- @param zone string
function PetsTab.ShowZone(zone)
  resetState()
  state.zone = zone
  showState()
  PetsTab.Update()
end

--- Shows what a search finds
--- @param text string
function PetsTab.ShowSearch(text)
  resetState()
  state.text = text
  showState()
  PetsTab.Update()
end

--- Shows the creatures that teach an ability, at a rank or at any
--- @param key string
--- @param rank number?
function PetsTab.ShowTeachers(key, rank)
  resetState()
  state.ability, state.rank = key, rank
  showState()
  PetsTab.Update()
end

--- Shows one creature: its family's looks, with its own selected
--- @param id number Npc id
function PetsTab.ShowCreature(id)
  local creature = private.Atlas.GetCreature(id)
  if not creature then
    return
  end
  resetState()
  state.family = creature.family
  showState()
  selectedLook, selectedCreature = creature.looks[1], id
  PetsTab.Update()
  selectCreature(id)
  showModel()
  for index, other in ipairs(panel.detail.list.items) do
    if other == id then
      panel.detail.list:ScrollTo(index)
    end
  end
end
