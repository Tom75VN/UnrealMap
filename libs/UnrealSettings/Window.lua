-- UnrealSettings, the desktop window: one category per Unreal addon in the list on the
-- left, its pages under it, the page on the right. Every measurement is unrealUI's
-- (core/media.lua M.foreverWow, modules/gamesettings.lua). See Widgets.lua.
local lib = UnrealSettings
if type(lib) ~= "table" or not lib.loading then return end

local draw, SHEET = lib.draw, lib.SHEET
local COLOR, Read, Number, Show, Frame = draw.COLOR, draw.Read, draw.Number, draw.Show, draw.Frame
local SetCell, Piece, Fill, Label = draw.SetCell, draw.Piece, draw.Fill, draw.Label
local AttachDrag, SetRegionShown, ReportError = draw.AttachDrag, lib.SetRegionShown, lib.ReportError
local groups = lib.groups

-- CreateFrame assigns the frame to a global of its name.
local NAME = "UnrealSettingsWindow"

-- unrealUI gs.* and M.foreverWow.panel / options.
local SIZE = {
  width = 749.3, height = 611.52, header = 30,
  plateTop = 66, plateSide = 17, plateBottom = 42, listDrop = 12,
  listLeft = 18, listWidth = 187.16, listContent = 167.16,
  row = 20, rowWidth = 147, categoryRow = 30, rowInset = 10, subIndent = 12,
  wrapStep = 13, textY = 0.5,
  containerGap = 16, contentHeader = 27.3, titleInset = 7,
  pageLogo = 20, categoryLogo = 18, logoGap = 5,
  leftPad = 30, shiftX = -10, barColumn = 22, pageWidth = 508,
}
SIZE.boxTop = SIZE.plateTop + SIZE.listDrop
SIZE.boxHeight = SIZE.height - SIZE.plateBottom - SIZE.listDrop - SIZE.boxTop
SIZE.contentLeft = SIZE.listLeft + SIZE.listWidth + SIZE.containerGap
SIZE.contentWidth = SIZE.width - SIZE.plateSide - 6 - SIZE.contentLeft
SIZE.hostDrop = SIZE.contentHeader + 4
SIZE.hostHeight = SIZE.boxHeight - SIZE.hostDrop

-- Scrollbar -------------------------------------------------------------------------

-- unrealUI M.modernWow.scrollbar.
local BAR = {
  width = 16, trackWidth = 8, cap = 8, minThumb = 44, topCap = 8, bottomCap = 36, fade = 28,
  arrowWidth = 17, arrowHeight = 11, arrowGap = 8,
  up = { { 1, 18, 1, 12 }, { 1, 18, 27, 38 }, { 1, 18, 14, 25 } },
  down = { { 20, 37, 1, 12 }, { 20, 37, 14, 25 }, { 1, 18, 40, 51 } },
  trackTop = { 39, 47, 14, 22 }, trackMiddle = { 1, 9, 0, 1 }, trackBottom = { 49, 57, 1, 9 },
  thumbTop = { 39, 47, 1, 9 }, thumbMiddle = { 31, 39, 1, 716 }, thumbBottom = { 40, 48, 27, 63 },
}

