--[[
unrealMap / MapMobile.lua

Fullscreen world map for the mobile (Android) client only (user request,
2026-11-28; design: assets/manifest.json ui.mobilemap). Loaded on every
client, it returns at once on desktop.

  * A header across the top: back (zoom out a level), "World Map", a
    continent > zone pill (opens its continent and zone menu) and close.
  * The canvas, fitted to the full screen height behind the header
    (MapZoom.lua W.ZoomFillArea),
    over a dark backdrop that covers the native frame and side panel.
  * Round controls on the right: layers (fog of war), locate, +, -.
  * Touch gesture hints bottom centre.

Client constraints (knowledge.json):
  * map.worldmap_child_render_user_confirmed: map chrome is built from
    Buttons carrying file-backed textures; plain Frames under the native
    tiles stayed invisible.
  * mobile.touch_drag_no_mouse_events: a still tap fires OnClick, a moving
    touch fires nothing, so every control is a tap target.
  * mobile.worldmap_scroll_child_layout: the native side panel sits right of
    the canvas; its WorldMap* children are faded and lose the mouse, never
    hidden, and only once the canvas has left their scroll frame.
]]

local W = type(unrealMap) == "table" and unrealMap.MapWindow
if type(W) ~= "table" or type(W.IsMobileClient) ~= "function" or
   not W.IsMobileClient() then
  return
end

-- MapWindow.lua and MapZoom.lua drop the desktop window chrome (minimize,
-- drag, resize, canvas + / -, zoom hint) when this is set.
W.fullscreenLayout = true

local Num = W.Num
local M = { natives = nil, fadeAt = 0, placedNames = {} }

local MEDIA = "Interface\\AddOns\\unrealMap\\Media\\Textures\\Mobile\\unrealmap-mobile-"
local PLAIN = "Interface\\BUTTONS\\WHITE8X8"

-- Measured on the 1672x941 design; every value is scaled by screen height /
-- DESIGN_HEIGHT, so the layout keeps the design's proportions on any screen.
local DESIGN_HEIGHT = 941
M.layout = {
  headerHeight = 92,
  backSize = 100,        -- art fills the frame between its rails
  backX = 78,            -- centre, from the left edge
  titleGap = 25,         -- back button to title
  separatorGap = 28,     -- title to separator, separator to pill
  separatorWidth = 8,
  separatorHeight = 58,
  crumbHeight = 58,
  crumbTextGap = 10,
  crumbArrow = 28,       -- continent > zone arrow; its art has ~9 px clear each side
  crumbDrop = 38,        -- dropdown arrow, inside the pill's right cap; larger than crumbArrow
  crumbDropX = 36,       -- its centre, from the pill's right edge
  closeSize = 62,
  zoneNameScale = 2.5,   -- hovered zone name, x its window size, under the header
  zoneNameRaise = 5,     -- the name, up from the header's bottom edge (pixels, unscaled)
  zoneNameLift = 0.2,    -- and up by this share of its own height (user request)
  closeX = 57,           -- centre, from the right edge
  controlSize = 151,     -- design 90, +40% then +20%
  controlX = 108,        -- centre, from the right edge
  controlY = 182,        -- lowest centre, from the bottom edge
  controlStep = 120,     -- visible gap ~25 (art is ~63% of the button)
  hintY = 79,            -- centre, from the bottom edge
  hintIcon = 93,         -- design 58, doubled then -20%
  hintGap = -16,         -- icon to text; the art has ~25 px clear on its right
  hintSpacing = 14,      -- between hints, before the next icon's clear left edge
  -- Continent and zone menu under the pill (two-column dropdown reference).
  menuGap = 4,           -- pill to menu rim
  menuRim = 0.55,        -- rim art, units per texel of unrealmap-dropdown-menu
  menuAlpha = 0.8,       -- rim and fill opacity; text and rows stay opaque
  menuPadX = 24,
  menuPadTop = 22,
  menuPadBottom = 24,
  menuTitleHeight = 52,  -- CONTINENT / ZONE, with the line under them
  menuTitleTextY = 20,   -- title text centre, from the title band's top
  menuRowHeight = 40,
  menuTextX = 14,        -- row text, from the row's left
  menuCheck = 26,
  menuCheckX = 12,       -- check's right edge, from the row's right
  menuCheckGap = 12,     -- text to check
  menuColumnMin = 200,
  menuColumnGap = 44,    -- continent to zone column; the divider sits in it
  menuZoneGap = 16,      -- between zone columns when the list wraps
  menuMargin = 20,       -- kept clear under the menu at the screen bottom
  menuLine = 2,          -- continent / zone column divider thickness
  menuTitleLine = 6,     -- CONTINENT / ZONE divider thickness (user request)
  menuRowLine = 2,       -- row divider thickness (at least 2 units); thinner than the title's
  menuRowLineAlpha = 0.8, -- row divider opacity (user request, 2026-11-28)
  menuTitleLineGap = 4,  -- title divider bottom to the first row
}
local BACKDROP = { 0.10, 0.065, 0.03, 1 }
local PRESSED_SHADE = 0.7
local LAYER_OFF_SHADE = 0.55
local FADE_SECONDS = 0.5

-- The pill art has the design's own place names baked in: it is drawn from
-- its left cap, a text-free stretch column and its right cap with the
-- chevron (texture pixels on the 512x128 sheet).
local CRUMB = {
  sheet = 512, rows = 128, top = 36, bottom = 92,
  left = { 69, 104 }, middle = { 372, 380 }, right = { 380, 439 },
}

-- Header frame sheet (512x128): end caps 64 px wide, the rest stretches.
-- raise: the art sits this many pixels above the header's top (user request).
local HEADER_FRAME = { sheet = 512, rows = 128, cap = 64, raise = 0 }

-- Drag hint shadow sheet (512x128): its half-opacity core spans x 109-411,
-- y 35-99 (measured alpha); the rest is feather. The core covers the visible
-- artwork of both 128 px icons and their labels.
local HINT_SHADOW = {
  sheet = 512, rows = 128, left = 109, right = 411, top = 35, bottom = 99,
  icon = 128, inkLeft = 30, inkTop = 32, inkBottom = 95, padX = 12, padY = 6,
}

-- The square red close X of the popup button atlas (512x2048), as on the
-- settings window (Settings.lua CLOSE_ATLAS): normal and pushed cells.
local CLOSE_ART = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\unrealmap-popup-button"
local CLOSE_ASPECT = 112 / 119   -- height / width of the cell
local CLOSE_CELLS = {
  normal = { 299 / 512, 418 / 512, 529 / 2048, 641 / 2048 },
  pushed = { 299 / 512, 418 / 512, 789 / 2048, 901 / 2048 },
}

-- Native children of WorldMapFrame left alone; every other WorldMap* child
-- is the native chrome this layout replaces.
local KEEP_NATIVE = {
  WorldMapButton = true,
  WorldMapDetailFrame = true,
  WorldMapTooltip = true,
  WorldMapPositioningGuide = true,
}

local function L(key, a, b)
  return unrealMapLocale.L(key, a, b)
end

local function Texture(frame, layer, file)
  local ok, texture = pcall(frame.CreateTexture, frame, nil, layer)
  if not ok or not texture then return nil end
  pcall(texture.SetTexture, texture, file)
  return texture
end

local function Shade(texture, value)
  if texture then pcall(texture.SetVertexColor, texture, value, value, value, 1) end
end

local function Font(frame, template)
  local ok, text = pcall(frame.CreateFontString, frame, nil, "OVERLAY", template)
  if not ok or not text then
    ok, text = pcall(frame.CreateFontString, frame, nil, "OVERLAY")
  end
  if not ok then return nil end
  return text
end

local function TextWidth(text)
  return text and Num(text, "GetStringWidth") or 0
end

-- A Button that draws only its file-backed texture art and darkens while
-- pressed. All controls take taps.
local function ArtButton(parent, name, file, size, level, onClick)
  local ok, button = pcall(CreateFrame, "Button", name, parent)
  if not ok or not button then return nil end
  button:SetWidth(size)
  button:SetHeight(size)
  button:SetFrameLevel(level)
  pcall(button.EnableMouse, button, true)
  pcall(button.RegisterForClicks, button, "LeftButtonUp")
  local face = Texture(button, "ARTWORK", file)
  if face then pcall(face.SetAllPoints, face, button) end
  button.unrealMapFace = face
  button.unrealMapShade = 1
  button:SetScript("OnMouseDown", function() Shade(face, button.unrealMapShade * PRESSED_SHADE) end)
  button:SetScript("OnMouseUp", function() Shade(face, button.unrealMapShade) end)
  button:SetScript("OnClick", onClick)
  -- Map taps under it are ignored (OnMapTap).
  M.controls = M.controls or {}
  table.insert(M.controls, button)
  return button
end

-- After a map change made here: the HD textures bind in this frame
-- (unrealMap.lua BindNow), not after a frame of native tiles, and the canvas
-- is held in place (W.ZoomHoldCanvas).
local function BindNow()
  if type(unrealMap.BindNow) == "function" then pcall(unrealMap.BindNow) end
  if W.ZoomHoldCanvas then pcall(W.ZoomHoldCanvas) end
end

-- Any map change, the client's own included: the client's update puts the
-- canvas back at its own place and scale (mobile.worldmap_scroll_child_layout),
-- and map input runs after the frame's OnUpdate here (maptap probe v5: the
-- frame after a menu pick still drew the canvas at the client's scale). So
-- the canvas is held straight after that update, before the frame draws
-- (user report 2026-11-28: the map flashed under the header on each change).
local nativeMapUpdate = _G["WorldMapFrame_Update"]
if type(nativeMapUpdate) == "function" then
  WorldMapFrame_Update = function(...)
    nativeMapUpdate(...)
    if W.ZoomHoldCanvas then pcall(W.ZoomHoldCanvas) end
  end
end

-- Calls a native Button's own click, so the client runs its handler.
local function ClickNative(name)
  local button = _G[name]
  if not button or type(button.Click) ~= "function" then return false end
  return pcall(button.Click, button)
end

-- ---------------------------------------------------------------------------
-- Place names
-- ---------------------------------------------------------------------------

local function Current(getter)
  if type(getter) ~= "function" then return 0 end
  local ok, value = pcall(getter)
  return ok and tonumber(value) or 0
end

-- The n-th name a list getter returns, or nil.
local function NameAt(getter, index, a)
  if type(getter) ~= "function" or index < 1 then return nil end
  local names = { pcall(getter, a) }
  if not names[1] then return nil end
  local name = names[index + 1]
  if type(name) == "string" and name ~= "" then return name end
  return nil
end

local function PlaceNames()
  local continent = Current(GetCurrentMapContinent)
  local zone = Current(GetCurrentMapZone)
  local continentName = NameAt(GetMapContinents, continent)
  local zoneName = continent > 0 and NameAt(GetMapZones, zone, continent) or nil
  return continentName, zoneName
end

-- ---------------------------------------------------------------------------
-- Zone taps
--
-- This file handles every tap on the map (user report, 2026-11-28). On the
-- continent map a tap fires no press, release or click on any frame, though
-- the cursor and the hover follow the finger and WorldMapButton is under it
-- (maptap probe v2/v4); where a release did come, the client's own handler
-- switched the zone just opened to another one (tap trace). So a tap is read
-- from the cursor, as MapZoom.lua reads drags (mobile.touch_drag_no_mouse_events):
-- the cursor jumping after a still spell is a finger landing, and a finger
-- that then stays put for TAP_SETTLE is a tap; one that moves is a drag. A
-- tap over the map (focus WorldMapBlackout or WorldMapButton, so not a
-- control or the menu) opens: on a continent the zone under it (OpenZoneAt),
-- on the world map the continent (ProcessMapClick). The client's release and
-- click handlers on the canvas and WorldMapBlackout are replaced.
-- ---------------------------------------------------------------------------

