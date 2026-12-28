--[[
unrealMap / SupportPopup.lua

A support reminder shown a few seconds after the UI loads, when it is unrealMap's
turn: one Unreal addon a login (libs/UnrealSettings/Like.lua). Two answers:
"I already liked it" stops it for good (account-wide); "OK, I will add a like"
opens the addon's page and closes it until the next login. Its art is UnrealUI's Modern WoW popup set,
imported under Media/Textures/UI (provenance in assets/manifest.json). Every
region is created on first show only, so a dismissed popup costs one timer
frame for a few seconds and no texture.

While the required unrealMap_World pack (or its Chinese edition) is missing, the same popup explains
how to install the data packs instead. That notice has one Close button
and ignores the support dismissal: it returns every login until the pack is
installed, because no map is shown in HD without it.

Both look like UnrealUI's own windows: the addon's emblem, its name and a line on
a band of its colour, then the texts beside an icon, then the buttons. On the
mobile client the text renders larger and wraps further, so the popup is wider
and stacks its two buttons. "/umap like" shows the reminder at any time.
]]

-- Seconds after the first frame, a long one of the loading counting for FRAME: the turns
-- are known before anyone decides.
local JOIN_DELAY = 3
local SHOW_DELAY = 6
local FRAME = 0.5
local DISMISSED_KEY = "supportPopupDismissed"
local TURN_KEY, TURN_AT_KEY = "supportPopupTurn", "supportPopupAt"
local TURN_ID = "unrealmap"
local REQUIRED_PACK = "unrealMap_World"
local CHINESE_PACK = "unrealMap_World_zhCN" -- holds the same maps
local OPTIONAL_PACKS = { "unrealMap_Unexplored", "unrealMap_Instances" }

local MEDIA = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\"
local ARROW = "Interface\\AddOns\\unrealMap\\libs\\UnrealSettings\\media\\unrealsettings-arrow"
local PAGE = "https://emberveil.org/wiki/addons/unrealmap"
local PLAIN_TEXTURE = "Interface\\Buttons\\WHITE8X8"

local BUTTON_HEIGHT = 30
-- The popup, from its top: a band of 88, 16, the blocks (8 apart), 16, the
-- buttons, 16. Its height follows from its texts. The icon's middle is at 52,
-- as the emblem's; every text starts at 92.
local DESKTOP = {
  width = 368, textRight = 16,
  title = -38, subtitle = -60,
  line = 16,       -- one line of text
  iconRow = 52,    -- the least height of the block with the icon
  buttonHeight = 34, buttonWidth = 164, oneButton = 200,
  close = 20,      -- the corner X
}
local MOBILE = {
  width = 420, textRight = 16,
  title = -35, subtitle = -62,
  line = 22,
  iconRow = 52,
  buttonHeight = 40, buttonWidth = 388, oneButton = 388, stacked = true,
  close = 36,
}
local BAND = { height = 88, inset = 8, tint = { 0.55, 0.36, 0.10 }, rule = { 1.00, 0.77, 0.29 } }
local EMBLEM = { size = 56, x = 24, y = -20 }
local ICON = { size = 36, x = 34 }
local TEXT_X = 92
local MARGIN = 16
local BLOCK_GAP = 8
local IVORY = { 0.886, 0.847, 0.769 }

local TITLE = "|cffffffffUnreal |cfff5ae0aMap|r"
local ACCENT = "|cfff5ae0a"
-- Translated when the popup is built, never at file scope (Locale.lua).
local L = unrealMapLocale.L

-- UnrealUI M.modernWow.metalFrame: the diamond-metal housing cells.
local METAL = {
  path = MEDIA .. "unrealmap-popup-metal",
  atlasWidth = 512,
  atlasHeight = 2048,
  scale = 0.12,
  inset = 5,
  outer = 52,
  arm = 120,
  fill = { 0.03, 0.03, 0.03, 0.78 },
  corners = {
    { point = "TOPLEFT",     x = 68,  y = 1104, h = -1, v = 1 },
    { point = "TOPRIGHT",    x = 189, y = 1362, h = 1,  v = 1 },
    { point = "BOTTOMLEFT",  x = 68,  y = 701,  h = -1, v = -1 },
    { point = "BOTTOMRIGHT", x = 189, y = 959,  h = 1,  v = -1 },
  },
  top    = { u1 = 64,  u2 = 448, v1 = 304,  v2 = 356 },
  bottom = { u1 = 64,  u2 = 448, v1 = 159,  v2 = 211 },
  left   = { u1 = 38,  u2 = 98,  v1 = 1190, v2 = 1280 },
  right  = { u1 = 159, u2 = 219, v1 = 1450, v2 = 1540 },
}

