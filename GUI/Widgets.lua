---------------------------------------------------------------------------------------------
--  Widgets: the frame building blocks the tabs share
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...

--- @class PetAtlasWidgets
local Widgets = {}
private.widgets = Widgets

--- A line of text
--- @param parent Frame
--- @param font string? Font object, GameFontHighlightSmall when not given
--- @param justify string? "LEFT" (the default), "CENTER" or "RIGHT"
--- @return FontString
function Widgets.Text(parent, font, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  text:SetJustifyH(justify or "LEFT")
  text:SetJustifyV("TOP")
  text:SetWordWrap(false)
  return text
end

--- A dark box with a thin border, to group things in
--- @param parent Frame
--- @return Frame
function Widgets.Panel(parent)
  local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  panel:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
  })
  panel:SetBackdropColor(0.04, 0.04, 0.05, 0.85)
  panel:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)
  return panel
end

--- Gives a frame a tooltip, shown while the mouse is over it
--- @param frame Frame
--- @param title string|fun(): string?
--- @param body (string|fun(): string?)?
function Widgets.Tooltip(frame, title, body)
  frame:HookScript("OnEnter", function(self)
    local heading = type(title) == "function" and title() or title
    if not heading then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(heading)
    local text = type(body) == "function" and body() or body
    if text then
      GameTooltip:AddLine(text, 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  frame:HookScript("OnLeave", function()
    GameTooltip:Hide()
  end)
end

--- A push button
--- @param parent Frame
--- @param label string
--- @param width number
--- @param onClick fun(self: Button, button: string)
--- @return Button
function Widgets.Button(parent, label, width, onClick)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width, 22)
  button:SetText(label)
  button:SetScript("OnClick", onClick)
  return button
end

--- A check box with its label on its right
--- @param parent Frame
--- @param label string
--- @param onClick fun(checked: boolean)
--- @return CheckButton
function Widgets.Check(parent, label, onClick)
  local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  check:SetSize(22, 22)
  local text = check.Text or check.text
  if not text then
    text = Widgets.Text(check)
    text:SetPoint("LEFT", check, "RIGHT", 1, 0)
  end
  check.Text = text
  text:SetFontObject("GameFontHighlightSmall")
  text:SetText(label)
  -- The label is part of what's clicked
  check:SetHitRectInsets(0, -math.min(140, text:GetStringWidth() + 4), 0, 0)
  check:SetScript("OnClick", function(self)
    PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
    onClick(self:GetChecked() and true or false)
  end)
  return check
end

--- A one-line text box. Escape gives the keyboard back, and so does Enter.
--- @param parent Frame
--- @param width number
--- @param onChange fun(text: string) Called when the user changes the text
--- @return EditBox
function Widgets.EditBox(parent, width, onChange)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(width, 20)
  box:SetAutoFocus(false)
  box:SetFontObject("GameFontHighlightSmall")
  box:SetScript("OnEscapePressed", box.ClearFocus)
  box:SetScript("OnEnterPressed", box.ClearFocus)
  box:SetScript("OnTextChanged", function(self, byUser)
    if byUser then
      onChange(self:GetText())
    end
  end)
  return box
end

--- A thin vertical scroll bar
--- @param parent Frame
--- @param onScroll fun(offset: number)
--- @return Slider
local function scrollBar(parent, onScroll)
  local bar = CreateFrame("Slider", nil, parent)
  bar:SetOrientation("VERTICAL")
  bar:SetWidth(8)
  bar:SetValueStep(1)
  if bar.SetObeyStepOnDrag then
    bar:SetObeyStepOnDrag(true)
  end
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  track:SetColorTexture(0, 0, 0, 0.4)
  local thumb = bar:CreateTexture(nil, "ARTWORK")
  thumb:SetColorTexture(0.55, 0.55, 0.6, 0.9)
  thumb:SetSize(8, 36)
  bar:SetThumbTexture(thumb)
  bar:SetMinMaxValues(0, 0)
  bar:SetValue(0)
  bar:SetScript("OnValueChanged", function(_, value)
    onScroll(math.floor(value + 0.5))
  end)
  return bar
end

--- A list that scrolls: as many rows as fit, each shown with the item it's on
--- @param parent Frame
--- @param width number
--- @param height number
--- @param rowHeight number
--- @param createRow fun(list: Frame, width: number): Frame Makes a row
--- @param updateRow fun(row: Frame, item: any, index: number) Shows an item in a row
--- @return Frame list With SetItems(items), Refresh() and ScrollTo(index)
function Widgets.List(parent, width, height, rowHeight, createRow, updateRow)
  local list = CreateFrame("Frame", nil, parent)
  list:SetSize(width, height)
  list.items, list.offset, list.rows = {}, 0, {}
  local visible = math.max(1, math.floor(height / rowHeight))

  for index = 1, visible do
    local row = createRow(list, width - 12)
    row:SetSize(width - 12, rowHeight)
    row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
    list.rows[index] = row
  end

  function list:Refresh()
    local last = math.max(0, #self.items - visible)
    self.offset = math.max(0, math.min(self.offset, last))
    self.bar:SetMinMaxValues(0, last)
    self.bar:SetShown(last > 0)
    if self.bar:GetValue() ~= self.offset then
      self.bar:SetValue(self.offset)
    end
    for index, row in ipairs(self.rows) do
      local item = self.items[self.offset + index]
      row.item = item
      row:SetShown(item ~= nil)
      if item ~= nil then
        updateRow(row, item, self.offset + index)
      end
    end
  end

  --- @param items any[]
  --- @param keepPlace boolean? Stays scrolled where it was, rather than going back to the top
  function list:SetItems(items, keepPlace)
    self.items = items
    if not keepPlace then
      self.offset = 0
    end
    self:Refresh()
  end

  --- Scrolls so that an item is in view
  function list:ScrollTo(index)
    if index <= self.offset then
      self.offset = index - 1
    elseif index > self.offset + visible then
      self.offset = index - visible
    end
    self:Refresh()
  end

  list.bar = scrollBar(list, function(offset)
    if offset ~= list.offset then
      list.offset = offset
      list:Refresh()
    end
  end)
  list.bar:SetPoint("TOPRIGHT", 0, 0)
  list.bar:SetPoint("BOTTOMRIGHT", 0, 0)

  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(self, delta)
    self.offset = self.offset - delta * 2
    self:Refresh()
  end)
  return list
end

--- A row of a list that can be clicked: lights up under the mouse, and can be marked selected
--- @param parent Frame
--- @return Button row With SetSelected(selected)
function Widgets.Row(parent)
  local row = CreateFrame("Button", nil, parent)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.08)
  row.selected = row:CreateTexture(nil, "BACKGROUND")
  row.selected:SetAllPoints()
  row.selected:SetColorTexture(0.67, 0.83, 0.45, 0.22)
  row.selected:Hide()
  function row:SetSelected(selected)
    self.selected:SetShown(selected and true or false)
  end
  return row