local function MapKey()
  return Current(GetCurrentMapContinent) * 1000 + Current(GetCurrentMapZone)
end

-- Touches landing closer than this to the map opening are ignored.
local OPEN_GUARD_SECONDS = 0.4
-- A cursor move after this long still is a new touch (MapZoom.lua TOUCH_GAP).
local TOUCH_GAP = 0.2
-- A touch still this long after landing is a tap; it may roll TAP_SLOP pixels.
local TAP_SETTLE = 0.2
local TAP_SLOP = 8
-- Only a touch over the map itself opens a map, not one on a control.
local TAP_FOCUS = { WorldMapBlackout = true, WorldMapButton = true }

-- On a continent map a tap opened no zone (user report, 2026-11-28): the
-- client's zone hit-test follows the hovered zone, and a touch never hovers.
-- The zone under the tap comes from UpdateMapHighlight (it names continent
-- zones under a canvas point, unrealUI worldmap.lua 2026-08-26 measurement)
-- and opens by its index in GetMapZones. Its name may not equal the list's
-- (a tap opened some zones and not others, user report 2026-11-28), so the
-- exact name wins, then a loose match of the name or the highlight's file.
-- False: no zone matched there.
-- Only ASCII spaces, punctuation and controls are dropped: Russian and
-- Chinese names are UTF-8 bytes above 127, which "[^%w]" erased whole.
local function Loose(text)
  if type(text) ~= "string" then return nil end
  text = string.gsub(string.lower(text), "[%s%p%c]", "")
  if text == "" then return nil end
  return text
end

local function LooseMatch(a, b)
  if not a or not b then return false end
  return a == b or string.find(a, b, 1, true) ~= nil or string.find(b, a, 1, true) ~= nil
end

local function ZoneIndexAt(continent, u, v)
  if type(UpdateMapHighlight) ~= "function" or type(GetMapZones) ~= "function" then
    return nil
  end
  local ok, name, file = pcall(UpdateMapHighlight, u, v)
  if not ok or type(name) ~= "string" or name == "" then return nil, name, file end
  local zones = { pcall(GetMapZones, continent) }
  if not zones[1] then return nil, name, file end
  local n, i = table.getn(zones)
  for i = 2, n do
    if zones[i] == name then return i - 1, name, file end
  end
  local looseName, looseFile = Loose(name), Loose(file)
  for i = 2, n do
    local zone = Loose(zones[i])
    if LooseMatch(zone, looseName) or LooseMatch(zone, looseFile) then
      return i - 1, name, file
    end
  end
  return nil, name, file
end

local function OpenZoneAt(continent, u, v)
  if type(SetMapZoom) ~= "function" then return false end
  local index = ZoneIndexAt(continent, u, v)
  if not index then return false end
  return (pcall(SetMapZoom, continent, index)) and true or false
end

local function OnMapFocus()
  -- The zoom's touch surface took the touch (MapZoom.lua, pinch): nothing
  -- above the map did, and the real cursor never moved there.
  if W.ZoomTouchFocus and W.ZoomTouchFocus() then return true end
  if type(GetMouseFocus) ~= "function" then return true end
  local ok, focus = pcall(GetMouseFocus)
  if not ok or type(focus) ~= "table" or type(focus.GetName) ~= "function" then return false end
  local named, name = pcall(focus.GetName, focus)
  return named and TAP_FOCUS[name] == true
end

-- Cursor pixels inside frame's rect (own units times effective scale).
local function HitsFrame(frame, x, y)
  if not frame or not frame:IsVisible() then return false end
  local scale = Num(frame, "GetEffectiveScale")
  local left, right = Num(frame, "GetLeft"), Num(frame, "GetRight")
  local top, bottom = Num(frame, "GetTop"), Num(frame, "GetBottom")
  if not scale or not left or not right or not top or not bottom then return false end
  return x >= left * scale and x <= right * scale and
         y >= bottom * scale and y <= top * scale
end
M.HitsFrame = HitsFrame

-- The header or a control under the touch. GetMouseFocus is no proof: a tap
-- on the header's continent pill opened the continent drawn under it (user
-- report 2026-11-28).
local function OnControl(x, y)
  if HitsFrame(M.header, x, y) then return true end
  local controls, i = M.controls or {}
  for i = 1, table.getn(controls) do
    if HitsFrame(controls[i], x, y) then return true end
  end
  return W.MobileTouchBlocked(x, y)
end

local function OnMapTap(touch)
  if type(ProcessMapClick) ~= "function" or not W.ZoomCursorCanvas then return end
  if not M.shownAt or touch.at - M.shownAt < OPEN_GUARD_SECONDS then return end
  -- The pill just opened the menu, or the touch is on the header or a control.
  if M.menuOpen or OnControl(touch.x, touch.y) then return end
  -- A control, the menu or a drag had it, or the map changed meanwhile.
  local zoom = W.zoomState
  if zoom and (zoom.dragging or zoom.gliding or zoom.pinched) then return end
  if touch.key ~= MapKey() or not OnMapFocus() then return end
  -- Only the world and continent maps open a map on a tap.
  local continent, zone = Current(GetCurrentMapContinent), Current(GetCurrentMapZone)
  if continent < 0 or zone ~= 0 then return end
  local u, v = W.ZoomCursorCanvas()
  if not u or u < 0 or u > 1 or v < 0 or v > 1 then return end
  if not (continent > 0 and OpenZoneAt(continent, u, v)) then
    pcall(ProcessMapClick, u, v)
  end
  BindNow()
end

-- Per map tick: follows the cursor into touches and fires a still one.
local function StepTap(now)
  if W.MobilePadActive and W.MobilePadActive() then
    M.touch, M.cursorX, M.cursorY, M.movedAt = nil, nil, nil, nil
    return
  end
  local x, y = W.CursorPixels()
  if not x then return end
  local touch = M.touch
  if x ~= M.cursorX or y ~= M.cursorY then
    local first = M.cursorX == nil
    local idle = now - (M.movedAt or 0) > TOUCH_GAP
    M.cursorX, M.cursorY, M.movedAt = x, y, now
    -- The first read after a show is where the cursor was, not a touch.
    if first then return end
    if idle then
      M.touch = { x = x, y = y, at = now, key = MapKey(), menu = M.menuOpen,
                  layers = M.layersOpen }
    elseif touch and (math.abs(x - touch.x) > TAP_SLOP or math.abs(y - touch.y) > TAP_SLOP) then
      touch.moved = true
    end
    return
  end
  if touch and not touch.moved and not touch.done and now - M.movedAt >= TAP_SETTLE then
    touch.done = true
    -- A touch that landed with the menu open belongs to the menu, never to
    -- the map below: on the world view a pick drew no click, and the tap
    -- that closed the menu opened the continent under it (user report
    -- 2026-11-28). The row under it is picked here; a row's own click,
    -- where it came, already closed the menu.
    if touch.menu then
      if M.menuOpen and not M.TapMenuRow(x, y) then M.CloseMenu() end
      return
    end
    -- The layers menu, the same way; its rows stay open (several switches).
    if touch.layers then
      if M.layersOpen and not M.TapLayerRow(x, y) then M.CloseLayers() end
      return
    end
    OnMapTap(touch)
  end
end

-- The client's release / click on the map would open or close maps itself
-- (Zone taps above); only the zoom's press is ended here.
local function OnMapRelease()
  local zoom = W.zoomState
  if zoom and not zoom.dragging then zoom.down = false end
end

local function SetHandler(frame, script, handler)
  if frame and type(frame.SetScript) == "function" then
    pcall(frame.SetScript, frame, script, handler)
  end
end

-- The hover highlight is hidden (user request, 2026-11-28): a touch has no
-- hover, and the highlight drawn under a finger did not fit the zone art.
-- Runs after the map's own OnUpdate and the zoom's crop, which redraw it.
local function HideHighlight()
  local highlight = _G["WorldMapHighlight"]
  if not highlight then return end
  if (Num(highlight, "GetAlpha") or 0) > 0 then pcall(highlight.SetAlpha, highlight, 0) end
end

-- ---------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------

-- Screen size in the map's units: the layout is anchored to WorldFrame,
-- whose effective scale may differ (frames.ui_scale_frame_anchor_space_ratio).
local function ScreenSize(map)
  local world = _G["WorldFrame"]
  local width, height = Num(world, "GetWidth"), Num(world, "GetHeight")
  local worldScale, mapScale = Num(world, "GetEffectiveScale"), Num(map, "GetEffectiveScale")
  if not width or not height or not worldScale or not mapScale or mapScale <= 0 then
    return nil
  end
  return width * worldScale / mapScale, height * worldScale / mapScale
end

local function BuildHeader(root, s, level)
  local layout = M.layout
  local height = layout.headerHeight * s
  local ok, header = pcall(CreateFrame, "Button", "unrealMapMobileHeader", root)
  if not ok or not header then return end
  header:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
  header:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
  header:SetHeight(height)
  header:SetFrameLevel(level)
  M.header = header
  -- Takes taps so none reaches the map under the header.
  pcall(header.EnableMouse, header, true)

  -- The ornate frame, drawn as fixed end caps and a centre stretched across
  -- the width (nine-slice insets of the 512x128 sheet, assets/manifest.json).
  local capWidth = height * HEADER_FRAME.cap / HEADER_FRAME.rows
  local function Slice(left, right)
    local piece = Texture(header, "BACKGROUND", MEDIA .. "header-frame")
    if piece then
      pcall(piece.SetTexCoord, piece, left / HEADER_FRAME.sheet,
            right / HEADER_FRAME.sheet, 0, 1)
      piece:SetHeight(height)
    end
    return piece
  end
  local sheet, cap = HEADER_FRAME.sheet, HEADER_FRAME.cap
  local leftCap = Slice(0, cap)
  local rightCap = Slice(sheet - cap, sheet)
  local middle = Slice(cap, sheet - cap)
  if leftCap then
    leftCap:SetWidth(capWidth)
    leftCap:SetPoint("TOPLEFT", header, "TOPLEFT", 0, HEADER_FRAME.raise)
  end
  if rightCap then
    rightCap:SetWidth(capWidth)
    rightCap:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, HEADER_FRAME.raise)
  end
  if middle then
    middle:SetPoint("TOPLEFT", header, "TOPLEFT", capWidth, HEADER_FRAME.raise)
    middle:SetPoint("TOPRIGHT", header, "TOPRIGHT", -capWidth, HEADER_FRAME.raise)
  end

  local back = ArtButton(header, "unrealMapMobileBack", MEDIA .. "back",
                         layout.backSize * s, level + 1,
                         function()
                           local continent = Current(GetCurrentMapContinent)
                           if (continent ~= 1 and continent ~= 2) or
                              type(SetMapZoom) ~= "function" then
                             ClickNative("WorldMapZoomOutButton")
                           else
                             -- The zone argument must be omitted to leave a zone.
                             local parent = Current(GetCurrentMapZone) > 0 and continent or 0
                             pcall(SetMapZoom, parent)
                           end
                           BindNow()
                         end)
  if back then back:SetPoint("CENTER", header, "LEFT", layout.backX * s, 0) end
  M.back = back

  local title = Font(header, "GameFontHighlightLarge")
  if title then
    -- The client's own "World Map" text, in the player's language.
    local clientTitle = _G["WORLD_MAP"]
    if type(clientTitle) ~= "string" or clientTitle == "" then
      clientTitle = L("MOBILE_MAP_TITLE")
    end
    title:SetText(clientTitle)
    if back then
      title:SetPoint("LEFT", back, "RIGHT", layout.titleGap * s, 0)
    else
      title:SetPoint("LEFT", header, "LEFT", layout.backX * s, 0)
    end
  end

  local separator = Texture(header, "ARTWORK", MEDIA .. "separator")
  if separator then
    separator:SetWidth(layout.separatorWidth * s)
    separator:SetHeight(layout.separatorHeight * s)
    separator:SetPoint("LEFT", title or header, title and "RIGHT" or "LEFT",
                       layout.separatorGap * s, 0)
  end

  M.BuildCrumb(header, s, level + 1, separator or title)

  local close = ArtButton(header, "unrealMapMobileClose", CLOSE_ART,
                          layout.closeSize * s, level + 1, M.CloseMap)
  if close then
    close:SetHeight(layout.closeSize * s * CLOSE_ASPECT)
    close:SetPoint("CENTER", header, "RIGHT", -layout.closeX * s, 0)
    local face = close.unrealMapFace
    local function Cell(cell)
      if face then pcall(face.SetTexCoord, face, cell[1], cell[2], cell[3], cell[4]) end
    end
    Cell(CLOSE_CELLS.normal)
    close:SetScript("OnMouseDown", function() Cell(CLOSE_CELLS.pushed) end)
    close:SetScript("OnMouseUp", function() Cell(CLOSE_CELLS.normal) end)
  end
