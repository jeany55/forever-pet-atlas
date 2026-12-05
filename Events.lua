---------------------------------------------------------------------------------------------
--  Events PetAtlas listens to
---------------------------------------------------------------------------------------------
--- @type nil, PetAtlasPrivate
local _, private = ...
local L = LibStub("AceLocale-3.0"):GetLocale(private.ADDON_NAME)

--- The Beast Training window lists the ranks the hunter can teach: they're read whenever it
--- opens or changes, and said once per session when new ones were found.
local function readBeastTraining()
  if not private.Hunter.IsHunter() then
    return
  end
  local before = 0
  for _, ranks in pairs(PetAtlas.db.char.knownRanks) do
    before = before + private.utils.count(ranks)
  end
  local read = private.Hunter.ScanBeastTraining()
  if not read then
    return
  end
  local after = 0
  for _, ranks in pairs(PetAtlas.db.char.knownRanks) do
    after = after + private.utils.count(ranks)
  end
  if after > before then
    PetAtlas:Print(string.format(L["scan_done"], after, after - before))
    private.MainFrame.Refresh()
  end
end

function PetAtlas:RegisterAllEvents()
  -- An event this client doesn't have can't be registered: each is tried on its own
  for _, event in ipairs({ "CRAFT_SHOW", "CRAFT_UPDATE" }) do
    pcall(self.RegisterEvent, self, event, readBeastTraining)
  end
  pcall(self.RegisterEvent, self, "PLAYER_LEVEL_UP", function()
    private.MainFrame.Refresh()
  end)
end
