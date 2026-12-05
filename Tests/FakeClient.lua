---------------------------------------------------------------------------------------------
--  A stand-in for the game client, to load the whole addon from the terminal and drive it.
--
--  Frames and regions only have the methods listed here, which are ones the real client has:
--  a call to one that isn't listed is an error, as is reading a global the game doesn't have.
--  Both catch a mistyped name before the game does.
---------------------------------------------------------------------------------------------
local Fake = { frames = {}, printed = {}, waypoints = {}, sounds = 0, fetching = {} }

---------------------------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------------------------

local function noop() end

local REGION = {
  "SetPoint", "ClearAllPoints", "SetAllPoints", "SetAlpha", "SetParent", "SetScale",
}
local FRAME = {
  "SetFrameStrata", "SetFrameLevel", "EnableMouse", "EnableMouseWheel", "SetMovable", "SetClampedToScreen",
  "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "SetToplevel", "Raise", "SetHitRectInsets", "SetID",
}
local KINDS = {
  Frame = {},
  Button = { "RegisterForClicks" },
  CheckButton = { "RegisterForClicks" },
  EditBox = { "SetAutoFocus", "SetFontObject", "ClearFocus", "SetFocus", "SetNumeric", "SetMaxLetters" },
  Slider = { "SetOrientation", "SetValueStep", "SetObeyStepOnDrag", "SetThumbTexture" },
  PlayerModel = { "SetCamDistanceScale", "SetPortraitZoom", "SetPosition" },
  GameTooltip = { "ClearLines" },
}
local TEXTURE = { "SetTexCoord", "SetDesaturated", "SetVertexColor", "SetColorTexture" }
local FONTSTRING = { "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetFontObject", "SetTextColor", "SetSpacing" }
local SCRIPTS = {
  Frame = { "OnShow", "OnHide", "OnUpdate", "OnEvent", "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp", "OnMouseWheel", "OnDragStart", "OnDragStop", "OnSizeChanged" },
  Button = { "OnClick" },
  CheckButton = { "OnClick" },
  EditBox = { "OnTextChanged", "OnEscapePressed", "OnEnterPressed" },
  Slider = { "OnValueChanged" },
  PlayerModel = { "OnModelLoaded" },
  GameTooltip = { "OnTooltipSetUnit" },
}

--- What every region has: a size, a place, and being shown or not
local function region(object, parent)
  object.parent = parent
  object.shown = true
  object.width, object.height = 0, 0
  for _, method in ipairs(REGION) do
    object[method] = noop
  end
  function object:SetSize(width, height)
    assert(type(width) == "number" and type(height) == "number", "SetSize needs two numbers")
    self.width, self.height = width, height
  end
  function object:SetWidth(width)
    assert(type(width) == "number", "SetWidth needs a number")
    self.width = width
  end
  function object:SetHeight(height)
    assert(type(height) == "number", "SetHeight needs a number")
    self.height = height
  end
  function object:GetWidth()
    return self.width
  end
  function object:GetHeight()
    return self.height
  end
  function object:GetParent()
    return self.parent
  end
  function object:GetScale()
    return 1
  end
  function object:GetEffectiveScale()
    return 1
  end
  function object:IsShown()
    return self.shown
  end
  function object:IsVisible()
    local frame = self
    while frame do
      if not frame.shown then
        return false
      end
      frame = frame.parent
    end
    return true
  end
  function object:IsMouseOver()
    return false
  end
  function object:Show()
    self:SetShown(true)
  end
  function object:Hide()
    self:SetShown(false)
  end
  -- As in the game, a frame is told it's shown or hidden when that changes on screen: by its
  -- own doing, or by a frame it's in
  function object:SetShown(shown)
    assert(type(shown) == "boolean", "SetShown needs a boolean, got " .. type(shown))
    if self.shown == shown then
      return
    end
    local outside = not self.parent or self.parent:IsVisible()
    self.shown = shown
    if outside then
      Fake.Tell(self, shown and "OnShow" or "OnHide")
    end
  end
  if parent then
    parent.children = parent.children or {}
    table.insert(parent.children, object)
  end
  return object
end

local function texture(parent)
  local object = region({ kind = "Texture" }, parent)
  for _, method in ipairs(TEXTURE) do
    object[method] = noop
  end
  function object:SetTexture(file)
    self.texture = file
  end
  return object
end