end

-- Continent > zone pill; a tap opens the continent and zone menu (the native
-- zone list if that menu cannot be built).
function M.BuildCrumb(header, s, level, after)
  local layout = M.layout
  local height = layout.crumbHeight * s
  local f = height / (CRUMB.bottom - CRUMB.top)
  local ok, crumb = pcall(CreateFrame, "Button", "unrealMapMobileCrumb", header)
  if not ok or not crumb then return end
  crumb:SetHeight(height)
  crumb:SetFrameLevel(level)
  if after then
    crumb:SetPoint("LEFT", after, "RIGHT", layout.separatorGap * s, 0)
  else
    crumb:SetPoint("LEFT", header, "CENTER", 0, 0)
  end
  pcall(crumb.EnableMouse, crumb, true)
  pcall(crumb.RegisterForClicks, crumb, "LeftButtonUp")

  local top, bottom = CRUMB.top / CRUMB.rows, CRUMB.bottom / CRUMB.rows
  local pieces = {}
  local function Piece(range)
    local piece = Texture(crumb, "ARTWORK", MEDIA .. "dropdown")
    if not piece then return nil end
    pcall(piece.SetTexCoord, piece, range[1] / CRUMB.sheet, range[2] / CRUMB.sheet, top, bottom)
    piece:SetHeight(height)
    table.insert(pieces, piece)
    return piece
  end
  local left, middle, right = Piece(CRUMB.left), Piece(CRUMB.middle), Piece(CRUMB.right)
  local leftWidth = (CRUMB.left[2] - CRUMB.left[1]) * f
  local rightWidth = (CRUMB.right[2] - CRUMB.right[1]) * f
  if left then
    left:SetWidth(leftWidth)
    left:SetPoint("LEFT", crumb, "LEFT", 0, 0)
  end
  if right then
    right:SetWidth(rightWidth)
    right:SetPoint("RIGHT", crumb, "RIGHT", 0, 0)
  end
  if middle then
    middle:SetPoint("TOPLEFT", crumb, "TOPLEFT", leftWidth, 0)
    middle:SetPoint("BOTTOMRIGHT", crumb, "BOTTOMRIGHT", -rightWidth, 0)
  end

  -- Continent, arrow, zone; the arrow and zone show only inside a zone.
  local text = Font(crumb, "GameFontNormal")
  if text then
    text:SetPoint("LEFT", crumb, "LEFT", leftWidth + layout.crumbTextGap * s, 0)
    pcall(text.SetJustifyH, text, "LEFT")
  end
  local arrowSize = layout.crumbArrow * s
  local arrow = Texture(crumb, "OVERLAY", MEDIA .. "arrow-next")
  if arrow then
    arrow:SetWidth(arrowSize)
    arrow:SetHeight(arrowSize)
    if text then
      arrow:SetPoint("LEFT", text, "RIGHT", 0, 0)
    else
      arrow:SetPoint("LEFT", crumb, "LEFT", leftWidth, 0)
    end
    arrow:Hide()
  end
  local zone = Font(crumb, "GameFontNormal")
  if zone then
    zone:SetPoint("LEFT", arrow or text or crumb, arrow and "RIGHT" or "LEFT", 0, 0)
    pcall(zone.SetJustifyH, zone, "LEFT")
    zone:Hide()
  end
  -- Dropdown arrow; M.SetCrumbOpen flips it while the list is open.
  local drop = Texture(crumb, "OVERLAY", MEDIA .. "arrow-dropdown")
  if drop then
    drop:SetWidth(layout.crumbDrop * s)
    drop:SetHeight(layout.crumbDrop * s)
    drop:SetPoint("CENTER", crumb, "RIGHT", -layout.crumbDropX * s, 0)
  end
  M.crumbDrop = drop

  crumb:SetScript("OnMouseDown", function()
    local i
    for i = 1, table.getn(pieces) do Shade(pieces[i], PRESSED_SHADE) end
  end)
  crumb:SetScript("OnMouseUp", function()
    local i
    for i = 1, table.getn(pieces) do Shade(pieces[i], 1) end
  end)
  crumb:SetScript("OnClick", function()
    if not M.ToggleMenu() then ClickNative("WorldMapZoneDropDownButton") end
  end)

  M.crumb, M.crumbText, M.crumbArrow, M.crumbZone = crumb, text, arrow, zone
  M.crumbArrowWidth = arrowSize
  M.crumbFrame = leftWidth + rightWidth + layout.crumbTextGap * s
end

function M.CloseMap()
  if ClickNative("WorldMapFrameCloseButton") then return end
  if type(ToggleWorldMap) == "function" then
    pcall(ToggleWorldMap)
  elseif type(HideUIPanel) == "function" then
    pcall(HideUIPanel, _G["WorldMapFrame"])
  end
end

local function ToggleFog()
  local api = unrealMap
  if type(api.SetFogRevealEnabled) ~= "function" or
     type(api.GetFogRevealEnabled) ~= "function" then
    return
  end
  pcall(api.SetFogRevealEnabled, not api.GetFogRevealEnabled())
  M.RefreshLayers()
end
M.ToggleFog = ToggleFog

-- Opens the player's zone and puts the player in the middle of the screen
-- (MapZoom.lua W.ZoomCenterPlayer; user request, 2026-11-28).
local function Locate()
  if type(SetMapToCurrentZone) == "function" then pcall(SetMapToCurrentZone) end
  BindNow()
  M.CloseMenu()
  M.CloseLayers()
  M.RefreshNames()
  if W.ZoomCenterPlayer then W.ZoomCenterPlayer() end
end

-- Holding + or - keeps zooming (user request, 2026-11-28). A still tap
-- delivers OnMouseDown, OnMouseUp and OnClick together on release, and only
-- GetCursorPosition follows a resting finger (mobile.touch_drag_no_mouse_events);
-- an OnMouseDown-timed hold zoomed one step only (user report). So the press
-- starts when the cursor jumps onto the button (a finger landing there; the
-- cursor never moves between touches) or on OnMouseDown, and ends on the
-- release (OnMouseUp / OnClick) or once the finger leaves the button. The
-- press zooms one step at once; held past HOLD_DELAY it zooms on smoothly
-- (MapZoom.lua W.ZoomHold) until released. Stepping stop by stop on a timer
-- felt laggy (user report, 2026-11-28). A release adds no second step.
local HOLD_DELAY = 0.3

-- margin: a share of the button's width the cursor may stray past its edge.
local function CursorOver(button, x, y, margin)
  if not x then x, y = W.CursorPixels() end
  local scale = Num(button, "GetEffectiveScale")
  local left, right = Num(button, "GetLeft"), Num(button, "GetRight")
  local top, bottom = Num(button, "GetTop"), Num(button, "GetBottom")
  if not x or not scale or scale <= 0 or not left or not right or not top or not bottom then
    return false
  end
  local m = (margin or 0) * (right - left)
  x, y = x / scale, y / scale
  return x >= left - m and x <= right + m and y >= bottom - m and y <= top + m
end

-- A held finger rolls a little; the hold ends only this far off the button.
local HOLD_LEAVE_MARGIN = 0.5

-- A cursor move onto the button is a new touch only after this long still
-- (MapZoom.lua TOUCH_GAP); quicker moves belong to a drag already running.
local PRESS_IDLE = 0.2

local function HoldZoom(button, steps)
  local function Step()
    if W.ZoomBy then W.ZoomBy(steps) end
  end
  -- pressAt: press start; stepped: this press already zoomed (no step on its
  -- click); holding: the smooth zoom runs.
  local function Start()
    if button.unrealMapPressAt then return end
    button.unrealMapPressAt = W.Now()
    button.unrealMapStepped = true
    Shade(button.unrealMapFace, button.unrealMapShade * PRESSED_SHADE)
    Step()
  end
  local function Stop()
    button.unrealMapPressAt = nil
    if button.unrealMapHolding then
      button.unrealMapHolding = false
      if W.ZoomHold then W.ZoomHold(0) end
    end
    Shade(button.unrealMapFace, button.unrealMapShade)
  end
  button:SetScript("OnMouseDown", Start)
  -- OnMouseUp comes before OnClick: the click learns whether this press zoomed.
  button:SetScript("OnMouseUp", function()
    button.unrealMapClickStepped = button.unrealMapStepped
    button.unrealMapStepped = false
    Stop()
  end)
  button:SetScript("OnClick", function()
    local stepped = button.unrealMapClickStepped or button.unrealMapStepped
    button.unrealMapClickStepped, button.unrealMapStepped = false, false
    Stop()
    if not stepped then Step() end
  end)
  -- Shown again: the cursor's last place is read afresh, never taken as a touch.
  button:SetScript("OnShow", function() button.unrealMapCursorX = nil end)
  button:SetScript("OnHide", function()
    button.unrealMapStepped, button.unrealMapClickStepped = false, false
    Stop()
  end)
  button:SetScript("OnUpdate", function()
    local x, y = W.CursorPixels()
    local lastX, lastY = button.unrealMapCursorX, button.unrealMapCursorY
    button.unrealMapCursorX, button.unrealMapCursorY = x, y
    if not x then return end
    if lastX and (x ~= lastX or y ~= lastY) then
      -- Only a finger landing here (the cursor still before it) presses; a
      -- drag sliding over the button does not (user report, 2026-11-28).
      local now = W.Now()
      local idle = now - (button.unrealMapMovedAt or 0) > PRESS_IDLE
      button.unrealMapMovedAt = now
      if idle and CursorOver(button, x, y) then Start() end
    end
    if not button.unrealMapPressAt then return end
    if not CursorOver(button, x, y, HOLD_LEAVE_MARGIN) then
      button.unrealMapStepped = false
      Stop()
      return
    end
    if not button.unrealMapHolding and W.Now() - button.unrealMapPressAt >= HOLD_DELAY then
      button.unrealMapHolding = true
    end
    -- Every frame of the hold: a slow frame that the zoom took for a closed
    -- map (MapZoom.lua OPEN_TICK_SECONDS) stopped it while still held.
    if button.unrealMapHolding and W.ZoomHold then W.ZoomHold(steps) end
  end)
end

