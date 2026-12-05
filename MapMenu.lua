--[[
unrealMap / MapMenu.lua

The world map's continent and zone lists (the native popup the map's two
dropdowns open) drawn on unrealUI's
Modern WoW dropdown menu art (user request, 2026-11-28): unrealUI's
M.modernWow.settingMenu, the game settings window's open menu, a nine-slice
of common-dropdown-c-bg from a byte copy of its setting-ui.tga
(assets/manifest.json ui.dropdownmenu).

The popup is one shared native list (DropDownList1), so the art is a
mouse-transparent child frame shown only while a map dropdown owns the list
and hidden for every other menu. The list's own fill is cleared while it
shows: the art is chamfered, and anything filling the list's rectangle shows
through its corners as a dark square (unrealUI core/dropdown.lua BedMenu).
With unrealUI installed, its flat list skin may run after this one on the
same open, so the clear is asserted again one frame later.
]]

if type(unrealMap) ~= "table" then return end

local TEXTURE = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\unrealmap-dropdown-menu"
local SHEET = 512
-- unrealUI M.modernWow.settingMenu: the 180x180 cell at 0.5 unit per texel,
-- cut per side to keep the chamfered corners, and the shadow drawn outside
-- the list so the bronze rim lands on its edge.
local MENU = {
  cell = { 1, 181, 1, 181 },
  cut = { left = 45, right = 45, top = 35, bottom = 56 },
  scale = 0.5,
  inset = { left = 16.5, top = 11.5, right = 16.5, bottom = 21.5 },
}

local OWNERS = {
  WorldMapContinentDropDown = true,
  WorldMapZoneDropDown = true,
}
-- The native list's backdrop children, hidden under the art.
local NATIVE_BACKDROPS = { "DropDownList1Backdrop", "DropDownList1MenuBackdrop" }

local art          -- the nine-slice frame, built on first use
local hiddenByUs = {} -- regions this file hid, put back for other menus
local hooked = false

local function OwnerName(frame)
  if type(frame) == "string" then return frame end
  if type(frame) == "table" and type(frame.GetName) == "function" then
    local ok, name = pcall(frame.GetName, frame)
    if ok then return name end
  end
  return nil
end

local function IsMapOwner(dropDownFrame)
  local name = OwnerName(dropDownFrame) or OwnerName(_G["UIDROPDOWNMENU_OPEN_MENU"])
  return name ~= nil and OWNERS[name] == true
end

local function Hide(region)
  local ok, shown = pcall(region.IsShown, region)
  if ok and shown then
    pcall(region.Hide, region)
    table.insert(hiddenByUs, region)
  end
end

-- Only standalone: unrealUI redraws the list's fill, outline and backdrop
-- children on every open, and showing what it hid would draw its flat edges
-- over its own Modern WoW menus. On the mobile client unrealUI runs only its
-- settings window (UnrealUI.mobile, 2026-12-02) and skins menus only once that
-- window has built one, which it reports through Dropdown.MenuSkinActive.
local function HostSkinsMenus()
  local host = _G["UnrealUI"]
  if type(host) ~= "table" then return false end
  if not host.mobile then return true end
  local dropdown = host.Dropdown
  if type(dropdown) ~= "table" or type(dropdown.MenuSkinActive) ~= "function" then
    return false
  end
  local ok, active = pcall(dropdown.MenuSkinActive)
  return ok and active and true or false
end

local function RestoreHidden()
  if HostSkinsMenus() then
    hiddenByUs = {}
    return
  end
  local i
  for i = 1, table.getn(hiddenByUs) do pcall(hiddenByUs[i].Show, hiddenByUs[i]) end
  hiddenByUs = {}
end

-- The list's own fill and outline: a backdrop (none natively, unrealUI's flat
-- skin otherwise), its own texture regions and the native backdrop children.
local function ClearListFill(list)
  pcall(list.SetBackdropColor, list, 0, 0, 0, 0)
  pcall(list.SetBackdropBorderColor, list, 0, 0, 0, 0)
  local ok, regions = pcall(function() return { list:GetRegions() } end)
  if ok and regions then
    local i
    for i = 1, table.getn(regions) do
      local region = regions[i]
      local typeOk, kind = pcall(region.GetObjectType, region)
      if typeOk and kind == "Texture" then Hide(region) end
    end
  end
  local i
  for i = 1, table.getn(NATIVE_BACKDROPS) do
    local backdrop = _G[NATIVE_BACKDROPS[i]]
    if backdrop then Hide(backdrop) end
  end
end

