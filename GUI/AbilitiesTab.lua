---------------------------------------------------------------------------------------------
--  Abilities tab: every ability a pet can be taught, its ranks with what each costs, which
--  of them this hunter knows, and the creatures to tame to learn a rank.
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...
local L = LibStub("AceLocale-3.0"):GetLocale(private.ADDON_NAME)
local Widgets, Utils = private.widgets, private.utils

local AbilitiesTab = {}
private.AbilitiesTab = AbilitiesTab

local LIST_WIDTH = 216
local RIGHT_WIDTH = 760
local RANK_ROWS, RANK_HEIGHT = 8, 24
local TEACHER_ROWS, TEACHER_HEIGHT = 9, 20

local panel
local selectedAbility, selectedRank
local colors = private.constants.COLORS

--- The abilities shown: those a family that can be tamed learns, by name
--- @return string[] keys
local function abilityKeys()
  local data = private.Atlas.data
  local keys = {}
  for _, key in ipairs(data.abilityOrder) do
    if #data.abilities[key].families > 0 then
      table.insert(keys, key)
    end
  end
  return keys
end

--- How many ranks of an ability this character knows
--- @param key string
--- @return number
local function knownCount(key)
  local count = 0
  for rank in ipairs(private.Atlas.data.abilities[key].ranks) do
    if private.Hunter.Knows(key, rank) then
      count = count + 1
    end
  end
  return count
end

