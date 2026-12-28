-- UnrealSettings: the settings window of the Unreal addons when unrealUI is not
-- installed. Each of them carries this folder; the copies differ by one line, FOLDER
-- below, and the newest one loaded serves them all through the global UnrealSettings.
--
-- It is unrealUI's Game Settings window (desktop) and its touch settings window (mobile
-- client), with the same art and measurements, and it answers unrealUI's registration
-- calls, so a page is written once for both:
--
--   RegisterSettingsGroup(id, label, { icon, defaultPage, language, saved })
--     language()  the language code the player chose in that addon, nil when none
--     saved()     a saved table of that addon, where the window keeps its place
--   RegisterSettingsTab(id, label, build, { parent, after, width })
--     build(parent) returns the page's widgets and a refresh function
--   RegisterTouchCategory(id, provider)
--     provider() returns the group's rows for the touch window:
--     { label, icon, sub, Items } or { label, icon, pages = { { id, label, Items } } },
--     a page's id being that of its desktop page. Without it, the touch window
--     links to the group's desktop pages.
--   OpenSettingsPage(id), OpenSettings(keepOpen), CloseSettings(), IsShown(),
--   RefreshSettingsPage(id), RelayoutIntegratedSettings(),
--   GetIntegratedSettingsPageHeight(), and the controls Create...
--
-- Widgets.lua: registry and controls. Window.lua: the desktop window. Like.lua: the
-- window asking for a like. Update.lua: the "new version" window, with or without unrealUI. TouchKit.lua and Touch.lua: the touch
-- window. Load them in that order. Nothing is drawn before the first opening. Code and
-- art: unrealUI (MIT, LICENSE).
-- To change it: raise VERSION, then bring every copy up to date.

local FOLDER = "unrealMap"
local VERSION = 5

if type(UnrealSettings) ~= "table" then UnrealSettings = {} end
local lib = UnrealSettings
-- Which addons carry a copy, for those bringing in versions that do not.
lib.copies = lib.copies or {}
lib.copies[FOLDER] = VERSION
-- The other files of a copy that is not the newest stop here too.
lib.loading = nil
if (lib.VERSION or 0) >= VERSION then return end
lib.VERSION, lib.loading = VERSION, true

local MEDIA = "Interface\\AddOns\\" .. FOLDER .. "\\libs\\UnrealSettings\\media\\"
lib.MEDIA = MEDIA
lib.SETTINGS_PAGE_WIDTH, lib.SETTINGS_COLUMN_X, lib.SETTINGS_COLUMN_WIDTH = 460, 240, 220

local COLOR = {
  accent = { 0.96, 0.68, 0.04 },
  gold = { 1.00, 0.82, 0.00 },
  white = { 1, 1, 1 },
  ivory = { 0.886, 0.847, 0.769 },
  dim = { 0.60, 0.60, 0.60 },
  off = { 0.50, 0.50, 0.50 },
}

-- Cells are in texels of their sheet.
-- The client takes two addon textures with the same file name for one, whatever their folder.
local SHEET = {
  options = { path = MEDIA .. "unrealsettings-options", w = 1024, h = 1024 },
  corners = { path = MEDIA .. "unrealsettings-metal-corners", w = 512, h = 512 },
  horizontal = { path = MEDIA .. "unrealsettings-metal-horizontal", w = 64, h = 256 },
  vertical = { path = MEDIA .. "unrealsettings-metal-vertical", w = 512, h = 32 },
  background = { path = MEDIA .. "unrealsettings-panel-background", w = 64, h = 32 },
  slider = { path = MEDIA .. "unrealsettings-slider", w = 32, h = 128 },
  scroll = { path = MEDIA .. "unrealsettings-scrollbar-caps", w = 64, h = 64 },
  scrollBody = { path = MEDIA .. "unrealsettings-scrollbar-bar", w = 64, h = 1024 },
  close = { path = MEDIA .. "unrealsettings-red-close", w = 256, h = 128 },
  red = { path = MEDIA .. "unrealsettings-red-button-face", w = 512, h = 2048 },
  check = { path = MEDIA .. "unrealsettings-checkmark", w = 64, h = 64 },
  dropdown = { path = MEDIA .. "unrealsettings-setting-ui", w = 512, h = 512 },
  diamond = { path = MEDIA .. "unrealsettings-diamond-metal", w = 512, h = 2048 },
}
lib.SHEET = SHEET

-- IsAndroidClient is the only mobile build check the client documents.
do
  local ok, mobile
  if type(IsAndroidClient) == "function" then ok, mobile = pcall(IsAndroidClient) end
  lib.mobile = ok and mobile and mobile ~= 0 and true or false
end

local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8X8"

-- Text --------------------------------------------------------------------------

