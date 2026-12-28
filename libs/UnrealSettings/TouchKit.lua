-- UnrealSettings, drawing helpers of the touch window (Touch.lua): full screen root,
-- panels, three-slice faces, frame border, fitted labels, text field and cursor reads.
-- From unrealUI's mobile client code (questjournalclient.lua, frameborder.lua). Mobile
-- client only. See Widgets.lua.
local lib = UnrealSettings
if type(lib) ~= "table" or not lib.loading or not lib.mobile then return end

local Client = {}
lib.TouchKit = Client

local ART = lib.MEDIA .. "touch-"

local function Resolve(name)
  local value = _G[name]
  return type(value) == "function" and value or nil
end

local function ResolveObject(name)
  return _G[name]
end

local function Call0(name)
  local fn = Resolve(name)
  if not fn then return false end
  return pcall(fn)
end

local function Read(object, method)
  local fn = object and object[method]
  if not fn then return nil end
  local ok, value = pcall(fn, object)
  if ok then return value end
  return nil
end

-- Geometry and art -------------------------------------------------------------
--
-- Design units of a 941-high screen times one scale, applied to every size and
-- offset rather than through SetScale, so every frame stays an unscaled
-- UIParent descendant that IsCursorOnObject can hit-test
-- (frames.scaled_frame_edge_coordinates_mixed_space).
Client.SPEC = {
  DESIGN_HEIGHT = 941,
  MIN_DESIGN_WIDTH = 1500,
  FALLBACK_FONT = "Fonts\\FRIZQT__.TTF",
  -- End widths and height in texels, then the sheets' widths and height.
  SLICES = {
    Tab_Normal = { 32, 32, 59, 32, 32, 64 },
    Tab_Selected = { 32, 32, 59, 32, 32, 64 },
    Row_Normal = { 32, 32, 76, 32, 32, 128 },
    Row_Selected = { 32, 32, 80, 32, 32, 128 },
    Button_Gold = { 64, 64, 96, 64, 64, 128 },
    Button_Dark = { 64, 64, 96, 64, 64, 128 },
    Field = { 16, 16, 40, 16, 16, 40 },
  },
  -- Cells of a shared sheet: path, left, right, top, bottom, width, height.
  CELLS = {},
  -- Whole files: the art's box, then the file's size.
  PIECES = {
    Header_Background = { 2048, 94, 2048, 128 },
    List_Tile = { 256, 128, 256, 128 },
    Content_Tile = { 128, 64, 128, 64 },
  },
  FILES = { Header_Background = ART .. "header-band", List_Tile = ART .. "list-tile",
    Content_Tile = ART .. "content-tile" },
  FRAME_UNIT = 0.5,
  HEADER_HEIGHT = 100,
  EMBLEM_X = 4, EMBLEM_Y = -4,
  CLOSE_WIDTH = 84, CLOSE_HEIGHT = 79, CLOSE_RIGHT = 24, CLOSE_TOP = 12,
  PANEL_TOP = 112, PANEL_BOTTOM = 23,
  SEARCH_TEXT_SIZE = 28, FIELD_GLASS = 22, FIELD_GLASS_X = 18, FIELD_TEXT_X = 50,
  SCROLL_WIDTH = 16,
  SCROLL_ARROW_WIDTH = 34, SCROLL_ARROW_HEIGHT = 22, SCROLL_ARROW_GAP = 16,
  SCROLL_ARROW_HIT = 48, SCROLL_ARROW_DIM = 0.35,
  SCROLL_CAP = 16, SCROLL_THUMB_TOP = 16, SCROLL_THUMB_BOTTOM = 72,
  SCROLL_THUMB_FADE = 56, SCROLL_THUMB_MIN = 88,
  COLOR = {
    tabSelected = { 1, 0.9, 0.62 },
    tab = { 0.86, 0.82, 0.74 },
    dark = { 0.20, 0.12, 0.04 },
  },
}