-- bar.Set(offset, maximum, shownShare); onScroll(offset) while dragged.
-- height is the track's: the arrows hang outside it.
local function CreateScrollbar(parent, level, height, wheelStep, onScroll)
  local bar = Frame("Frame", nil, parent, level)
  bar:SetWidth(BAR.width)
  bar:SetHeight(height)
  local top = Piece(bar, "BACKGROUND", SHEET.scroll, BAR.trackTop, BAR.trackWidth, BAR.cap)
  top:SetPoint("TOP", bar, "TOP", 0, 0)
  local bottom = Piece(bar, "BACKGROUND", SHEET.scroll, BAR.trackBottom, BAR.trackWidth, BAR.cap)
  bottom:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
  local middle = Piece(bar, "BACKGROUND", SHEET.scrollBody, BAR.trackMiddle, BAR.trackWidth,
    height - 2 * BAR.cap)
  middle:SetPoint("TOP", bar, "TOP", 0, -BAR.cap)

  local thumb = Frame("Button", nil, bar, level + 1)
  thumb:SetWidth(BAR.trackWidth)
  thumb:EnableMouse(true)
  pcall(thumb.SetHitRectInsets, thumb, -4, -4, 0, 0)
  local thumbTop = Piece(thumb, "ARTWORK", SHEET.scroll, BAR.thumbTop, BAR.trackWidth, BAR.topCap)
  thumbTop:SetPoint("TOP", thumb, "TOP", 0, 0)
  local thumbBottom = Piece(thumb, "OVERLAY", SHEET.scroll, BAR.thumbBottom, BAR.trackWidth,
    BAR.bottomCap)
  thumbBottom:SetPoint("BOTTOM", thumb, "BOTTOM", 0, 0)
  local thumbMiddle = Piece(thumb, "ARTWORK", SHEET.scrollBody, BAR.thumbMiddle, BAR.trackWidth)
  thumbMiddle:SetPoint("TOP", thumb, "TOP", 0, -BAR.topCap)

  local offset, maximum, travel, grabbed = 0, 0, 0, 0
  local function Arrow(cells, direction)
    local button = Frame("Button", nil, bar, level + 1)
    button:SetWidth(BAR.arrowWidth)
    button:SetHeight(BAR.arrowHeight)
    button:EnableMouse(true)
    local face = Piece(button, "ARTWORK", SHEET.scroll, cells[1])
    face:SetAllPoints(button)
    button:SetScript("OnEnter", function() SetCell(face, SHEET.scroll, cells[2]) end)
    button:SetScript("OnLeave", function() SetCell(face, SHEET.scroll, cells[1]) end)
    button:SetScript("OnMouseDown", function() SetCell(face, SHEET.scroll, cells[3]) end)
    button:SetScript("OnMouseUp", function() SetCell(face, SHEET.scroll, cells[1]) end)
    button:SetScript("OnClick", function() onScroll(offset + direction * wheelStep) end)
    button.SetUsable = function(usable)
      local shade = usable and 1 or 0.35
      face:SetVertexColor(shade, shade, shade, 1)
    end
    return button
  end
  local up, down = Arrow(BAR.up, -1), Arrow(BAR.down, 1)
  up:SetPoint("BOTTOM", bar, "TOP", 0, BAR.arrowGap)
  down:SetPoint("TOP", bar, "BOTTOM", 0, -BAR.arrowGap)
  AttachDrag(thumb, function() grabbed = offset end, function(_, dy)
    if travel > 0 then onScroll(grabbed - dy / travel * maximum) end
  end)

  function bar.Set(newOffset, newMaximum, share)
    offset, maximum = newOffset, newMaximum
    local shown = maximum > 0
    Show(bar, shown)
    Show(thumb, shown)
    Show(up, shown)
    Show(down, shown)
    if not shown then return end
    local extent = math.floor(math.max(BAR.minThumb, height * share) + 0.5)
    travel = height - extent
    thumb:SetHeight(extent)
    thumbMiddle:SetHeight(extent - BAR.topCap - BAR.bottomCap + BAR.fade)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOP", bar, "TOP", 0, -math.floor(travel * offset / maximum + 0.5))
    up.SetUsable(offset > 0)
    down.SetUsable(offset < maximum)
  end
  return bar
end

local function Wheel(scroll, step, onWheel)
  pcall(scroll.EnableMouseWheel, scroll, true)
  scroll:SetScript("OnMouseWheel", function()
    -- Only the sign of the raw delta means anything on this client.
    local delta = tonumber(arg1) or 0
    if delta ~= 0 then onWheel(delta > 0 and -step or step) end
  end)
end

-- Window ------------------------------------------------------------------------------

local window -- { panel, list, canvas parts }, built on first open
local active, lastId
local listItems, listOffset = {}, 0
local settle = 0

-- lib.IsShown answers for the touch window on the mobile client.
local function Shown()
  return window ~= nil and Read(window.panel, "IsShown") and true or false
end

-- Rows are pooled by their place in the registry and never destroyed.
local rowPool = {}

local function PageUnits(page)
  local viewport = SIZE.contentWidth - SIZE.barColumn - SIZE.shiftX
  local scale = math.min(1, viewport / (page.width + SIZE.leftPad))
  return scale, SIZE.hostHeight / scale, viewport
end