-- + and - hide while the zoom sits at their end (user request, 2026-11-28).
-- Run every map frame: each button is shown or hidden only when its state
-- changes (nothing else shows or hides them).
local function SetZoomButtonShown(button, shown)
  if not button or button.unrealMapShown == shown then return end
  if shown then button:Show() else button:Hide() end
  button.unrealMapShown = shown
end

local function RefreshZoomButtons()
  if not W.ZoomAtLimits or not M.zoomButtons then return end
  local atMin, atMax = W.ZoomAtLimits()
  SetZoomButtonShown(M.zoomButtons[-1], not atMin)
  SetZoomButtonShown(M.zoomButtons[1], not atMax)
end

local function BuildControls(root, s, level)
  local layout = M.layout
  M.zoomButtons = {}
  local size = layout.controlSize * s
  local controls = {
    { "zoom-out", "unrealMapMobileZoomOut", nil, -1 },
    { "zoom-in", "unrealMapMobileZoomIn", nil, 1 },
    { "locate", "unrealMapMobileLocate", Locate },
    { "layers", "unrealMapMobileLayers", function() M.OnLayersTap() end },
  }
  local i
  for i = 1, table.getn(controls) do
    local spec = controls[i]
    local button = ArtButton(root, spec[2], MEDIA .. spec[1], size, level, spec[3])
    if button and spec[4] then
      HoldZoom(button, spec[4])
      M.zoomButtons[spec[4]] = button
    end
    if button then
      button:SetPoint("CENTER", root, "BOTTOMRIGHT", -layout.controlX * s,
                      (layout.controlY + (i - 1) * layout.controlStep) * s)
      if spec[1] == "layers" then
        M.layers = button
        M.layersY = layout.controlY + (i - 1) * layout.controlStep
      elseif spec[1] == "locate" then
        M.locate = button
      end
    end
  end
  M.RefreshLayers()
end

-- The layers button is lit while the fog of war is removed or its menu is open.
-- Once it opens a menu (M.layersMenuMode) it stays lit; only the press
-- darkens it, as on the other buttons (user request, 2026-11-30).
function M.RefreshLayers()
  local button = M.layers
  if not button then return end
  local api = unrealMap
  local on = type(api.GetFogRevealEnabled) == "function" and api.GetFogRevealEnabled()
  on = on or M.layersOpen or M.layersMenuMode
  button.unrealMapShade = on and 1 or LAYER_OFF_SHADE
  Shade(button.unrealMapFace, button.unrealMapShade)
end

local function BuildHint(root, s, level)
  local layout = M.layout
  local ok, hint = pcall(CreateFrame, "Button", "unrealMapMobileHint", root)
  if not ok or not hint then return end
  M.hint = hint
  local size = layout.hintIcon * s
  hint:SetHeight(size)
  hint:SetFrameLevel(level)
  -- Mouse off: the map under it keeps its touches.
  pcall(hint.EnableMouse, hint, false)
  local gestures = {
    { "drag", "MOBILE_MAP_HINT" },
    { "pinch", "MOBILE_MAP_PINCH_HINT" },
  }
  local width = 0
  for i = 1, table.getn(gestures) do
    local gesture = gestures[i]
    local icon = Texture(hint, "ARTWORK", MEDIA .. gesture[1])
    if icon then
      icon:SetWidth(size)
      icon:SetHeight(size)
      icon:SetPoint("LEFT", hint, "LEFT", width, 0)
    end
    width = width + size
    local label = Font(hint, "GameFontHighlight")
    if label then
      width = width + layout.hintGap * s
      label:SetPoint("LEFT", hint, "LEFT", width, 0)
      label:SetText(L(gesture[2]))
      width = width + TextWidth(label)
    end
    if i < table.getn(gestures) then width = width + layout.hintSpacing * s end
  end
  hint:SetWidth(width)
  hint:SetPoint("CENTER", root, "BOTTOM", 0, layout.hintY * s)

  local shadow = Texture(hint, "BACKGROUND", MEDIA .. "drag-shadow")
  if shadow then
    local art = HINT_SHADOW
    local x0 = size * art.inkLeft / art.icon - art.padX * s
    local x1 = width + art.padX * s
    local y0 = size * art.inkTop / art.icon - art.padY * s
    local y1 = size * art.inkBottom / art.icon + art.padY * s
    local kx = (x1 - x0) / (art.right - art.left)
    local ky = (y1 - y0) / (art.bottom - art.top)
    shadow:SetWidth(art.sheet * kx)
    shadow:SetHeight(art.rows * ky)
    shadow:SetPoint("TOPLEFT", hint, "TOPLEFT", x0 - art.left * kx,
                    art.top * ky - y0)
  end
end

-- Called once from MapWindow.lua's Build, after the zoom is built.
function W.MobileBuild(map, canvas)
  if M.root or M.failed then return end
  local width, height = ScreenSize(map)
  if not width or width <= 0 or not height or height <= 0 then
    M.failed = true
    return
  end
  local ok, root = pcall(CreateFrame, "Button", "unrealMapMobileMap", map)
  if not ok or not root then
    M.failed = true
    return
  end
  M.root, M.screenWidth, M.screenHeight = root, width, height
  local s = height / DESIGN_HEIGHT
  M.scale = s
  local world = _G["WorldFrame"]
  root:SetPoint("TOPLEFT", world, "TOPLEFT", 0, 0)
  root:SetPoint("BOTTOMRIGHT", world, "BOTTOMRIGHT", 0, 0)
  -- Over the native frame art, under the canvas (MapZoom.lua lifts the view
  -- above it). Mouse off: taps beside the canvas reach nothing.
  root:SetFrameLevel((Num(map, "GetFrameLevel") or 0) + 1)
  pcall(root.EnableMouse, root, false)
  local backdrop = Texture(root, "BACKGROUND", PLAIN)
  if backdrop then
    pcall(backdrop.SetVertexColor, backdrop, BACKDROP[1], BACKDROP[2], BACKDROP[3], BACKDROP[4])
    pcall(backdrop.SetAllPoints, backdrop, root)
  end

  -- The whole screen height: a zoomed map's top edge goes behind the header,
  -- which is drawn above it; at zoom 1 the canvas fits below it (MapZoom.lua).
  local made, area = pcall(CreateFrame, "Frame", "unrealMapMobileMapArea", root)
  if made and area then
    area:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    area:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    M.area, M.areaHeight = area, height
  end

  -- Above the zoom's own controls (+25) and every map marker.
  local level = W.ControlLevel(canvas) + 28
  M.level = level
  BuildHeader(root, s, level)
  -- Re-pin, so the zone name moves under the header (W.PlacePin).
  if W.state then W.state.pinsVersion = (W.state.pinsVersion or 0) + 1 end
  BuildControls(root, s, level)
  BuildHint(root, s, level)

  -- Taps are read from the cursor (StepTap); the client's own release and
  -- click handlers on the map are replaced (Zone taps above).
  local blackout = _G["WorldMapBlackout"]
  SetHandler(blackout, "OnMouseUp", OnMapRelease)
  SetHandler(blackout, "OnClick", OnMapRelease)
  SetHandler(canvas, "OnMouseUp", OnMapRelease)
  SetHandler(canvas, "OnClick", OnMapRelease)
  -- Once hidden here every frame, MapZoom.lua stops cropping the highlight.
  if W.PostHookScript(canvas, "OnUpdate", HideHighlight) then W.highlightHidden = true end

  local events = CreateFrame("Frame", "unrealMapMobileEvents", world or map)
  events:RegisterEvent("WORLD_MAP_UPDATE")
  events:SetScript("OnEvent", function()
    M.RefreshNames()
    M.RefreshMenu()
  end)
end

-- The hovered zone name (unrealMap's, or unrealUI's when it draws it) stays
-- just under the header at zoneNameScale, at any zoom: MapZoom.lua's pin
-- step calls this instead of pinning it to the top of the view, which on the
-- full-height map sits behind the header (user request, 2026-11-28).
local ZONE_NAMES = {
  unrealMapWorldMapZoneLabel = true,
  UnrealUIWorldMapZoneLabel = true,
}

function W.PlacePin(name, frame, zoom)
  if not ZONE_NAMES[name] or not M.header then return false end
  pcall(frame.SetScale, frame, M.layout.zoneNameScale / (zoom or 1))
  -- zoneNameRaise is in header units; the offset is in the name's own.
  local raise = M.layout.zoneNameRaise
  local headerScale, nameScale = Num(M.header, "GetEffectiveScale"), Num(frame, "GetEffectiveScale")
  if headerScale and nameScale and nameScale > 0 then raise = raise * headerScale / nameScale end
  -- Plus zoneNameLift of the name's own height (its text is centred in it).
  raise = raise + (Num(frame, "GetHeight") or 0) * M.layout.zoneNameLift
  pcall(frame.ClearAllPoints, frame)
  pcall(frame.SetPoint, frame, "TOP", M.header, "BOTTOM", 0, raise)
  return true
end

-- Points the pill's dropdown arrow up while its list is open, down otherwise.
function M.SetCrumbOpen(open)
  local drop = M.crumbDrop
  if not drop then return end
  if open then
    pcall(drop.SetTexCoord, drop, 0, 1, 1, 0)
  else
    pcall(drop.SetTexCoord, drop, 0, 1, 0, 1)
  end
end

-- ---------------------------------------------------------------------------
-- Continent and zone menu (user request, 2026-11-28; design: the two-column
-- dropdown reference, assets/manifest.json ui.mobilemap). Opens under the
-- pill: continents on the left, the shown continent's zones on the right, the
-- current one on the selected-row art with a check. A tap on another
-- continent shows it and closes the menu (user request, 2026-11-28); a zone
-- tap opens that zone and closes it. A tap beside
-- the menu, or on the pill again, closes it. Zones wrap into more columns
-- when they do not fit the screen height (no scrolling: a moving touch fires
-- no event, mobile.touch_drag_no_mouse_events). Every frame is a Button:
-- plain Frames may not draw on this map (map.worldmap_child_render_user_confirmed).
-- ---------------------------------------------------------------------------

local MENU_GOLD = { 1, 0.82, 0 }
local MENU_WHITE = { 1, 1, 1 }
-- Selected-row sheet (512x128): 32 px end caps, the rest stretches.
local MENU_ACTIVE_CAP = 32 / 512
-- The separators' visible line on their 512x32 / 32x512 sheets (texels
-- 14-17), so the whole drawn thickness is line, not clear margin.
local MENU_LINE = { 14 / 32, 18 / 32 }

-- Names a list getter returns, each with its 1-based index in that list.
local function IndexedNames(getter, a)
  local out = {}
  if type(getter) ~= "function" then return out end
  local values = { pcall(getter, a) }
  if not values[1] then return out end
  local i
  for i = 2, table.getn(values) do
    local name = values[i]
    if type(name) == "string" and name ~= "" then
      table.insert(out, { name = name, index = i - 1 })
    end
  end
  return out
end

local function MenuButton(parent, name, level, mouse)
  local ok, button = pcall(CreateFrame, "Button", name, parent)
  if not ok or not button then return nil end
  button:SetFrameLevel(level)
  pcall(button.EnableMouse, button, mouse and true or false)
  if mouse then pcall(button.RegisterForClicks, button, "LeftButtonUp") end
  return button
end

local function Line(parent, vertical)
  local line = Texture(parent, "ARTWORK",
                       MEDIA .. (vertical and "menu-separator-vertical" or "menu-separator-horizontal"))
  if not line then return nil end
  if vertical then
    pcall(line.SetTexCoord, line, MENU_LINE[1], MENU_LINE[2], 0, 1)
    line:SetWidth(M.layout.menuLine * M.scale)
  else
    pcall(line.SetTexCoord, line, 0, 1, MENU_LINE[1], MENU_LINE[2])
    line:SetHeight(M.layout.menuLine * M.scale)
  end
  return line