do
  local SHEET, cells, files = lib.SHEET, Client.SPEC.CELLS, Client.SPEC.FILES
  local function Cell(name, path, left, right, top, bottom, width, height)
    cells[name] = { path, left, right, top, bottom, width, height }
  end
  local caps, body, field = SHEET.scroll.path, SHEET.scrollBody.path, ART .. "field"
  Cell("Scroll_Up", caps, 1, 18, 1, 12, 64, 64)
  Cell("Scroll_Down", caps, 20, 37, 1, 12, 64, 64)
  Cell("Scroll_TrackTop", caps, 39, 47, 14, 22, 64, 64)
  Cell("Scroll_TrackBottom", caps, 49, 57, 1, 9, 64, 64)
  Cell("Scroll_ThumbTop", caps, 39, 47, 1, 9, 64, 64)
  Cell("Scroll_ThumbBottom", caps, 40, 48, 27, 63, 64, 64)
  Cell("Scroll_TrackMiddle", body, 1, 9, 0, 1, 64, 1024)
  Cell("Scroll_ThumbMiddle", body, 31, 39, 1, 716, 64, 1024)
  Cell("Field_L", field, 227, 243, 43, 83, 256, 128)
  Cell("Field_M", field, 1, 225, 43, 83, 256, 128)
  Cell("Field_R", field, 1, 17, 85, 125, 256, 128)
  Cell("Field_Glass", field, 19, 43, 85, 109, 256, 128)
  -- The square red X of the red button sheet.
  Cell("Close", SHEET.red.path, 299, 418, 529, 641, 512, 2048)
  local faces = { Tab_Normal = "tab-normal", Tab_Selected = "tab-selected", Row_Normal = "row-normal",
    Row_Selected = "row-selected", Button_Gold = "button-gold", Button_Dark = "button-dark" }
  local family, file
  for family, file in pairs(faces) do
    files[family .. "_L"] = ART .. file .. "-l"
    files[family .. "_M"] = ART .. file .. "-m"
    files[family .. "_R"] = ART .. file .. "-r"
  end
end

-- The bronze frame border --------------------------------------------------------
--
-- One nine-slice art set, symmetric and transparent outside its rim, so every
-- piece uses its whole canvas.

local border = {}
Client.border = border

-- Piece: file suffix, width and height in texels.
border.PIECES = {
  TL = { "tl", 64, 64 }, TR = { "tr", 64, 64 },
  BL = { "bl", 64, 64 }, BR = { "br", 64, 64 },
  T = { "t", 256, 32 }, B = { "b", 256, 32 },
  L = { "l", 32, 256 }, R = { "r", 32, 256 },
}
border.ORDER = { "TL", "TR", "BL", "BR", "T", "B", "L", "R" }
-- Texels from the outer edge to a fill's edge: under the dark rim, inside
-- the gold line.
border.FILL_INSET = 8

function border.Build(owner, layer)
  local parts = {}
  if not owner or type(owner.CreateTexture) ~= "function" then return parts end
  local index = 1
  while border.ORDER[index] do
    local name = border.ORDER[index]
    local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "BORDER")
    if ok and texture then
      pcall(texture.SetTexture, texture, ART .. "border-" .. border.PIECES[name][1])
      parts[name] = texture
    end
    index = index + 1
  end
  return parts
end