-- The window's own words, unrealUI's (locales, mobile/settingslocale.lua). Accents are
-- left out of the French and Spanish ones, as there.
local TEXT = {
  enUS = {
    TITLE = "Game Settings", SUBTITLE = "%s  -  version %s", OPEN = "Open",
    ON = "ON", OFF = "OFF", APPLY = "Apply", CANCEL = "Cancel", RELOAD = "Reload",
    PENDING = "%d change(s) not applied yet.",
    PENDING_RELOAD = "%d change(s) not applied yet. Some need a UI reload.",
    RELOAD_NEEDED = "Saved. Reload the UI to see every change.",
    RELOAD_TYPE = "Saved. Type /reload in chat to see every change.",
    RELOAD_TAG = "Needs a UI reload",
    DISCARD_ASK = "Discard the changes not applied?", DISCARD = "Discard",
  },
  frFR = {
    TITLE = "Options du jeu", SUBTITLE = "%s  -  version %s", OPEN = "Ouvrir",
    ON = "ON", OFF = "OFF", APPLY = "Appliquer", CANCEL = "Annuler", RELOAD = "Recharger",
    PENDING = "%d changement(s) pas encore applique(s).",
    PENDING_RELOAD = "%d changement(s) pas encore applique(s). Certains demandent de recharger l'interface.",
    RELOAD_NEEDED = "Enregistre. Rechargez l'interface pour tout voir.",
    RELOAD_TYPE = "Enregistre. Tapez /reload dans le chat pour tout voir.",
    RELOAD_TAG = "Demande de recharger l'interface",
    DISCARD_ASK = "Abandonner les changements non appliques ?", DISCARD = "Abandonner",
  },
  esES = {
    TITLE = "Opciones del juego", SUBTITLE = "%s  -  version %s", OPEN = "Abrir",
    ON = "SI", OFF = "NO", APPLY = "Aplicar", CANCEL = "Cancelar", RELOAD = "Recargar",
    PENDING = "%d cambio(s) sin aplicar.",
    PENDING_RELOAD = "%d cambio(s) sin aplicar. Algunos necesitan recargar la interfaz.",
    RELOAD_NEEDED = "Guardado. Recarga la interfaz para ver todos los cambios.",
    RELOAD_TYPE = "Guardado. Escribe /reload en el chat para ver todos los cambios.",
    RELOAD_TAG = "Necesita recargar la interfaz",
    DISCARD_ASK = "Descartar los cambios sin aplicar?", DISCARD = "Descartar",
  },
  ruRU = {
    TITLE = "Настройки игры", SUBTITLE = "%s  -  версия %s", OPEN = "Открыть",
    ON = "ВКЛ", OFF = "ВЫКЛ", APPLY = "Применить", CANCEL = "Отмена", RELOAD = "Перезагрузить",
    PENDING = "Не применено изменений: %d.",
    PENDING_RELOAD = "Не применено изменений: %d. Для некоторых нужна перезагрузка интерфейса.",
    RELOAD_NEEDED = "Сохранено. Перезагрузите интерфейс, чтобы увидеть все изменения.",
    RELOAD_TYPE = "Сохранено. Введите /reload в чате, чтобы увидеть все изменения.",
    RELOAD_TAG = "Нужна перезагрузка интерфейса",
    DISCARD_ASK = "Отменить неприменённые изменения?", DISCARD = "Отменить",
  },
  zhCN = {
    TITLE = "游戏设置", SUBTITLE = "%s  -  版本 %s", OPEN = "打开",
    ON = "开", OFF = "关", APPLY = "应用", CANCEL = "取消", RELOAD = "重载",
    PENDING = "%d 项更改尚未应用。",
    PENDING_RELOAD = "%d 项更改尚未应用，部分需要重载界面。",
    RELOAD_NEEDED = "已保存。重载界面以查看全部更改。",
    RELOAD_TYPE = "已保存。在聊天框输入 /reload 以查看全部更改。",
    RELOAD_TAG = "需要重载界面",
    DISCARD_ASK = "放弃尚未应用的更改？", DISCARD = "放弃",
  },
}

-- Registry state, kept when a newer copy takes over.
lib.groups = lib.groups or {} -- in list order
lib.pages = lib.pages or {}   -- by id
lib.touchProviders = lib.touchProviders or {}

-- The language chosen in one of the addons, the first in list order, else the game's.
function lib.Language()
  local i
  for i = 1, table.getn(lib.groups) do
    local chosen = lib.groups[i].language
    if type(chosen) == "function" then
      local ok, code = pcall(chosen)
      if ok and type(code) == "string" and TEXT[code] then return code end
    end
  end
  local ok, code
  if type(GetLocale) == "function" then ok, code = pcall(GetLocale) end
  if ok and code == "esMX" then code = "esES" end
  return ok and type(code) == "string" and TEXT[code] and code or "enUS"
end

function lib.L(key, a, b)
  local text = TEXT[lib.Language()][key] or TEXT.enUS[key] or key
  if a == nil then return text end
  return string.format(text, a, b)
end

-- Helpers ---------------------------------------------------------------------

local function Read(object, method)
  if not object or type(object[method]) ~= "function" then return nil end
  local ok, value = pcall(object[method], object)
  if ok then return value end
  return nil
end

local function Number(object, method)
  return tonumber(Read(object, method))
end

local function Show(object, shown)
  if not object then return end
  if shown then pcall(object.Show, object) else pcall(object.Hide, object) end
end