-- The visible height of the open page, in its own units.
function lib.GetIntegratedSettingsPageHeight()
  if not active then return nil end
  local _, height = PageUnits(active)
  return height
end

local function BuildBackground(panel)
  local color = { 0.110, 0.153, 0.188, 0.95 }
  local corner, sheet = 16, SHEET.background
  local left, right, top, bottom = 3, 3, 18, 3
  local function Tint(texture) texture:SetVertexColor(color[1], color[2], color[3], color[4]) end
  local cornerLeft = Piece(panel, "BACKGROUND", sheet, { 1, 17, 1, 17 }, corner, corner)
  cornerLeft:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", left, bottom)
  Tint(cornerLeft)
  local cornerRight = Piece(panel, "BACKGROUND", sheet, { 19, 35, 1, 17 }, corner, corner)
  cornerRight:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -right, bottom)
  Tint(cornerRight)
  local foot = Fill(panel, "BACKGROUND", color[1], color[2], color[3], color[4])
  foot:SetWidth(SIZE.width - left - right - 2 * corner)
  foot:SetHeight(corner)
  foot:SetPoint("BOTTOM", panel, "BOTTOM", 0, bottom)
  local body = Fill(panel, "BACKGROUND", color[1], color[2], color[3], color[4])
  body:SetWidth(SIZE.width - left - right)
  body:SetHeight(SIZE.height - top - bottom - corner)
  body:SetPoint("TOP", panel, "TOP", 0, -top)
end

-- The metal housing, on a frame over the panel's own regions.
local function BuildRim(panel, level)
  local rim = Frame("Frame", nil, panel, level)
  rim:SetAllPoints(panel)
  rim:EnableMouse(false)
  local left, right, top, bottom = -8, 4, 16, -3
  local width, height = SIZE.width - left + right, SIZE.height + top - bottom
  local function Corner(cell, w, h, point, x, y)
    local piece = Piece(rim, "OVERLAY", SHEET.corners, cell, w, h)
    piece:SetPoint(point, panel, point, x, y)
  end
  Corner({ 1, 151, 1, 151 }, 75, 74, "TOPLEFT", left, top)
  Corner({ 153, 303, 1, 151 }, 75, 74, "TOPRIGHT", right, top)
  Corner({ 153, 217, 153, 217 }, 32, 32, "BOTTOMLEFT", left, bottom)
  Corner({ 219, 283, 153, 217 }, 32, 32, "BOTTOMRIGHT", right, bottom)
  local edge = Piece(rim, "OVERLAY", SHEET.horizontal, { 0, 64, 1, 151 }, width - 150, 74)
  edge:SetPoint("TOPLEFT", panel, "TOPLEFT", left + 75, top)
  edge = Piece(rim, "OVERLAY", SHEET.horizontal, { 0, 32, 153, 217 }, width - 64, 32)
  edge:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", left + 32, bottom)
  edge = Piece(rim, "OVERLAY", SHEET.vertical, { 1, 151, 0, 32 }, 75, height - 74 - 32)
  edge:SetPoint("TOPLEFT", panel, "TOPLEFT", left, top - 74)
  edge = Piece(rim, "OVERLAY", SHEET.vertical, { 153, 303, 0, 32 }, 75, height - 74 - 32)
  edge:SetPoint("TOPRIGHT", panel, "TOPRIGHT", right, top - 74)
  return rim
end

-- Options_InnerFrame (886x618 at texel 1,150) as a 5x3 grid: rims 1:1, the seam
-- 1:1 at the list's right edge, only the flat fields stretched.
local function BuildPlate(panel, level)
  local plate = Frame("Frame", nil, panel, level)
  local width = SIZE.width - 2 * SIZE.plateSide
  local height = SIZE.height - SIZE.plateTop - SIZE.plateBottom
  plate:SetWidth(width)
  plate:SetHeight(height)
  plate:SetPoint("TOPLEFT", panel, "TOPLEFT", SIZE.plateSide, -SIZE.plateTop)
  plate:EnableMouse(false)
  local seam = SIZE.listLeft - SIZE.plateSide + SIZE.listWidth
  local columns = { { 0, 8, 0, 8 }, { 8, 199, 8, seam - 8 }, { 199, 210, seam, 11 },
    { 210, 856, seam + 11, width - seam - 41 }, { 856, 886, width - 30, 30 } }
  local rows = { { 0, 8, 0, 8 }, { 8, 610, 8, height - 16 }, { 610, 618, height - 8, 8 } }
  local i, j
  for i = 1, 5 do
    for j = 1, 3 do
      local c, r = columns[i], rows[j]
      local piece = Piece(plate, "BACKGROUND", SHEET.options,
        { 1 + c[1], 1 + c[2], 150 + r[1], 150 + r[2] }, c[4], r[4])
      piece:SetPoint("TOPLEFT", plate, "TOPLEFT", c[3], -r[3])
    end
  end