-- Over the whole of `target`; `unit` is UI units per texel. Corners keep
-- their size, edges stretch between them by two-point anchors.
function border.Lay(parts, target, unit)
  if not parts or not target or type(unit) ~= "number" then return false end
  local pieces = border.PIECES
  local index = 1
  while border.ORDER[index] do
    local texture = parts[border.ORDER[index]]
    if texture then pcall(texture.ClearAllPoints, texture) end
    index = index + 1
  end
  local function Corner(name, point)
    local texture = parts[name]
    if texture then
      pcall(texture.SetPoint, texture, point, target, point, 0, 0)
      pcall(texture.SetWidth, texture, pieces[name][2] * unit)
      pcall(texture.SetHeight, texture, pieces[name][3] * unit)
    end
  end
  Corner("TL", "TOPLEFT")
  Corner("TR", "TOPRIGHT")
  Corner("BL", "BOTTOMLEFT")
  Corner("BR", "BOTTOMRIGHT")
  local function Edge(name, firstPoint, first, firstRelative, secondPoint, second, secondRelative, across)
    local texture = parts[name]
    if texture and parts[first] and parts[second] then
      pcall(texture.SetPoint, texture, firstPoint, parts[first], firstRelative, 0, 0)
      pcall(texture.SetPoint, texture, secondPoint, parts[second], secondRelative, 0, 0)
      if across == "height" then
        pcall(texture.SetHeight, texture, pieces[name][3] * unit)
      else
        pcall(texture.SetWidth, texture, pieces[name][2] * unit)
      end
    end
  end
  Edge("T", "TOPLEFT", "TL", "TOPRIGHT", "TOPRIGHT", "TR", "TOPLEFT", "height")
  Edge("B", "BOTTOMLEFT", "BL", "BOTTOMRIGHT", "BOTTOMRIGHT", "BR", "BOTTOMLEFT", "height")
  Edge("L", "TOPLEFT", "TL", "BOTTOMLEFT", "BOTTOMLEFT", "BL", "TOPLEFT", "width")
  Edge("R", "TOPRIGHT", "TR", "BOTTOMRIGHT", "BOTTOMRIGHT", "BR", "TOPRIGHT", "width")
  return true
end

-- Objects and labels -------------------------------------------------------------

function Client.Now()
  local ok, value = Call0("GetTime")
  if ok and type(value) == "number" then return value end
  return nil
end

function Client.ShowObject(object)
  if not object or type(object.Show) ~= "function" then return false end
  return pcall(object.Show, object) and true or false
end

function Client.HideObject(object)
  if not object or type(object.Hide) ~= "function" then return false end
  return pcall(object.Hide, object) and true or false
end

function Client.SetObjectSize(object, width, height)
  if not object then return false end
  if type(width) == "number" and type(object.SetWidth) == "function" then
    pcall(object.SetWidth, object, width)
  end
  if type(height) == "number" and type(object.SetHeight) == "function" then
    pcall(object.SetHeight, object, height)
  end
  return true
end

function Client.IsObjectVisible(object)
  local visible = Read(object, "IsVisible")
  return visible and true or false
end

function Client.GetCursorPixels()
  local read = Resolve("GetCursorPosition")
  if not read then return nil end
  local ok, x, y = pcall(read)
  if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
  return x, y
end

-- Cursor pixels inside a shown, unscaled frame's rectangle
-- (frames.ui_scale_frame_anchor_space_ratio).
function Client.IsCursorOnObject(frame, x, y)
  if not frame or type(x) ~= "number" or type(y) ~= "number"
      or Client.IsObjectVisible(frame) ~= true then
    return false
  end
  local scale = Read(frame, "GetEffectiveScale")
  local left, right = Read(frame, "GetLeft"), Read(frame, "GetRight")
  local top, bottom = Read(frame, "GetTop"), Read(frame, "GetBottom")
  if type(scale) ~= "number" or type(left) ~= "number" or type(right) ~= "number"
      or type(top) ~= "number" or type(bottom) ~= "number" then
    return false
  end
  return x >= left * scale and x <= right * scale and y >= bottom * scale and y <= top * scale
end

function Client.GetObjectEffectiveScale(frame)
  local scale = Read(frame, "GetEffectiveScale")
  if type(scale) ~= "number" or scale <= 0 then return nil end
  return scale
end