-- One page region, including composite controls (uuiSetShown / uuiParts, the
-- names unrealUI's window reads too). Parent visibility is not relied on.
local function SetRegionShown(region, shown)
  if type(region) ~= "table" then return end
  if type(region.uuiSetShown) == "function" then
    region.uuiSetShown(shown)
    return
  end
  if type(region.uuiParts) == "table" then
    local i
    for i = 1, table.getn(region.uuiParts) do SetRegionShown(region.uuiParts[i], shown) end
    return
  end
  Show(region, shown)
  if type(region.label) == "table" then Show(region.label, shown) end
end
lib.SetRegionShown = SetRegionShown

local function ReportError(err)
  local handler = type(geterrorhandler) == "function" and geterrorhandler() or nil
  if type(handler) == "function" then pcall(handler, "Unreal settings: " .. tostring(err)) end
end
lib.ReportError = ReportError

local function Frame(kind, name, parent, level)
  local frame = CreateFrame(kind, name, parent)
  if level then pcall(frame.SetFrameLevel, frame, level) end
  return frame
end

local function SetCell(texture, sheet, cell)
  pcall(texture.SetTexCoord, texture, cell[1] / sheet.w, cell[2] / sheet.w,
    cell[3] / sheet.h, cell[4] / sheet.h)
end

local function Piece(parent, layer, sheet, cell, width, height)
  local texture = parent:CreateTexture(nil, layer)
  texture:SetTexture(sheet.path)
  if cell then SetCell(texture, sheet, cell) end
  if width then texture:SetWidth(width) end
  if height then texture:SetHeight(height) end
  return texture
end

local function Fill(parent, layer, r, g, b, a)
  local texture = parent:CreateTexture(nil, layer)
  texture:SetTexture(WHITE_TEXTURE)
  texture:SetVertexColor(r, g, b, a or 1)
  return texture
end

local function Label(parent, template, color, text, width, justify)
  local label = parent:CreateFontString(nil, "OVERLAY", template)
  pcall(label.SetJustifyH, label, justify or "LEFT")
  if width then label:SetWidth(width) end
  if color then label:SetTextColor(color[1], color[2], color[3]) end
  label:SetText(text or "")
  return label
end
lib.Label = Label

local function PostHook(frame, script, fn)
  local ok, old = pcall(frame.GetScript, frame, script)
  if not ok or type(old) ~= "function" then old = nil end
  frame:SetScript(script, function(a, b, c)
    if old then old(a, b, c) end
    fn(a, b, c)
  end)
  return true
end
lib.PostHookScript = PostHook

-- The cursor in a frame's own units. Only differences are used: the edges of a
-- scaled frame are not in one space here
-- (frames.scaled_frame_edge_coordinates_mixed_space).
local function Cursor(frame)
  if type(GetCursorPosition) ~= "function" then return nil end
  local ok, x, y = pcall(GetCursorPosition)
  local scale = Number(frame, "GetEffectiveScale")
  if not ok or not tonumber(x) or not tonumber(y) or not scale or scale <= 0 then return nil end
  return x / scale, y / scale
end

-- Press, follow, release. move(dx, dy) counts from the press. OnUpdate stays
-- set and is gated: clearing a script is unreliable here.
local function AttachDrag(button, start, move, finish)
  local x, y
  local function Stop()
    if not x then return end
    x = nil
    if finish then finish() end
  end
  button:SetScript("OnMouseDown", function()
    x, y = Cursor(button)
    if x and start then start() end
  end)
  button:SetScript("OnMouseUp", Stop)
  button:SetScript("OnHide", Stop)
  button:SetScript("OnUpdate", function()
    if not x then return end
    if type(IsMouseButtonDown) == "function" then
      local ok, down = pcall(IsMouseButtonDown, "LeftButton")
      if ok and (not down or down == 0) then Stop() return end
    end
    local nowX, nowY = Cursor(button)
    if nowX then move(nowX - x, nowY - y) end
  end)
end

-- A stretched three-slice from cap cells of one row.
local function ThreeSlice(parent, layer, sheet, height, leftWidth, rightWidth)
  local left = Piece(parent, layer, sheet, nil, leftWidth, height)
  local middle = Piece(parent, layer, sheet, nil, nil, height)
  local right = Piece(parent, layer, sheet, nil, rightWidth, height)
  middle:SetPoint("LEFT", left, "RIGHT", 0, 0)
  middle:SetPoint("RIGHT", right, "LEFT", 0, 0)
  return left, middle, right
end

-- Buttons -----------------------------------------------------------------------

-- unrealUI M.modernWow.button128Red, in texels of the red sheet.
local RED = {
  cellHeight = 125, leftWidth = 113, cap = 40, barLeft = 1, barWidth = 291,
  normal = { barTop = 523, capLeft = 392, capTop = 913 },
  pressed = { barTop = 783, capLeft = 378, capTop = 1043 },
  disabled = { barTop = 653, capLeft = 262, capTop = 1043 },
  glow = { 15, 424, 418, 490 }, glowMargin = 4, glowShade = 0.8,
}

function lib.CreateButton(parent, options)
  options = options or {}
  local height = options.height or 22
  local button = Frame("Button", options.name, parent)
  button:SetWidth(options.width or 96)
  button:SetHeight(height)
  button:EnableMouse(true)
  pcall(button.RegisterForClicks, button, "LeftButtonUp")
  local scale = height / RED.cellHeight
  local left, middle, right = ThreeSlice(button, "BACKGROUND", SHEET.red, height,
    RED.leftWidth * scale, RED.cap * scale)
  left:SetPoint("LEFT", button, "LEFT", 0, 0)
  right:SetPoint("RIGHT", button, "RIGHT", 0, 0)
  local glow = Piece(button, "ARTWORK", SHEET.red, RED.glow)
  glow:SetBlendMode("ADD")
  glow:SetVertexColor(RED.glowShade, RED.glowShade, RED.glowShade, 1)
  glow:SetPoint("TOPLEFT", button, "TOPLEFT", RED.glowMargin, -RED.glowMargin)
  glow:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -RED.glowMargin, RED.glowMargin)
  glow:Hide()
  button.label = Label(button, "GameFontNormal", COLOR.gold, options.text, nil, "CENTER")
  button.label:SetPoint("CENTER", button, "CENTER", 0, -0.5)

  local over, down, enabled = false, false, true
  local function Paint()
    local cell = not enabled and RED.disabled or (down and RED.pressed or RED.normal)
    SetCell(left, SHEET.red, { cell.capLeft, cell.capLeft + RED.leftWidth,
      cell.capTop, cell.capTop + RED.cellHeight })
    SetCell(middle, SHEET.red, { RED.barLeft, RED.barWidth - RED.cap,
      cell.barTop, cell.barTop + RED.cellHeight })
    SetCell(right, SHEET.red, { RED.barWidth - RED.cap, RED.barWidth,
      cell.barTop, cell.barTop + RED.cellHeight })
    Show(glow, enabled and over and not down)
    local color = not enabled and COLOR.off or (over and COLOR.white or COLOR.gold)
    button.label:SetTextColor(color[1], color[2], color[3])
  end
  button:SetScript("OnEnter", function() over = true Paint() end)
  button:SetScript("OnLeave", function() over, down = false, false Paint() end)
  button:SetScript("OnMouseDown", function() down = true Paint() end)
  button:SetScript("OnMouseUp", function() down = false Paint() end)
  button:SetScript("OnClick", function()
    if enabled and options.onClick then options.onClick() end
  end)
  button.SetUsable = function(usable)
    enabled = usable and true or false
    Paint()
  end
  Paint()
  return button
end

-- Labels, panels, section headers -----------------------------------------------

function lib.CreateSettingsLabel(parent, options)
  options = options or {}
  local label = Label(parent, options.inherits or "GameFontNormalSmall", options.color,
    options.text, options.width, options.justify)
  if options.height then label:SetHeight(options.height) end
  return label
end
lib.CreateLabel = lib.CreateSettingsLabel

-- A box of its own, over the window: a question, a warning.
function lib.CreatePanel(parent, options)
  options = options or {}
  local panel = Frame("Frame", options.name, parent)
  if options.width then panel:SetWidth(options.width) end
  if options.height then panel:SetHeight(options.height) end
  Fill(panel, "BACKGROUND", 0.04, 0.05, 0.06, 0.97):SetAllPoints(panel)
  local function Edge(first, second, across)
    local edge = Fill(panel, "BORDER", 0.45, 0.36, 0.14, 1)
    edge:SetPoint(first, panel, first, 0, 0)
    edge:SetPoint(second, panel, second, 0, 0)
    if across then edge:SetHeight(1) else edge:SetWidth(1) end
  end
  Edge("TOPLEFT", "TOPRIGHT", true)
  Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
  Edge("TOPLEFT", "BOTTOMLEFT")
  Edge("TOPRIGHT", "BOTTOMRIGHT")
  return panel
end

function lib.CreateSectionHeader(parent, options)
  options = options or {}
  local label = Label(parent, "GameFontHighlightLarge", COLOR.white, options.text,
    options.width or 400)
  label:SetPoint("TOPLEFT", parent, "TOPLEFT", options.x or 0, options.y or 0)
  label.uuiParts = { }
  label.uuiSetShown = function(shown) Show(label, shown) end
  return label
end

-- Checkbox ------------------------------------------------------------------------

local CHECK = {
  box = { 1, 31, 1, 30 }, tick = { 1, 31, 32, 61 }, tickOff = { 33, 63, 1, 30 },
  width = 20.25, height = 19.575, size = 14,
}