end

local function Paint(text, color)
  if text then pcall(text.SetTextColor, text, color[1], color[2], color[3]) end
end

function M.BuildMenu()
  if M.menu then return M.menu end
  if M.menuFailed or not M.root or not M.crumb then return nil end
  M.menuFailed = true
  local layout, s, level = M.layout, M.scale, M.level or 0
  -- The full-screen tap catcher, above the header and the controls.
  local catcher = MenuButton(M.root, "unrealMapMobileMenuCatcher", level + 4, true)
  if not catcher then return nil end
  catcher:SetAllPoints(M.root)
  catcher:SetScript("OnClick", function() M.CloseMenu() end)
  catcher:Hide()
  -- Takes taps on its padding so they do not close it.
  local menu = MenuButton(catcher, "unrealMapMobileMenu", level + 5, true)
  if not menu then return nil end
  menu:SetPoint("TOPLEFT", M.crumb, "BOTTOMLEFT", 0, -layout.menuGap * s)
  -- The rim on the catcher, one level under the menu, so it never covers the
  -- menu's titles and lines.
  if type(unrealMap.MenuNineSlice) == "function" then
    local rim = unrealMap.MenuNineSlice(catcher, menu, layout.menuRim * s, "Button")
    if rim then
      pcall(rim.SetFrameLevel, rim, level + 4)
      -- 80% opaque (user request, 2026-11-28). Set on each piece: a parent's
      -- alpha does not reliably reach its regions (rendering.parent_alpha_not_propagated).
      local key, piece
      for key, piece in pairs(rim.unrealMapPieces or {}) do
        pcall(piece.SetVertexColor, piece, 1, 1, 1, layout.menuAlpha)
      end
    end
  end
  local continentTitle = Font(menu, "GameFontNormal")
  local zoneTitle = Font(menu, "GameFontNormal")
  if not continentTitle or not zoneTitle then return nil end
  continentTitle:SetText(L("MOBILE_MAP_MENU_CONTINENT"))
  zoneTitle:SetText(L("MOBILE_MAP_MENU_ZONE"))
  Paint(continentTitle, MENU_GOLD)
  Paint(zoneTitle, MENU_GOLD)
  M.menuCatcher, M.menu = catcher, menu
  M.menuTitles = { continentTitle, zoneTitle }
  M.menuTitleLines = { Line(menu), Line(menu) }
  -- Each title line drawn twice: its art is only ~55-95% opaque and its
  -- vertex alpha is already full, so a second copy makes it near solid
  -- (user request, 2026-11-28).
  M.menuTitleBoost = { Line(menu), Line(menu) }
  M.menuDivider = Line(menu, true)
  M.menuRows = {}
  M.menuFailed = false
  return menu
end

local function SetActive(row, active)
  local i
  for i = 1, 3 do
    local piece = row.unrealMapActive[i]
    if piece then
      if active then piece:Show() else piece:Hide() end
    end
  end
  if row.unrealMapCheck then
    if active then row.unrealMapCheck:Show() else row.unrealMapCheck:Hide() end
  end
  Paint(row.unrealMapText, active and MENU_GOLD or MENU_WHITE)
end

local function MenuRow(i)
  local row = M.menuRows[i]
  if row then return row end
  local layout, s = M.layout, M.scale
  local height = layout.menuRowHeight * s
  row = MenuButton(M.menu, "unrealMapMobileMenuRow" .. i, (M.level or 0) + 6, true)
  if not row then return nil end
  height = math.floor(height + 0.5)
  row:SetHeight(height)
  -- Selected-row art: end caps and a stretched middle.
  local capWidth = height * MENU_ACTIVE_CAP * 4
  local left = Texture(row, "BACKGROUND", MEDIA .. "menu-active")
  local middle = Texture(row, "BACKGROUND", MEDIA .. "menu-active")
  local right = Texture(row, "BACKGROUND", MEDIA .. "menu-active")
  if left and middle and right then
    pcall(left.SetTexCoord, left, 0, MENU_ACTIVE_CAP, 0, 1)
    pcall(middle.SetTexCoord, middle, MENU_ACTIVE_CAP, 1 - MENU_ACTIVE_CAP, 0, 1)
    pcall(right.SetTexCoord, right, 1 - MENU_ACTIVE_CAP, 1, 0, 1)
    left:SetWidth(capWidth)
    left:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    right:SetWidth(capWidth)
    right:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
  end
  row.unrealMapActive = { left, middle, right }
  local text = Font(row, "GameFontNormal")
  if text then
    text:SetPoint("LEFT", row, "LEFT", layout.menuTextX * s, 0)
    pcall(text.SetJustifyH, text, "LEFT")
  end
  row.unrealMapText = text
  local check = Texture(row, "OVERLAY", MEDIA .. "menu-check")
  if check then
    check:SetWidth(layout.menuCheck * s)
    check:SetHeight(layout.menuCheck * s)
    check:SetPoint("RIGHT", row, "RIGHT", -layout.menuCheckX * s, 0)
  end
  row.unrealMapCheck = check
  -- Inside the row's bottom edge, whole units thick: a thinner line on a
  -- fractional place vanished on some rows (user screenshot, 2026-11-28).
  local line = Line(row)
  if line then
    line:SetHeight(math.max(2, math.floor(layout.menuRowLine * s + 0.5)))
    -- Vertex alpha, as on the menu rim: a texture's SetAlpha darkens instead
    -- (rendering.texture_setalpha_darkens_not_translucent).
    pcall(line.SetVertexColor, line, 1, 1, 1, layout.menuRowLineAlpha)
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
  end
  row.unrealMapLine = line
  row:SetScript("OnMouseDown", function() Paint(row.unrealMapText, MENU_GOLD) end)
  row:SetScript("OnClick", function()
    if row.unrealMapOnTap then row.unrealMapOnTap() end
  end)
  M.menuRows[i] = row
  return row
end

-- A tap on another continent shows it; a zone tap opens the zone. Both
-- close the menu.
local function ShowContinent(index)
  if index == Current(GetCurrentMapContinent) then return end
  if type(SetMapZoom) == "function" then pcall(SetMapZoom, index) end
  BindNow()
  M.CloseMenu()
  M.RefreshNames()
end

local function ShowZone(continent, index)
  if type(SetMapZoom) == "function" then pcall(SetMapZoom, continent, index) end
  BindNow()
  M.CloseMenu()
  M.RefreshNames()
end

-- Keeps the menu inside the screen: under the pill, moved left by what would
-- pass the right edge. On narrow (tablet, foldable) screens the zone columns
-- ran off it (user report, 2026-11-30). Wider than the screen, it is scaled
-- down. The pill and root share one scale, so their edges compare directly.
local function PlaceMenu(width)
  local layout, s = M.layout, M.scale
  local margin = layout.menuMargin * s
  local screen = M.screenWidth
  local scale = math.min(1, (screen - 2 * margin) / width)
  local shift = 0
  local crumbLeft, rootLeft = Num(M.crumb, "GetLeft"), Num(M.root, "GetLeft")
  if crumbLeft and rootLeft then
    local left = crumbLeft - rootLeft
    local fitted = math.max(margin, screen - margin - width * scale)
    shift = math.floor(math.min(0, fitted - left))
  end
  if scale < 1 then pcall(M.menu.SetScale, M.menu, scale) end
  M.menu:ClearAllPoints()
  -- Offsets are in the menu's own units (frames.ui_scale_frame_anchor_space_ratio).
  M.menu:SetPoint("TOPLEFT", M.crumb, "BOTTOMLEFT", shift / scale,
                  -layout.menuGap * s / scale)
end

-- Fills, measures and places every row for the map on show.
function M.RefreshMenu()
  if not M.menuOpen or not M.menu then return end
  -- Measured unscaled; PlaceMenu scales it down when it must.
  pcall(M.menu.SetScale, M.menu, 1)
  local layout, s = M.layout, M.scale
  local continent = Current(GetCurrentMapContinent)
  local zone = Current(GetCurrentMapZone)
  local continents = IndexedNames(GetMapContinents)
  local zones = continent > 0 and IndexedNames(GetMapZones, continent) or {}
  local nc, nz = table.getn(continents), table.getn(zones)

  -- Whole units, so every row (and its separator) lands on the same grid.
  local rowHeight = math.floor(layout.menuRowHeight * s + 0.5)
  local top = math.floor((layout.menuPadTop + layout.menuTitleHeight) * s + 0.5)
  local room = M.screenHeight - (layout.headerHeight + layout.menuGap +
               layout.menuPadTop + layout.menuTitleHeight + layout.menuPadBottom +
               layout.menuMargin) * s
  local maxRows = math.max(1, math.floor(room / rowHeight))
  local zoneColumns = math.max(1, math.ceil(nz / maxRows))
  local perColumn = math.max(1, math.ceil(nz / zoneColumns))

  -- Fill, and measure the widest name of each side.
  local extra = (layout.menuTextX + layout.menuCheckGap + layout.menuCheck +
                 layout.menuCheckX) * s
  local continentWidth = layout.menuColumnMin * s
  local zoneWidth = layout.menuColumnMin * s
  local used, i = 0
  for i = 1, nc + nz do
    local row = MenuRow(i)
    if not row then break end
    used = i
    local entry = i <= nc and continents[i] or zones[i - nc]
    if row.unrealMapText then row.unrealMapText:SetText(entry.name) end
    local width = TextWidth(row.unrealMapText) + extra
    local index = entry.index
    if i <= nc then
      if width > continentWidth then continentWidth = width end
      SetActive(row, index == continent)
      row.unrealMapOnTap = function() ShowContinent(index) end
    else
      if width > zoneWidth then zoneWidth = width end
      SetActive(row, index == zone)
      row.unrealMapOnTap = function() ShowZone(continent, index) end
    end
  end
  for i = used + 1, table.getn(M.menuRows) do M.menuRows[i]:Hide() end

  -- Place: continents, the divider, then the zone columns.
  local padX = layout.menuPadX * s
  local zoneX = padX + continentWidth + layout.menuColumnGap * s
  local zoneGap = layout.menuZoneGap * s
  for i = 1, used do
    local row = M.menuRows[i]
    local x, y, width, last
    if i <= nc then
      x, y, width, last = padX, top + (i - 1) * rowHeight, continentWidth, true
    else
      local k = i - nc - 1
      local column = math.floor(k / perColumn)
      local line = k - column * perColumn
      x = zoneX + column * (zoneWidth + zoneGap)
      y = top + line * rowHeight
      width = zoneWidth
      last = line == perColumn - 1 or i == nc + nz
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", M.menu, "TOPLEFT", math.floor(x + 0.5), -y)
    row:SetWidth(width)
    if row.unrealMapLine then
      if last then row.unrealMapLine:Hide() else row.unrealMapLine:Show() end
    end
    row:Show()
  end

  local zonesWidth = zoneColumns * zoneWidth + (zoneColumns - 1) * zoneGap
  local rows = math.max(nc, nz > 0 and perColumn or 0, 1)
  local titleY = layout.menuPadTop * s
  local titleHeight = layout.menuTitleHeight * s
  local titles, lines = M.menuTitles, M.menuTitleLines
  local titleX = { padX, zoneX }
  local titleWidth = { continentWidth, zonesWidth }
  for i = 1, 2 do
    titles[i]:ClearAllPoints()
    titles[i]:SetPoint("LEFT", M.menu, "TOPLEFT", titleX[i] + layout.menuTextX * s,
                       -(titleY + layout.menuTitleTextY * s))
    -- Wholly above the first row: centred on the row's top edge, the row's
    -- selected art covered half of it (user report, 2026-11-28).
    local copies = { lines[i], M.menuTitleBoost and M.menuTitleBoost[i] }
    local k
    for k = 1, 2 do
      local line = copies[k]
      if line then
        line:ClearAllPoints()
        line:SetPoint("BOTTOMLEFT", M.menu, "TOPLEFT", titleX[i],
                      -(titleY + titleHeight - layout.menuTitleLineGap * s))
        line:SetWidth(titleWidth[i])
        line:SetHeight(layout.menuTitleLine * s)
        line:Show()
      end
    end
  end
  local divider = M.menuDivider
  if divider then
    divider:ClearAllPoints()
    divider:SetPoint("TOP", M.menu, "TOPLEFT", zoneX - layout.menuColumnGap * s / 2, -titleY)
    divider:SetHeight(titleHeight + rows * rowHeight)
  end
  local width = zoneX + zonesWidth + padX
  M.menu:SetWidth(width)
  M.menu:SetHeight(top + rows * rowHeight + layout.menuPadBottom * s)
  PlaceMenu(width)