-- A mouse-enabled Button; taps are its clicks (mobile.touch_drag_no_mouse_events).
function Client.CreateButton(name, parent, level, onClick)
  if not parent then return nil end
  local ok, button = pcall(CreateFrame, "Button", name, parent)
  if not ok or not button then return nil end
  if type(level) == "number" then pcall(button.SetFrameLevel, button, level) end
  pcall(button.EnableMouse, button, true)
  if type(button.RegisterForClicks) == "function" then
    pcall(button.RegisterForClicks, button, "LeftButtonUp")
  end
  if type(onClick) == "function" then
    pcall(button.SetScript, button, "OnClick", function() onClick(button) end)
  end
  return button
end

-- Vertex colour: a texture's own SetAlpha darkens here
-- (rendering.texture_setalpha_darkens_not_translucent).
function Client.SetColor(object, color)
  if not object or type(color) ~= "table" then return false end
  local setter = object.SetVertexColor or object.SetTextColor
  if type(setter) ~= "function" then return false end
  return pcall(setter, object, color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1)
end

function Client.Place(object, point, relative, relativePoint, x, y, keep)
  if not object or type(object.SetPoint) ~= "function" or not relative then return false end
  if not keep and type(object.ClearAllPoints) == "function" then pcall(object.ClearAllPoints, object) end
  return pcall(object.SetPoint, object, point, relative, relativePoint or point, x or 0, y or 0)
end

-- UIParent units per design unit, and the screen in design units.
function Client.GetScale()
  local spec = Client.SPEC
  local parent = ResolveObject("UIParent")
  local width, height
  local left, right = Read(parent, "GetLeft"), Read(parent, "GetRight")
  local top, bottom = Read(parent, "GetTop"), Read(parent, "GetBottom")
  if type(left) == "number" and type(right) == "number" and type(top) == "number"
      and type(bottom) == "number" and right > left and top > bottom then
    width, height = right - left, top - bottom
  else
    width, height = Read(parent, "GetWidth"), Read(parent, "GetHeight")
  end
  if type(width) ~= "number" or type(height) ~= "number" or width <= 0 or height <= 0 then
    return nil
  end
  local scale = height / spec.DESIGN_HEIGHT
  if width / scale < spec.MIN_DESIGN_WIDTH then scale = width / spec.MIN_DESIGN_WIDTH end
  return scale, width / scale, height / scale
end

-- The fullscreen root at FULLSCREEN_DIALOG: at HIGH the client's own HUD
-- buttons drew over it (user screenshot 2026-11-29).
function Client.CreateRoot(name)
  local parent = ResolveObject("UIParent")
  if not parent or type(name) ~= "string" then return nil end
  local ok, frame = pcall(CreateFrame, "Frame", name, parent)
  if not ok or not frame then return nil end
  pcall(frame.SetFrameStrata, frame, "FULLSCREEN_DIALOG")
  if type(frame.SetToplevel) == "function" then pcall(frame.SetToplevel, frame, true) end
  pcall(frame.EnableMouse, frame, true)
  pcall(frame.SetAllPoints, frame, parent)
  pcall(frame.Hide, frame)
  return frame
end

function Client.CreatePanel(name, parent, raise)
  if not parent then return nil end
  local ok, frame = pcall(CreateFrame, "Frame", name, parent)
  if not ok or not frame then return nil end
  if type(raise) == "number" then
    local levelOk, level = pcall(parent.GetFrameLevel, parent)
    if levelOk and type(level) == "number" then pcall(frame.SetFrameLevel, frame, level + raise) end
  end
  return frame
end

function Client.GetCoords(piece)
  local spec = Client.SPEC
  local cell = spec.CELLS[piece]
  if cell then
    return { cell[2] / cell[6], cell[3] / cell[6], cell[4] / cell[7], cell[5] / cell[7] }
  end
  local box = spec.PIECES[piece]
  if box then return { 0, box[1] / box[3], 0, box[2] / box[4] } end
  local family, part
  local _, _, head, tail = string.find(piece, "^(.*)_([^_]*)$")
  if head then family, part = head, tail end
  local slice = family and spec.SLICES[family]
  if not slice then return { 0, 1, 0, 1 } end
  local bottom = slice[3] / slice[6]
  if part == "L" then return { 0, slice[1] / slice[4], 0, bottom } end
  if part == "R" then return { 0, slice[2] / slice[5], 0, bottom } end
  return { 0, 1, 0, bottom }