local function fontString(parent)
  local object = region({ kind = "FontString", text = "" }, parent)
  for _, method in ipairs(FONTSTRING) do
    object[method] = noop
  end
  function object:SetText(text)
    assert(text == nil or type(text) == "string" or type(text) == "number", "SetText needs a string, got " .. type(text))
    self.text = tostring(text or "")
  end
  function object:GetText()
    return self.text
  end
  function object:GetStringWidth()
    -- Colour codes and textures aren't drawn as letters
    local plain = self.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "xx")
    return #plain * 6
  end
  return object
end

--- Tells a frame and the shown frames in it that they came on screen, or left it
function Fake.Tell(frame, script)
  if frame.scripts then
    Fake.Fire(frame, script)
  end
  for _, child in ipairs(frame.children or {}) do
    if child.shown then
      Fake.Tell(child, script)
    end
  end
end

--- Runs a frame's script and what was hooked on it
function Fake.Fire(frame, script, ...)
  local handler = frame.scripts[script]
  if handler then
    handler(frame, ...)
  end
  for _, hook in ipairs(frame.hooks[script] or {}) do
    hook(frame, ...)
  end
end

local function hasScript(kind, script)
  for _, list in ipairs({ SCRIPTS.Frame, SCRIPTS[kind] or {} }) do
    for _, name in ipairs(list) do
      if name == script then
        return true
      end
    end
  end
  return false
end

function Fake.CreateFrame(kind, name, parent, template)
  assert(KINDS[kind], "unknown kind of frame: " .. tostring(kind))
  local frame = region({ kind = kind, name = name, template = template, scripts = {}, hooks = {}, level = 1 }, parent)
  for _, list in ipairs({ FRAME, KINDS[kind] }) do
    for _, method in ipairs(list) do
      frame[method] = noop
    end
  end
  if parent then
    frame.level = (parent.level or 1) + 1
  end
  function frame:GetFrameLevel()
    return self.level
  end
  function frame:SetFrameLevel(level)
    self.level = level
  end
  function frame:GetChildren()
    local frames = {}
    for _, child in ipairs(self.children or {}) do
      if child.scripts then
        table.insert(frames, child)
      end
    end
    return unpack(frames)
  end
  function frame:SetScript(script, handler)
    assert(hasScript(self.kind, script), self.kind .. " has no script " .. tostring(script))
    assert(handler == nil or type(handler) == "function", script .. " needs a function")
    self.scripts[script] = handler
  end
  function frame:GetScript(script)
    return self.scripts[script]
  end
  function frame:HasScript(script)
    return hasScript(self.kind, script)
  end
  function frame:HookScript(script, handler)
    assert(hasScript(self.kind, script), self.kind .. " has no script " .. tostring(script))
    assert(type(handler) == "function", script .. " needs a function")
    self.hooks[script] = self.hooks[script] or {}
    table.insert(self.hooks[script], handler)
  end
  function frame:CreateTexture()
    return texture(self)
  end
  function frame:CreateFontString()
    return fontString(self)
  end
  function frame:RegisterEvent() end

  if template and template:find("Backdrop") then
    frame.SetBackdrop, frame.SetBackdropColor, frame.SetBackdropBorderColor = noop, noop, noop
  end
  if template == "BasicFrameTemplateWithInset" then
    frame.TitleText = fontString(frame)
  end
  if kind == "Button" or kind == "CheckButton" then
    frame.enabled = true
    frame.label = fontString(frame)
    function frame:SetText(text)
      self.label:SetText(text)
    end
    function frame:GetText()
      return self.label:GetText()
    end
    function frame:SetEnabled(enabled)
      assert(type(enabled) == "boolean", "SetEnabled needs a boolean, got " .. type(enabled))
      self.enabled = enabled
    end
    function frame:IsEnabled()
      return self.enabled
    end
    function frame:Click(button)
      if self.enabled and self:IsVisible() then
        if self.kind == "CheckButton" then
          self.checked = not self.checked
        end
        Fake.Fire(self, "OnClick", button or "LeftButton")
      end
    end
  end
  if kind == "CheckButton" then
    frame.checked = false
    if template == "UICheckButtonTemplate" then
      frame.Text = fontString(frame)
    end
    function frame:SetChecked(checked)
      self.checked = checked and true or false
    end
    function frame:GetChecked()
      return self.checked
    end
  end
  if kind == "EditBox" then
    frame.text = ""
    function frame:SetText(text)
      assert(type(text) == "string", "EditBox:SetText needs a string")
      self.text = text
      Fake.Fire(self, "OnTextChanged", false)
    end
    function frame:GetText()
      return self.text
    end
    --- As if the user typed it
    function frame:Type(text)
      self.text = text
      Fake.Fire(self, "OnTextChanged", true)
    end
  end
  if kind == "Slider" then
    frame.value, frame.min, frame.max = 0, 0, 0
    function frame:SetMinMaxValues(min, max)
      self.min, self.max = min, max
      if self.value > max then
        self:SetValue(max)
      end
    end
    function frame:SetValue(value)
      value = math.max(self.min, math.min(self.max, value))
      if value ~= self.value then
        self.value = value
        Fake.Fire(self, "OnValueChanged", value)
      end
    end
    function frame:GetValue()
      return self.value
    end
  end
  if kind == "PlayerModel" then
    -- A model comes one update after it's asked for. Not for a creature Fake.noModel names, which
    -- the server never tells of; and for one Fake.unmet names, which the client hasn't met, the
    -- first asking only fetches the answer: the model comes to who asks after that.
    function frame:SetCreature(npc)
      assert(type(npc) == "number", "SetCreature needs a number")
      self.asked, self.display, self.file = npc, nil, nil
      Fake.modelRequests = (Fake.modelRequests or 0) + 1
      if Fake.unmet and Fake.unmet[npc] then
        self.asked = nil
        Fake.fetching[npc] = true
      end
    end
    function frame:SetDisplayInfo(display)
      assert(type(display) == "number", "SetDisplayInfo needs a number")
      self.asked, self.display, self.file = nil, display, display
    end
    function frame:ClearModel()
      self.asked, self.display, self.file = nil, nil, nil
    end
    function frame:GetModelFileID()
      return self.file
    end
    function frame:GetDisplayInfo()
      return self.display or 0
    end
    function frame:SetFacing(facing)
      assert(type(facing) == "number", "SetFacing needs a number")
      self.facing = facing
    end
  end
  if kind == "GameTooltip" then
    frame.lines = {}
    function frame:SetOwner(owner)
      assert(type(owner) == "table", "SetOwner needs a frame")
      self.lines = {}
    end
    function frame:AddLine(text)
      assert(type(text) == "string", "AddLine needs a string, got " .. type(text))
      table.insert(self.lines, text)
    end
    function frame:AddDoubleLine(left, right)
      assert(type(left) == "string" and type(right) == "string", "AddDoubleLine needs two strings")
      table.insert(self.lines, left .. " | " .. right)
    end
    function frame:GetUnit()
      return Fake.unit and Fake.unit.name, Fake.unit and "mouseover"
    end
  end
  table.insert(Fake.frames, frame)
  if name then
    rawset(_G, name, frame)
  end
  return frame