end

function M.OpenMenu()
  if not M.BuildMenu() then return false end
  M.CloseLayers()
  M.menuOpen = true
  M.menuCatcher:Show()
  M.SetCrumbOpen(true)
  M.RefreshMenu()
  return true
end

function M.CloseMenu()
  M.menuOpen = false
  if M.menuCatcher then M.menuCatcher:Hide() end
  M.SetCrumbOpen(false)
end

-- A tap read from the cursor (StepTap) while the menu is open: picks the row
-- under it. True when it landed on the menu, a row or its padding.
function M.TapMenuRow(x, y)
  local HitsFrame = M.HitsFrame
  if not M.menu or not HitsFrame(M.menu, x, y) then return false end
  local i
  for i = 1, table.getn(M.menuRows or {}) do
    local row = M.menuRows[i]
    if row.unrealMapOnTap and HitsFrame(row, x, y) then
      row.unrealMapOnTap()
      break
    end
  end
  return true
end

-- False when the menu could not be built: the pill opens the native list.
function M.ToggleMenu()
  if M.menuOpen then
    M.CloseMenu()
    return true
  end
  return M.OpenMenu()
end

-- ---------------------------------------------------------------------------
-- Layers menu (user request, 2026-11-29). With no other addon's layer, the
-- layers button keeps toggling the fog of war. Once one is added
-- (W.MobileAddLayer: unrealQuest's quest markers), the button opens this menu
-- left of it, on the continent menu's rim: the fog of war, then each added
-- layer, a check on those shown. A row tap switches it and keeps the menu
-- open; a tap beside it closes it. A row answers its own click and the tap
-- read from the cursor (StepTap, as the continent menu); whichever comes
-- second for the same touch is dropped, or one tap would switch a layer
-- twice (FireLayer). Rows that do not fit between the header and the screen
-- bottom wrap into balanced columns (unrealQuest adds its map filters), and
-- the menu slides up or down to stay between them.
-- ---------------------------------------------------------------------------

local extraLayers = {}
local LAYER_ROW_HEIGHT = 50
local LAYER_HEAD_HEIGHT = 44   -- a category's title, over its rows
local LAYER_HEAD_BAND = 40     -- the tinted strip behind the title
local LAYER_HEAD_COLOR = { 1, 0.9, 0.55 }
local LAYER_MIN_WIDTH = 300
local LAYER_GAP = 16          -- layers button to menu rim
local LAYER_CLICK_AFTER_TAP = 0.8  -- a click this soon after the cursor's tap is that tap
local LAYER_ICON = 34          -- an added layer's spec.icon, before its text
local LAYER_ICON_GAP = 10
-- Rows switch with the Modern WoW checkbox of Settings.lua (CHECKBOX_ATLAS):
-- the empty box, and the gold tick over it while shown.
local LAYER_CHECKBOX = {
  path = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\unrealmap-popup-checkmark",
  box = { 1 / 64, 31 / 64, 1 / 64, 30 / 64 },
  tick = { 1 / 64, 31 / 64, 32 / 64, 61 / 64 },
  aspect = 15.6 / 15,
}

local function LayerSpecs()
  local specs = { {
    label = function() return L("SETTINGS_REVEAL_FOG") end,
    category = function() return L("MOBILE_MAP_LAYERS_CATEGORY") end,
    categoryIcon = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\uM_logo",
    get = function()
      return type(unrealMap.GetFogRevealEnabled) == "function" and
             unrealMap.GetFogRevealEnabled() and true or false
    end,
    set = function() ToggleFog() end,
  } }
  local i
  for i = 1, table.getn(extraLayers) do table.insert(specs, extraLayers[i]) end
  return specs
end

local function LayerShown(spec)
  local ok, on = pcall(spec.get)
  return ok and on and true or false
end

local function LayerCategory(spec)
  local name = spec.category
  if type(name) == "function" then
    local ok, value = pcall(name)
    name = ok and value or nil
  end
  if type(name) ~= "string" or name == "" then return nil end
  return name
end

-- Specs without a category first (they stand under no title), then each
-- category's specs together. Returns the specs, the category per index and
-- each category's icon (the first one a spec gives).
local function GroupLayers(specs)
  local order, groups, sorted, names, icons = {}, {}, {}, {}, {}
  local i, k
  for i = 1, table.getn(specs) do
    local name = LayerCategory(specs[i])
    if not name then
      table.insert(sorted, specs[i])
    else
      if not groups[name] then
        groups[name] = {}
        table.insert(order, name)
      end
      table.insert(groups[name], specs[i])
      if not icons[name] and type(specs[i].categoryIcon) == "string" then
        icons[name] = specs[i].categoryIcon
      end
    end
  end
  for i = 1, table.getn(order) do
    local group = groups[order[i]]
    for k = 1, table.getn(group) do
      table.insert(sorted, group[k])
      names[table.getn(sorted)] = order[i]
    end
  end
  return sorted, names, icons
end

-- Places rows and category titles in columns no taller than `limit` (design
-- units). A title goes with its first row, and is repeated where its category
-- runs into the next column.
local function FlowLayers(count, names, limit)
  local slots, heads = {}, {}
  local column, y, tallest, last, i = 0, 0, 0, nil
  for i = 1, count do
    local name = names[i]
    local head = (name and name ~= last) and LAYER_HEAD_HEIGHT or 0
    if y > 0 and y + head + LAYER_ROW_HEIGHT > limit then
      column, y = column + 1, 0
      head = name and LAYER_HEAD_HEIGHT or 0
    end
    if head > 0 then
      table.insert(heads, { name = name, column = column, top = y })
      y = y + head
    end
    slots[i] = { column = column, top = y }
    y = y + LAYER_ROW_HEIGHT
    tallest = math.max(tallest, y)
    last = name
  end
  return slots, heads, column + 1, tallest
end

function M.BuildLayers()
  if M.layersMenu then return M.layersMenu end
  if M.layersFailed or not M.root or not M.layers then return nil end
  M.layersFailed = true
  local layout, s, level = M.layout, M.scale, M.level or 0
  local catcher = MenuButton(M.root, "unrealMapMobileLayersCatcher", level + 4, true)
  if not catcher then return nil end
  catcher:SetAllPoints(M.root)
  catcher:SetScript("OnClick", function() M.CloseLayers() end)
  catcher:Hide()
  local menu = MenuButton(catcher, "unrealMapMobileLayersMenu", level + 5, true)
  if not menu then return nil end
  menu:SetPoint("RIGHT", M.layers, "LEFT", -LAYER_GAP * s, 0)
  if type(unrealMap.MenuNineSlice) == "function" then
    local rim = unrealMap.MenuNineSlice(catcher, menu, layout.menuRim * s, "Button")
    if rim then
      pcall(rim.SetFrameLevel, rim, level + 4)
      local key, piece
      for key, piece in pairs(rim.unrealMapPieces or {}) do
        pcall(piece.SetVertexColor, piece, 1, 1, 1, layout.menuAlpha)
      end
    end
  end
  local title = Font(menu, "GameFontNormal")
  if not title then return nil end
  title:SetText(L("MOBILE_MAP_MENU_LAYERS"))
  Paint(title, MENU_GOLD)
  title:SetPoint("LEFT", menu, "TOPLEFT", (layout.menuPadX + layout.menuTextX) * s,
                 -(layout.menuPadTop + layout.menuTitleTextY) * s)
  M.layersTitleLines = { Line(menu), Line(menu) }
  M.layersCatcher, M.layersMenu, M.layersTitle = catcher, menu, title
  M.layerRows = {}
  M.layersFailed = false
  return menu
end

-- Switches the layer of row `index`, once per touch: the cursor's tap (on a
-- resting finger) is dropped when the touch's click already ran, and a click
-- within LAYER_CLICK_AFTER_TAP of the cursor's tap is dropped. A second tap
-- on the very same pixel starts no touch (the cursor does not move), so only
-- its click comes, and that is let through.
local function FireLayer(index, fromCursor)
  local touch, now = M.touch, W.Now()
  if touch then
    touch.layerClicked = touch.layerClicked or {}
    touch.layerTapped = touch.layerTapped or {}
  end
  if fromCursor then
    if touch and touch.layerClicked[index] then return end
    if touch then touch.layerTapped[index] = now end
  else
    local tappedAt = touch and touch.layerTapped[index]
    if tappedAt and now - tappedAt < LAYER_CLICK_AFTER_TAP then return end
    if touch then touch.layerClicked[index] = true end
  end
  local spec = M.layerSpecs and M.layerSpecs[index]
  if not spec then return end
  pcall(spec.set, not LayerShown(spec))
  M.RefreshLayerRows()
  M.RefreshLayers()
end

local function LayerRow(i)
  local row = M.layerRows[i]
  if row then return row end
  local layout, s = M.layout, M.scale
  row = MenuButton(M.layersMenu, "unrealMapMobileLayerRow" .. i, (M.level or 0) + 6, true)
  if not row then return nil end
  row:SetHeight(math.floor(LAYER_ROW_HEIGHT * s + 0.5))
  local icon = Texture(row, "ARTWORK", nil)
  if icon then
    icon:SetWidth(LAYER_ICON * s)
    icon:SetHeight(LAYER_ICON * s)
    icon:SetPoint("LEFT", row, "LEFT", layout.menuTextX * s, 0)
    icon:Hide()
  end
  row.unrealMapIcon = icon
  local text = Font(row, "GameFontHighlight")
  if text then
    pcall(text.SetJustifyH, text, "LEFT")
  end
  row.unrealMapText = text
  local size = layout.menuCheck * 1.2 * s
  local box = Texture(row, "ARTWORK", LAYER_CHECKBOX.path)
  if box then
    pcall(box.SetTexCoord, box, LAYER_CHECKBOX.box[1], LAYER_CHECKBOX.box[2],
          LAYER_CHECKBOX.box[3], LAYER_CHECKBOX.box[4])
    box:SetWidth(size * LAYER_CHECKBOX.aspect)
    box:SetHeight(size)
    box:SetPoint("RIGHT", row, "RIGHT", -layout.menuCheckX * s, 0)
  end
  local check = Texture(row, "OVERLAY", LAYER_CHECKBOX.path)
  if check then
    pcall(check.SetTexCoord, check, LAYER_CHECKBOX.tick[1], LAYER_CHECKBOX.tick[2],
          LAYER_CHECKBOX.tick[3], LAYER_CHECKBOX.tick[4])
    if box then
      check:SetAllPoints(box)
    else
      check:SetWidth(size * LAYER_CHECKBOX.aspect)
      check:SetHeight(size)
      check:SetPoint("RIGHT", row, "RIGHT", -layout.menuCheckX * s, 0)
    end
  end
  row.unrealMapCheck = check
  local line = Line(row)
  if line then
    line:SetHeight(math.max(2, math.floor(layout.menuRowLine * s + 0.5)))
    pcall(line.SetVertexColor, line, 1, 1, 1, layout.menuRowLineAlpha)
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
  end
  row.unrealMapLine = line
  row:SetScript("OnClick", function() FireLayer(i, false) end)
  M.layerRows[i] = row
  return row