end

function Client.SetArt(texture, piece)
  if not texture or type(texture.SetTexture) ~= "function" or type(piece) ~= "string" then
    return false
  end
  if texture.usPiece ~= piece then
    local spec = Client.SPEC
    local cell = spec.CELLS[piece]
    local path = cell and cell[1] or spec.FILES[piece]
    pcall(texture.SetTexture, texture, path)
    local coords = Client.GetCoords(piece)
    pcall(texture.SetTexCoord, texture, coords[1], coords[2], coords[3], coords[4])
    texture.usPiece = piece
  end
  return true
end

function Client.AddArt(owner, layer, piece)
  if not owner or type(owner.CreateTexture) ~= "function" then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  Client.SetArt(texture, piece)
  return texture
end

function Client.RaiseRoot(frame)
  if not frame or type(frame.Raise) ~= "function" then return false end
  return pcall(frame.Raise, frame) and true or false
end

function Client.BuildSlices(owner, layer, family)
  return {
    L = Client.AddArt(owner, layer, family .. "_L"),
    M = Client.AddArt(owner, layer, family .. "_M"),
    R = Client.AddArt(owner, layer, family .. "_R"),
    family = family,
  }
end

function Client.SetSlicesFamily(slices, family)
  if not slices or slices.family == family then return false end
  Client.SetArt(slices.L, family .. "_L")
  Client.SetArt(slices.M, family .. "_M")
  Client.SetArt(slices.R, family .. "_R")
  slices.family = family
  return true
end

-- The ends keep the art's aspect at `unitHeight`; the middle stretches.
function Client.PlaceSlices(slices, target, unitHeight)
  local spec = slices and Client.SPEC.SLICES[slices.family]
  if not spec or not target or type(unitHeight) ~= "number" or unitHeight <= 0 then return false end
  local ratio = unitHeight / spec[3]
  local function Pin(texture, side, width)
    if not texture then return end
    pcall(texture.ClearAllPoints, texture)
    pcall(texture.SetPoint, texture, "TOP" .. side, target, "TOP" .. side, 0, 0)
    pcall(texture.SetPoint, texture, "BOTTOM" .. side, target, "BOTTOM" .. side, 0, 0)
    Client.SetObjectSize(texture, width)
  end
  Pin(slices.L, "LEFT", spec[1] * ratio)
  Pin(slices.R, "RIGHT", spec[2] * ratio)
  local middle = slices.M
  if middle and slices.L and slices.R then
    pcall(middle.ClearAllPoints, middle)
    pcall(middle.SetPoint, middle, "TOPLEFT", slices.L, "TOPRIGHT", 0, 0)
    pcall(middle.SetPoint, middle, "BOTTOMRIGHT", slices.R, "BOTTOMLEFT", 0, 0)
  end
  return true
end

-- The panels' bronze frame border (border, below) and an optional fill tile.
function Client.BuildFrameArt(owner, layer, fill)
  local parts = Client.border.Build(owner, layer)
  if fill then parts.fill = Client.AddArt(owner, "BACKGROUND", fill) end
  return parts
end

function Client.LayFrameArt(parts, target, unit)
  if not parts or not target or type(unit) ~= "number" then return false end
  local border = Client.border
  if parts.fill then
    local inset = border.FILL_INSET * unit
    pcall(parts.fill.ClearAllPoints, parts.fill)
    pcall(parts.fill.SetPoint, parts.fill, "TOPLEFT", target, "TOPLEFT", inset, -inset)
    pcall(parts.fill.SetPoint, parts.fill, "BOTTOMRIGHT", target, "BOTTOMRIGHT", -inset, inset)
  end
  return border.Lay(parts, target, unit)