-- onChange(value) runs on a click only. With rowHover the whole row takes the
-- click, and onEnter / onLeave run with it.
function lib.CreateCheckbox(parent, options)
  options = options or {}
  local control = { value = options.value and true or false,
                    enabled = options.disabled ~= true, over = false }
  local row
  if options.rowHover then
    row = Frame("Button", options.name and options.name .. "Row", parent)
    row:SetWidth(options.rowWidth or 420)
    row:SetHeight(options.rowHeight or 18)
    control.row = row
  end
  local box = Frame("Button", options.name, row or parent)
  box:SetWidth(CHECK.size)
  box:SetHeight(CHECK.size)
  control.box = box
  local face = Piece(box, "ARTWORK", SHEET.check, CHECK.box, CHECK.width, CHECK.height)
  face:SetPoint("CENTER", box, "CENTER", 0, 0)
  local tick = Piece(box, "OVERLAY", SHEET.check, CHECK.tick, CHECK.width, CHECK.height)
  tick:SetPoint("CENTER", box, "CENTER", 0, 0)
  local label = Label(row or parent, "GameFontNormal", COLOR.gold, options.text,
    options.textWidth or 400)
  label:SetPoint("LEFT", box, "RIGHT", 6, 0)
  control.label = label
  control.uuiParts = { row or box, label }

  function control.Apply()
    local shade = control.enabled and 1 or 0.5
    face:SetVertexColor(shade, shade, shade, 1)
    SetCell(tick, SHEET.check, control.enabled and CHECK.tick or CHECK.tickOff)
    Show(tick, control.shown ~= false and control.value)
    local color = not control.enabled and COLOR.dim or (control.over and COLOR.white or COLOR.gold)
    label:SetTextColor(color[1], color[2], color[3])
  end
  function control.SetValue(value)
    control.value = value and true or false
    control.Apply()
  end
  function control.SetEnabled(enabled)
    control.enabled = enabled and true or false
    control.Apply()
  end
  function control.SetPoint(point, relative, relativePoint, x, y)
    local target = row or box
    target:ClearAllPoints()
    target:SetPoint(point, relative, relativePoint, x or 0, y or 0)
  end
  function control.uuiSetShown(shown)
    control.shown = shown and true or false
    if not shown then control.over = false end
    Show(row, shown)
    Show(box, shown)
    Show(label, shown)
    control.Apply()
  end

  local target = row or box
  if row then
    box:SetPoint("LEFT", row, "LEFT", 3, 0)
    box:EnableMouse(false)
  end
  target:EnableMouse(true)
  pcall(target.RegisterForClicks, target, "LeftButtonUp")
  target:SetScript("OnClick", function()
    if not control.enabled then return end
    control.SetValue(not control.value)
    if options.onChange then options.onChange(control.value) end
  end)
  target:SetScript("OnEnter", function()
    control.over = true
    control.Apply()
    if options.onEnter then options.onEnter() end
  end)
  target:SetScript("OnLeave", function()
    control.over = false
    control.Apply()
    if options.onLeave then options.onLeave() end
  end)
  control.Apply()
  return control
end

-- One choice of several, each a checkbox row, on the caller's one anchor.
function lib.CreateRadioGroup(parent, options)
  options = options or {}
  local items, i = options.items or {}
  local columns = math.max(1, math.floor(tonumber(options.columns) or 1))
  local width = tonumber(options.width) or 220
  local rowHeight = tonumber(options.rowHeight) or 18
  local rowStep = rowHeight + (tonumber(options.rowGap or options.gap) or 3)
  local columnStep = width + (tonumber(options.columnGap or options.gap) or 3)
  local control = { value = options.value, uuiParts = {} }
  function control.Apply()
    local k
    for k = 1, table.getn(items) do
      control.uuiParts[k].SetValue(items[k].value == control.value)
    end
  end
  function control.SetValue(value, notify)
    local changed = value ~= control.value
    control.value = value
    control.Apply()
    if notify and changed and options.onChange then options.onChange(value) end
  end
  function control.GetValue() return control.value end
  for i = 1, table.getn(items) do
    local item = items[i]
    control.uuiParts[i] = lib.CreateCheckbox(parent, {
      name = options.name and options.name .. i, text = item.text, disabled = item.disabled,
      rowHover = true, rowWidth = width, rowHeight = rowHeight, textWidth = width - 24,
      onChange = function()
        control.SetValue(item.value, true)
        control.Apply()
      end,
    })
  end
  function control.SetPoint(point, relative, relativePoint, x, y)
    local k
    for k = 1, table.getn(items) do
      local line = math.floor((k - 1) / columns)
      control.uuiParts[k].SetPoint(point, relative, relativePoint,
        (x or 0) + (k - 1 - line * columns) * columnStep, (y or 0) - line * rowStep)
    end
  end
  control.Apply()
  return control
end

-- Slider --------------------------------------------------------------------------

local SLIDER = {
  width = 158.6, barHeight = 13, cap = 8.3,
  left = { 14, 25, 41, 58 }, middle = { 0, 1, 1, 18 }, right = { 1, 12, 62, 79 },
  thumb = { 1, 21, 20, 39 }, thumbWidth = 15, thumbHeight = 14.3,
  back = { cell = { 1, 12, 41, 60 }, width = 8.3, height = 14.3 },
  forward = { cell = { 1, 10, 81, 99 }, width = 6.9, height = 13.65 },
  gap = 3, valueGap = 18.2,
}

