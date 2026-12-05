---------------------------------------------------------------------------------------------
--  Models: shows a creature in a PlayerModel frame, from its npc id.
--
--  The client finds a creature's model by asking the server (SetCreature). For a creature it
--  hasn't met, the first asking only fetches the answer: the model comes when it's asked for
--  again a moment later. So requests go out one a frame, each is asked again every couple of
--  seconds until its model is there, and when it never comes another creature of the same
--  look is shown in its place. The display id the client ends up with is kept in the saved
--  variables: the next time, the model is set from it at once.
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...

--- @class PetAtlasModels
local Models = {}
private.Models = Models

-- Requests not sent yet, in order, and those sent and waited for: both by model frame
local queue, queued, waiting = {}, {}, {}
local ticker

--- Whether a model frame has a model loaded
--- @param model PlayerModel
--- @return boolean
local function hasModel(model)
  if model.GetModelFileID then
    local ok, file = pcall(model.GetModelFileID, model)
    if ok and file and file ~= 0 then
      return true
    end
  end
  return false
end

--- The display id a model frame shows, when it has one
--- @param model PlayerModel
--- @return number?
local function displayOf(model)
  if not model.GetDisplayInfo then
    return nil
  end
  local ok, display = pcall(model.GetDisplayInfo, model)
  if ok and type(display) == "number" and display > 0 then
    return display
  end
  return nil
end

--- Ends a request: tells its frame whether a model came
--- @param model PlayerModel
--- @param request table
--- @param loaded boolean
local function finish(model, request, loaded)
  waiting[model] = nil
  if loaded and request.asked then
    local display = displayOf(model)
    if display then
      PetAtlas.db.global.displayIDs[request.asked] = display
    end
  end
  if request.callback then
    request.callback(loaded, request.candidates[request.index])
  end
end

--- Asks for the model of the candidate a request is on: from its display id when the client
--- told it before, else from the server
--- @param model PlayerModel
--- @param request table
--- @return boolean asked false when the client refused
local function ask(model, request)
  local npc = request.candidates[request.index]
  local display = PetAtlas.db.global.displayIDs[npc]
  request.elapsed, request.loaded = 0, false
  if model.ClearModel then
    pcall(model.ClearModel, model)
  end
  if display then
    request.asked = nil
    return (pcall(model.SetDisplayInfo, model, display))
  end
  request.asked = npc
  request.tries = request.tries + 1
  return (pcall(model.SetCreature, model, npc))
end

--- Moves a request on when its model hasn't come: the same creature is asked for again, as the
--- server's answer to the first asking is only used by the next; after a few times, the next
--- candidate is tried.
--- @param model PlayerModel
--- @param request table
local function retry(model, request)
  if not request.asked or request.tries >= private.constants.MODEL_TRIES then
    request.index, request.tries = request.index + 1, 0
    if request.index > math.min(#request.candidates, private.constants.MODEL_CANDIDATES) then
      request.index = 1
      finish(model, request, false)
      return
    end
  end
  if not ask(model, request) then
    retry(model, request)
  end
end

local function onUpdate(_, elapsed)
  -- One new request a frame
  local model = table.remove(queue, 1)
  if model then
    local request = queued[model]
    queued[model] = nil
    if request then
      waiting[model] = request
      if not ask(model, request) then
        retry(model, request)
      end
    end
  end

  for frame, request in pairs(waiting) do
    request.elapsed = request.elapsed + elapsed
    -- A client without GetModelFileID is asked for the display id instead, once it has had time to change
    if request.loaded or hasModel(frame) or (not frame.GetModelFileID and request.elapsed > 0.5 and displayOf(frame)) then
      finish(frame, request, true)
    elseif request.elapsed > private.constants.MODEL_RETRY then
      retry(frame, request)
    end
  end

  if #queue == 0 and next(waiting) == nil then
    ticker:Hide()
  end
end

--- Shows a creature in a model frame. Whatever the frame showed is cleared at once; the
--- callback is told when a model is there, or that none came.
---
--- Several creatures can be given, that look the same: the first is the one wanted, the others
--- stand in for it when the server doesn't say what it looks like.
--- @param model PlayerModel
--- @param candidates number|number[] Npc ids
--- @param callback (fun(loaded: boolean, npc: number))?
--- @param quick boolean? Rather than ask the server about the first, shows one whose looks are known already
function Models.Show(model, candidates, callback, quick)
  Models.Clear(model)
  if type(candidates) == "number" then
    candidates = { candidates }
  end
  local displays = PetAtlas.db.global.displayIDs
  if quick and not displays[candidates[1]] then
    for _, known in ipairs(candidates) do
      if displays[known] then
        local reordered = { known }
        for _, npc in ipairs(candidates) do
          if npc ~= known then
            table.insert(reordered, npc)
          end
        end
        candidates = reordered
        break
      end
    end
  end
  if not ticker then
    ticker = CreateFrame("Frame")
    ticker:SetScript("OnUpdate", onUpdate)
  end
  if not model.petAtlasHooked then
    model.petAtlasHooked = true
    model:HookScript("OnModelLoaded", function(self)
      local request = waiting[self]
      if request then
        request.loaded = true
      end
    end)
  end
  queued[model] = { candidates = candidates, index = 1, tries = 0, callback = callback }
  table.insert(queue, model)
  ticker:Show()
end

--- Empties a model frame and drops what it was waiting for
--- @param model PlayerModel
function Models.Clear(model)
  if queued[model] then
    queued[model] = nil
    for index, other in ipairs(queue) do
      if other == model then
        table.remove(queue, index)
        break
      end
    end
  end
  waiting[model] = nil
  if model.ClearModel then
    pcall(model.ClearModel, model)
  end
end

--- Makes a model frame turn with the left mouse button held, and zoom with the wheel
--- @param model PlayerModel
function Models.MakeInteractive(model)
  model.petAtlasFacing = 0.4
  model.petAtlasZoom = 1
  model:EnableMouse(true)
  model:EnableMouseWheel(true)
  model:SetScript("OnMouseDown", function(self, button)
    if button == "LeftButton" then
      self.petAtlasDragFrom = GetCursorPosition()
    end
  end)
  model:SetScript("OnMouseUp", function(self)
    self.petAtlasDragFrom = nil
  end)
  model:SetScript("OnMouseWheel", function(self, delta)
    self.petAtlasZoom = math.max(0.5, math.min(2.5, self.petAtlasZoom - delta * 0.1))
    if self.SetCamDistanceScale then
      pcall(self.SetCamDistanceScale, self, self.petAtlasZoom)
    end
  end)
  model:SetScript("OnUpdate", function(self, elapsed)
    if self.petAtlasDragFrom then
      local x = GetCursorPosition()
      self.petAtlasFacing = self.petAtlasFacing + (x - self.petAtlasDragFrom) * 0.012
      self.petAtlasDragFrom = x
    elseif self.petAtlasSpin and PetAtlas.db.profile.spinModel and not self:IsMouseOver() then
      self.petAtlasFacing = self.petAtlasFacing + elapsed * 0.5
    else
      return
    end
    self:SetFacing(self.petAtlasFacing)
  end)
end

--- Puts a model frame's view back to how it starts: a little turned, at its normal distance
--- @param model PlayerModel
--- @param facing number? Radians it's turned by
function Models.ResetView(model, facing)
  model.petAtlasFacing = facing or 0.4
  model.petAtlasZoom = 1
  model:SetFacing(model.petAtlasFacing)
  if model.SetCamDistanceScale then
    pcall(model.SetCamDistanceScale, model, 1)
  end
end