end

--- Lets time pass: every shown frame with an OnUpdate gets it, and asked-for models arrive
function Fake.Update(elapsed, times)
  for _ = 1, times or 1 do
    for npc in pairs(Fake.fetching) do
      Fake.fetching[npc] = nil
      if Fake.unmet then
        Fake.unmet[npc] = nil
      end
    end
    for _, frame in ipairs(Fake.frames) do
      if frame.kind == "PlayerModel" and frame.asked then
        if not (Fake.noModel and Fake.noModel[frame.asked]) then
          frame.display, frame.file = 100000 + frame.asked, 200000 + frame.asked
          frame.asked = nil
          Fake.Fire(frame, "OnModelLoaded")
        end
      end
    end
    for _, frame in ipairs(Fake.frames) do
      if frame.scripts.OnUpdate and frame:IsVisible() then
        frame.scripts.OnUpdate(frame, elapsed or 0.05)
      end
    end
  end
end

---------------------------------------------------------------------------------------------
-- Libraries
---------------------------------------------------------------------------------------------

local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local result = {}
  for key, inner in pairs(value) do
    result[key] = copy(inner)
  end
  return result
end

local function libraries()
  local locale = setmetatable({}, {
    __index = function(_, key)
      error("no string for L[" .. tostring(key) .. "]", 2)
    end,
  })
  local libs = {}
  libs["AceLocale-3.0"] = {
    NewLocale = function()
      return locale
    end,
    GetLocale = function()
      return locale
    end,
  }
  libs["AceAddon-3.0"] = {
    NewAddon = function(_, name)
      local addon = { name = name, commands = {}, events = {} }
      function addon:RegisterChatCommand(command, method)
        self.commands[command] = method
      end
      function addon:RegisterEvent(event, handler)
        assert(type(event) == "string" and type(handler) == "function", "RegisterEvent needs an event and a function")
        if Fake.unknownEvents and Fake.unknownEvents[event] then
          error("Attempt to register unknown event " .. event)
        end
        self.events[event] = handler
      end
      function addon:Print(text)
        assert(type(text) == "string", "Print needs a string")
        table.insert(Fake.printed, text)
      end
      return addon
    end,
  }
  libs["AceDB-3.0"] = {
    New = function(_, _, defaults)
      local db = copy(defaults)
      db.RegisterCallback = noop
      return db
    end,
  }
  libs["AceConfig-3.0"] = {
    RegisterOptionsTable = function(_, name, options)
      Fake.options = Fake.options or {}
      Fake.options[name] = options
    end,
  }
  libs["AceConfigDialog-3.0"] = {
    AddToBlizOptions = function()
      return {}, 42
    end,
    Open = noop,
  }
  libs["AceDBOptions-3.0"] = {
    GetOptionsTable = function()
      return { name = "Profiles", type = "group", args = {} }
    end,
  }
  local objects, registered = {}, {}
  libs["LibDataBroker-1.1"] = {
    GetDataObjectByName = function(_, name)
      return objects[name]
    end,
    NewDataObject = function(_, name, object)
      objects[name] = object
      Fake.launcher = object
      return object
    end,
  }
  libs["LibDBIcon-1.0"] = {
    Register = function(_, name)
      registered[name] = true
      Fake.minimapButton = true
    end,
    IsRegistered = function(_, name)
      return registered[name] == true
    end,
    Show = function(_, name)
      Fake.minimapButton = registered[name] == true
    end,
    Hide = function()
      Fake.minimapButton = false
    end,
    Refresh = noop,
  }
  return setmetatable({}, {
    __call = function(_, name)
      return libs[name] or error("no library " .. tostring(name))
    end,
    __index = {
      GetLibrary = function(_, name)
        return libs[name] or error("no library " .. tostring(name))
      end,
    },
  })