-- Published on every step while dragging, as unrealUI's slider does.
function lib.CreateSlider(parent, options)
  options = options or {}
  local low, high = tonumber(options.min) or 0, tonumber(options.max) or 100
  local step = tonumber(options.step) or 1
  local control = { enabled = options.disabled ~= true }
  local track = Frame("Frame", options.name and options.name .. "Track", parent)
  track:SetWidth(SLIDER.width)
  track:SetHeight(8)
  local left, middle, right = ThreeSlice(track, "BACKGROUND", SHEET.slider, SLIDER.barHeight,
    SLIDER.cap, SLIDER.cap)
  SetCell(left, SHEET.slider, SLIDER.left)
  SetCell(middle, SHEET.slider, SLIDER.middle)
  SetCell(right, SHEET.slider, SLIDER.right)
  left:SetPoint("LEFT", track, "LEFT", 0, 0)
  right:SetPoint("RIGHT", track, "RIGHT", 0, 0)
  local caption = Label(parent, "GameFontNormal", COLOR.gold, options.text, options.width or 220)
  caption:SetPoint("BOTTOMLEFT", track, "TOPLEFT", 0, 4)
  local readout = Label(parent, "GameFontHighlight", COLOR.white, "", 60)
  readout:SetPoint("LEFT", track, "RIGHT", SLIDER.valueGap, 0)
  local thumb = Frame("Button", options.name and options.name .. "Thumb", track)
  thumb:SetWidth(SLIDER.thumbWidth)
  thumb:SetHeight(SLIDER.thumbHeight)
  thumb:EnableMouse(true)
  Piece(thumb, "OVERLAY", SHEET.slider, SLIDER.thumb):SetAllPoints(thumb)
  control.track, control.caption, control.thumb, control.readout = track, caption, thumb, readout

  local usable = SLIDER.width - SLIDER.thumbWidth
  local back, forward
  local function Clamp(value)
    value = math.floor(((tonumber(value) or low) - low) / step + 0.5) * step + low
    return math.max(low, math.min(high, value))
  end
  function control.SetValue(value)
    control.current = Clamp(value)
    local offset = high > low and (control.current - low) / (high - low) * usable or 0
    thumb:ClearAllPoints()
    thumb:SetPoint("LEFT", track, "LEFT", offset, 0)
    readout:SetText(tostring(control.current))
    back.SetUsable(control.enabled and control.current > low)
    forward.SetUsable(control.enabled and control.current < high)
  end
  function control.SetEnabled(enabled)
    control.enabled = enabled and true or false
    local text, value = control.enabled and COLOR.gold or COLOR.dim,
      control.enabled and COLOR.white or COLOR.dim
    caption:SetTextColor(text[1], text[2], text[3])
    readout:SetTextColor(value[1], value[2], value[3])
    control.SetValue(control.current)
  end
  local function Publish(value)
    if not control.enabled then return end
    local before = control.current
    control.SetValue(value)
    if control.current ~= before and options.onChange then options.onChange(control.current) end
  end
  local function Stepper(spec, direction)
    local button = Frame("Button", nil, track)
    button:SetWidth(spec.width)
    button:SetHeight(spec.height)
    button:EnableMouse(true)
    pcall(button.SetHitRectInsets, button, -4, -4, -4, -4)
    local face = Piece(button, "ARTWORK", SHEET.slider, spec.cell)
    face:SetAllPoints(button)
    button.SetUsable = function(usable)
      local shade = usable and 1 or 0.45
      face:SetVertexColor(shade, shade, shade, 1)
    end
    button:SetScript("OnClick", function() Publish(control.current + direction * step) end)
    return button
  end
  back, forward = Stepper(SLIDER.back, -1), Stepper(SLIDER.forward, 1)
  back:SetPoint("RIGHT", track, "LEFT", -SLIDER.gap, 0)
  forward:SetPoint("LEFT", track, "RIGHT", SLIDER.gap, 0)

  local grabbed
  AttachDrag(thumb, function() grabbed = control.current end, function(dx)
    Publish(grabbed + dx / usable * (high - low))
  end)
  function control.SetPoint(point, relative, relativePoint, x, y)
    track:ClearAllPoints()
    track:SetPoint(point, relative, relativePoint, x or 0, y or 0)
  end
  control.uuiParts = { track, thumb, back, forward, caption, readout }
  control.SetValue(options.value)
  if not control.enabled then control.SetEnabled(false) end
  return control
end

-- Dropdown ------------------------------------------------------------------------

local DROPDOWN = {
  width = 140, maxWidth = 220, height = 18.2, bed = 29.25, overhang = 5.5, capTexels = 22,
  normal = { 431, 509, 1, 79 }, hover = { 401, 479, 85, 163 },
  open = { 1, 79, 425, 503 },
  arrow = { 321, 345, 165, 175 }, arrowWidth = 9, arrowHeight = 4, arrowY = -4,
  textInset = 10, rowHeight = 20, rowInset = 8, menuGap = 4, levelRaise = 40,
  flagWidth = 16, flagHeight = 12, flagGap = 5,
  stepWidth = 19.5, stepHeight = 18.9, stepIcon = 13, gapLeft = 3.9, gapRight = 3,
  stepNormal = { 431, 509, 1, 79 }, stepHover = { 1, 79, 345, 423 },
  stepPressed = { 81, 159, 425, 503 }, stepOff = { 321, 399, 85, 163 },
  back = { 393, 427, 183, 217 }, backOff = { 429, 463, 183, 217 },
  next = { 465, 499, 183, 217 }, nextOff = { 393, 427, 237, 271 },
}

local openDropdown

-- One of the two arrow buttons beside a dropdown.
local function DropdownStepper(face, icon, iconOff, onClick)
  local d = DROPDOWN
  local button = Frame("Button", nil, face)
  button:SetWidth(d.stepWidth)
  button:SetHeight(d.stepHeight)
  button:EnableMouse(true)
  local bed = Piece(button, "BACKGROUND", SHEET.dropdown, d.stepNormal, d.bed, d.bed)
  bed:SetPoint("CENTER", button, "CENTER", 0, 0)
  local glyph = Piece(button, "OVERLAY", SHEET.dropdown, icon, d.stepIcon, d.stepIcon)
  glyph:SetPoint("CENTER", button, "CENTER", 0, 0)
  local over, down, usable = false, false, true
  local function Paint()
    SetCell(bed, SHEET.dropdown, not usable and d.stepOff
      or (down and d.stepPressed or (over and d.stepHover or d.stepNormal)))
    SetCell(glyph, SHEET.dropdown, usable and icon or iconOff)
  end
  button:SetScript("OnEnter", function() over = true Paint() end)
  button:SetScript("OnLeave", function() over, down = false, false Paint() end)
  button:SetScript("OnMouseDown", function() down = true Paint() end)
  button:SetScript("OnMouseUp", function() down = false Paint() end)
  button:SetScript("OnClick", function() if usable then onClick() end end)
  button.SetUsable = function(value)
    usable = value and true or false
    Paint()
  end
  return button
end

-- A flag (optional) and a text on a button. Returns the painter.
local function DropdownEntry(button, inset, template)
  local d = DROPDOWN
  local icon = button:CreateTexture(nil, "OVERLAY")
  icon:SetWidth(d.flagWidth)
  icon:SetHeight(d.flagHeight)
  icon:SetPoint("LEFT", button, "LEFT", inset, 0)
  icon:Hide()
  local label = Label(button, template, COLOR.white, "")
  return function(item)
    if item.icon then icon:SetTexture(item.icon) end
    Show(icon, item.icon)
    label:ClearAllPoints()
    label:SetPoint("LEFT", button, "LEFT",
      item.icon and inset + d.flagWidth + d.flagGap or inset, 0)
    label:SetText(item.text or "")
  end, label
end