--- Shows who teaches the selected rank
local function showTeachers()
  local ability = private.Atlas.data.abilities[selectedAbility]
  local rank = ability.ranks[selectedRank]
  local teachers = rank.teachers and private.Atlas.TeachersOf(selectedAbility, selectedRank) or {}
  local title = string.format(L["rank_title"], ability.name, selectedRank)
  if not rank.teachers then
    panel.teachersTitle:SetText(title .. "  " .. Utils.color(L["from_trainer"], colors.NOTE))
  elseif #teachers == 0 then
    panel.teachersTitle:SetText(title .. "  " .. Utils.color(L["no_teacher_known"], colors.WARN))
  else
    panel.teachersTitle:SetText(title .. "  " .. Utils.color(string.format(L["taught_by_n"], #teachers), colors.NOTE))
  end
  panel.find:SetShown(#teachers > 0)
  panel.teachers:SetItems(teachers)
end

--- Shows the selected ability
local function showAbility()
  local data = private.Atlas.data
  local ability = data.abilities[selectedAbility]
  panel.icon:SetTexture(private.constants.ICON_PATH .. ability.icon)
  panel.name:SetText(ability.name)
  panel.desc:SetText(ability.desc)
  local families = {}
  for _, key in ipairs(ability.families) do
    table.insert(families, data.families[key].name)
  end
  panel.learners:SetText(
    Utils.color(L["learned_by"] .. ": ", colors.NOTE)
      .. (#families == #data.familyOrder and L["every_family"] or table.concat(families, ", "))
  )
  local ranks = {}
  for rank in ipairs(ability.ranks) do
    table.insert(ranks, rank)
  end
  panel.ranks:SetItems(ranks)
  panel.list:Refresh()
  showTeachers()
end

--- @param key string
--- @param rank number?
local function select(key, rank)
  local ability = private.Atlas.data.abilities[key]
  if not ability then
    return
  end
  selectedAbility = key
  -- Without a rank asked for: the first one not known yet, as that's the one to go and get
  if not rank or not ability.ranks[rank] then
    rank = 1
    if private.Hunter.IsHunter() and private.Hunter.HasRecords() then
      for index in ipairs(ability.ranks) do
        if not private.Hunter.Knows(key, index) then
          rank = index
          break
        end
      end
    end
  end
  selectedRank = rank
  showAbility()
end

--- Makes the tab's frames. Called once, when the tab is first shown.
--- @param parent Frame
--- @return Frame
function AbilitiesTab.Create(parent)
  panel = CreateFrame("Frame", nil, parent)
  panel:SetAllPoints()
  local data = private.Atlas.data

  -- Left: the abilities
  panel.list = Widgets.List(panel, LIST_WIDTH, 21 * 24, 24, function(list)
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
      select(self.item)
    end)
    return row
  end, function(row, key)
    local ability = data.abilities[key]
    row.icon:SetTexture(private.constants.ICON_PATH .. ability.icon)
    row.name:SetText(ability.name)
    local total, known = #ability.ranks, knownCount(key)
    if not private.Hunter.IsHunter() then
      row.count:SetText(Utils.color(total, colors.KNOWN))
    elseif known == total then
      row.count:SetText(Utils.color(known .. "/" .. total, colors.KNOWN))
    else
      row.count:SetText(Utils.color(known, colors.NEW) .. Utils.color("/" .. total, colors.KNOWN))
    end
    row:SetSelected(key == selectedAbility)
  end)
  panel.list:SetPoint("TOPLEFT", 2, -2)

  -- Right, top: the ability
  local right = CreateFrame("Frame", nil, panel)
  right:SetPoint("TOPLEFT", LIST_WIDTH + 12, 0)
  right:SetSize(RIGHT_WIDTH, 10)
  panel.icon = right:CreateTexture(nil, "ARTWORK")
  panel.icon:SetSize(40, 40)
  panel.icon:SetPoint("TOPLEFT", 0, -2)
  panel.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  panel.name = Widgets.Text(right, "GameFontNormalLarge")
  panel.name:SetPoint("TOPLEFT", 50, -2)
  panel.desc = Widgets.Text(right)
  panel.desc:SetPoint("TOPLEFT", 50, -21)
  panel.desc:SetWidth(RIGHT_WIDTH - 50)
  panel.desc:SetWordWrap(true)
  panel.learners = Widgets.Text(right)
  panel.learners:SetPoint("TOPLEFT", 0, -52)
  panel.learners:SetSize(RIGHT_WIDTH, 26)
  panel.learners:SetWordWrap(true)

  -- Right, middle: its ranks
  local header = CreateFrame("Frame", nil, right)
  header:SetPoint("TOPLEFT", 0, -84)
  header:SetSize(RIGHT_WIDTH, 16)
  local columns = {
    { 30, L["column_rank"] },
    { 96, L["column_pet_level"] },
    { 172, L["column_cost"] },
    { 236, L["column_effect"] },
  }
  for _, column in ipairs(columns) do
    local text = Widgets.Text(header, "GameFontNormalSmall")
    text:SetPoint("LEFT", column[1], 0)
    text:SetText(column[2])
  end
  local source = Widgets.Text(header, "GameFontNormalSmall", "RIGHT")
  source:SetPoint("RIGHT", -16, 0)
  source:SetText(L["column_source"])

  local ranksBox = Widgets.Panel(right)
  ranksBox:SetPoint("TOPLEFT", 0, -102)
  ranksBox:SetSize(RIGHT_WIDTH, RANK_ROWS * RANK_HEIGHT + 8)
  panel.ranks = Widgets.List(ranksBox, RIGHT_WIDTH - 8, RANK_ROWS * RANK_HEIGHT, RANK_HEIGHT, function(list, width)
    local row = Widgets.Row(list)
    row.known = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.known:SetSize(22, 22)
    row.known:SetPoint("LEFT", 2, 0)
    row.known:SetScript("OnClick", function(self)
      private.Hunter.SetKnown(selectedAbility, row.item, self:GetChecked() and true or false)
      panel.list:Refresh()
      panel.ranks:Refresh()
      private.PetsTab.Update()
    end)
    Widgets.Tooltip(row.known, L["known_check"], L["known_check_tip"])
    row.rank = Widgets.Text(row, "GameFontHighlight")
    row.rank:SetPoint("LEFT", 28, 0)
    row.level = Widgets.Text(row, "GameFontHighlight")
    row.level:SetPoint("LEFT", 94, 0)
    row.cost = Widgets.Text(row, "GameFontHighlight")
    row.cost:SetPoint("LEFT", 170, 0)
    row.desc = Widgets.Text(row)
    row.desc:SetPoint("LEFT", 234, 0)
    row.desc:SetWidth(width - 234 - 110)
    row.source = Widgets.Text(row, nil, "RIGHT")
    row.source:SetPoint("RIGHT", -6, 0)
    row:SetScript("OnClick", function(self)
      selectedRank = self.item
      panel.ranks:Refresh()
      showTeachers()
    end)
    row:SetScript("OnEnter", function(self)
      local ability = data.abilities[selectedAbility]
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(string.format(L["rank_title"], ability.name, self.item))
      GameTooltip:AddLine(ability.ranks[self.item].desc, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    return row
  end, function(row, rank)
    local entry = data.abilities[selectedAbility].ranks[rank]
    local isHunter = private.Hunter.IsHunter()
    row.known:SetShown(isHunter)
    row.known:SetChecked(private.Hunter.Knows(selectedAbility, rank))
    row.rank:SetText(string.format(L["rank_n"], rank))
    local tooLow = isHunter and entry.level > private.Hunter.Level()
    row.level:SetText(Utils.color(entry.level, tooLow and colors.WARN or colors.WHITE))
    row.cost:SetText(string.format(L["tp_n"], entry.tp))
    row.desc:SetText(entry.desc)
    if not entry.teachers then
      row.source:SetText(Utils.color(L["source_trainer"], colors.NOTE))
    elseif #entry.teachers == 0 then
      row.source:SetText(Utils.color(L["source_unknown"], colors.WARN))
    else
      row.source:SetText(string.format(#entry.teachers == 1 and L["source_creature"] or L["source_creatures"], #entry.teachers))
    end
    row:SetSelected(rank == selectedRank)
  end)
  panel.ranks:SetPoint("TOPLEFT", 4, -4)

  -- Right, bottom: who teaches the selected rank
  local teachersTop = -(102 + RANK_ROWS * RANK_HEIGHT + 8 + 14)
  panel.teachersTitle = Widgets.Text(right, "GameFontNormal")
  panel.teachersTitle:SetPoint("TOPLEFT", 0, teachersTop)
  panel.find = Widgets.Button(right, L["button_find_teachers"], 150, function()
    private.MainFrame.ShowTeachers(selectedAbility, selectedRank)
  end)
  panel.find:SetPoint("TOPRIGHT", 0, teachersTop + 5)
  Widgets.Tooltip(panel.find, L["button_find_teachers"], L["button_find_teachers_tip"])

  local teachersBox = Widgets.Panel(right)
  teachersBox:SetPoint("TOPLEFT", 0, teachersTop - 20)
  teachersBox:SetSize(RIGHT_WIDTH, TEACHER_ROWS * TEACHER_HEIGHT + 8)
  panel.teachers = Widgets.List(teachersBox, RIGHT_WIDTH - 8, TEACHER_ROWS * TEACHER_HEIGHT, TEACHER_HEIGHT, function(list)
    local row = Widgets.Row(list)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = Widgets.Text(row, "GameFontHighlight")
    row.name:SetPoint("LEFT", 26, 0)
    row.name:SetWidth(210)
    row.level = Widgets.Text(row, "GameFontHighlight")
    row.level:SetPoint("LEFT", 242, 0)
    row.family = Widgets.Text(row)
    row.family:SetPoint("LEFT", 300, 0)
    row.place = Widgets.Text(row)
    row.place:SetPoint("LEFT", 400, 0)
    row.place:SetPoint("RIGHT", -6, 0)
    row:SetScript("OnClick", function(self, button)
      if button == "RightButton" then
        private.Maps.ShowOnMap(private.Atlas.GetCreature(self.item))
      else
        private.MainFrame.ShowCreature(self.item)
      end
    end)
    row:SetScript("OnEnter", function(self)
      private.PetsTab.CreatureTooltip(self, private.Atlas.GetCreature(self.item))
    end)
    row:SetScript("OnLeave", function()
      GameTooltip:Hide()
    end)
    return row
  end, function(row, id)
    local creature = private.Atlas.GetCreature(id)
    local family = data.families[creature.family]
    row.icon:SetTexture(private.constants.ICON_PATH .. family.icon)
    row.name:SetText(private.PetsTab.ColoredName(creature))
    local tooHigh = private.Hunter.IsHunter() and (creature.min or 0) > private.Hunter.Level()
    row.level:SetText(Utils.color(private.PetsTab.LevelText(creature), tooHigh and colors.WARN or colors.WHITE))
    row.family:SetText(family.singular)
    row.place:SetText(Utils.color(creature.location, colors.NOTE))
  end)
  panel.teachers:SetPoint("TOPLEFT", 4, -4)

  panel.hint = Widgets.Text(right)
  panel.hint:SetPoint("TOPLEFT", teachersBox, "BOTTOMLEFT", 2, -6)
  panel.hint:SetWidth(RIGHT_WIDTH)
  panel.hint:SetWordWrap(true)
  panel.hint:SetText(Utils.color(private.Hunter.IsHunter() and L["abilities_hint_hunter"] or L["abilities_hint"], colors.NOTE))

  panel.list:SetItems(abilityKeys())
  panel:SetScript("OnShow", AbilitiesTab.Update)
  select(selectedAbility or abilityKeys()[1], selectedRank)
  return panel
end

--- Shows everything again, after what this character knows may have changed
function AbilitiesTab.Update()
  if not panel then
    return
  end
  panel.list:Refresh()
  panel.ranks:Refresh()
  panel.teachers:Refresh()
end

--- Shows an ability, at one of its ranks when given
--- @param key string
--- @param rank number?
function AbilitiesTab.Show(key, rank)
  if not panel then
    selectedAbility, selectedRank = key, rank
    return
  end
  select(key, rank)
  for index, other in ipairs(panel.list.items) do
    if other == key then
      panel.list:ScrollTo(index)
    end
  end
end