-- UnrealUI M.modernWow.button128Red: three-slice cells, pressed row and glow.
local BUTTON = {
  path = MEDIA .. "unrealmap-popup-button",
  atlasWidth = 512,
  atlasHeight = 2048,
  cellHeight = 125,
  barWidth = 291,
  barLeft = 1,
  leftWidth = 113,
  cap = 40,
  normal  = { barTop = 523, capLeft = 392, capTop = 913 },
  pressed = { barTop = 783, capLeft = 378, capTop = 1043 },
  glow = { 15, 424, 418, 490 },
  glowMargin = -4,
  glowIntensity = 0.8,
}

local supportPopup

-- IsAndroidClient is the only mobile build check the client documents.
local function IsMobileClient()
  if type(IsAndroidClient) ~= "function" then return false end
  local ok, mobile = pcall(IsAndroidClient)
  return ok and mobile and mobile ~= 0 and true or false
end

-- Side by side with the other Unreal addons' like popups (unrealUI,
-- unrealQuest all show theirs a few seconds after login, centred). Shared
-- protocol, identical in each addon: every popup adds its frame once to the
-- global UnrealSupportPopups list, and showing or hiding one re-lays every
-- shown popup in centred rows, wrapping when a row would leave the screen.
local stack = { gap = 12 }

function stack.Layout()
  local list = UnrealSupportPopups
  if type(list) ~= "table" then return end
  local shown = {}
  local width, height = 0, 0
  local i
  for i = 1, table.getn(list) do
    local f = list[i]
    local ok, visible = pcall(f.IsShown, f)
    if ok and visible then
      table.insert(shown, f)
      local okW, w = pcall(f.GetWidth, f)
      local okH, h = pcall(f.GetHeight, f)
      w = okW and tonumber(w) or 0
      h = okH and tonumber(h) or 0
      if w > width then width = w end
      if h > height then height = h end
    end
  end
  local n = table.getn(shown)
  if n == 0 then return end

  local gap = stack.gap
  local okP, screen = pcall(UIParent.GetWidth, UIParent)
  screen = okP and tonumber(screen) or 0
  local perRow = n
  if screen > 0 and width > 0 then
    perRow = math.floor((screen - gap) / (width + gap))
    if perRow < 1 then perRow = 1 end
    if perRow > n then perRow = n end
  end
  local rows = math.ceil(n / perRow)
  for i = 1, n do
    local row = math.floor((i - 1) / perRow)
    local col = (i - 1) - row * perRow
    local inRow = math.min(perRow, n - row * perRow)
    local x = (col - (inRow - 1) / 2) * (width + gap)
    local y = ((rows - 1) / 2 - row) * (height + gap)
    pcall(shown[i].ClearAllPoints, shown[i])
    pcall(shown[i].SetPoint, shown[i], "CENTER", UIParent, "CENTER", x, y)
  end
end

function stack.Register(frame)
  if type(UnrealSupportPopups) ~= "table" then UnrealSupportPopups = {} end
  local i
  for i = 1, table.getn(UnrealSupportPopups) do
    if UnrealSupportPopups[i] == frame then return end
  end
  table.insert(UnrealSupportPopups, frame)
end

local function Dismissed()
  local db = _G["unrealMapDB"]
  return type(db) == "table" and db[DISMISSED_KEY] == true
end

local function SetDismissed()
  if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
  unrealMapDB[DISMISSED_KEY] = true
end

-- Without unrealMap.lua's pack check the support popup is shown as before.
local function RequiredPackMissing()
  local addon = _G["unrealMap"]
  if type(addon) ~= "table" or type(addon.IsPackInstalled) ~= "function" then return false end
  local ok, installed = pcall(addon.IsPackInstalled, REQUIRED_PACK)
  if not ok or installed then return false end
  local okChinese, chinese = pcall(addon.IsPackInstalled, CHINESE_PACK)
  return not (okChinese and chinese)
end

local function Accent(text)
  return ACCENT .. text .. "|r"
end