end

-- red-button.tga: 34x38 cells every 38x40 texels from 2,2.
local function CloseCell(column, row)
  return { 2 + 38 * column, 36 + 38 * column, 2 + 40 * row, 40 + 40 * row }
end

local function BuildClose(panel, level)
  local button = Frame("Button", NAME .. "Close", panel, level)
  button:SetWidth(24)
  button:SetHeight(24)
  button:SetPoint("RIGHT", panel, "TOPRIGHT", -2, -SIZE.header / 2 + 2)
  button:EnableMouse(true)
  local face = Piece(button, "ARTWORK", SHEET.close, CloseCell(1, 0))
  face:SetAllPoints(button)
  local glow = Piece(button, "OVERLAY", SHEET.close, CloseCell(3, 0))
  glow:SetAllPoints(button)
  glow:SetBlendMode("ADD")
  glow:Hide()
  button:SetScript("OnEnter", function() glow:Show() end)
  button:SetScript("OnLeave", function()
    glow:Hide()
    SetCell(face, SHEET.close, CloseCell(1, 0))
  end)
  button:SetScript("OnMouseDown", function() SetCell(face, SHEET.close, CloseCell(1, 2)) end)
  button:SetScript("OnMouseUp", function() SetCell(face, SHEET.close, CloseCell(1, 0)) end)
  button:SetScript("OnClick", function() lib.Close() end)
end

-- Each addon keeps the window's place in its own saved table (RegisterSettingsGroup's
-- `saved`), so it stays when one of them is removed. visit(table) returns true to stop.
local function EachSaved(visit)
  local i
  for i = 1, table.getn(groups) do
    if type(groups[i].saved) == "function" then
      local ok, store = pcall(groups[i].saved)
      if ok and type(store) == "table" and visit(store) then return end
    end
  end
end

local function PlacePanel(panel)
  local saved
  EachSaved(function(store)
    saved = store.settingsWindow
    return type(saved) == "table"
  end)
  pcall(panel.SetClampedToScreen, panel, true)
  panel:ClearAllPoints()
  if type(saved) == "table" and type(saved.point) == "string" and tonumber(saved.x)
      and tonumber(saved.y) then
    panel:SetPoint(saved.point, UIParent, saved.point, saved.x, saved.y)
  else
    panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

-- The header is a Button moved with StartMoving, warmed up once
-- (frames.movable_drag_requires_button_handle).
local function BuildHandle(panel, level)
  local handle = Frame("Button", NAME .. "Handle", panel, level)
  handle:SetWidth(SIZE.width - 34)
  handle:SetHeight(SIZE.header)
  handle:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
  handle:EnableMouse(true)
  pcall(handle.RegisterForDrag, handle, "LeftButton")
  handle:SetScript("OnDragStart", function()
    pcall(panel.SetMovable, panel, true)
    pcall(panel.StartMoving, panel)
    pcall(panel.StopMovingOrSizing, panel)
    pcall(panel.StartMoving, panel)
  end)
  handle:SetScript("OnDragStop", function()
    pcall(panel.StopMovingOrSizing, panel)
    local ok, point, _, _, x, y = pcall(panel.GetPoint, panel)
    if ok and type(point) == "string" and type(x) == "number" and type(y) == "number" then
      EachSaved(function(store) store.settingsWindow = { point = point, x = x, y = y } end)
    end
  end)
end

-- Category list ------------------------------------------------------------------------