end

function Client.AddLabel(owner, template)
  if not owner or type(owner.CreateFontString) ~= "function" then return nil end
  local ok, label = pcall(owner.CreateFontString, owner, nil, "OVERLAY", template or "GameFontHighlight")
  if not ok or not label then ok, label = pcall(owner.CreateFontString, owner, nil, "OVERLAY") end
  if not ok or not label then return nil end
  pcall(label.SetJustifyH, label, "LEFT")
  pcall(label.SetShadowOffset, label, 1, -1)
  return label
end

-- The template's own face at `height`: FontString:SetFont first, then a named
-- Font of its own (fonts.setfont_silent_failure).
function Client.SizeLabel(label, height)
  if not label or type(height) ~= "number" or height <= 0 then return false end
  height = math.floor(height + 0.5)
  if height < 6 then height = 6 end
  if label.usFaceHeight == height then return true end
  local path = label.usFacePath
  if not path then
    path = Client.SPEC.FALLBACK_FONT
    local ok, readPath = pcall(label.GetFont, label)
    if ok and type(readPath) == "string" and string.find(string.lower(readPath), "^fonts[\\/]") then
      path = readPath
    end
    label.usFacePath = path
  end
  if type(label.SetFont) == "function" and not label.usNoShadow then
    local ok, accepted = pcall(label.SetFont, label, path, height)
    if ok and accepted ~= false then
      label.usFaceHeight = height
      return true
    end
  end
  if type(CreateFont) ~= "function" or type(label.SetFontObject) ~= "function" then return false end
  local font = label.usFont
  if not font then
    local spec = Client.SPEC
    spec.fontCount = (spec.fontCount or 0) + 1
    local ok, created = pcall(CreateFont, "UnrealSettingsTouchFont" .. spec.fontCount)
    if not ok or not created then return false end
    font = created
    label.usFont = font
  end
  if not pcall(font.SetFont, font, path, height) then return false end
  if label.usNoShadow then
    pcall(font.SetShadowOffset, font, 0, 0)
    -- A fresh Font draws uncoloured text black (chat.private_font_default_colour_black).
    pcall(font.SetTextColor, font, 1, 1, 1)
  end
  if not pcall(label.SetFontObject, label, font) then return false end
  label.usFaceHeight = height
  return true
end

-- Only a private stock-path Font is verified to drop the shadow
-- (chat.native_private_font_removes_shadow).
function Client.ClearLabelShadow(label)
  if not label then return false end
  label.usNoShadow = true
  label.usFaceHeight = nil
  pcall(label.SetShadowOffset, label, 0, 0)
  if not pcall(label.SetShadowColor, label, 0, 0, 0, 0) then
    pcall(label.SetShadowColor, label, 0, 0, 0)
  end
  return true
end

function Client.TrimText(text, last)
  local index = last
  while index > 1 do
    local byte = string.byte(text, index)
    if not byte or byte < 128 or byte >= 192 then break end
    index = index - 1
  end
  return string.sub(text, 1, index - 1)
end

-- One line within `limit`, cut with "..."; the label is narrowed to the drawn
-- text (GetStringWidth clamps to SetWidth,
-- widgets.fontstring_stringwidth_clamped_by_setwidth). Returns the width.
function Client.FitLabel(label, text, limit)
  if not label or type(label.SetText) ~= "function" then return 0 end
  text = type(text) == "string" and text or ""
  if type(label.SetWordWrap) == "function" then pcall(label.SetWordWrap, label, false) end
  limit = type(limit) == "number" and limit > 0 and limit or 100
  Client.SetObjectSize(label, limit * 4)
  local function Measure(value)
    pcall(label.SetText, label, value)
    local width = Read(label, "GetStringWidth")
    return type(width) == "number" and width or 0
  end
  local fit = limit * 0.94
  local width = Measure(text)
  if width > fit then
    local shown, guard = text, 0
    while string.len(shown) > 0 and width > fit and guard < 200 do
      shown = Client.TrimText(shown, string.len(shown))
      width = Measure(shown .. "...")
      guard = guard + 1
    end
    text = shown .. "..."
    width = Measure(text)
  end
  local drawn = math.ceil(width) + 4
  if drawn > limit then drawn = limit end
  Client.SetObjectSize(label, drawn)
  return drawn