local function Texture(parent, layer, path, u1, u2, v1, v2)
  local ok, texture = pcall(parent.CreateTexture, parent, nil, layer)
  if not ok or not texture then return nil end
  pcall(texture.SetTexture, texture, path)
  if u1 then pcall(texture.SetTexCoord, texture, u1, u2, v1, v2) end
  return texture
end

local function Label(parent, template, text)
  local ok, label = pcall(parent.CreateFontString, parent, nil, "OVERLAY", template)
  if not ok or not label then return nil end
  pcall(label.SetText, label, text)
  return label
end

-- Breaks `text` between its words: the client's own wrapping cuts them in two.
-- Text without spaces (Chinese) is left to the client. Returns the line count.
local function Wrap(label, text, room)
  local function Width(value)
    pcall(label.SetText, label, value)
    local ok, width = pcall(label.GetStringWidth, label)
    return ok and tonumber(width) or 0
  end
  local done, line, count, from = "", "", 1, 1
  while true do
    local space = string.find(text, " ", from, true)
    local word = string.sub(text, from, (space or string.len(text) + 1) - 1)
    if Width(word) > room then
      count = math.ceil(Width(text) / room)
      pcall(label.SetWidth, label, room)
      return count
    end
    local longer = line == "" and word or line .. " " .. word
    -- A lone "!" stays with its word.
    if line ~= "" and string.len(word) > 1 and Width(longer) > room then
      done, line, count = done .. line .. "\n", word, count + 1
    else
      line = longer
    end
    if not space then break end
    from = space + 1
  end
  pcall(label.SetText, label, done .. line)
  return count
end

-- The band with the addon's emblem, its name and `subtitle`.
local function Header(frame, layout, subtitle)
  local inside = layout.width - 2 * BAND.inset
  local tint, gold = BAND.tint, BAND.rule
  local function Strip(width, height, y, color, left, right)
    local strip = Texture(frame, "ARTWORK", PLAIN_TEXTURE)
    if not strip then return end
    pcall(strip.SetWidth, strip, width)
    pcall(strip.SetHeight, strip, height)
    pcall(strip.SetPoint, strip, "TOPLEFT", frame, "TOPLEFT", BAND.inset, y)
    if not pcall(strip.SetGradientAlpha, strip, "HORIZONTAL",
        color[1], color[2], color[3], left, color[1], color[2], color[3], right) then
      pcall(strip.SetVertexColor, strip, color[1], color[2], color[3], (left + right) / 2)
    end
  end
  Strip(inside * 0.85, BAND.height - BAND.inset, -BAND.inset, tint, 0.62, 0)
  Strip(inside, 1, -BAND.height, gold, 0.6, 0.15)

  local emblem = Texture(frame, "ARTWORK", MEDIA .. "uM_logo")
  if emblem then
    pcall(emblem.SetWidth, emblem, EMBLEM.size)
    pcall(emblem.SetHeight, emblem, EMBLEM.size)
    pcall(emblem.SetPoint, emblem, "TOPLEFT", frame, "TOPLEFT", EMBLEM.x, EMBLEM.y)
  end
  local title = Label(frame, "GameFontNormalLarge", TITLE)
  if title then pcall(title.SetPoint, title, "LEFT", frame, "TOPLEFT", TEXT_X, layout.title) end
  local line = Label(frame, "GameFontHighlight", subtitle)
  if line then
    pcall(line.SetTextColor, line, IVORY[1], IVORY[2], IVORY[3])
    pcall(line.SetPoint, line, "LEFT", frame, "TOPLEFT", TEXT_X, layout.subtitle)
  end
end