local function HeaderRow(parent, level)
  local row = Frame("Frame", nil, parent, level)
  row:SetWidth(SIZE.listContent)
  row:SetHeight(SIZE.categoryRow)
  row:EnableMouse(false)
  -- Options_CategoryHeader, 199x144 with its band at the top.
  row.art = Piece(row, "ARTWORK", SHEET.options, { 1, 200, 1, 145 }, SIZE.listContent, 144)
  row.art:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
  row.logo = row:CreateTexture(nil, "OVERLAY")
  row.logo:SetWidth(SIZE.categoryLogo)
  row.logo:SetHeight(SIZE.categoryLogo)
  row.logo:SetPoint("LEFT", row, "LEFT", SIZE.rowInset, 0)
  row.label = Label(row, "GameFontHighlight", COLOR.white, "")
  row.parts = { row.art, row.logo, row.label }
  return row
end

local function PageRow(parent, level)
  local row = Frame("Button", nil, parent, level)
  row:SetWidth(SIZE.rowWidth)
  row:EnableMouse(true)
  row.hover = Piece(row, "BACKGROUND", SHEET.options, { 793, 980, 1, 22 }, SIZE.rowWidth + 12, 21)
  row.hover:SetPoint("CENTER", row, "CENTER", 6, 0)
  row.hover:Hide()
  row.plate = Piece(row, "BACKGROUND", SHEET.options, { 604, 791, 1, 22 }, SIZE.rowWidth + 12, 21)
  row.plate:SetPoint("CENTER", row, "CENTER", 6, 0)
  row.plate:Hide()
  local inset = SIZE.rowInset + SIZE.subIndent
  row.label = Label(row, "GameFontNormal", COLOR.dim, "", SIZE.rowWidth - inset - 4)
  row.label:SetPoint("LEFT", row, "LEFT", inset, SIZE.textY)
  row:SetScript("OnEnter", function()
    if row.page ~= active then row.hover:Show() end
  end)
  row:SetScript("OnLeave", function() row.hover:Hide() end)
  row:SetScript("OnClick", function() if row.page then lib.Select(row.page) end end)
  return row
end