-- The open menu's art, unrealUI's M.modernWow.settingMenu: a 180x180 cell at half a unit
-- per texel, cut in nine to keep its chamfered corners, its shadow outside the menu so
-- that the bronze rim lands on the edge.
local MENU = {
  x = { 1, 46, 136, 181 }, y = { 1, 36, 125, 181 }, scale = 0.5,
  left = 16.5, top = 11.5, right = 16.5, bottom = 21.5,
}

local function MenuBed(menu)
  local bed = Frame("Frame", nil, menu)
  bed:EnableMouse(false)
  bed:SetPoint("TOPLEFT", menu, "TOPLEFT", -MENU.left, MENU.top)
  bed:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", MENU.right, -MENU.bottom)
  local x, y, scale = MENU.x, MENU.y, MENU.scale
  local function Part(column, row)
    return Piece(bed, "BACKGROUND", SHEET.dropdown, { x[column], x[column + 1], y[row], y[row + 1] })
  end
  local function Corner(column, row, point)
    local part = Part(column, row)
    part:SetWidth((x[column + 1] - x[column]) * scale)
    part:SetHeight((y[row + 1] - y[row]) * scale)
    part:SetPoint(point, bed, point, 0, 0)
    return part
  end
  local topLeft, topRight = Corner(1, 1, "TOPLEFT"), Corner(3, 1, "TOPRIGHT")
  local lowLeft, lowRight = Corner(1, 3, "BOTTOMLEFT"), Corner(3, 3, "BOTTOMRIGHT")
  local function Between(column, row, first, firstPoint, second, secondPoint)
    local part = Part(column, row)
    part:SetPoint("TOPLEFT", first, firstPoint, 0, 0)
    part:SetPoint("BOTTOMRIGHT", second, secondPoint, 0, 0)
  end
  Between(2, 1, topLeft, "TOPRIGHT", topRight, "BOTTOMLEFT")
  Between(2, 3, lowLeft, "TOPRIGHT", lowRight, "BOTTOMLEFT")
  Between(1, 2, topLeft, "BOTTOMLEFT", lowLeft, "TOPRIGHT")
  Between(3, 2, topRight, "BOTTOMLEFT", lowRight, "TOPRIGHT")
  Between(2, 2, topLeft, "BOTTOMRIGHT", lowRight, "TOPLEFT")
  return bed
end

-- items: { value, text, icon }. The rows are children of the page, raised over
-- the options below while open.
function lib.CreateDropdown(parent, options)
  options = options or {}
  local d, items = DROPDOWN, options.items or {}
  local count = table.getn(items)
  local width = math.min(options.width or d.width, d.width)
  local control = { value = options.value, rows = {}, height = d.height, shown = true }
  local over, open = false, false
  local face = Frame("Button", options.name, parent)
  face:SetWidth(width)
  face:SetHeight(d.height)
  face:EnableMouse(true)
  control.button = face
  local cap = d.capTexels * d.bed / 78
  local left, middle, right = ThreeSlice(face, "BACKGROUND", SHEET.dropdown, d.bed, cap, cap)
  left:SetPoint("LEFT", face, "LEFT", -d.overhang, 0)
  right:SetPoint("RIGHT", face, "RIGHT", d.overhang, 0)
  local arrow = Piece(face, "OVERLAY", SHEET.dropdown, d.arrow, d.arrowWidth, d.arrowHeight)
  arrow:SetPoint("BOTTOM", face, "BOTTOM", 0, d.arrowY)
  local SetFace, faceLabel = DropdownEntry(face, d.textInset, "GameFontNormal")
  local n
  for n = 1, count do
    faceLabel:SetText(items[n].text or "")
    width = math.max(width, math.min(d.maxWidth, (Number(faceLabel, "GetStringWidth") or 0)
      + (items[n].icon and d.flagWidth + d.flagGap or 0) + d.textInset * 2 + 2))
  end
  face:SetWidth(width)
  faceLabel:SetTextColor(COLOR.gold[1], COLOR.gold[2], COLOR.gold[3])

  local menu = Frame("Frame", options.name and options.name .. "Menu", parent)
  menu:SetWidth(width)
  menu:SetHeight(count * d.rowHeight)
  menu:SetPoint("TOPLEFT", face, "BOTTOMLEFT", 0, -d.menuGap)
  menu:EnableMouse(false)
  local bed = MenuBed(menu)
  local back, forward

  local function Index()
    local i
    for i = 1, count do if items[i].value == control.value then return i end end
    return nil
  end
  local function Paint()
    local cell = open and d.open or (over and d.hover or d.normal)
    SetCell(left, SHEET.dropdown, { cell[1], cell[1] + d.capTexels, cell[3], cell[4] })
    SetCell(middle, SHEET.dropdown, { cell[1] + d.capTexels, cell[2] - d.capTexels, cell[3], cell[4] })
    SetCell(right, SHEET.dropdown, { cell[2] - d.capTexels, cell[2], cell[3], cell[4] })
    Show(arrow, control.shown and (open or over))
    local index, i = Index()
    if index then SetFace(items[index]) end
    for i = 1, table.getn(control.rows) do
      local color = i == index and COLOR.gold or COLOR.white
      control.rows[i].label:SetTextColor(color[1], color[2], color[3])
    end
    back.SetUsable(index ~= nil and index > 1)
    forward.SetUsable(index ~= nil and index < count)
  end
  function control.SetOpen(value)
    open = value and control.shown and true or false
    if open then
      if openDropdown and openDropdown ~= control then openDropdown.SetOpen(false) end
      openDropdown = control
      local level = (Number(face, "GetFrameLevel") or 1) + d.levelRaise
      pcall(menu.SetFrameLevel, menu, level)
      if bed then pcall(bed.SetFrameLevel, bed, level + 1) end
      local i
      for i = 1, count do
        pcall(control.rows[i].SetFrameLevel, control.rows[i], level + 2)
      end
    elseif openDropdown == control then
      openDropdown = nil
    end
    Show(menu, open)
    Show(bed, open)
    local i
    for i = 1, count do Show(control.rows[i], open) end
    Paint()
  end
  local function Choose(value)
    local changed = value ~= control.value
    control.value = value
    control.SetOpen(false)
    if changed and options.onChange then options.onChange(value) end
  end
  local function StepBy(direction)
    local item = items[(Index() or 1) + direction]
    if item then Choose(item.value) end
  end
  back = DropdownStepper(face, d.back, d.backOff, function() StepBy(-1) end)
  back:SetPoint("RIGHT", face, "LEFT", -d.gapLeft, 0)
  forward = DropdownStepper(face, d.next, d.nextOff, function() StepBy(1) end)
  forward:SetPoint("LEFT", face, "RIGHT", d.gapRight, 0)

  local i
  for i = 1, count do
    local item = items[i]
    local row = Frame("Button", options.name and options.name .. "Item" .. i, parent)
    row:SetWidth(width)
    row:SetHeight(d.rowHeight)
    row:SetPoint("TOPLEFT", menu, "TOPLEFT", 0, -(i - 1) * d.rowHeight)
    row:EnableMouse(true)
    local hover = Fill(row, "ARTWORK", 1, 1, 1, 0.1)
    hover:SetAllPoints(row)
    hover:Hide()
    local SetRow
    SetRow, row.label = DropdownEntry(row, d.rowInset, "GameFontNormal")
    SetRow(item)
    row:SetScript("OnEnter", function() hover:Show() end)
    row:SetScript("OnLeave", function() hover:Hide() end)
    row:SetScript("OnClick", function() hover:Hide() Choose(item.value) end)
    control.rows[i] = row
  end

  face:SetScript("OnEnter", function() over = true Paint() end)
  face:SetScript("OnLeave", function() over = false Paint() end)
  face:SetScript("OnClick", function() control.SetOpen(not open) end)
  function control.SetValue(value)
    control.value = value
    Paint()
  end
  function control.SetPoint(point, relative, relativePoint, x, y)
    face:ClearAllPoints()
    face:SetPoint(point, relative, relativePoint, x or 0, y or 0)
  end
  function control.uuiSetShown(shown)
    control.shown = shown and true or false
    over = false
    Show(face, shown)
    Show(back, shown)
    Show(forward, shown)
    control.SetOpen(false)
  end
  control.SetOpen(false)
  return control
