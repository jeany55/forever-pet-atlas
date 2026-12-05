-- Addon namespace
--- @type nil, PetAtlasPrivate
local _, private = ...
local L = LibStub("AceLocale-3.0"):GetLocale(private.ADDON_NAME)

--- Opens the addon's options panel in the Blizzard settings UI
function private.openOptions()
  if Settings and Settings.OpenToCategory and private.optionsCategory then
    Settings.OpenToCategory(private.optionsCategory)
  else
    LibStub("AceConfigDialog-3.0"):Open(private.ADDON_NAME)
  end
end

--- An option that reads and writes a profile setting of the same name
--- @param key string
--- @param order number
--- @param extra table? More fields for the option
--- @return table
local function toggle(key, order, extra)
  local option = {
    type = "toggle",
    order = order,
    width = "full",
    name = L["option_" .. key],
    desc = L["option_" .. key .. "_desc"],
    get = function()
      return PetAtlas.db.profile[key]
    end,
    set = function(_, value)
      PetAtlas.db.profile[key] = value
    end,
  }
  for field, value in pairs(extra or {}) do
    option[field] = value
  end
  return option
end

local function tooltipsOff()
  return not PetAtlas.db.profile.tooltip
end

local function asleep()
  return PetAtlas:IsAsleep()
end

function PetAtlas:SetupOptions()
  --- @type AceConfig.OptionsTable
  local options = {
    type = "group",
    name = private.ADDON_NAME,
    args = {
      about = {
        type = "description",
        order = 1,
        fontSize = "medium",
        name = string.format(L["option_about"], private.ADDON_VERSION) .. "\n",
      },
      open = {
        type = "execute",
        order = 2,
        name = L["option_open"],
        disabled = asleep,
        func = function()
          private.MainFrame.ShowTab()
        end,
      },
      onlyHunters = toggle("onlyHunters", 3, {
        set = function(_, value)
          PetAtlas.db.profile.onlyHunters = value
          PetAtlas:RefreshProfile()
        end,
      }),
      window = {
        type = "group",
        order = 10,
        inline = true,
        name = L["option_group_window"],
        args = {
          showMinimap = toggle("showMinimap", 1, {
            set = function(_, value)
              PetAtlas.db.profile.showMinimap = value
              PetAtlas:RefreshMinimapIcon()
            end,
          }),
          scale = {
            type = "range",
            order = 2,
            name = L["option_scale"],
            desc = L["option_scale_desc"],
            min = 0.6,
            max = 1.3,
            step = 0.05,
            isPercent = true,
            get = function()
              return PetAtlas.db.profile.scale
            end,
            set = function(_, value)
              PetAtlas.db.profile.scale = value
              private.MainFrame.ApplySettings()
            end,
          },
          spinModel = toggle("spinModel", 3),
          useQuestie = toggle("useQuestie", 4),
        },
      },
      tooltips = {
        type = "group",
        order = 20,
        inline = true,
        name = L["option_group_tooltip"],
        args = {
          tooltip = toggle("tooltip", 1),
          tooltipOnlyHunter = toggle("tooltipOnlyHunter", 2, {
            -- Said already, and of more than tooltips, by the addon being for hunters only
            disabled = function()
              return tooltipsOff() or PetAtlas.db.profile.onlyHunters
            end,
          }),
          tooltipFamily = toggle("tooltipFamily", 3, { disabled = tooltipsOff }),
          tooltipLook = toggle("tooltipLook", 4, { disabled = tooltipsOff }),
          tooltipSpeed = toggle("tooltipSpeed", 5, { disabled = tooltipsOff }),
          tooltipTeaches = toggle("tooltipTeaches", 6, { disabled = tooltipsOff }),
        },
      },
      character = {
        type = "group",
        order = 30,
        inline = true,
        name = L["option_group_character"],
        args = {
          help = { type = "description", order = 1, name = L["option_known_help"] .. "\n" },
          resetKnown = {
            type = "execute",
            order = 2,
            name = L["option_reset_known"],
            desc = L["option_reset_known_desc"],
            confirm = true,
            func = function()
              private.Hunter.ResetKnown()
              private.MainFrame.Refresh()
            end,
          },
          clearWishlist = {
            type = "execute",
            order = 3,
            name = L["option_clear_wishlist"],
            desc = L["option_clear_wishlist_desc"],
            confirm = true,
            func = function()
              PetAtlas.db.char.wishlist = {}
              private.MainFrame.Refresh()
            end,
          },
        },
      },
    },
  }

  LibStub("AceConfig-3.0"):RegisterOptionsTable(private.ADDON_NAME, options)
  _, private.optionsCategory = LibStub("AceConfigDialog-3.0"):AddToBlizOptions(private.ADDON_NAME, private.ADDON_NAME)

  local profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)
  LibStub("AceConfig-3.0"):RegisterOptionsTable(private.ADDON_NAME .. "-Profiles", profiles)
  LibStub("AceConfigDialog-3.0"):AddToBlizOptions(private.ADDON_NAME .. "-Profiles", profiles.name, private.ADDON_NAME)
end

--- Shows or hides the minimap icon, as the settings say
function PetAtlas:RefreshMinimapIcon()
  local libIcon = LibStub("LibDBIcon-1.0", true)
  if not libIcon then
    return
  end
  if self.db.profile.showMinimap and not self:IsAsleep() then
    PetAtlas:RegisterMinimapIcon()
    libIcon:Show(private.ADDON_NAME)
  elseif libIcon:IsRegistered(private.ADDON_NAME) then
    libIcon:Hide(private.ADDON_NAME)
  end
end