end

---------------------------------------------------------------------------------------------
-- The game's globals
---------------------------------------------------------------------------------------------

-- Globals the addon asks for that may not be there: reading them is nil, not an error
local OPTIONAL = {
  TomTom = true, QuestieLoader = true, TooltipDataProcessor = true, Enum = true, SOUNDKIT = true,
  GetNumCrafts = true, GetCraftInfo = true, Settings = true, WorldMapFrame = true, ToggleWorldMap = true,
  ShowUIPanel = true, InCombatLockdown = true, C_Map = true, GetRealZoneText = true, GetZoneText = true,
  PetAtlas = true, PetAtlasFrame = true, GameTypes = true, LibQuestieDB = true, PetAtlasSpawns = true,
}

--- Sets the game's globals up, fresh. `player` says who's playing: { class, level, zone }
function Fake.Install(player)
  Fake.frames, Fake.printed, Fake.waypoints, Fake.sounds = {}, {}, {}, 0
  Fake.unit, Fake.noModel, Fake.modelRequests, Fake.crafts, Fake.options = nil, nil, 0, nil, nil
  Fake.unmet, Fake.fetching = nil, {}
  Fake.launcher, Fake.minimapButton, Fake.openedOptions = nil, false, nil
  Fake.player = player or { class = "HUNTER", level = 30, zone = "Tirisfal Glades" }
  for name in pairs(OPTIONAL) do
    rawset(_G, name, nil)
  end

  local G = {}
  G.LibStub = libraries()
  G.CreateFrame = Fake.CreateFrame
  G.UIParent = Fake.CreateFrame("Frame", "UIParent")
  G.UIParent:SetSize(1365, 768)
  G.GameTooltip = Fake.CreateFrame("GameTooltip", "GameTooltip")
  G.UISpecialFrames = {}
  G.C_AddOns = {
    GetAddOnMetadata = function(_, field)
      return ({ Version = "0.0.0-test", ["X-GameType"] = "FOREVER" })[field]
    end,
  }
  G.strtrim = function(text)
    return (text:gsub("^%s*(.-)%s*$", "%1"))
  end
  G.hooksecurefunc = function(object, method, hook)
    local original = object[method]
    object[method] = function(...)
      local results = { original(...) }
      hook(...)
      return unpack(results)
    end
  end
  G.PlaySound = function(sound)
    assert(sound ~= nil, "PlaySound needs a sound")
    Fake.sounds = Fake.sounds + 1
  end
  G.GetCursorPosition = function()
    return 0, 0
  end
  G.IsShiftKeyDown = function()
    return false
  end
  G.UnitClass = function()
    return "Class", Fake.player.class
  end
  G.UnitLevel = function(unit)
    if unit == "player" then
      return Fake.player.level
    end
    return Fake.unit and Fake.unit.level or 0
  end
  G.UnitGUID = function(unit)
    return unit ~= "player" and Fake.unit and Fake.unit.guid or nil
  end
  G.UnitIsPlayer = function()
    return false
  end
  G.GetRealZoneText = function()
    return Fake.player.zone
  end
  G.GetZoneText = G.GetRealZoneText
  G.InCombatLockdown = function()
    return Fake.player.combat == true
  end
  -- Maps: Azeroth (947) with two zones, one of which shares its name with a cave in it
  local maps = {
    [1420] = { mapID = 1420, name = "Tirisfal Glades", mapType = 3, parentMapID = 947 },
    [1423] = { mapID = 1423, name = "Eastern Plaguelands", mapType = 3, parentMapID = 947 },
    [1500] = { mapID = 1500, name = "Tirisfal Glades", mapType = 5, parentMapID = 1420 },
  }
  G.C_Map = {
    GetMapChildrenInfo = function(root)
      local children = {}
      if root == 947 then
        for _, id in ipairs({ 1500, 1420, 1423 }) do
          table.insert(children, maps[id])
        end
      end
      return children
    end,
    GetMapInfo = function(id)
      return maps[id]
    end,
    GetBestMapForUnit = function()
      return 1420
    end,
    GetPlayerMapPosition = function()
      return { x = 0.2, y = 0.5 }
    end,
  }
  local canvas = Fake.CreateFrame("Frame")
  canvas:SetSize(1002, 668)
  -- As in the game, the map's art sits on the canvas thousands of levels up
  local art = Fake.CreateFrame("Frame", nil, canvas)
  art:SetAllPoints()
  art:SetFrameLevel(2920)
  local map = Fake.CreateFrame("Frame", "WorldMapFrame")
  map.shown = false
  map.GetCanvas = function()
    return canvas
  end
  map.GetMapID = function(self)
    return self.mapID
  end
  map.SetMapID = function(self, id)
    self.mapID = id
    self:OnMapChanged()
  end
  map.OnMapChanged = noop
  G.WorldMapFrame = map
  G.ToggleWorldMap = function()
    map:SetShown(not map.shown)
  end
  G.Settings = {
    OpenToCategory = function(category)
      Fake.openedOptions = category
    end,
  }
  G.GetNumCrafts = function()
    return Fake.crafts and #Fake.crafts or 0
  end
  G.GetCraftInfo = function(index)
    return unpack(Fake.crafts[index])
  end
  for name, value in pairs(G) do
    rawset(_G, name, value)
  end

  setmetatable(_G, {
    __index = function(_, name)
      if OPTIONAL[name] then
        return nil
      end
      error("the game has no global " .. tostring(name), 2)
    end,
  })
end

--- Loads the addon's files, in the order of its toc. The libraries are the fake ones.
--- @return table private The addon's private table
function Fake.LoadAddon(root)
  local private = {}
  local toc = assert(io.open(root .. "/PetAtlas.toc"))
  for line in toc:lines() do
    line = line:gsub("\r", ""):gsub("\\", "/")
    if line:match("%.lua$") then
      assert(loadfile(root .. "/" .. line))("PetAtlas", private)
    elseif line == "Locales/Locales.xml" then
      assert(loadfile(root .. "/Locales/enUS.lua"))("PetAtlas", private)
    end
  end
  toc:close()
  return private
end

--- Every frame of a kind that is on screen, in the order they were made
function Fake.Visible(kind, test)
  local found = {}
  for _, frame in ipairs(Fake.frames) do
    if frame.kind == kind and frame:IsVisible() and (not test or test(frame)) then
      table.insert(found, frame)
    end
  end
  return found
end

--- The visible button with a text on it
function Fake.ButtonNamed(text)
  local found = Fake.Visible("Button", function(frame)
    return frame.label.text == text
  end)
  return found[1] or error("no button named " .. text)
end

return Fake
