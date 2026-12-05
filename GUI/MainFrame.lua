---------------------------------------------------------------------------------------------
--  Main window: a title, the tabs, and the tab that's shown. A tab's frames are only made
--  when it's first opened.
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...
local L = LibStub("AceLocale-3.0"):GetLocale(private.ADDON_NAME)
local Widgets, Utils = private.widgets, private.utils

local MainFrame = {}
private.MainFrame = MainFrame

local WIDTH, HEIGHT = 1014, 652
local INSET, BODY_TOP, FOOTER = 12, 62, 26

local TABS = {
  { key = "pets", label = "tab_pets", module = "PetsTab" },
  { key = "abilities", label = "tab_abilities", module = "AbilitiesTab" },
}

local frame
local panels, buttons = {}, {}
local current

--- Shows a tab, making it first when it never was shown
--- @param key string
local function showTab(key)
  current = key
  PetAtlas.db.char.lastTab = key
  for _, tab in ipairs(TABS) do
    local shown = tab.key == key
    if shown and not panels[tab.key] then
      panels[tab.key] = private[tab.module].Create(frame.body)
    end
    if panels[tab.key] then
      panels[tab.key]:SetShown(shown)
    end
    buttons[tab.key]:SetEnabled(not shown)
  end
end

local function create()
  frame = CreateFrame("Frame", "PetAtlasFrame", UIParent, "BasicFrameTemplateWithInset")
  frame:SetSize(WIDTH, HEIGHT)
  frame:SetPoint("CENTER")
  -- Where Blizzard's own panels are, under the world map: "Show on map" opens it over us
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetScript("OnShow", function(self)
    self:Raise()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN or 839)
  end)
  frame:SetScript("OnHide", function()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE or 840)
  end)
  frame:Hide()
  table.insert(UISpecialFrames, "PetAtlasFrame")
  if frame.TitleText then
    frame.TitleText:SetText(private.ADDON_NAME)
  end

  local previous
  for _, tab in ipairs(TABS) do
    local button = Widgets.Button(frame, L[tab.label], 110, function()
      PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB or 841)
      showTab(tab.key)
    end)
    if previous then
      button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
    else
      button:SetPoint("TOPLEFT", INSET, -30)
    end
    buttons[tab.key] = button
    previous = button
  end

  local options = Widgets.Button(frame, L["button_options"], 90, function()
    private.openOptions()
  end)
  options:SetPoint("TOPRIGHT", -INSET, -30)

  frame.body = CreateFrame("Frame", nil, frame)
  frame.body:SetPoint("TOPLEFT", INSET, -BODY_TOP)
  frame.body:SetPoint("BOTTOMRIGHT", -INSET, FOOTER)

  -- What to do when no ranks are known yet
  frame.status = Widgets.Text(frame, nil, "RIGHT")
  frame.status:SetPoint("BOTTOMRIGHT", -INSET - 2, 9)

  MainFrame.ApplySettings()
end

--- Says, at the bottom of the window, how much this hunter's known ranks are known
local function showStatus()
  local Hunter = private.Hunter
  if not Hunter.IsHunter() then
    frame.status:SetText(Utils.color(L["status_not_hunter"], private.constants.COLORS.KNOWN))
  elseif not Hunter.HasRecords() then
    frame.status:SetText(Utils.color(L["status_no_records"], private.constants.COLORS.WARN))
  else
    local known = 0
    for _, ranks in pairs(PetAtlas.db.char.knownRanks) do
      known = known + Utils.count(ranks)
    end
    frame.status:SetText(Utils.color(string.format(L["status_known"], known), private.constants.COLORS.KNOWN))
  end
end

--- Applies the settings the window depends on
function MainFrame.ApplySettings()
  if frame then
    frame:SetScale(PetAtlas.db.profile.scale or 1)
  end
end

--- Shows the window, on a tab: the one it was on when none is given
--- @param key string?
function MainFrame.ShowTab(key)
  if not frame then
    create()
  end
  showTab(key or current or PetAtlas.db.char.lastTab or "pets")
  showStatus()
  frame:Show()
end

function MainFrame.Toggle()
  if frame and frame:IsShown() then
    frame:Hide()
  else
    MainFrame.ShowTab()
  end
end

function MainFrame.Hide()
  if frame then
    frame:Hide()
  end
end

--- Shows everything again, after what this character knows may have changed
function MainFrame.Refresh()
  if not frame or not frame:IsShown() then
    return
  end
  showStatus()
  private.PetsTab.Update()
  private.AbilitiesTab.Update()
end

--- Shows what can be tamed in a zone, or says that the player's isn't one with anything to tame
--- @param zone string?
function MainFrame.ShowZone(zone)
  if not zone then
    PetAtlas:Print(L["here_unknown"])
    return
  end
  MainFrame.ShowTab("pets")
  private.PetsTab.ShowZone(zone)
end

--- @param text string
function MainFrame.ShowSearch(text)
  MainFrame.ShowTab("pets")
  private.PetsTab.ShowSearch(text)
end

--- @param id number Npc id
function MainFrame.ShowCreature(id)
  MainFrame.ShowTab("pets")
  private.PetsTab.ShowCreature(id)
end

--- Shows the creatures that teach a rank of an ability, in the Pets tab
--- @param key string
--- @param rank number?
function MainFrame.ShowTeachers(key, rank)
  MainFrame.ShowTab("pets")
  private.PetsTab.ShowTeachers(key, rank)
end

--- Shows an ability in the Abilities tab
--- @param key string
--- @param rank number?
function MainFrame.ShowAbility(key, rank)
  private.AbilitiesTab.Show(key, rank)
  MainFrame.ShowTab("abilities")
end