end

-- The strip, icon and text of category title `i`, reused between refreshes.
local function LayerHead(i)
  local head = M.layerHeads[i]
  if head then return head end
  local text = Font(M.layersMenu, "GameFontNormal")
  if not text then return nil end
  pcall(text.SetJustifyH, text, "LEFT")
  local band = Texture(M.layersMenu, "BACKGROUND", PLAIN)
  if band then pcall(band.SetVertexColor, band, 1, 0.82, 0, 0.13) end
  head = { text = text, band = band, icon = Texture(M.layersMenu, "ARTWORK", nil) }
  M.layerHeads[i] = head
  return head
end

local function ShowLayerHead(head, shown)
  local method = shown and "Show" or "Hide"
  head.text[method](head.text)
  if head.band then head.band[method](head.band) end
  if head.icon then
    if shown and head.path then head.icon:Show() else head.icon:Hide() end
  end
end

function M.RefreshLayerRows()
  if not M.layersOpen or not M.layersMenu then return end
  local layout, s = M.layout, M.scale
  local specs, names, icons = GroupLayers(LayerSpecs())
  M.layerSpecs = specs
  local rowHeight = math.floor(LAYER_ROW_HEIGHT * s + 0.5)
  local top = math.floor((layout.menuPadTop + layout.menuTitleHeight) * s + 0.5)
  local extra = (layout.menuTextX + layout.menuCheckGap + layout.menuCheck * 1.2 +
                 layout.menuCheckX) * s
  local width = math.max(LAYER_MIN_WIDTH * s, TextWidth(M.layersTitle) + extra)
  local n, used, i = table.getn(specs), 0
  local columnWidth = LAYER_MIN_WIDTH * s
  -- With any icon in the menu every text starts after the icon column, so
  -- the names line up.
  local textX = layout.menuTextX
  for i = 1, n do
    if type(specs[i].icon) == "string" then
      textX = layout.menuTextX + LAYER_ICON + LAYER_ICON_GAP
      break
    end
  end
  extra = extra + (textX - layout.menuTextX) * s
  for i = 1, n do
    local row = LayerRow(i)
    if not row then break end
    used = i
    local ok, label = pcall(specs[i].label)
    if row.unrealMapText then
      row.unrealMapText:SetText(ok and tostring(label or "") or "")
      row.unrealMapText:ClearAllPoints()
      row.unrealMapText:SetPoint("LEFT", row, "LEFT", textX * s, 0)
    end
    if row.unrealMapIcon then
      if type(specs[i].icon) == "string" then
        pcall(row.unrealMapIcon.SetTexture, row.unrealMapIcon, specs[i].icon)
        row.unrealMapIcon:Show()
      else
        row.unrealMapIcon:Hide()
      end
    end
    local shown = LayerShown(specs[i])
    if row.unrealMapCheck then
      if shown then row.unrealMapCheck:Show() else row.unrealMapCheck:Hide() end
    end
    Paint(row.unrealMapText, shown and MENU_GOLD or MENU_WHITE)
    columnWidth = math.max(columnWidth, TextWidth(row.unrealMapText) + extra)
  end
  for i = used + 1, table.getn(M.layerRows) do M.layerRows[i]:Hide() end
  -- As few columns as fit between the header and the screen bottom, then
  -- the shortest height that still needs no more.
  local room = DESIGN_HEIGHT - layout.headerHeight - 2 * layout.menuMargin -
               (layout.menuPadTop + layout.menuTitleHeight + layout.menuPadBottom)
  local _, columns, count, slots, heads, tallest
  _, _, columns = FlowLayers(used, names, room)
  local limit = LAYER_ROW_HEIGHT + LAYER_HEAD_HEIGHT
  slots, heads, count, tallest = FlowLayers(used, names, limit)
  while count > columns and limit < room do
    limit = math.min(room, limit + 10)
    slots, heads, count, tallest = FlowLayers(used, names, limit)
  end
  columns = count
  M.layerHeads = M.layerHeads or {}
  local h
  for h = 1, table.getn(heads) do
    local head = LayerHead(h)
    if head then
      head.path = head.icon and icons[heads[h].name] or nil
      if head.path then pcall(head.icon.SetTexture, head.icon, head.path) end
      head.text:SetText(heads[h].name)
      Paint(head.text, LAYER_HEAD_COLOR)
      head.textX = layout.menuTextX + (head.path and LAYER_ICON + LAYER_ICON_GAP or 0)
      columnWidth = math.max(columnWidth,
                             TextWidth(head.text) + (head.textX + layout.menuTextX) * s)
    end
  end
  for h = table.getn(heads) + 1, table.getn(M.layerHeads) do
    ShowLayerHead(M.layerHeads[h], false)
  end
  local gap = layout.menuZoneGap * s
  local padX = layout.menuPadX * s
  for h = 1, table.getn(heads) do
    local head = M.layerHeads[h]
    if head then
      local x = padX + heads[h].column * (columnWidth + gap)
      local y = -(top + math.floor((heads[h].top + LAYER_HEAD_HEIGHT / 2) * s + 0.5))
      if head.band then
        head.band:ClearAllPoints()
        head.band:SetPoint("LEFT", M.layersMenu, "TOPLEFT", math.floor(x + 0.5), y)
        head.band:SetWidth(columnWidth)
        head.band:SetHeight(LAYER_HEAD_BAND * s)
      end
      if head.icon then
        head.icon:ClearAllPoints()
        head.icon:SetPoint("LEFT", M.layersMenu, "TOPLEFT",
                           math.floor(x + layout.menuTextX * s + 0.5), y)
        head.icon:SetWidth(LAYER_ICON * s)
        head.icon:SetHeight(LAYER_ICON * s)
      end
      head.text:ClearAllPoints()
      head.text:SetPoint("LEFT", M.layersMenu, "TOPLEFT",
                         math.floor(x + head.textX * s + 0.5), y)
      ShowLayerHead(head, true)
    end
  end
  for i = 1, used do
    local row, slot = M.layerRows[i], slots[i]
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", M.layersMenu, "TOPLEFT",
                 math.floor(padX + slot.column * (columnWidth + gap) + 0.5),
                 -(top + math.floor(slot.top * s + 0.5)))
    row:SetWidth(columnWidth)
    if row.unrealMapLine then
      if i == used or slots[i + 1].column ~= slot.column then row.unrealMapLine:Hide()
      else row.unrealMapLine:Show() end
    end
    row:Show()
  end
  width = math.max(width, columns * columnWidth + (columns - 1) * gap)
  local height = top + math.floor(math.max(tallest, LAYER_ROW_HEIGHT) * s + 0.5) +
                 layout.menuPadBottom * s
  -- Centred on the layers button, slid to stay under the header and above
  -- the screen bottom.
  local half = height / (2 * s)
  local centre = M.layersY or (DESIGN_HEIGHT / 2)
  centre = math.min(centre, DESIGN_HEIGHT - layout.headerHeight - layout.menuMargin - half)
  centre = math.max(centre, layout.menuMargin + half)
  M.layersMenu:ClearAllPoints()
  M.layersMenu:SetPoint("RIGHT", M.layers, "LEFT", -LAYER_GAP * s,
                        (centre - (M.layersY or centre)) * s)
  local k
  for k = 1, 2 do
    local line = M.layersTitleLines[k]
    if line then
      line:ClearAllPoints()
      line:SetPoint("BOTTOMLEFT", M.layersMenu, "TOPLEFT", padX,
                    -((layout.menuPadTop + layout.menuTitleHeight - layout.menuTitleLineGap) * s))
      line:SetWidth(width)
      line:SetHeight(layout.menuTitleLine * s)
      line:Show()
    end
  end
  M.layersMenu:SetWidth(width + 2 * padX)
  M.layersMenu:SetHeight(height)
end

function M.OpenLayers()
  if not M.BuildLayers() then return false end
  M.CloseMenu()
  M.layersOpen = true
  M.layersCatcher:Show()
  M.RefreshLayerRows()
  M.RefreshLayers()
  return true
end

function M.CloseLayers()
  if not M.layersOpen then return end
  M.layersOpen = false
  if M.layersCatcher then M.layersCatcher:Hide() end
  M.RefreshLayers()
end

-- The layers button: the fog of war alone toggles straight away.
function M.OnLayersTap()
  if table.getn(extraLayers) == 0 then
    ToggleFog()
  elseif M.layersOpen then
    M.CloseLayers()
  elseif not M.OpenLayers() then
    ToggleFog()
  end
end

-- For a controller (unrealUI mobile/mappad.lua): the map's root and round
-- controls by kind ("root", "zoom-in", "zoom-out", "layers"), and the layers
-- press. Same contract in unrealUI mobile/worldmap.lua.
function W.MobileControl(kind)
  if kind == "root" then return M.root end
  if kind == "layers" then return M.layers end
  if kind == "locate" then return M.locate end
  if kind == "zones" then return M.crumb end
  if kind == "back" then return M.back end
  if kind == "hint" then return M.hint end
  if not M.zoomButtons then return nil end
  if kind == "zoom-in" then return M.zoomButtons[1] end
  if kind == "zoom-out" then return M.zoomButtons[-1] end
  return nil
end

function W.MobileLayersTap()
  if M.layers and M.layers:IsVisible() then M.OnLayersTap() end
end

function W.MobilePadMenu()
  if M.layersOpen then return M.layersMenu, M.layerRows end
  if M.menuOpen then return M.menu, M.menuRows end
end

function W.MobilePadBack()
  if M.layersOpen then M.CloseLayers() return true end
  if M.menuOpen then M.CloseMenu() return true end
  return false
end

W.MobilePadClose = M.CloseMap

-- Uses the same verified continent/zone lookup as a touch, at the reticle.
function W.MobilePadSelect()
  if M.menuOpen or M.layersOpen or not W.ZoomToCanvas then return end
  local continent, zone = Current(GetCurrentMapContinent), Current(GetCurrentMapZone)
  local u, v = W.ZoomToCanvas(0.5, 0.5)
  if continent >= 0 and zone == 0 and u and u >= 0 and u <= 1 and v >= 0 and v <= 1 then
    if not (continent > 0 and OpenZoneAt(continent, u, v)) and type(ProcessMapClick) == "function" then
      pcall(ProcessMapClick, u, v)
    end
    BindNow()
  elseif W.ZoomBy then
    W.ZoomBy(1)
  end
end

-- A tap read from the cursor while the layers menu is open. True when it
-- landed on the menu, a row or its padding.
function M.TapLayerRow(x, y)
  if not M.layersMenu or not HitsFrame(M.layersMenu, x, y) then return false end
  local i
  for i = 1, table.getn(M.layerRows or {}) do
    local row = M.layerRows[i]
    if row:IsVisible() and HitsFrame(row, x, y) then
      FireLayer(i, true)
      break
    end
  end
  return true
end

-- ---------------------------------------------------------------------------
-- Extension points for another addon's panels on this layout (unrealQuest's
-- quest drawer, user request 2026-11-29). Touches are read from the cursor
-- there as here (mobile.touch_drag_no_mouse_events).
-- ---------------------------------------------------------------------------

local blockers = {}

