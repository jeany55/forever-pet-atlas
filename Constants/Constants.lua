--- @type nil, PetAtlasPrivate
local _, private = ...

--- @enum GameTypes Versions of WoW PetAtlas knows about
GameTypes = { FOREVER = "FOREVER" }

local tocGameVersion = C_AddOns.GetAddOnMetadata(private.ADDON_NAME, "X-GameType")
private.GameTypes = GameTypes
private.wowVersion = GameTypes[tocGameVersion] or GameTypes.FOREVER

private.constants = {
  ADDON_ICON = "Interface\\Icons\\Ability_Hunter_BeastTaming",
  ICON_PATH = "Interface\\Icons\\",
  UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark",
  -- A creature's model is asked for again every MODEL_RETRY seconds, MODEL_TRIES times in all,
  -- then another creature of its look is tried, up to MODEL_CANDIDATES of them
  MODEL_RETRY = 2,
  MODEL_TRIES = 4,
  MODEL_CANDIDATES = 4,
  -- Colours, as "rrggbb"
  COLORS = {
    ADDON = "abd473",
    NEW = "40ff40",
    KNOWN = "9d9d9d",
    RARE = "c0c0ff",
    ELITE = "ffd100",
    NOTE = "b0b0b0",
    WARN = "ff6060",
    WHITE = "ffffff",
  },
  -- How a family is labelled by what it's best at
  ROLE_COLORS = { offensive = "ff7070", defensive = "70a0ff", general = "70e070" },
}

--- Default settings for the addon
private.default_settings = {
  profile = {
    showMinimap = true,
    minimapIconOptions = {},
    scale = 1,
    -- PetAtlas keeps out of the way of characters that aren't hunters
    onlyHunters = false,
    -- Tooltips on creatures in the world
    tooltip = true,
    tooltipOnlyHunter = false,
    tooltipFamily = true,
    tooltipTeaches = true,
    tooltipSpeed = true,
    tooltipLook = true,
    -- Models
    spinModel = true,
    -- Spawn points asked of Questie, or of QuestieDB alone, when one is installed
    useQuestie = true,
  },
  char = {
    -- Ranks this character can teach its pets: knownRanks[<ability key>][<rank>] = true
    knownRanks = {},
    -- Creatures starred for later: wishlist[<npc id>] = true
    wishlist = {},
    lastTab = "pets",
  },
  global = {
    -- Display ids the client has told us, so a model shows at once the next time: displayIDs[<npc id>]
    displayIDs = {},
  },
}