-- fillColor: the panel inside the housing; the popup's own dark fill if nil.
local function MetalFrame(frame, width, height, fillColor)
  local t = METAL
  fillColor = fillColor or t.fill
  local aw, ah, s, inset, e = t.atlasWidth, t.atlasHeight, t.scale, t.inset, t.outer

  local fill = Texture(frame, "BACKGROUND", PLAIN_TEXTURE)
  if fill then
    pcall(fill.SetVertexColor, fill, fillColor[1], fillColor[2], fillColor[3], fillColor[4])
    pcall(fill.SetPoint, fill, "TOPLEFT", frame, "TOPLEFT", inset, -inset)
    pcall(fill.SetPoint, fill, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
  end

  local n = math.min(t.arm, (math.min(width, height) / 2 - inset) / s)
  if n < 0 then n = 0 end
  local shift = e * s - inset
  local i
  for i = 1, table.getn(t.corners) do
    local c = t.corners[i]
    local u1, u2, v1, v2
    if c.h < 0 then u1, u2 = c.x - e, c.x + n else u1, u2 = c.x - n, c.x + e end
    if c.v > 0 then v1, v2 = c.y - e, c.y + n else v1, v2 = c.y - n, c.y + e end
    local piece = Texture(frame, "BORDER", t.path, u1 / aw, u2 / aw, v1 / ah, v2 / ah)
    if piece then
      pcall(piece.SetWidth, piece, (e + n) * s)
      pcall(piece.SetHeight, piece, (e + n) * s)
      pcall(piece.SetPoint, piece, c.point, frame, c.point, c.h * shift, c.v * shift)
    end
  end

  local function Edge(slice)
    return Texture(frame, "BORDER", t.path,
      slice.u1 / aw, slice.u2 / aw, slice.v1 / ah, slice.v2 / ah)
  end
  local reach = inset + n * s
  local halfT = (t.top.v2 - t.top.v1) / 2 * s
  local halfB = (t.bottom.v2 - t.bottom.v1) / 2 * s
  local halfL = (t.left.u2 - t.left.u1) / 2 * s
  local halfR = (t.right.u2 - t.right.u1) / 2 * s
  pcall(function()
    local top = Edge(t.top)
    top:SetHeight(halfT * 2)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", reach, -inset + halfT)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -reach, -inset + halfT)
    local bottom = Edge(t.bottom)
    bottom:SetHeight(halfB * 2)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", reach, inset - halfB)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -reach, inset - halfB)
    local left = Edge(t.left)
    left:SetWidth(halfL * 2)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", inset - halfL, -reach)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset - halfL, reach)
    local right = Edge(t.right)
    right:SetWidth(halfR * 2)
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset + halfR, -reach)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset + halfR, reach)
  end)
end