end

--- An icon button that is on or off, like a wishlist star
--- @param parent Frame
--- @param size number
--- @param texture string
--- @param onClick fun(self: Button, button: string)
--- @return Button button With SetOn(on): bright when on, dim when off
function Widgets.IconButton(parent, size, texture, onClick)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(size, size)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints()
  button.icon:SetTexture(texture)
  local highlight = button:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.2)
  button:SetScript("OnClick", onClick)
  function button:SetOn(on)
    self.icon:SetDesaturated(not on)
    self.icon:SetAlpha(on and 1 or 0.45)
  end
  return button
end

--- @class PetAtlasPickerItem
--- @field value any nil is the "any" choice
--- @field text string
--- @field icon string? Texture shown before the text

local PICKER_ROWS, PICKER_ROW_HEIGHT = 16, 18
local popup, catcher

--- The one list every picker opens, made when the first is opened
--- @return Frame
local function pickerPopup()
  if popup then
    return popup
  end
  -- Under the list and over everything else: a click anywhere but in the list closes it
  catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN")
  catcher:RegisterForClicks("AnyUp")
  catcher:SetScript("OnClick", function()
    popup:Hide()
  end)
  catcher:Hide()

  popup = Widgets.Panel(UIParent)
  popup:SetFrameStrata("FULLSCREEN_DIALOG")
  popup:SetBackdropColor(0.05, 0.05, 0.06, 0.97)
  popup:SetClampedToScreen(true)
  popup:Hide()
  popup:SetScript("OnHide", function(self)
    catcher:Hide()
    self.owner = nil
  end)
  popup.list = Widgets.List(popup, 220, PICKER_ROWS * PICKER_ROW_HEIGHT, PICKER_ROW_HEIGHT, function(list)
    local row = Widgets.Row(list)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(14, 14)
    row.icon:SetPoint("LEFT", 4, 0)
    row.text = Widgets.Text(row)
    row.text:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnClick", function(self)
      local owner = popup.owner
      popup:Hide()
      owner:SetValue(self.item.value, self.item.text)
      owner.onSelect(self.item.value)
    end)
    return row
  end, function(row, item)
    row.icon:SetShown(item.icon ~= nil)
    row.icon:SetTexture(item.icon)
    row.text:SetPoint("LEFT", item.icon and 22 or 6, 0)
    row.text:SetText(item.text)
    row:SetSelected(popup.owner ~= nil and item.value == popup.owner.value)
  end)
  popup.list:SetPoint("TOPLEFT", 5, -5)
  return popup