-- How many lines a text takes at a width, on one hidden label without a width
-- (a label's own GetStringWidth is clamped by its SetWidth).
local function Lines(text, width)
  local ruler = window.ruler
  ruler:SetText(text)
  local measured = Number(ruler, "GetStringWidth") or 0
  return math.max(1, math.ceil(measured / width))
end

local function ListMaximum()
  local used, i = 0
  for i = table.getn(listItems), 1, -1 do
    used = used + listItems[i].height
    if used > SIZE.boxHeight then return i end
  end
  return 0
end

local function DrawList()
  if not window then return end
  local maximum = ListMaximum()
  listOffset = math.max(0, math.min(maximum, math.floor(listOffset + 0.5)))
  local y, full, i = 0, false
  for i = 1, table.getn(listItems) do
    local item = listItems[i]
    local row = item.row
    if i > listOffset and y + item.height > SIZE.boxHeight + 0.5 then full = true end
    local shown = i > listOffset and not full
    if shown then
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", window.list, "TOPLEFT", 0, -y)
      row:SetHeight(item.height)
      y = y + item.height
    end
    Show(row, shown)
    Show(row.label, shown)
    if item.page then
      local selected = item.page == active
      local color = selected and COLOR.white or COLOR.dim
      row.label:SetTextColor(color[1], color[2], color[3])
      Show(row.plate, shown and selected)
      if selected or not shown then row.hover:Hide() end
    else
      Show(row.art, shown)
      Show(row.logo, shown and item.icon)
    end
  end
  window.listBar.Set(listOffset, maximum, SIZE.boxHeight / (SIZE.boxHeight + maximum * SIZE.row))
end

local function AddItem(kind, height)
  local index = table.getn(listItems) + 1
  local key = kind .. index
  local row = rowPool[key]
  if not row then
    row = (kind == "header" and HeaderRow or PageRow)(window.list, window.level + 3)
    rowPool[key] = row
  end
  local item = { row = row, height = height }
  listItems[index] = item
  return item
end

local function HeaderItem(text, icon)
  local item = AddItem("header", SIZE.categoryRow)
  local row = item.row
  item.icon = icon
  if icon then row.logo:SetTexture(icon) end
  row.label:ClearAllPoints()
  row.label:SetPoint("LEFT", row, "LEFT",
    SIZE.rowInset + (icon and SIZE.categoryLogo + SIZE.logoGap or 0), SIZE.textY)
  row.label:SetText(text)
end

local function RenderList()
  if not window then return end
  local key, row, i, j
  for key, row in pairs(rowPool) do
    Show(row, false)
    Show(row.label, false)
  end
  listItems = {}
  HeaderItem(lib.L("TITLE"))
  local labelWidth = SIZE.rowWidth - SIZE.rowInset - SIZE.subIndent - 4
  for i = 1, table.getn(groups) do
    local group = groups[i]
    if table.getn(group.pages) > 0 then
      HeaderItem(group.label .. lib.VersionText(group), group.icon)
      for j = 1, table.getn(group.pages) do
        local page = group.pages[j]
        local item = AddItem("page",
          SIZE.row + (Lines(page.label, labelWidth) - 1) * SIZE.wrapStep)
        item.page, item.row.page = page, page
        item.row.label:SetText(page.label)
      end
    end
  end
  DrawList()
end

-- A window not built yet draws its list on opening.
function lib.Changed()
  if window and Shown() then RenderList() end
end

-- Pages ----------------------------------------------------------------------------------

-- The lowest visible widget of the open page, in page units (unrealUI's
-- IntegratedContentHeight: a scaled frame's edges come back unscaled here).
local function ContentHeight(page, scale)
  local top = Number(page.frame, "GetTop")
  if not top or type(page.frame.GetChildren) ~= "function" then return 0 end
  local lowest = top
  local function Measure(list)
    local i
    for i = 1, table.getn(list) do
      if type(list[i]) == "table" and Read(list[i], "IsVisible") then
        local bottom = Number(list[i], "GetBottom")
        if bottom and bottom < lowest then lowest = bottom end
      end
    end
  end
  local ok, kids = pcall(function() return { page.frame:GetChildren() } end)
  if ok then Measure(kids) end
  if type(page.frame.GetRegions) == "function" then
    ok, kids = pcall(function() return { page.frame:GetRegions() } end)
    if ok then Measure(kids) end
  end
  return (top - lowest) / scale
end

local function Scroll(value)
  if not active then return end
  local canvas = window.canvas
  canvas.offset = math.max(0, math.min(canvas.maximum, value))
  -- The scroll frame itself stays at 0 (its SetVerticalScroll flashes): the
  -- sheet inside its child moves instead.
  canvas.sheet:ClearAllPoints()
  canvas.sheet:SetPoint("TOPLEFT", canvas.holder, "TOPLEFT", 0, canvas.offset)
  canvas.bar.Set(canvas.offset, canvas.maximum, canvas.share)
end

local function Relayout()
  if not active or not window then return end
  local canvas = window.canvas
  local scale, height = PageUnits(active)
  local content = ContentHeight(active, scale)
  -- A page that fills the visible height exactly must not gain a bar.
  canvas.maximum = content > height + 2 and content - height or 0
  canvas.share = content > 0 and math.min(1, height / content) or 1
  Scroll(canvas.offset)
end

local function ShowWidgets(page, shown)
  local i
  for i = 1, table.getn(page.widgets or {}) do SetRegionShown(page.widgets[i], shown) end
end

local function Park(page)
  if not page or not page.frame then return end
  ShowWidgets(page, false)
  page.frame:ClearAllPoints()
  page.frame:SetParent(window.parking)
  page.frame:SetPoint("TOPLEFT", window.parking, "TOPLEFT", 0, 0)
end

function lib.Select(page)
  if not window or not page then return false end
  lib.CloseMenu()
  if active and active ~= page then Park(active) end
  active, lastId = page, page.id
  local canvas = window.canvas
  local scale, height = PageUnits(page)
  canvas.sheet:SetScale(scale)
  if not page.frame then
    page.frame = Frame("Frame", nil, canvas.sheet, window.level + 8)
    page.frame:SetWidth(page.width)
  else
    page.frame:SetParent(canvas.sheet)
    pcall(page.frame.SetFrameLevel, page.frame, window.level + 8)
  end
  page.frame:ClearAllPoints()
  page.frame:SetPoint("TOPLEFT", canvas.sheet, "TOPLEFT", SIZE.leftPad, 0)
  -- What a page sizing itself to its parent may fill without scrolling.
  page.frame:SetHeight(height)
  page.frame:Show()
  if not page.widgets then
    local ok, widgets, refresh = pcall(page.build, page.frame)
    if not ok then ReportError(widgets) end
    page.widgets = ok and type(widgets) == "table" and widgets or {}
    page.refresh = ok and refresh or nil
  end
  ShowWidgets(page, true)
  if type(page.refresh) == "function" then
    local ok, err = pcall(page.refresh)
    if not ok then ReportError(err) end
  end

  local group, logo = page.group, window.logo
  Show(logo, group.icon)
  if group.icon then logo:SetTexture(group.icon) end
  window.title:ClearAllPoints()
  window.title:SetPoint("LEFT", window.panel, "TOPLEFT", SIZE.contentLeft + SIZE.titleInset
    + (group.icon and SIZE.pageLogo + SIZE.logoGap or 0),
    -(SIZE.boxTop + SIZE.contentHeader / 2))
  window.title:SetText(lib.PageTitle(group))

  canvas.offset = 0
  Relayout()
  DrawList()
  -- Text heights settle a tick after the text is set.
  settle = 2
  return true
end

-- The values changed elsewhere (a slash command, another window).
function lib.Refresh()
  if active and Shown() and type(active.refresh) == "function" then
    pcall(active.refresh)
  end
end

local function BuildCanvas(panel, level)
  local canvas = { offset = 0, maximum = 0, share = 1 }
  local _, _, viewport = PageUnits({ width = SIZE.pageWidth })
  local top = SIZE.boxTop + SIZE.hostDrop
  local scroll = Frame("ScrollFrame", NAME .. "Scroll", panel, level + 5)
  scroll:SetWidth(viewport)
  scroll:SetHeight(SIZE.hostHeight)
  scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", SIZE.contentLeft + SIZE.shiftX, -top)
  canvas.holder = Frame("Frame", NAME .. "Holder", scroll, level + 6)
  canvas.holder:SetWidth(viewport)
  canvas.holder:SetHeight(SIZE.hostHeight)
  scroll:SetScrollChild(canvas.holder)
  canvas.sheet = Frame("Frame", NAME .. "Sheet", canvas.holder, level + 7)
  canvas.sheet:SetWidth(viewport)
  canvas.sheet:SetHeight(SIZE.hostHeight)
  canvas.sheet:SetPoint("TOPLEFT", canvas.holder, "TOPLEFT", 0, 0)
  canvas.bar = CreateScrollbar(panel, level + 8, SIZE.hostHeight - 40, 36, Scroll)
  canvas.bar:SetPoint("TOPRIGHT", panel, "TOPLEFT", SIZE.contentLeft + SIZE.contentWidth,
    -(top + 20))
  Wheel(scroll, 36, function(delta) Scroll(canvas.offset + delta) end)
  return canvas
end

local function BuildWindow()
  if window then return window end
  local panel = Frame("Frame", NAME, UIParent)
  panel:SetWidth(SIZE.width)
  panel:SetHeight(SIZE.height)
  -- As unrealUI's window; on the mobile client it must clear the HUD.
  panel:SetFrameStrata(lib.mobile and "FULLSCREEN_DIALOG" or "HIGH")
  panel:EnableMouse(true)
  local level = Number(panel, "GetFrameLevel") or 1
  window = { panel = panel, level = level }

  local screen = Number(UIParent, "GetHeight")
  if screen and screen > 100 and screen < SIZE.height + 20 then
    pcall(panel.SetScale, panel, (screen - 20) / SIZE.height)
  end
  PlacePanel(panel)
  BuildBackground(panel)
  BuildPlate(panel, level + 1)
  local rim = BuildRim(panel, level + 6)
  local title = Label(rim, "GameFontNormalLarge", COLOR.accent,
    lib.L("TITLE"), nil, "CENTER")
  title:SetPoint("CENTER", panel, "TOP", 0, -13)
  BuildHandle(panel, level + 7)
  BuildClose(panel, level + 9)

  -- Okay and Cancel both close: every option applies at once.
  local labels, i = { _G["CANCEL"] or "Cancel", _G["OKAY"] or "Okay" }
  for i = 1, 2 do
    local button = lib.CreateButton(panel, { name = NAME .. "Foot" .. i, text = labels[i],
      width = 96, height = 22, onClick = function() lib.Close() end })
    pcall(button.SetFrameLevel, button, level + 8)
    button:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -16 - (i - 1) * 98, 16)
  end

  local list = Frame("ScrollFrame", NAME .. "List", panel, level + 2)
  list:SetWidth(SIZE.listWidth)
  list:SetHeight(SIZE.boxHeight)
  list:SetPoint("TOPLEFT", panel, "TOPLEFT", SIZE.listLeft, -SIZE.boxTop)
  local listChild = Frame("Frame", nil, list, level + 2)
  listChild:SetWidth(SIZE.listWidth)
  listChild:SetHeight(SIZE.boxHeight)
  list:SetScrollChild(listChild)
  window.list = listChild
  window.ruler = Label(panel, "GameFontNormal", nil, "")
  window.ruler:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
  window.ruler:Hide()
  local function ScrollList(value)
    listOffset = value
    DrawList()
  end
  window.listBar = CreateScrollbar(panel, level + 4, SIZE.boxHeight - 40, 1, ScrollList)
  window.listBar:SetPoint("TOPRIGHT", panel, "TOPLEFT", SIZE.listLeft + SIZE.listWidth - 3,
    -(SIZE.boxTop + 20))
  Wheel(list, 3, function(delta) ScrollList(listOffset + delta) end)

  local over = Frame("Frame", nil, panel, level + 3)
  over:SetAllPoints(panel)
  over:EnableMouse(false)
  window.logo = over:CreateTexture(nil, "OVERLAY")
  window.logo:SetWidth(SIZE.pageLogo)
  window.logo:SetHeight(SIZE.pageLogo)
  window.logo:SetPoint("LEFT", panel, "TOPLEFT", SIZE.contentLeft + SIZE.titleInset,
    -(SIZE.boxTop + SIZE.contentHeader / 2))
  window.title = Label(over, "GameFontHighlight", COLOR.white, "")
  local rule = Piece(over, "ARTWORK", SHEET.options, { 1, 631, 147, 148 }, SIZE.contentWidth, 1)
  rule:SetPoint("TOPLEFT", panel, "TOPLEFT", SIZE.contentLeft, -(SIZE.boxTop + SIZE.contentHeader))

  window.parking = Frame("Frame", nil, UIParent)
  window.parking:SetWidth(1)
  window.parking:SetHeight(1)
  window.parking:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
  window.parking:Hide()
  window.canvas = BuildCanvas(panel, level)

  panel:SetScript("OnUpdate", function()
    if settle > 0 then
      settle = settle - 1
      Relayout()
    end
  end)
  -- Escape hides the panel through UISpecialFrames; the page follows.
  panel:SetScript("OnHide", function()
    lib.CloseMenu()
    if active then ShowWidgets(active, false) end
  end)
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAME) end
  panel:Hide()
  return window