-- The nine-slice drawn around `anchor` as a mouse-transparent child of
-- `parent`, at `scale` units per texel (MENU.scale on the native list); the
-- shadow insets follow the scale. kind: "Frame" by default; the mobile map
-- passes "Button" (plain Frames there may not draw,
-- map.worldmap_child_render_user_confirmed). Also used by MapMobile.lua's
-- continent and zone menu.
local function NineSlice(parent, anchor, scale, kind)
  local ok, frame = pcall(CreateFrame, kind or "Frame", nil, parent)
  if not ok or not frame then return nil end
  pcall(frame.EnableMouse, frame, false)
  local pieces = {}
  local keys = { "tl", "t", "tr", "l", "c", "r", "bl", "b", "br" }
  local cols = { 1, 2, 3, 1, 2, 3, 1, 2, 3 }
  local rows = { 1, 1, 1, 2, 2, 2, 3, 3, 3 }
  local x0, x1, y0, y1 = MENU.cell[1], MENU.cell[2], MENU.cell[3], MENU.cell[4]
  local cut = MENU.cut
  local xs = { x0, x0 + cut.left, x1 - cut.right, x1 }
  local ys = { y0, y0 + cut.top, y1 - cut.bottom, y1 }
  local i
  for i = 1, 9 do
    local made, texture = pcall(frame.CreateTexture, frame, nil, "BACKGROUND")
    if not made or not texture then
      pcall(frame.Hide, frame)
      return nil
    end
    pcall(texture.SetTexture, texture, TEXTURE)
    pcall(texture.SetTexCoord, texture, xs[cols[i]] / SHEET, xs[cols[i] + 1] / SHEET,
          ys[rows[i]] / SHEET, ys[rows[i] + 1] / SHEET)
    pieces[keys[i]] = texture
  end
  -- Kept for callers that tint or fade the art (MapMobile.lua's menu).
  frame.unrealMapPieces = pieces

  local s = scale or MENU.scale
  local wl, wr, ht, hb = cut.left * s, cut.right * s, cut.top * s, cut.bottom * s
  local inset, f = MENU.inset, s / MENU.scale
  local p = pieces
  pcall(function()
    frame:SetPoint("TOPLEFT", anchor, "TOPLEFT", -inset.left * f, inset.top * f)
    frame:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", inset.right * f, -inset.bottom * f)
    p.tl:SetWidth(wl); p.tl:SetHeight(ht); p.tl:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    p.tr:SetWidth(wr); p.tr:SetHeight(ht); p.tr:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    p.bl:SetWidth(wl); p.bl:SetHeight(hb); p.bl:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    p.br:SetWidth(wr); p.br:SetHeight(hb); p.br:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    p.t:SetPoint("TOPLEFT", p.tl, "TOPRIGHT", 0, 0)
    p.t:SetPoint("BOTTOMRIGHT", p.tr, "BOTTOMLEFT", 0, 0)
    p.b:SetPoint("TOPLEFT", p.bl, "TOPRIGHT", 0, 0)
    p.b:SetPoint("BOTTOMRIGHT", p.br, "BOTTOMLEFT", 0, 0)
    p.l:SetPoint("TOPLEFT", p.tl, "BOTTOMLEFT", 0, 0)
    p.l:SetPoint("BOTTOMRIGHT", p.bl, "TOPRIGHT", 0, 0)
    p.r:SetPoint("TOPLEFT", p.tr, "BOTTOMLEFT", 0, 0)
    p.r:SetPoint("BOTTOMRIGHT", p.br, "TOPRIGHT", 0, 0)
    p.c:SetPoint("TOPLEFT", p.tl, "BOTTOMRIGHT", 0, 0)
    p.c:SetPoint("BOTTOMRIGHT", p.br, "TOPLEFT", 0, 0)
  end)
  return frame
end
unrealMap.MenuNineSlice = NineSlice

local function BuildArt(list)
  local frame = NineSlice(list, list, MENU.scale)
  if not frame then return nil end
  -- The one-frame re-assert after a later skin on the same open.
  pcall(frame.SetScript, frame, "OnUpdate", function()
    if not frame.unrealMapPending then return end
    frame.unrealMapPending = false
    ClearListFill(list)
  end)
  return frame
end

local function OnToggle(level, value, dropDownFrame)
  if level ~= nil and level ~= 1 then return end
  local list = _G["DropDownList1"]
  if not list then return end
  local shownOk, shown = pcall(list.IsShown, list)
  if not IsMapOwner(dropDownFrame) or not (shownOk and shown) then
    if art then pcall(art.Hide, art) end
    RestoreHidden()
    return
  end
  if not art then art = BuildArt(list) end
  if not art then return end
  local levelOk, frameLevel = pcall(list.GetFrameLevel, list)
  if levelOk and tonumber(frameLevel) then pcall(art.SetFrameLevel, art, frameLevel) end
  ClearListFill(list)
  art.unrealMapPending = true
  pcall(art.Show, art)
end

-- Hooked on the first map show, not at load: a skin hooked earlier (unrealUI
-- loads later and hooks the same global) would otherwise run after this one.
local function Hook()
  if hooked then return end
  hooked = true
  if type(hooksecurefunc) ~= "function" or type(_G["ToggleDropDownMenu"]) ~= "function" then
    return
  end
  pcall(hooksecurefunc, "ToggleDropDownMenu", function(level, value, dropDownFrame)
    pcall(OnToggle, level, value, dropDownFrame)
  end)
end

local W = unrealMap.MapWindow
local map = _G["WorldMapFrame"]
if type(W) == "table" and type(W.PostHookScript) == "function" and map then
  W.PostHookScript(map, "OnShow", Hook)
else
  Hook()
end