end

function lib.CloseMenu()
  if openDropdown then openDropdown.SetOpen(false) end
end

-- Registry --------------------------------------------------------------------------

-- The list's order, unrealUI's; an addon not named here comes last.
local ORDER = { "unrealquest", "unrealmap", "warfront", "homefront" }
local groups, pages = lib.groups, lib.pages

-- Names and versions of the known addons, unrealUI's gs.WORDMARK. Names, not
-- text: the same in every language.
local BRONZE = { 0.55, 0.36, 0.10 }
local MARK = {
  unrealquest = { title = "Unreal Quest", word = "Quest", global = "UnrealQuest", folder = "unrealQuest",
    logo = "media\\Textures\\Settings\\uQ_logo", tint = BRONZE },
  unrealmap = { title = "Unreal Map", word = "Map", global = "unrealMap", folder = "unrealMap",
    logo = "Media\\Textures\\UI\\uM_logo", tint = BRONZE },
  warfront = { title = "Warfront", global = "Warfront", folder = "unrealWarfront",
    logo = "media\\Textures\\UI\\WarfrontMinimapIcon", tint = { 0.69, 0.17, 0.13 } },
  homefront = { title = "Homefront", word = "Homefront", folder = "unrealHomefront",
    logo = "media\\logo", tint = { 0.55, 0.23, 0.69 } },
}

function lib.VersionOf(id)
  local mark = MARK[id]
  if not mark then return nil end
  local addon = mark.global and _G[mark.global]
  if type(addon) == "table" and addon.version then return tostring(addon.version) end
  if type(GetAddOnMetadata) ~= "function" then return nil end
  local ok, version = pcall(GetAddOnMetadata, mark.folder, "Version")
  return ok and version and tostring(version) or nil
end

function lib.VersionText(group)
  local version = lib.VersionOf(group.id)
  return version and " |cff999999v" .. version .. "|r" or ""
end

-- An addon's name in its colours, then plain.
function lib.WordMark(id)
  local mark, group = MARK[id], lib.FindGroup(id)
  local title = mark and mark.title or group and group.label or id
  if mark and mark.word then return "|cffffffffUnreal|r |cfff5ae0a" .. mark.word .. "|r", title end
  return "|cfff5ae0a" .. title .. "|r", title
end

-- An addon's emblem, nil for one not known here, and its colour.
function lib.Emblem(id)
  local mark = MARK[id]
  if not mark then return nil, BRONZE end
  return "Interface\\AddOns\\" .. mark.folder .. "\\" .. mark.logo, mark.tint
end

function lib.PageTitle(group)
  return lib.WordMark(group.id) .. lib.VersionText(group)
end

local function Rank(id)
  local i
  for i = 1, table.getn(ORDER) do if ORDER[i] == id then return i end end
  return table.getn(ORDER) + 1
end

function lib.FindGroup(id)
  local i
  for i = 1, table.getn(groups) do if groups[i].id == id then return groups[i] end end
  return nil
end

-- Called by every registration; Window.lua and Touch.lua draw their list again.
function lib.Changed() end

-- Registering an id again returns the first registration.
function lib.RegisterSettingsGroup(id, label, options)
  if type(id) ~= "string" then return nil end
  options = options or {}
  local group = lib.FindGroup(id)
  if not group then
    group = { id = id, pages = {} }
    local at = table.getn(groups) + 1
    while at > 1 and Rank(groups[at - 1].id) > Rank(id) do at = at - 1 end
    table.insert(groups, at, group)
  end
  local key, value
  for key, value in pairs(options) do group[key] = value end
  group.label = MARK[id] and MARK[id].title or label or id
  lib.Changed()
  return group
end

function lib.RegisterSettingsTab(id, label, build, options)
  if type(id) ~= "string" or type(build) ~= "function" then return nil end
  if pages[id] then return pages[id] end
  options = options or {}
  local group = options.parent and lib.FindGroup(options.parent)
    or lib.RegisterSettingsGroup(id, label, { icon = options.icon })
  local page = { id = id, label = label or id, build = build, group = group,
                 width = options.width or group.width or 508 }
  pages[id] = page
  local at, i = table.getn(group.pages) + 1
  for i = 1, table.getn(group.pages) do
    if group.pages[i].id == options.after then at = i + 1 end
  end
  table.insert(group.pages, at, page)
  lib.Changed()
  return page
end

function lib.HasPage(id) return pages[id] ~= nil end

function lib.RegisterTouchCategory(id, provider)
  if type(id) ~= "string" or type(provider) ~= "function" then return false end
  lib.touchProviders[id] = provider
  if not lib.FindGroup(id) then lib.RegisterSettingsGroup(id) end
  lib.Changed()
  return true
end

-- A page id, or a group's (its default page).
function lib.FindPage(id)
  if pages[id] then return pages[id] end
  local group = lib.FindGroup(id)
  if not group then return nil end
  return pages[group.defaultPage or ""] or group.pages[1]
end

