--[[
unrealMap / UpdateNotice.lua

Tells the player, in chat and in a window, that a guild or group member runs a
newer unrealMap. Everything is done by the code the Unreal addons share
(libs/UnrealSettings/Update.lua); this file says who we are and keeps the
version already shown, so each one is announced once.

The saved table is read when asked, never while this file loads.
]]

local shared = _G["UnrealSettings"]
if type(shared) ~= "table" or type(shared.WatchUpdates) ~= "function" then return end

shared.WatchUpdates("unrealmap", {
  prefix = "UMAPV1",
  version = function() return unrealMap.version end,
  language = function() return unrealMapLocale.GetLanguage() end,
  noticed = function()
    local db = _G["unrealMapDB"]
    return type(db) == "table" and db.updateNoticed or nil
  end,
  remember = function(version)
    if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
    unrealMapDB.updateNoticed = version
  end,
})