end

function Client.WrapLabel(label, text, width)
  if not label or type(label.SetText) ~= "function" then return 0 end
  if type(label.SetWordWrap) == "function" then pcall(label.SetWordWrap, label, true) end
  Client.SetObjectSize(label, width)
  pcall(label.SetText, label, type(text) == "string" and text or "")
  local height = Read(label, "GetHeight")
  return type(height) == "number" and height or 0
end

-- Search field: a scriptless EditBox, the one shape measured safe
-- (widgets.editbox_minimal_search.v1; a scripted one crashed,
-- widgets.editbox_focus_crash). Its text is polled.
function Client.CreateSearchBox(parent, name)
  if not parent or type(name) ~= "string" then return nil end
  local ok, box = pcall(CreateFrame, "EditBox", name, parent)
  if not ok or not box then return nil end
  pcall(box.SetAutoFocus, box, false)
  pcall(box.SetJustifyH, box, "LEFT")
  pcall(box.SetTextColor, box, 0.96, 0.92, 0.84)
  pcall(box.SetText, box, "")
  local template = ResolveObject("GameFontHighlight")
  if template then pcall(box.SetFontObject, box, template) end
  return box
end

function Client.SizeSearchBox(box, height)
  if not box or type(CreateFont) ~= "function" or type(box.SetFontObject) ~= "function" then
    return false
  end
  height = math.floor(height + 0.5)
  if box.usFaceHeight == height then return true end
  local path = Client.SPEC.FALLBACK_FONT
  local template = ResolveObject("GameFontHighlight")
  if template and type(template.GetFont) == "function" then
    local readOk, readPath = pcall(template.GetFont, template)
    if readOk and type(readPath) == "string" and string.find(string.lower(readPath), "^fonts[\\/]") then
      path = readPath
    end
  end
  local font = box.usFont
  if not font then
    local ok, created = pcall(CreateFont, "UnrealSettingsTouchFieldFont")
    if not ok or not created then return false end
    font = created
    box.usFont = font
  end
  if not pcall(font.SetFont, font, path, height) then return false end
  pcall(font.SetJustifyH, font, "LEFT")
  pcall(font.SetJustifyV, font, "TOP")
  pcall(box.SetFontObject, box, font)
  -- The font object brings its own justification (centred both ways, user
  -- screenshot 2026-12-04), so it is set again after it. The line then sits
  -- at the top of the box, MIDDLE asked or not (second screenshot), so
  -- callers lower the box (Client.GetSearchTop).
  pcall(box.SetJustifyH, box, "LEFT")
  pcall(box.SetJustifyV, box, "TOP")
  pcall(box.SetTextColor, box, 0.96, 0.92, 0.84)
  box.usFaceHeight = height
  return true
end

-- How far under its bed's top a search box starts, so that its line is
-- centred in the bed: a capital's middle is drawn 0.39 of the text size under
-- the box's top (measured on that screenshot). The box runs to the bed's
-- bottom, so a tap under the line still lands on it. Design units.
function Client.GetSearchTop(field, textSize)
  return field / 2 - textSize * 0.39
end

function Client.GetSearchText(box)
  local text = Read(box, "GetText")
  return type(text) == "string" and text or ""
end

function Client.ResetSearch(box)
  if not box then return false end
  pcall(box.SetText, box, "")
  pcall(box.ClearFocus, box)
  return true
end