-- A frame whose visible rectangle owns the touches on it: a touch landing
-- there neither pans the map (MapZoom.lua StepTouch) nor taps it (OnMapTap).
function W.MobileAddBlocker(frame)
  if type(frame) ~= "table" or type(frame.IsVisible) ~= "function" then return false end
  local i
  for i = 1, table.getn(blockers) do
    if blockers[i] == frame then return true end
  end
  table.insert(blockers, frame)
  return true
end

-- Cursor pixels x, y on a shown blocker.
function W.MobileTouchBlocked(x, y)
  local i
  for i = 1, table.getn(blockers) do
    if HitsFrame(blockers[i], x, y) then return true end
  end
  return false
end

-- Cursor pixels x, y on this layout's own chrome (the header or a control),
-- or a menu of it is open and owns every touch.
function W.MobileOnChrome(x, y)
  if not M.root then return false end
  if M.menuOpen or M.layersOpen then return true end
  if HitsFrame(M.header, x, y) then return true end
  local controls, i = M.controls or {}
  for i = 1, table.getn(controls) do
    if HitsFrame(controls[i], x, y) then return true end
  end
  return false
end

-- Adds a switch to the layers menu: spec.label() -> its text, spec.get() ->
-- shown, spec.set(shown), and optionally spec.icon, a texture path drawn
-- before the text, and spec.category, the title (text or function) the switch
-- is listed under: give the adding addon's name, and spec.categoryIcon, a
-- texture path drawn before that title. From then on the layers button opens the menu.
function W.MobileAddLayer(spec)
  if type(spec) ~= "table" or type(spec.label) ~= "function" or
     type(spec.get) ~= "function" or type(spec.set) ~= "function" then
    return false
  end
  table.insert(extraLayers, spec)
  M.layersMenuMode = true
  M.RefreshLayerRows()
  M.RefreshLayers()
  return true
end

-- The built layout, or nil until the map's first show builds it. Sizes are
-- in root's units: `scale` turns this file's 941-high design units into them;
-- `controlsInset` is how far the round controls' column reaches in from the
-- right edge. Panels go at `level` (the header's and controls'); the menus
-- open at level + 4 and cover them. `art` prefixes this layout's textures
-- (MEDIA: "locate", "arrow-next", "menu-active"...).
function W.MobileHost()
  if not M.root then return nil end
  local layout, s = M.layout, M.scale
  return {
    root = M.root, header = M.header, scale = s, level = M.level or 0,
    width = M.screenWidth, height = M.screenHeight,
    headerHeight = layout.headerHeight * s,
    controlsInset = (layout.controlX + layout.controlSize / 2) * s,
    hintHeight = (layout.hintY + layout.hintIcon / 2) * s,
    art = MEDIA,
  }
end

-- The area the zoom fits the canvas into, with its size in its own units.
function W.ZoomFillArea()
  if not M.area then return nil end
  -- The header's height: the canvas fits below it at zoom 1.
  return M.area, M.screenWidth, M.areaHeight, M.layout.headerHeight * M.scale
end

-- ---------------------------------------------------------------------------
-- Updating
-- ---------------------------------------------------------------------------

function M.RefreshNames()
  if not M.root then return end
  -- No level above the world view: its back button is hidden there.
  if M.back then
    if Current(GetCurrentMapContinent) > 0 then M.back:Show() else M.back:Hide() end
  end
  local continentName, zoneName = PlaceNames()
  local world = L("MOBILE_MAP_WORLD")
  local first = continentName or world
  local second = continentName and zoneName or nil
  if (first ~= M.path or second ~= M.pathZone) and M.crumbText then
    M.path, M.pathZone = first, second
    M.crumbText:SetText(first)
    local width = M.crumbFrame + TextWidth(M.crumbText)
    if second and M.crumbZone then
      M.crumbZone:SetText(second)
      M.crumbZone:Show()
      if M.crumbArrow then M.crumbArrow:Show() end
      width = width + M.crumbArrowWidth + TextWidth(M.crumbZone)
    else
      if M.crumbZone then M.crumbZone:Hide() end
      if M.crumbArrow then M.crumbArrow:Hide() end
    end
    if M.crumb then M.crumb:SetWidth(width) end
  end
end

-- The native chrome, collected once on the first show:
--  * every WorldMap* or unnamed child of the map (one-shot walk of
--    WorldMapFrame, not WorldFrame: nameplates.flicker_probe_walk_crash);
--  * every global WorldMap* frame outside the canvas, which takes the mobile
--    side panel (continent, zone, zoom out, + / -). Frames reached by a walk
--    may be wrappers that ignore SetAlpha
--    (widgets.region_walk_wrapper_hide_honoured_setalpha_ignored); the side
--    panel stayed visible faded that way (user screenshots, 2026-11-28), so
--    the globals, the real widgets, are faded too.
-- Kept: the canvas, everything inside it, every named ancestor of the canvas,
-- the tap target (WorldMapBlackout) and this layout.
local function NameOf(frame)
  local ok, name = pcall(frame.GetName, frame)
  if ok and type(name) == "string" then return name end
  return nil
end

local function Parent(frame)
  local ok, parent = pcall(frame.GetParent, frame)
  if ok then return parent end
  return nil
end

local CANVAS_NAMES = { WorldMapDetailFrame = true, WorldMapButton = true }

-- True when the frame is the canvas, inside it, or one of this addon's own.
local function InsideCanvas(frame)
  local depth = 0
  while frame and depth < 16 do
    local name = NameOf(frame)
    if name and (CANVAS_NAMES[name] or string.find(name, "^unrealMap")) then
      return true
    end
    frame = Parent(frame)
    depth = depth + 1
  end
  return false
end

local function KeptNames(view)
  local kept = { WorldMapFrame = true, WorldMapBlackout = true }
  local name
  for name in pairs(KEEP_NATIVE) do kept[name] = true end
  local starts = { _G["WorldMapDetailFrame"], _G["WorldMapButton"],
                   _G["WorldMapBlackout"], M.root, view }
  local i
  for i = 1, 5 do
    local frame, depth = starts[i], 0
    while frame and depth < 16 do
      name = NameOf(frame)
      if name then kept[name] = true end
      frame = Parent(frame)
      depth = depth + 1
    end
  end
  return kept
end

local function Natives(map)
  if M.natives then return M.natives end
  M.natives = {}
  local added = {}
  local own = { [M.root] = true }
  local view = W.ZoomView and W.ZoomView()
  if view then own[view] = true end
  local kept = KeptNames(view)
  local children = { map:GetChildren() }
  local i
  for i = 1, table.getn(children) do
    local child = children[i]
    local ok, name = pcall(child.GetName, child)
    if ok and not own[child] and not (name and kept[name]) and
       (name == nil or (type(name) == "string" and string.find(name, "^WorldMap"))) then
      table.insert(M.natives, child)
      added[child] = true
    end
  end

  local name, value
  for name, value in pairs(_G) do
    if type(name) == "string" and string.find(name, "^WorldMap") and
       not kept[name] and type(value) == "table" and
       type(value.IsObjectType) == "function" and not added[value] then
      local ok, isFrame = pcall(value.IsObjectType, value, "Frame")
      if ok and isFrame and not InsideCanvas(value) then
        table.insert(M.natives, value)
        added[value] = true
      end
    end
  end
  return M.natives
end

-- A faded frame's text stays drawn (rendering.parent_alpha_not_propagated):
-- the side panel's labels (continent, zone, zoom out) showed over the map
-- (user screenshot, 2026-11-28). Their font strings are hidden instead, which
-- a walked region honours (widgets.region_walk_wrapper_hide_honoured_setalpha_ignored).
-- The hover zone name and its description stay.
local KEEP_TEXT = {
  WorldMapFrameAreaLabel = true,
  WorldMapFrameAreaDescription = true,
}

local function NativeTexts(natives)
  if M.texts then return M.texts end
  M.texts = {}
  local added = {}
  local function Add(region)
    if not region or added[region] or type(region.IsObjectType) ~= "function" then return end
    local ok, isText = pcall(region.IsObjectType, region, "FontString")
    if not ok or not isText then return end
    local name = NameOf(region)
    if (name and KEEP_TEXT[name]) or InsideCanvas(region) then return end
    added[region] = true
    table.insert(M.texts, region)
  end
  local i, j
  for i = 1, table.getn(natives) do
    local frame = natives[i]
    if type(frame.GetRegions) == "function" then
      local regions = { pcall(frame.GetRegions, frame) }
      if regions[1] then
        for j = 2, table.getn(regions) do Add(regions[j]) end
      end
    end
    if type(frame.GetFontString) == "function" then
      local ok, text = pcall(frame.GetFontString, frame)
      if ok then Add(text) end
    end
  end
  return M.texts
end

-- Re-asserted while the map is open: the client may restore its own chrome.
-- Only once the canvas is in the zoom view, so a failed install keeps the
-- native map usable.
local function FadeNatives()
  if not W.ZoomView or not W.ZoomView() then return end
  local map = _G["WorldMapFrame"]
  if not map then return end
  local natives = Natives(map)
  local i
  for i = 1, table.getn(natives) do
    local frame = natives[i]
    if (Num(frame, "GetAlpha") or 0) > 0.01 then pcall(frame.SetAlpha, frame, 0) end
    if type(frame.EnableMouse) == "function" then pcall(frame.EnableMouse, frame, false) end
  end
  local texts = NativeTexts(natives)
  for i = 1, table.getn(texts) do
    local text = texts[i]
    local ok, shown = pcall(text.IsShown, text)
    if not ok or shown then pcall(text.Hide, text) end
  end
end

-- The native scroll frame the canvas left stays over the left and middle of
-- the screen and takes every moving touch landing on it: the cursor never
-- moves there, so a zoomed map panned only from the top, the bottom edge and
-- the right (user report 2026-11-30). Hiding it, disabling its mouse or
-- parenting it to a hidden frame leaves it taking them; only its place or
-- size counts (mobile.native_map_scrollframe_takes_drags). The client anchors
-- it again when the map shows, so its place is checked every tick.
local OFFSCREEN = 5000

local function MoveNativeScroll()
  if not W.ZoomView or not W.ZoomView() then return end
  local scroll, map = _G["WorldMapScrollFrame"], _G["WorldMapFrame"]
  if not scroll or not map then return end
  if (Num(scroll, "GetLeft") or 0) > OFFSCREEN / 2 then return end
  pcall(function()
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", map, "TOPLEFT", OFFSCREEN, 0)
  end)
end

-- From MapWindow.lua's OnMapShow: the canvas goes into the fullscreen view
-- at once, not on the first zoom.
function W.MobileShow()
  if not M.root then return end
  M.shownAt, M.touch, M.cursorX, M.cursorY = W.Now(), nil, nil, nil
  if W.ZoomInstall then W.ZoomInstall() end
  M.CloseMenu()
  M.CloseLayers()
  FadeNatives()
  MoveNativeScroll()
  M.fadeAt = W.Now()
  M.RefreshNames()
  M.RefreshLayers()
end

-- From MapWindow.lua's map tick.
function W.MobileTick()
  if not M.root then return end
  -- A zone name is built on its first hover, after the zoom's last pin pass
  -- (which re-runs only on a zoom change): placed here as soon as it exists.
  local name
  for name in pairs(ZONE_NAMES) do
    local frame = _G[name]
    if frame and M.placedNames[name] ~= frame then
      local zoom = W.zoomState and W.zoomState.zoom or 1
      if W.PlacePin(name, frame, zoom) then M.placedNames[name] = frame end
    end
  end
  local now = W.Now()
  StepTap(now)
  RefreshZoomButtons()
  MoveNativeScroll()
  if now - M.fadeAt < FADE_SECONDS then return end
  M.fadeAt = now
  FadeNatives()
end