-- For the other files of this copy.
-- M.modernWow.metalFrame: corner cells and rails of the diamond metal sheet, all drawn at
-- 0.12 of their size around a rectangle 5 inside the panel.
local METAL = {
  corners = {
    TOPLEFT = { 16, 188, 1052, 1224 }, TOPRIGHT = { 69, 241, 1310, 1482 },
    BOTTOMLEFT = { 16, 188, 581, 753 }, BOTTOMRIGHT = { 69, 241, 839, 1011 },
  },
  corner = 20.64, shift = 1.24, inset = 5, reach = 19.4,
  top = { 64, 448, 304, 356 }, bottom = { 64, 448, 159, 211 }, rail = 6.24,
  left = { 38, 98, 1190, 1280 }, right = { 159, 219, 1450, 1540 }, post = 7.2,
}

-- The housing of the update and like windows.
local function Metal(panel)
  local sheet, inset, reach = SHEET.diamond, METAL.inset, METAL.reach
  local fill = Fill(panel, "BACKGROUND", 0.03, 0.03, 0.03, 0.78)
  fill:SetPoint("TOPLEFT", panel, "TOPLEFT", inset, -inset)
  fill:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -inset, inset)
  local point, cell
  for point, cell in pairs(METAL.corners) do
    local x = string.find(point, "LEFT") and -METAL.shift or METAL.shift
    local y = string.find(point, "TOP") and METAL.shift or -METAL.shift
    Piece(panel, "BORDER", sheet, cell, METAL.corner, METAL.corner):SetPoint(point, panel, point, x, y)
  end
  local rail, post = METAL.rail / 2, METAL.post / 2
  local edge = Piece(panel, "BORDER", sheet, METAL.top, nil, METAL.rail)
  edge:SetPoint("TOPLEFT", panel, "TOPLEFT", reach, rail - inset)
  edge:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -reach, rail - inset)
  edge = Piece(panel, "BORDER", sheet, METAL.bottom, nil, METAL.rail)
  edge:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", reach, inset - rail)
  edge:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -reach, inset - rail)
  edge = Piece(panel, "BORDER", sheet, METAL.left, METAL.post)
  edge:SetPoint("TOPLEFT", panel, "TOPLEFT", inset - post, -reach)
  edge:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", inset - post, reach)
  edge = Piece(panel, "BORDER", sheet, METAL.right, METAL.post)
  edge:SetPoint("TOPRIGHT", panel, "TOPRIGHT", post - inset, -reach)
  edge:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", post - inset, reach)
end

-- Breaks `text` between its words: the client's own wrapping cuts them in two. Text
-- without spaces (Chinese) is left to the client. Returns the line count.
local function Wrap(label, text, room)
  local function Width(value)
    label:SetText(value)
    return Number(label, "GetStringWidth") or 0
  end
  local done, line, count, from = "", "", 1, 1
  while true do
    local space = string.find(text, " ", from, true)
    local word = string.sub(text, from, (space or string.len(text) + 1) - 1)
    if Width(word) > room then
      count = math.ceil(Width(text) / room)
      label:SetWidth(room)
      return count
    end
    local longer = line == "" and word or line .. " " .. word
    if line ~= "" and Width(longer) > room then
      done, line, count = done .. line .. "\n", word, count + 1
    else
      line = longer
    end
    if not space then break end
    from = space + 1
  end
  label:SetText(done .. line)
  return count
end

local function Picture(parent, path, size, point, x, y)
  local picture = parent:CreateTexture(nil, "ARTWORK")
  picture:SetTexture(path)
  picture:SetWidth(size)
  picture:SetHeight(size)
  picture:SetPoint(point, parent, "TOPLEFT", x, y)
  return picture
end

-- `color` from the left, fading from `left` to `right`.
local function Fade(strip, color, left, right)
  local r, g, b = color[1], color[2], color[3]
  if not strip.SetGradientAlpha
      or not pcall(strip.SetGradientAlpha, strip, "HORIZONTAL", r, g, b, left, r, g, b, right) then
    strip:SetVertexColor(r, g, b, (left + right) / 2)
  end
end

-- The top of the update and like windows: a band of the addon's colour, `inset` inside the
-- border, with its emblem. Returns the function that gives it an addon by its id.
local function Header(panel, width, height, inset, emblem, x, y, layer)
  local function Strip(wide, high, top)
    local strip = panel:CreateTexture(nil, layer or "ARTWORK")
    strip:SetTexture(WHITE_TEXTURE)
    strip:SetWidth(wide)
    strip:SetHeight(high)
    strip:SetPoint("TOPLEFT", panel, "TOPLEFT", inset, top)
    return strip
  end
  local inside = width - 2 * inset
  local band = Strip(inside * 0.85, height - inset, -inset)
  Fade(Strip(inside, 1, -height), { 1.00, 0.77, 0.29 }, 0.6, 0.15)
  local picture = Picture(panel, nil, emblem, "TOPLEFT", x, y)
  return function(id)
    local logo, tint = lib.Emblem(id)
    Fade(band, tint, 0.62, 0)
    if logo then picture:SetTexture(logo) end
    Show(picture, logo ~= nil)
  end
end

-- The red X in the top right corner of the update and like windows.
local function CloseButton(panel, name, size, onClick)
  local sheet = SHEET.close
  local normal, pushed, lit = { 40, 74, 2, 40 }, { 40, 74, 82, 120 }, { 116, 150, 2, 40 }
  local button = Frame("Button", name, panel)
  button:SetWidth(size)
  button:SetHeight(size)
  button:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)
  button:EnableMouse(true)
  local face, glow = Piece(button, "ARTWORK", sheet, normal), Piece(button, "OVERLAY", sheet, lit)
  face:SetAllPoints(button)
  glow:SetAllPoints(button)
  glow:SetBlendMode("ADD")
  glow:Hide()
  button:SetScript("OnEnter", function() glow:Show() end)
  button:SetScript("OnLeave", function()
    glow:Hide()
    SetCell(face, sheet, normal)
  end)
  button:SetScript("OnMouseDown", function() SetCell(face, sheet, pushed) end)
  button:SetScript("OnMouseUp", function() SetCell(face, sheet, normal) end)
  button:SetScript("OnClick", onClick)
  button.uuiPadClose = true -- unrealUI: the controller's B presses it
  return button
end

lib.draw = {
  COLOR = COLOR, Read = Read, Number = Number, Show = Show, Frame = Frame, SetCell = SetCell,
  Piece = Piece, Fill = Fill, Label = Label, AttachDrag = AttachDrag, Metal = Metal,
  Wrap = Wrap, Picture = Picture, Header = Header, CloseButton = CloseButton,
}