end

--- A box showing one choice, that opens a scrolling list to choose another from
--- @param parent Frame
--- @param width number
--- @param items fun(): PetAtlasPickerItem[] The choices, asked for each time the list opens
--- @param onSelect fun(value: any)
--- @return Button picker With SetValue(value, text) to show a choice as the selected one
function Widgets.Picker(parent, width, items, onSelect)
  local picker = CreateFrame("Button", nil, parent, "BackdropTemplate")
  picker:SetSize(width, 22)
  picker:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
  })
  picker:SetBackdropColor(0, 0, 0, 0.6)
  picker:SetBackdropBorderColor(0.5, 0.5, 0.55, 1)
  picker.onSelect = onSelect
  picker.label = Widgets.Text(picker)
  picker.label:SetPoint("LEFT", 7, 0)
  picker.label:SetPoint("RIGHT", -18, 0)
  local arrow = picker:CreateTexture(nil, "ARTWORK")
  arrow:SetSize(12, 12)
  arrow:SetPoint("RIGHT", -5, -2)
  arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
  local highlight = picker:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetPoint("TOPLEFT", 3, -3)
  highlight:SetPoint("BOTTOMRIGHT", -3, 3)
  highlight:SetColorTexture(1, 1, 1, 0.08)

  --- Shows a value as the selected one, without telling onSelect
  --- @param value any
  --- @param text string? The text to show for it, found among the items when not given
  function picker:SetValue(value, text)
    self.value = value
    if not text then
      for _, item in ipairs(items()) do
        if item.value == value then
          text = item.text
          break
        end
      end
    end
    self.label:SetText(text or "")
    -- The "any" choice is shown dimmed: nothing is filtered by it
    self.label:SetTextColor(value == nil and 0.6 or 1, value == nil and 0.6 or 1, value == nil and 0.6 or 1)
  end

  picker:SetScript("OnClick", function(self)
    local list = pickerPopup()
    if list:IsShown() and list.owner == self then
      list:Hide()
      return
    end
    local choices = items()
    local rows = math.min(#choices, PICKER_ROWS)
    list.owner = self
    list:SetSize(230, rows * PICKER_ROW_HEIGHT + 10)
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, 1)
    list.list:SetItems(choices)
    for index, item in ipairs(choices) do
      if item.value == self.value then
        list.list:ScrollTo(index)
      end
    end
    catcher:Show()
    list:Show()
    PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
  end)
  picker:SetScript("OnHide", function(self)
    if popup and popup.owner == self then
      popup:Hide()
    end
  end)
  return picker
end
