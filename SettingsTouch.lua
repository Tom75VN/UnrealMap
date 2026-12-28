--[[
unrealMap / SettingsTouch.lua

The options as rows of the touch settings window, on the mobile client without
unrealUI (libs/UnrealSettings/Touch.lua, whose head lists the kinds of rows).
Same options as Settings.lua's pages, same strings. With unrealUI its own touch
window lists them (unrealUI mobile/settingsaddons.lua): keep the two alike.
]]

if type(unrealMap) ~= "table" then return end

local L = unrealMapLocale.L

local INSTALLED = { 0.36, 0.84, 0.28 }
-- Display name and description of each launcher pack; a pack missing here is
-- listed by its folder name.
local PACKS = {
  unrealMap_World = { "PACK_WORLD_NAME", "PACK_WORLD_NOTE" },
  unrealMap_World_zhCN = { "PACK_CHINESE_NAME", "PACK_CHINESE_NOTE" },
  unrealMap_Unexplored = { "PACK_UNEXPLORED_NAME", "PACK_UNEXPLORED_NOTE" },
  unrealMap_Instances = { "PACK_INSTANCES_NAME", "PACK_INSTANCES_NOTE" },
}

local function Saved()
  if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
  return unrealMapDB
end

local function PackRow(pack)
  local info = PACKS[pack]
  local installed = unrealMap.IsPackInstalled(pack)
  local disabled = installed and unrealMap.IsPackDisabled(pack)
  local version = installed and unrealMap.GetPackVersion(pack)
  local title = info and L(info[1]) or pack
  if version then title = title .. "  " .. L("PACK_VERSION", version) end
  return {
    kind = "info", title = title, desc = info and L(info[2]) or nil,
    status = L(disabled and "PACK_DISABLED" or installed and "PACK_INSTALLED" or "PACK_NOT_INSTALLED"),
    color = installed and not disabled and INSTALLED or nil,
  }
end

local function PackRows(items)
  local packs = unrealMap.GetPacks()
  local total = table.getn(packs)
  if total == 0 then return end
  local installed, i = 0
  for i = 1, total do
    if unrealMap.IsPackInstalled(packs[i]) then installed = installed + 1 end
  end
  table.insert(items, { kind = "section", text = L("SETTINGS_HEADING_PACKS") })
  table.insert(items, { kind = "info", title = L("SETTINGS_PACKS_COUNT", installed, total),
    desc = L("SETTINGS_PACKS_NOTE") })
  for i = 1, total do table.insert(items, PackRow(packs[i])) end
end

local function LanguageRow()
  local options, languages, i = {}, unrealMapLocale.GetLanguages()
  for i = 1, table.getn(languages) do
    local entry = languages[i]
    options[i] = { value = entry.code, text = entry.short .. "  " .. entry.label,
                   icon = unrealMapLocale.FlagTexture(entry.code) }
  end
  return {
    kind = "choice", style = "segments", columns = 3, key = "unrealmap.language", reload = true,
    title = L("SETTINGS_LANGUAGE"), options = options,
    get = unrealMapLocale.GetLanguage, set = unrealMapLocale.SetLanguage,
  }
end

-- setMinimapButtonShown(shown): Settings.lua's, which owns that button.
function unrealMap.TouchCategory(setMinimapButtonShown)
  return { sub = L("SETTINGS_TOUCH_NOTE"), Items = function()
    local items = {
      { kind = "section", text = L("SETTINGS_HEADING_WORLD_MAP") },
      {
        kind = "toggle", key = "unrealmap.revealFog",
        title = L("SETTINGS_REVEAL_FOG"), desc = L("SETTINGS_REVEAL_FOG_NOTE"),
        get = function() return Saved().revealFog ~= false end,
        set = function(value) unrealMap.SetFogRevealEnabled(value and true or false) end,
      },
      {
        kind = "toggle", key = "unrealmap.hideMarkersOnMove",
        title = L("SETTINGS_HIDE_MARKERS_ON_MOVE"), desc = L("SETTINGS_HIDE_MARKERS_ON_MOVE_NOTE"),
        get = function() return Saved().hideMarkersOnMove == true end,
        set = function(value) Saved().hideMarkersOnMove = value and true or false end,
      },
      {
        kind = "toggle", key = "unrealmap.minimapButton", title = L("SETTINGS_MINIMAP_BUTTON"),
        get = function() return Saved().minimapButton ~= false end,
        set = setMinimapButtonShown,
      },
    }
    if not unrealMapLocale.IsFollowingUnrealUI() then table.insert(items, LanguageRow()) end
    PackRows(items)
    return items
  end }
end