local function RedButton(parent, text, width, onClick, name, height)
  height = height or BUTTON_HEIGHT
  local ok, button = pcall(CreateFrame, "Button", name, parent)
  if not ok or not button then return nil end
  local t = BUTTON
  pcall(button.SetWidth, button, width)
  pcall(button.SetHeight, button, height)
  pcall(button.EnableMouse, button, true)
  pcall(button.RegisterForClicks, button, "LeftButtonUp")

  local scale = height / t.cellHeight
  local left = Texture(button, "BACKGROUND", t.path)
  local middle = Texture(button, "BACKGROUND", t.path)
  local right = Texture(button, "BACKGROUND", t.path)
  if not left or not middle or not right then return nil end
  pcall(left.SetWidth, left, t.leftWidth * scale)
  pcall(right.SetWidth, right, t.cap * scale)
  pcall(left.SetPoint, left, "TOPLEFT", button, "TOPLEFT", 0, 0)
  pcall(left.SetPoint, left, "BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
  pcall(right.SetPoint, right, "TOPRIGHT", button, "TOPRIGHT", 0, 0)
  pcall(right.SetPoint, right, "BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
  pcall(middle.SetPoint, middle, "TOPLEFT", left, "TOPRIGHT", 0, 0)
  pcall(middle.SetPoint, middle, "BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)

  local g = t.glow
  local glow = Texture(button, "OVERLAY", t.path, g[1] / t.atlasWidth,
    g[2] / t.atlasWidth, g[3] / t.atlasHeight, g[4] / t.atlasHeight)
  if glow then
    pcall(glow.SetBlendMode, glow, "ADD")
    pcall(glow.SetVertexColor, glow, t.glowIntensity, t.glowIntensity, t.glowIntensity, 1)
    pcall(glow.SetPoint, glow, "TOPLEFT", button, "TOPLEFT", -t.glowMargin, t.glowMargin)
    pcall(glow.SetPoint, glow, "BOTTOMRIGHT", button, "BOTTOMRIGHT", t.glowMargin, -t.glowMargin)
    pcall(glow.Hide, glow)
  end

  local function Slice(texture, u1, u2, top)
    pcall(texture.SetTexCoord, texture, u1 / t.atlasWidth, u2 / t.atlasWidth,
      top / t.atlasHeight, (top + t.cellHeight) / t.atlasHeight)
  end
  local hovered, pressed = false, false
  local function Paint()
    local cell = pressed and t.pressed or t.normal
    Slice(left, cell.capLeft, cell.capLeft + t.leftWidth, cell.capTop)
    Slice(middle, t.barLeft, t.barWidth - t.cap, cell.barTop)
    Slice(right, t.barWidth - t.cap, t.barWidth, cell.barTop)
    if glow then
      if hovered and not pressed then pcall(glow.Show, glow) else pcall(glow.Hide, glow) end
    end
  end
  Paint()

  local label = Label(button, "GameFontNormal", text)
  button.unrealMapLabel = label
  if label then
    pcall(label.SetPoint, label, "CENTER", button, "CENTER", 0, 0)
    pcall(label.SetTextColor, label, 1, 1, 1)
  end

  pcall(button.SetScript, button, "OnEnter", function() hovered = true; Paint() end)
  pcall(button.SetScript, button, "OnLeave", function()
    hovered, pressed = false, false
    Paint()
  end)
  pcall(button.SetScript, button, "OnMouseDown", function() pressed = true; Paint() end)
  pcall(button.SetScript, button, "OnMouseUp", function() pressed = false; Paint() end)
  pcall(button.SetScript, button, "OnClick", onClick)
  return button
end

-- Settings.lua draws its window frame and Close button with the same art.
if type(unrealMap) == "table" then
  unrealMap.CreateMetalFrame = MetalFrame
  unrealMap.CreateRedButton = RedButton
end

-- blocks: { { text, icon or nil, gold }, ... } under the header, one above the other.
-- buttons: { { text, onClick or nil, arrow }, ... }, one or two; the arrow says that a page opens.
-- cross: with a close X in the top right corner.
local function Build(name, subtitle, blocks, buttons, cross)
  local layout = IsMobileClient() and MOBILE or DESKTOP
  local ok, frame = pcall(CreateFrame, "Frame", name, UIParent)
  if not ok or not frame then return nil end
  pcall(frame.Hide, frame)
  pcall(frame.SetFrameStrata, frame, "DIALOG")
  pcall(frame.SetWidth, frame, layout.width)
  pcall(frame.SetPoint, frame, "CENTER", UIParent, "CENTER", 0, 0)
  pcall(frame.EnableMouse, frame, true)
  Header(frame, layout, subtitle)

  local y = BAND.height + MARGIN
  local i
  for i = 1, table.getn(blocks) do
    local spec = blocks[i]
    local height = layout.line
    local label = Label(frame, spec[3] and "GameFontNormal" or "GameFontHighlight", "")
    if label then
      pcall(label.SetJustifyH, label, "LEFT")
      if not spec[3] then pcall(label.SetTextColor, label, IVORY[1], IVORY[2], IVORY[3]) end
      height = layout.line * Wrap(label, spec[1], layout.width - TEXT_X - layout.textRight)
    end
    if spec[2] and height < layout.iconRow then height = layout.iconRow end
    local middle = -(y + height / 2)
    if label then pcall(label.SetPoint, label, "LEFT", frame, "TOPLEFT", TEXT_X, middle) end
    local icon = spec[2] and Texture(frame, "ARTWORK", MEDIA .. spec[2])
    if icon then
      pcall(icon.SetWidth, icon, ICON.size)
      pcall(icon.SetHeight, icon, ICON.size)
      pcall(icon.SetPoint, icon, "LEFT", frame, "TOPLEFT", ICON.x, middle)
    end
    y = y + height + BLOCK_GAP
  end

  local count = table.getn(buttons)
  local rows = layout.stacked and count or 1
  local height = y - BLOCK_GAP + MARGIN + rows * (layout.buttonHeight + BLOCK_GAP) - BLOCK_GAP + MARGIN
  pcall(frame.SetHeight, frame, height)
  MetalFrame(frame, layout.width, height)

  -- Child frames are shown and hidden explicitly; this client does not
  -- reliably carry parent visibility to them (rendering.parent_alpha_not_propagated).
  local parts = {}
  local function Close()
    local k
    for k = 1, table.getn(parts) do pcall(parts[k].Hide, parts[k]) end
    pcall(frame.Hide, frame)
    stack.Layout()
  end

  -- One centred, or two side by side (stacked on mobile, first on top); each
  -- closes before its onClick.
  local width = count == 1 and layout.oneButton or layout.buttonWidth
  for i = 1, count do
    local spec = buttons[i]
    local button = RedButton(frame, spec[1], width, function()
      Close()
      if spec[2] then spec[2]() end
    end, nil, layout.buttonHeight)
    if not button then return nil end
    local arrow = spec[3] and Texture(button, "OVERLAY", ARROW)
    if arrow then
      pcall(arrow.SetWidth, arrow, 16)
      pcall(arrow.SetHeight, arrow, 16)
      pcall(arrow.SetPoint, arrow, "RIGHT", button, "RIGHT", -8, 0)
      pcall(button.unrealMapLabel.SetPoint, button.unrealMapLabel, "CENTER", button, "CENTER", -8, 0)
    end
    if layout.stacked or count == 1 then
      local y = MARGIN + (count - i) * (layout.buttonHeight + BLOCK_GAP)
      pcall(button.SetPoint, button, "BOTTOM", frame, "BOTTOM", 0, y)
    else
      local side = i == 1 and "LEFT" or "RIGHT"
      pcall(button.SetPoint, button, "BOTTOM" .. side, frame, "BOTTOM" .. side,
        i == 1 and MARGIN or -MARGIN, MARGIN)
    end
    table.insert(parts, button)
  end
  if cross then
    table.insert(parts, UnrealSettings.draw.CloseButton(frame, name .. "Close", layout.close, Close))
  end
  frame.parts = parts
  return frame
end

-- An addon cannot like by itself: its page opens in the browser, where the player
-- presses the heart.
local function OpenPage()
  if type(LaunchURL) == "function" then pcall(LaunchURL, PAGE) end
end

local function BuildSupport()
  return Build("unrealMapSupportPopup", L("POPUP_QUESTION"), {
    { L("POPUP_MESSAGE"), "unrealmap-popup-like" },
    { L("POPUP_THANKS"), nil, true },
  }, {
    { L("POPUP_ALREADY_LIKED"), SetDismissed },
    { L("POPUP_WILL_LIKE"), OpenPage, true },
  }, true) -- the X is no answer: asked again at a later login
end

local function BuildPackNotice()
  return Build("unrealMapPackPopup", L("POPUP_PACK_REQUIRED"), {
    { L("POPUP_PACK_MESSAGE", Accent(REQUIRED_PACK), Accent(CHINESE_PACK)), "unrealmap-pack-notice" },
    { L("POPUP_PACK_OPTIONAL", Accent(OPTIONAL_PACKS[1]), Accent(OPTIONAL_PACKS[2])) },
  }, { { L("COMMON_CLOSE") } })
end

local function Open(popup)
  if not popup then return end
  stack.Register(popup)
  pcall(popup.Show, popup)
  local i
  for i = 1, table.getn(popup.parts) do pcall(popup.parts[i].Show, popup.parts[i]) end
  stack.Layout()
end

local function OpenSupport()
  supportPopup = supportPopup or BuildSupport()
  Open(supportPopup)
end

-- "/umap like" (Settings.lua): even once dismissed.
if type(unrealMap) == "table" then unrealMap.ShowSupportPopup = OpenSupport end

local function JoinTurn(asks)
  local shared, db = UnrealSettings, _G["unrealMapDB"]
  if type(shared) ~= "table" or not shared.JoinLikeTurn then return end
  if type(db) ~= "table" then db = {} end
  shared.JoinLikeTurn(TURN_ID, db[TURN_KEY], db[TURN_AT_KEY], asks)
end

-- Whether the reminder shows at this login, which is then saved.
local function TakeTurn()
  local shared = UnrealSettings
  if type(shared) ~= "table" or not shared.IsLikeTurn then return true end
  if not shared.IsLikeTurn(TURN_ID) then return false end
  if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
  unrealMapDB[TURN_KEY], unrealMapDB[TURN_AT_KEY] = shared.TakeLikeTurn()
  return true
end

local timer = CreateFrame("Frame", "unrealMapSupportPopupTimer", UIParent)
local waited, last, joined, fired = 0
timer:SetScript("OnUpdate", function()
  if fired then return end
  local now = type(GetTime) == "function" and GetTime() or 0
  waited = waited + math.min(now - (last or now), FRAME)
  last = now
  if waited >= JOIN_DELAY and not joined then
    joined = true
    JoinTurn(not Dismissed() and not RequiredPackMissing())
  end
  if waited < SHOW_DELAY then return end
  fired = true
  timer:SetScript("OnUpdate", nil)
  timer:Hide()
  if RequiredPackMissing() then
    Open(BuildPackNotice())
  elseif not Dismissed() and TakeTurn() then
    OpenSupport()
  end
end)