end

-- Opening -----------------------------------------------------------------------------------

lib.IsShown = Shown

-- id: a page, a group, or nil for the page last shown.
function lib.Open(id)
  local first, page, i
  for i = 1, table.getn(groups) do first = first or lib.FindPage(groups[i].id) end
  if id then page = lib.FindPage(id) else page = lib.FindPage(lastId or "") or first end
  if not page then return false end
  local ok, err = pcall(BuildWindow)
  if not ok then
    ReportError(err)
    window = nil
    return false
  end
  window.panel:Show()
  RenderList()
  return lib.Select(page)
end

function lib.Close()
  if not Shown() then return false end
  window.panel:Hide()
  return true
end

-- The page being shown, as { page id, group id }.
function lib.ActivePage()
  if not active or not Shown() then return nil end
  return active.id, active.group.id
end

-- unrealUI's names for the calls above; Touch.lua answers them on the mobile client.
function lib.OpenSettingsPage(id)
  return lib.Open(id)
end

function lib.OpenSettings(keepOpen)
  if Shown() then return keepOpen and true or lib.Close() end
  return lib.Open()
end

function lib.CloseSettings() return lib.Close() end

function lib.RefreshSettingsPage(id)
  if id and lib.ActivePage() ~= id then return false end
  lib.Refresh()
  return true
end

-- A page that changed its own height.
function lib.RelayoutIntegratedSettings() settle = 2 end

-- The controls are already drawn as in unrealUI's window.
function lib.StyleGameSettingsWidgets() end
