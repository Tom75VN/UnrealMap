-- UnrealSettings, the settings window on the mobile client: unrealUI's touch settings
-- window (mobile/settingswindow.lua) with the Unreal addons as its categories. See
-- Widgets.lua.
--
--   Header:  the addon's logo in an emblem ring, title, addon and version, Close.
--   Left:    one tab per addon, gold when selected; the tabs scroll like the rows once
--            they no longer fit.
--   Content: a band with the addon's name and a line about it, or one button per page;
--            the rows, scrolled by dragging; a footer with the pending / reload notice
--            and large Cancel and Apply buttons.
--
-- Nothing clips on this client (map.worldmap_zoom_scaled_canvas_unclipped), so a row half
-- out of the list is covered instead: the header, the band and the footer are frames above
-- the rows, each drawn with the same fill and border art as what lies under it, cut to its
-- place by texture coords. They also take the taps on a covered part of a row.
--
-- Values are staged: a tap changes what the row shows, Apply writes them all, Cancel or
-- Close drops them (Close asks first when something is pending). After Apply the footer
-- asks for a reload when one is needed. A row's `immediate` value applies at once.
--
-- Rows, as in unrealUI (mobile/settingsdata.lua): kind = section, toggle, stepper, choice,
-- action, info, input or pager, with key, title, desc, get, set and what the kind needs.
--
-- Sizes are design units of a 941-high screen times one scale. The side insets keep
-- everything clear of notches and rounded corners.
local lib = UnrealSettings
if type(lib) ~= "table" or not lib.loading or not lib.TouchKit then return end
lib.loading = nil

local S = {
  Client = lib.TouchKit,
  NAME = "UnrealSettingsTouch",
  WHITE = "Interface\\Buttons\\WHITE8X8",
  MOBILE = lib.MEDIA .. "touch-",
  REFRESH_INTERVAL = 0.25,
  IDLE_REFRESH = 2,
  -- Frame levels over their parent: rows sit at content + 1..3.
  CHROME_RAISE = 30,
  BAND_RAISE = 10,
  -- Scrolling (seconds; design units, per second where a speed).
  TOUCH_GAP = 0.12,     -- no cursor move this long: the next move is a new touch
  RELEASE_GAP = 0.08,   -- no move this long during a drag: the finger left
  JUMP = 200,           -- one frame's move this far: a new touch, not a drag
  FRICTION = 5,         -- glide slows by e^-FRICTION per second
  FLING_MIN = 450,      -- slower releases stop dead
  FLING_MAX = 6000,
  GLIDE_STOP = 25,
  ARROW_SPEED = 1500,   -- an arrow tap glides about ARROW_SPEED / FRICTION
  TAP_GUARD = 0.25,     -- a tap this soon after a drag or glide only stops it
  built = false,
  buildFailed = false,
  shown = false,
  category = nil,     -- the group shown
  subpages = {},      -- category id -> the page picked in its band
  pending = {},       -- key -> { value = staged value }
  offsets = {},       -- category or page id -> scroll offset, design units
  offset = 0,
  maxOffset = 0,
  velocity = 0,
  -- The left menu's own scroll; the rows' is on S itself (same fields).
  navScroll = { offset = 0, maxOffset = 0, velocity = 0 },
}
lib.touch = S

S.ART = {
  emblem = S.MOBILE .. "emblem",
  diamond = S.MOBILE .. "diamond",
  divider = S.MOBILE .. "divider",
  line = S.MOBILE .. "line",
  -- The client's own page arrows (core/media.lua prevPage / nextPage).
  prevPage = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up",
  prevPageOff = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled",
  nextPage = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up",
  nextPageOff = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Disabled",
  toggleOn = S.MOBILE .. "toggle-on",
  toggleOff = S.MOBILE .. "toggle-off",
}

-- Header emblem.
S.EMBLEM = { canvas = { 256, 128 }, box = { 141, 112 }, centre = { 74, 54.5 }, logo = 86 }

-- Design units (941-high screen).
S.SPEC = {
  SAFE_SHARE = 0.03, SAFE_MIN = 18,
  NAME_X = 160, NAME_Y = 32, NAME_SIZE = 42,
  SUB_Y = 72, SUB_SIZE = 28, DIAMOND = 26, DIAMOND_GAP = 8,
  TOUCH = 104,
  NAV_TOP = 134, NAV_WIDTH = 300, NAV_MIN = 84, NAV_GAP = 12, NAV_BOTTOM = 30,
  NAV_ICON = 50, NAV_ICON_X = 22, NAV_TEXT_X = 88, NAV_TEXT_Y = -2, NAV_SIZE = 30,
  CONTENT_GAP = 18,
  PAD_X = 34, HEAD = 116, HEAD_TITLE_Y = 26, HEAD_TITLE_SIZE = 38, HEAD_SUB_Y = 72, HEAD_SUB_SIZE = 25,
  RULE = 16,
  FOOT = 140, BUTTON_HEIGHT = 104, BUTTON_WIDTH = 300, BUTTON_GAP = 22, BUTTON_BOTTOM = 18,
  BUTTON_SIZE = 32, NOTICE_SIZE = 25,
  LIST_TOP_GAP = 10, LIST_BOTTOM_GAP = 10, SCROLL_GAP = 18, SCROLL_RIGHT = 14,
  SECTION = 74, SECTION_SIZE = 30, SECTION_RULE = 14,
  ROW_PAD_Y = 22, ROW_TEXT_X = 46, ROW_GAP = 8, TEXT_GAP = 8,
  TITLE_SIZE = 31, DESC_SIZE = 25, MARK = 22, MARK_X = 14,
  SWITCH_WIDTH = 124, SWITCH_HEIGHT = 62, STATE_SIZE = 26, CONTROL_GAP = 28,
  ACTION_WIDTH = 230, ACTION_HEIGHT = 88, ACTION_SIZE = 29,
  SEGMENT = 100, SEGMENT_GAP = 12, SEGMENT_SIZE = 28, SEGMENT_ICON = 40,
  -- Steppers (numbers): [-] value [+].
  STEP_BUTTON = 96, STEP_HEIGHT = 88, STEP_VALUE = 150, STEP_SIZE = 40, STEP_VALUE_SIZE = 31,
  -- The page buttons in the category band; tab labels shrink to TAB_MIN_SIZE
  -- before they are cut.
  PAGE_WIDTH = 300, PAGE_HEIGHT = 84, PAGE_GAP = 12, PAGE_TITLE_GAP = 30, PAGE_SIZE = 28,
  TAB_MIN_SIZE = 22,
  -- Pagination: an arrow, a fixed slot for the page text, an arrow.
  PAGER_ARROW = 104, PAGER_TEXT = 340, PAGER_GAP = 16,
  -- Text fields (search) and the state text of info rows.
  INPUT_WIDTH = 560, INPUT_HEIGHT = 80, INFO_WIDTH = 260, INFO_SIZE = 28,
  -- The question box (S:Ask): footer-sized buttons under the wrapped text.
  CONFIRM_WIDTH = 900, CONFIRM_PAD = 48, CONFIRM_TEXT_SIZE = 34,
  CONFIRM_GAP = 30, CONFIRM_DIM = 0.6,
}

S.COLOR = {
  gold = { 0.98, 0.78, 0.36 },
  title = { 0.96, 0.92, 0.84 },
  desc = { 0.68, 0.64, 0.56 },
  heading = { 0.95, 0.74, 0.36 },
  stripe = { 1, 1, 1, 0.035 },
  pressed = { 1, 0.82, 0.30, 0.14 },
  line = { 1, 1, 1, 0.45 },
  off = { 0.45, 0.43, 0.40 },
  danger = { 1, 0.48, 0.38 },
  dim = { 1, 1, 1, 0.45 },
}

S.ACCENT = "|cfff5ae0a"

-- Helpers -------------------------------------------------------------------------

S.L = lib.L

-- fn's own failure is reported, never raised into a handler.
function S.Try(fn, a, b)
  local ok, err = pcall(fn, a, b)
  if not ok then lib.ReportError(err) end
  return ok
end

function S.S(value)
  return value * (S.s or 1)
end

function S.At(object, x, y, width, height, owner)
  if not object then return end
  S.Client.Place(object, "TOPLEFT", owner or S.root, "TOPLEFT", S.S(x), -S.S(y))
  if width or height then
    S.Client.SetObjectSize(object, width and S.S(width) or nil, height and S.S(height) or nil)
  end
end

function S.Pin(object, point, relative, relativePoint, x, y)
  if object and relative then
    S.Client.Place(object, point, relative, relativePoint, S.S(x or 0), S.S(y or 0))
  end
end

function S.Cover(object, target)
  if not object or not target then return end
  S.Client.Place(object, "TOPLEFT", target, "TOPLEFT", 0, 0)
  S.Client.Place(object, "BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0, true)
end

function S.Label(owner, template)
  return S.Client.AddLabel(owner, template or "GameFontHighlight")
end

-- One line, cut with "..." past `limit`.
function S.Fit(label, text, size, limit, color)
  if not label then return 0 end
  S.Client.SizeLabel(label, S.S(size))
  local width = S.Client.FitLabel(label, text, S.S(math.max(limit, 10)))
  if color then S.Client.SetColor(label, color) end
  return width / (S.s or 1)
end

-- S.Fit, in smaller sizes down to `smallest` before the text is cut.
function S.FitShrink(label, text, size, smallest, limit, color)
  if not label then return 0 end
  while true do
    local width = S.Fit(label, text, size, limit, color)
    local ok, shown = pcall(label.GetText, label)
    if not ok or shown == text or size <= smallest then return width end
    size = size - 2
  end
end

-- Wrapped at `width`; returns the height in design units.
function S.Wrap(label, text, size, width, color)
  if not label then return 0 end
  S.Client.SizeLabel(label, S.S(size))
  if color then S.Client.SetColor(label, color) end
  local height = S.Client.WrapLabel(label, text or "", S.S(math.max(width, 10)))
  return height / (S.s or 1)
end

function S.Texture(owner, layer, path)
  if not owner then return nil end
  local ok, texture = pcall(owner.CreateTexture, owner, nil, layer or "ARTWORK")
  if not ok or not texture then return nil end
  if path then pcall(texture.SetTexture, texture, path) end
  return texture
end

function S.Show(object, shown)
  if shown then S.Client.ShowObject(object) else S.Client.HideObject(object) end
end

function S.Button(name, parent)
  return S.Client.CreateButton(S.NAME .. name, parent, nil, function(button)
    S:OnTap(button)
  end)
end

function S:FacedButton(name, parent, family)
  local button = S.Button(name, parent)
  if button then
    button.slices = self.Client.BuildSlices(button, "BORDER", family)
    button.label = S.Label(button, "GameFontNormal")
    if button.label then pcall(button.label.SetJustifyH, button.label, "CENTER") end
  end
  return button
end

function S.Tint(slices, alpha)
  if not slices then return end
  local color = { 1, 1, 1, alpha }
  S.Client.SetColor(slices.L, color)
  S.Client.SetColor(slices.M, color)
  S.Client.SetColor(slices.R, color)
end

function S.ShowSlices(slices, shown)
  if not slices then return end
  S.Show(slices.L, shown)
  S.Show(slices.M, shown)
  S.Show(slices.R, shown)
end

-- Pressed feedback: a tap's press and release arrive together, so the shade
-- is held a moment after the click (mobile-client.md "Touch input").
function S.Press(button)
  if not button or not button.shade then return end
  S.Show(button.shade, true)
  button.pressedAt = S.Client.Now() or 0
end

-- Categories ---------------------------------------------------------------------------

-- A group with desktop pages only: a row that opens each of them.
function S.Linked(group)
  return { Items = function()
    local items, i = {}
    for i = 1, table.getn(group.pages) do
      local page = group.pages[i]
      items[i] = { kind = "action", title = page.label, button = S.L("OPEN"), run = function()
        S:Leave(function()
          S:Close()
          lib.Open(page.id)
        end)
      end }
    end
    return items
  end }
end

-- One category per group, in list order, named and pictured as in the desktop window.
function lib.TouchCategories()
  local list, i = {}
  for i = 1, table.getn(lib.groups) do
    local group, category = lib.groups[i], nil
    local provider = lib.touchProviders[group.id]
    if provider then
      local ok, made = pcall(provider)
      if ok and type(made) == "table" then category = made else lib.ReportError(made) end
    end
    if not category and table.getn(group.pages) > 0 then category = S.Linked(group) end
    if category then
      category.id, category.label = group.id, group.label
      category.icon = category.icon or group.icon
      table.insert(list, category)
    end
  end
  return list
end

-- The category of a group's id or a page's, and that page's id when it has rows here.
function lib.TouchFind(id)
  local categories = lib.TouchCategories()
  local page, i, j = lib.pages[id]
  for i = 1, table.getn(categories) do
    local category = categories[i]
    for j = 1, table.getn(category.pages or {}) do
      if category.pages[j].id == id then return category, id end
    end
    if category.id == id or page and page.group.id == category.id then return category end
  end
  return nil
end

-- Staged values ---------------------------------------------------------------------

function S:Value(item)
  local staged = item.key and self.pending[item.key]
  if staged then return staged.value end
  if not item.get then return nil end
  local ok, value = pcall(item.get)
  if ok then return value end
  return nil
end

function S:Stage(item, value)
  if item.immediate then
    S.Try(item.set, value)
    return
  end
  if not item.key then return end
  local ok, current = pcall(item.get)
  if ok and current == value then
    self.pending[item.key] = nil
  else
    self.pending[item.key] = { value = value, reload = item.reload }
  end
end

-- Whether a row takes taps: `needs` follows another row's staged value.
function S:Enabled(item)
  if item.enabled == false then return false end
  if item.needs then return self:Value(item.needs) and true or false end
  return true
end

function S:PendingCount()
  local count, reload = 0, false
  local key, staged
  for key, staged in pairs(self.pending) do
    count = count + 1
    if staged.reload then reload = true end
  end
  return count, reload
end

-- Every staged value, written through its own row's set().
function S:Apply()
  local byKey = {}
  local categories = lib.TouchCategories()
  local n, p, i
  for n = 1, table.getn(categories) do
    local sources = categories[n].pages or { categories[n] }
    for p = 1, table.getn(sources) do
      local source = sources[p]
      if source.Items and not source.live then
        local ok, items = pcall(source.Items)
        if ok and type(items) == "table" then
          for i = 1, table.getn(items) do
            local item = items[i]
            if item.key and item.set and not byKey[item.key] then byKey[item.key] = item end
          end
        end
      end
    end
  end
  local key, staged
  for key, staged in pairs(self.pending) do
    local item = byKey[key]
    if item and S.Try(item.set, staged.value) and item.reload then self.reloadNeeded = true end
  end
  self.pending = {}
end

function S:Reload()
  local reload = _G["ReloadUI"]
  if type(reload) == "function" and pcall(reload) then return end
  self.reloadBlocked = true
end

-- Leaving with staged values asks first; `run` goes on after the answer.
function S:Leave(run)
  local count = self:PendingCount()
  if count == 0 then
    self.pending = {}
    run()
    return
  end
  S:Ask({
    text = S.L("DISCARD_ASK"),
    accept = S.L("DISCARD"),
    onAccept = function()
      S.pending = {}
      run()
    end,
  })
end

function S:RunAction(item)
  if not item or type(item.run) ~= "function" or item.enabled == false then return end
  S.Try(item.run)
  self.dirty = true
  if self.shown then S.Try(self.Refresh, self) end
end

-- Question box ------------------------------------------------------------------------

-- A dimmed cover over the whole window and a framed box with the question,
-- Cancel and the answer. ask = { text, accept, onAccept }.
function S:Ask(ask)
  if not self.built or not self:BuildConfirm() then
    ask.onAccept()
    return
  end
  self.asking = ask
  self.touch, self.velocity, self.navScroll.velocity = nil, 0, 0
  self:ClearFocus()
  S.Try(self.DrawConfirm, self)
end

-- Built the first time a question is asked.
function S:BuildConfirm()
  if self.confirm ~= nil then return self.confirm end
  local Client = self.Client
  self.confirm = false
  local cover = Client.CreatePanel(S.NAME .. "Confirm", self.root, S.CHROME_RAISE + 20)
  if not cover then return false end
  -- Takes every tap outside the box, so nothing under it reacts.
  pcall(cover.EnableMouse, cover, true)
  local box = Client.CreatePanel(S.NAME .. "ConfirmBox", cover, 2)
  if not box then return false end
  pcall(box.EnableMouse, box, true)
  local c = { cover = cover, box = box }
  c.dim = S.Texture(cover, "BACKGROUND", S.WHITE)
  Client.SetColor(c.dim, { 0, 0, 0, S.SPEC.CONFIRM_DIM })
  S.Cover(c.dim, cover)
  c.frame = Client.BuildFrameArt(box, "BORDER", "List_Tile")
  c.text = S.Label(box, "GameFontNormalLarge")
  if c.text then pcall(c.text.SetJustifyH, c.text, "CENTER") end
  c.rule = S.Texture(box, "ARTWORK", S.ART.divider)
  c.cancel = self:FacedButton("ConfirmCancel", box, "Button_Dark")
  c.accept = self:FacedButton("ConfirmAccept", box, "Button_Dark")
  if not c.cancel or not c.accept then return false end
  c.cancel.usAction, c.cancel.usSubject = "confirm", "cancel"
  c.accept.usAction, c.accept.usSubject = "confirm", "accept"
  S.Show(cover, false)
  self.confirm = c
  return c
end

-- Lays the box out for the current question, centred; hides it when none.
function S:DrawConfirm()
  local c, ask = self.confirm, self.asking
  if not c then return end
  if not ask or not self.shown then
    S.Show(c.cover, false)
    return
  end
  local spec, journal = S.SPEC, self.Client.SPEC
  local W, H = self.W, self.H
  local width = math.min(spec.CONFIRM_WIDTH, W - (self.safe or spec.SAFE_MIN) * 2)
  local pad = spec.CONFIRM_PAD
  local inner = width - pad * 2
  local text = S.Wrap(c.text, ask.text or "", spec.CONFIRM_TEXT_SIZE, inner, S.COLOR.title)
  local ruleY = pad + text + spec.CONFIRM_GAP
  local buttonY = ruleY + spec.RULE + spec.CONFIRM_GAP
  local height = buttonY + spec.BUTTON_HEIGHT + pad

  S.At(c.cover, 0, 0, W, H)
  S.At(c.box, (W - width) / 2, math.max(0, (H - height) / 2), width, height, c.cover)
  self.Client.LayFrameArt(c.frame, c.box, S.S(journal.FRAME_UNIT))
  S.Pin(c.text, "TOP", c.box, "TOP", 0, -pad)
  S.At(c.rule, pad - 10, ruleY, inner + 20, spec.RULE, c.box)

  local each = math.min(spec.BUTTON_WIDTH, (inner - spec.BUTTON_GAP) / 2)
  local left = (width - each * 2 - spec.BUTTON_GAP) / 2
  local buttons = {
    { c.cancel, left, S.L("CANCEL"), journal.COLOR.tabSelected },
    -- Dropping changes: the dark face with red text.
    { c.accept, left + each + spec.BUTTON_GAP, ask.accept, S.COLOR.danger },
  }
  local n
  for n = 1, 2 do
    local button, x, label, color = buttons[n][1], buttons[n][2], buttons[n][3], buttons[n][4]
    S.At(button, x, buttonY, each, spec.BUTTON_HEIGHT, c.box)
    self.Client.PlaceSlices(button.slices, button, S.S(spec.BUTTON_HEIGHT))
    S.Fit(button.label, label, spec.BUTTON_SIZE, each - 40, color)
    S.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
    self.Client.ShowObject(button)
  end
  S.Show(c.cover, true)
end

-- A tap on the box's buttons: closes it, and runs the answer on accept.
function S:Answer(choice)
  local ask = self.asking
  self.asking = nil
  self:DrawConfirm()
  if ask and choice == "accept" then S.Try(ask.onAccept) end
end

-- Build ------------------------------------------------------------------------------

function S:Build()
  local Client = self.Client
  local root = Client.CreateRoot(S.NAME)
  if not root then return false end
  self.root = root
  local art = Client.AddArt

  self.fill = art(root, "BACKGROUND", "List_Tile")
  S.Cover(self.fill, root)

  -- The window header and outer border, above the rows (S.CHROME_RAISE).
  local chrome = Client.CreatePanel(S.NAME .. "Chrome", root, S.CHROME_RAISE)
  if not chrome then return false end
  self.chrome = chrome
  pcall(chrome.EnableMouse, chrome, true)
  self.chromeFill = art(chrome, "BACKGROUND", "List_Tile")
  self.outer = Client.BuildFrameArt(chrome, "BORDER")
  self.header = art(chrome, "ARTWORK", "Header_Background")

  local e = S.EMBLEM
  self.emblem = S.Texture(chrome, "OVERLAY", S.ART.emblem)
  if self.emblem then
    pcall(self.emblem.SetTexCoord, self.emblem, 0, e.box[1] / e.canvas[1], 0, e.box[2] / e.canvas[2])
  end
  local logoHolder = Client.CreatePanel(S.NAME .. "Logo", chrome, 2)
  self.logo = S.Texture(logoHolder or chrome, "ARTWORK")
  self.title = S.Label(chrome, "GameFontNormalLarge")
  self.diamond = S.Texture(chrome, "OVERLAY", S.ART.diamond)
  self.subtitle = S.Label(chrome)
  self.close = S.Button("Close", chrome)
  if self.close then
    self.close.usAction = "close"
    self.close.art = art(self.close, "ARTWORK", "Close")
    S.Cover(self.close.art, self.close)
  end

  -- The left menu: its touch area (size only, no mouse), and the covers
  -- a tab scrolls under at the top and bottom.
  self.tabs = {}
  self.navArea = Client.CreatePanel(S.NAME .. "NavArea", root, 0)
  self.navTop = self:BuildNavCover("NavTop")
  self.navBottom = self:BuildNavCover("NavBottom")
  if not self.navTop or not self.navBottom then return false end

  local content = Client.CreatePanel(S.NAME .. "Content", root, 1)
  if not content then return false end
  self.content = content
  self.contentFrame = Client.BuildFrameArt(content, "BORDER", "List_Tile")

  -- The rows' touch area: size only, no mouse.
  self.area = Client.CreatePanel(S.NAME .. "Area", content, 0)
  self.rows = {}
  self.bar = self:BuildScrollbar(content)

  -- Category band (top) and footer (bottom), above the rows.
  local head = self:BuildBand("Head", { "BL", "BR", "B" })
  local foot = self:BuildBand("Foot", { "TL", "TR", "T" })
  if not head or not foot then return false end
  self.head, self.foot = head, foot

  self.pageTabs = {}
  self.headTitle = S.Label(head, "GameFontNormalLarge")
  self.headSub = S.Label(head)
  self.headRule = S.Texture(head, "ARTWORK", S.ART.divider)

  self.footRule = S.Texture(foot, "ARTWORK", S.ART.divider)
  self.notice = S.Label(foot)
  self.cancel = self:FacedButton("Cancel", foot, "Button_Dark")
  if self.cancel then self.cancel.usAction = "cancel" end
  self.apply = self:FacedButton("Apply", foot, "Button_Gold")
  if self.apply then
    self.apply.usAction = "apply"
    -- Dark text on the gold face: no shadow (user request).
    Client.ClearLabelShadow(self.apply.label)
  end
  return true
end

-- A cover over the content's top or bottom: a copy of the root fill for the
-- strip between the content and the screen edge, a copy of the content fill,
-- and the content border's top or bottom half (`hidden` pieces left out).
function S:BuildBand(name, hidden)
  local Client = self.Client
  local band = Client.CreatePanel(S.NAME .. name, self.content, S.BAND_RAISE)
  if not band then return nil end
  pcall(band.EnableMouse, band, true)
  band.strip = Client.AddArt(band, "BACKGROUND", "List_Tile")
  band.fill = Client.AddArt(band, "BACKGROUND", "List_Tile")
  band.target = Client.CreatePanel(S.NAME .. name .. "Edge", band, 0)
  band.border = S.Client.border.Build(band, "BORDER")
  local n
  for n = 1, table.getn(hidden) do
    S.Show(band.border[hidden[n]], false)
  end
  return band
end

-- A copy of the root fill above the menu's tabs.
function S:BuildNavCover(name)
  local cover = self.Client.CreatePanel(S.NAME .. name, self.root, S.BAND_RAISE)
  if not cover then return nil end
  pcall(cover.EnableMouse, cover, true)
  cover.fill = self.Client.AddArt(cover, "BACKGROUND", "List_Tile")
  S.Show(cover, false)
  return cover
end

-- `texture` shows the part fx1..fx2 x fy1..fy2 (0..1) of `piece`'s art.
function S.Crop(texture, piece, fx1, fx2, fy1, fy2)
  if not texture then return end
  local c = S.Client.GetCoords(piece)
  pcall(texture.SetTexCoord, texture,
    c[1] + (c[2] - c[1]) * fx1, c[1] + (c[2] - c[1]) * fx2,
    c[3] + (c[4] - c[3]) * fy1, c[3] + (c[4] - c[3]) * fy2)
end

function S:BuildScrollbar(owner)
  local art = self.Client.AddArt
  local bar = {
    trackTop = art(owner, "BORDER", "Scroll_TrackTop"),
    track = art(owner, "BORDER", "Scroll_TrackMiddle"),
    trackBottom = art(owner, "BORDER", "Scroll_TrackBottom"),
    thumbTop = art(owner, "ARTWORK", "Scroll_ThumbTop"),
    thumb = art(owner, "ARTWORK", "Scroll_ThumbMiddle"),
    thumbBottom = art(owner, "OVERLAY", "Scroll_ThumbBottom"),
  }
  local steps = { "Up", "Down" }
  local n
  for n = 1, 2 do
    local button = S.Button("Scroll" .. steps[n], owner)
    if button then
      button.usAction = "scroll"
      button.usSubject = n == 1 and -1 or 1
      button.art = art(button, "ARTWORK", "Scroll_" .. steps[n])
      S.Pin(button.art, "CENTER", button, "CENTER", 0, 0)
    end
    bar[string.lower(steps[n])] = button
  end
  return bar
end

function S:Tab(n)
  if self.tabs[n] then return self.tabs[n] end
  local tab = self:FacedButton("Tab" .. n, self.root, "Tab_Normal")
  if not tab then return nil end
  tab.usAction = "tab"
  if tab.label then pcall(tab.label.SetJustifyH, tab.label, "LEFT") end
  tab.icon = S.Texture(tab, "OVERLAY")
  self.tabs[n] = tab
  return tab
end

-- One pooled row frame draws any kind of row; its parts show as needed.
function S:Row(n)
  if self.rows[n] then return self.rows[n] end
  local row = S.Button("Row" .. n, self.content)
  if not row then return nil end
  row.usAction = "row"
  row.stripe = S.Texture(row, "BACKGROUND", S.WHITE)
  self.Client.SetColor(row.stripe, S.COLOR.stripe)
  S.Cover(row.stripe, row)
  row.shade = S.Texture(row, "BACKGROUND", S.WHITE)
  self.Client.SetColor(row.shade, S.COLOR.pressed)
  S.Cover(row.shade, row)
  S.Show(row.shade, false)
  row.line = S.Texture(row, "ARTWORK", S.ART.line)
  row.rule = S.Texture(row, "ARTWORK", S.ART.divider)
  row.mark = S.Texture(row, "OVERLAY", S.ART.diamond)
  row.title = S.Label(row, "GameFontNormal")
  row.desc = S.Label(row)
  row.switch = S.Texture(row, "ARTWORK")
  row.state = S.Label(row, "GameFontNormal")
  if row.state then
    pcall(row.state.SetJustifyH, row.state, "CENTER")
    -- Text on the switch face: no shadow (user request).
    self.Client.ClearLabelShadow(row.state)
  end
  row.action = self:FacedButton("Row" .. n .. "Action", row, "Button_Dark")
  if row.action then row.action.usAction = "action" end
  row.minus = self:FacedButton("Row" .. n .. "Minus", row, "Button_Dark")
  if row.minus then row.minus.usAction, row.minus.usStep = "step", -1 end
  row.plus = self:FacedButton("Row" .. n .. "Plus", row, "Button_Dark")
  if row.plus then row.plus.usAction, row.plus.usStep = "step", 1 end
  row.value = S.Label(row, "GameFontNormal")
  if row.value then pcall(row.value.SetJustifyH, row.value, "CENTER") end
  row.choices = {}
  row.index = n
  self.rows[n] = row
  return row
end

function S:Choice(row, n)
  if row.choices[n] then return row.choices[n] end
  local family = "Row_Normal"
  local choice = self:FacedButton(row:GetName() .. "Choice" .. n, row, family)
  if not choice then return nil end
  choice.usAction = "choose"
  choice.icon = S.Texture(choice, "OVERLAY")
  row.choices[n] = choice
  return choice
end

-- Text fields ------------------------------------------------------------------------

-- Built on the first row that needs one and kept with that row.
function S:BuildInput(row)
  if row.input ~= nil then return row.input end
  local Client = self.Client
  local holder = Client.CreatePanel(S.NAME .. "Input" .. row.index, row, 1)
  if not holder then
    row.input = false
    return false
  end
  local input = {
    holder = holder,
    slices = Client.BuildSlices(holder, "BORDER", "Field"),
    glass = Client.AddArt(holder, "ARTWORK", "Field_Glass"),
    hint = S.Label(holder),
    box = Client.CreateSearchBox(holder, S.NAME .. "InputBox" .. row.index),
    text = "",
  }
  row.input = input
  return input
end

-- The field at the row's right edge; `height` nil hides it.
function S:DrawInput(row, item, value, height)
  if height == nil then
    local old = row.input
    if old and old.shown then
      old.shown = false
      self.Client.ResetSearch(old.box)
      old.key, old.text = nil, ""
      S.Show(old.holder, false)
    end
    return
  end
  local input = self:BuildInput(row)
  if not input or not input.box then return end
  local spec, journal = S.SPEC, self.Client.SPEC
  local width, field = spec.INPUT_WIDTH, spec.INPUT_HEIGHT
  input.shown = true
  S.At(input.holder, self.rowWidth - spec.PAD_X / 2 - width, (height - field) / 2, width, field, row)
  self.Client.PlaceSlices(input.slices, input.holder, S.S(field))
  S.Pin(input.glass, "LEFT", input.holder, "LEFT", journal.FIELD_GLASS_X, 0)
  self.Client.SetObjectSize(input.glass, S.S(journal.FIELD_GLASS), S.S(journal.FIELD_GLASS))
  S.Pin(input.hint, "LEFT", input.holder, "LEFT", journal.FIELD_TEXT_X + 2, 0)
  local top = self.Client.GetSearchTop(field, journal.SEARCH_TEXT_SIZE)
  S.Pin(input.box, "BOTTOMLEFT", input.holder, "BOTTOMLEFT", journal.FIELD_TEXT_X, 0)
  self.Client.SetObjectSize(input.box, S.S(width - journal.FIELD_TEXT_X - 16), S.S(field - top))
  self.Client.SizeSearchBox(input.box, S.S(journal.SEARCH_TEXT_SIZE))
  -- Text set from outside (a picked suggestion, another row's field).
  value = type(value) == "string" and value or ""
  if input.key ~= item.key or input.text ~= value then
    input.key, input.text = item.key, value
    pcall(input.box.SetText, input.box, value)
  end
  S.Fit(input.hint, item.hint or "", journal.SEARCH_TEXT_SIZE, width - journal.FIELD_TEXT_X - 24, S.COLOR.desc)
  S.Show(input.hint, input.text == "")
  S.Show(input.holder, true)
end

-- Typed text is polled: a scripted EditBox is unsafe on this client
-- (widgets.editbox_focus_crash).
function S:PollInputs()
  local n
  for n = 1, (self.count or 0) do
    local row = self.rows[n]
    local input = row and row.input
    if input and input.shown and row.usSubject and row.usSubject.set then
      local text = self.Client.GetSearchText(input.box)
      if text ~= input.text then
        input.text = text
        S.Show(input.hint, text == "")
        S.Try(row.usSubject.set, text)
        self.dirty = true
      end
    end
  end
end

-- Any other tap leaves the text field.
function S:ClearFocus()
  local n
  for n = 1, table.getn(self.rows or {}) do
    local input = self.rows[n].input
    if input and input.box then pcall(input.box.ClearFocus, input.box) end
  end
end

-- Pagination -------------------------------------------------------------------------

function S:PagerArrow(row, field, suffix, step)
  if row[field] then return row[field] end
  local button = S.Button("Row" .. row.index .. suffix, row)
  if not button then return nil end
  button.usAction, button.usStep = "step", step
  button.art = S.Texture(button, "ARTWORK")
  S.Cover(button.art, button)
  row[field] = button
  return button
end

-- [<] page text [>] centred in the row; `height` nil hides the arrows.
function S:DrawPager(row, item, value, height)
  local spec = S.SPEC
  if not height then
    if row.pagePrev then S.Show(row.pagePrev, false) end
    if row.pageNext then S.Show(row.pageNext, false) end
    return
  end
  local page = S.StepDisplay(item, value)
  S.Fit(row.title, item.title or "", spec.TITLE_SIZE, spec.PAGER_TEXT, S.COLOR.title)
  S.Pin(row.title, "CENTER", row, "CENTER", 0, 0)
  local centre = self.rowWidth / 2
  local reach = spec.PAGER_TEXT / 2 + spec.PAGER_GAP
  local arrows = {
    { self:PagerArrow(row, "pagePrev", "Prev", -1), centre - reach - spec.PAGER_ARROW,
      not item.min or page > item.min, S.ART.prevPage, S.ART.prevPageOff },
    { self:PagerArrow(row, "pageNext", "Next", 1), centre + reach,
      not item.max or page < item.max, S.ART.nextPage, S.ART.nextPageOff },
  }
  local n
  for n = 1, 2 do
    local button, x, enabled = arrows[n][1], arrows[n][2], arrows[n][3]
    if button then
      button.usSubject = item
      button.usDisabled = not enabled
      S.At(button, x, (height - spec.PAGER_ARROW) / 2, spec.PAGER_ARROW, spec.PAGER_ARROW, row)
      if button.art then pcall(button.art.SetTexture, button.art, enabled and arrows[n][4] or arrows[n][5]) end
      S.Show(button, true)
    end
  end
end

-- Layout -----------------------------------------------------------------------------

function S:Layout()
  local spec, journal = S.SPEC, self.Client.SPEC
  local W, H = self.W, self.H
  local root = self.root
  local unit = S.S(journal.FRAME_UNIT)
  self.Client.LayFrameArt(self.outer, root, unit)
  self.safe = math.max(spec.SAFE_MIN, W * spec.SAFE_SHARE)
  local safe = self.safe
  -- Header: emblem at the left edge, Close at the right edge, as every
  -- journal window; the inset only keeps the tabs and content clear.

  S.At(self.chrome, 0, 0, W, journal.HEADER_HEIGHT)
  S.At(self.chromeFill, 0, 0, W, journal.HEADER_HEIGHT)
  S.Crop(self.chromeFill, "List_Tile", 0, 1, 0, journal.HEADER_HEIGHT / H)
  S.At(self.header, 0, 0, W, journal.HEADER_HEIGHT)
  local e = S.EMBLEM
  S.At(self.emblem, journal.EMBLEM_X, journal.EMBLEM_Y, e.box[1], e.box[2])
  S.At(self.logo, journal.EMBLEM_X + e.centre[1] - e.logo / 2,
    journal.EMBLEM_Y + e.centre[2] - e.logo / 2, e.logo, e.logo)
  S.Pin(self.title, "LEFT", root, "TOPLEFT", spec.NAME_X, -spec.NAME_Y)
  S.At(self.diamond, spec.NAME_X, spec.SUB_Y - spec.DIAMOND / 2, spec.DIAMOND, spec.DIAMOND)
  S.Pin(self.subtitle, "LEFT", root, "TOPLEFT", spec.NAME_X + spec.DIAMOND + spec.DIAMOND_GAP, -spec.SUB_Y)
  S.At(self.close, W - journal.CLOSE_RIGHT - journal.CLOSE_WIDTH, journal.CLOSE_TOP,
    journal.CLOSE_WIDTH, journal.CLOSE_HEIGHT)

  self.navX = safe
  local contentX = safe + spec.NAV_WIDTH + spec.CONTENT_GAP
  local contentWidth = W - safe - contentX
  local contentHeight = H - journal.PANEL_TOP - journal.PANEL_BOTTOM
  self.contentWidth, self.contentHeight = contentWidth, contentHeight
  S.At(self.content, contentX, journal.PANEL_TOP, contentWidth, contentHeight)
  self.Client.LayFrameArt(self.contentFrame, self.content, unit)

  -- The menu scrolls between the content panel's top and bottom.
  S.At(self.navArea, self.navX, journal.PANEL_TOP, spec.NAV_WIDTH, contentHeight)
  S.At(self.navTop, 0, journal.HEADER_HEIGHT, contentX, journal.PANEL_TOP - journal.HEADER_HEIGHT)
  S.Cover(self.navTop.fill, self.navTop)
  S.Crop(self.navTop.fill, "List_Tile", 0, contentX / W, journal.HEADER_HEIGHT / H, journal.PANEL_TOP / H)
  S.At(self.navBottom, 0, H - journal.PANEL_BOTTOM, contentX, journal.PANEL_BOTTOM)
  S.Cover(self.navBottom.fill, self.navBottom)
  S.Crop(self.navBottom.fill, "List_Tile", 0, contentX / W, 1 - journal.PANEL_BOTTOM / H, 1)

  self.listTop = spec.HEAD + spec.LIST_TOP_GAP
  self.listBottom = contentHeight - spec.FOOT - spec.LIST_BOTTOM_GAP
  self.scrollX = contentWidth - spec.SCROLL_RIGHT - journal.SCROLL_WIDTH
  self.rowX = spec.PAD_X
  self.rowWidth = self.scrollX - spec.SCROLL_GAP - spec.PAD_X
  S.At(self.area, self.rowX, self.listTop, self.rowWidth, self.listBottom - self.listTop, self.content)

  -- Covers: what lies under each, cut to its place (S.BuildBand).
  local inset = S.Client.border.FILL_INSET * journal.FRAME_UNIT
  local fillHeight = contentHeight - inset * 2
  local corner = S.Client.border.PIECES.TL[3] * journal.FRAME_UNIT
  local gapTop = journal.PANEL_TOP - journal.HEADER_HEIGHT
  local fx1, fx2 = contentX / W, (contentX + contentWidth) / W
  local head, foot = self.head, self.foot

  S.At(head, 0, -gapTop, contentWidth, gapTop + self.listTop, self.content)
  S.At(head.strip, 0, -gapTop, contentWidth, gapTop, self.content)
  S.Crop(head.strip, "List_Tile", fx1, fx2, journal.HEADER_HEIGHT / H, journal.PANEL_TOP / H)
  S.At(head.fill, inset, inset, contentWidth - inset * 2, self.listTop - inset, self.content)
  S.Crop(head.fill, "List_Tile", 0, 1, 0, (self.listTop - inset) / fillHeight)
  -- The border laid on the band's own frame, its bottom corners just
  -- under the band, so its side edges end at the list's top.
  S.At(head.target, 0, 0, contentWidth, self.listTop + corner, self.content)
  S.Client.border.Lay(head.border, head.target, unit)

  local gapBottom = journal.PANEL_BOTTOM
  S.At(foot, 0, self.listBottom, contentWidth, contentHeight - self.listBottom + gapBottom, self.content)
  S.At(foot.strip, 0, contentHeight, contentWidth, gapBottom, self.content)
  S.Crop(foot.strip, "List_Tile", fx1, fx2, (journal.PANEL_TOP + contentHeight) / H, 1)
  S.At(foot.fill, inset, self.listBottom, contentWidth - inset * 2,
    contentHeight - inset - self.listBottom, self.content)
  S.Crop(foot.fill, "List_Tile", 0, 1, (self.listBottom - inset) / fillHeight, 1)
  S.At(foot.target, 0, self.listBottom - corner, contentWidth,
    contentHeight - self.listBottom + corner, self.content)
  S.Client.border.Lay(foot.border, foot.target, unit)
end

function S:UpdateScale()
  local s, W, H = self.Client.GetScale()
  if not s then
    s, W, H = self.s or 1, self.W or 1672, self.H or self.Client.SPEC.DESIGN_HEIGHT
  end
  if self.s and math.abs(s - self.s) < 0.0001 and math.abs(W - self.W) < 0.5
      and math.abs(H - (self.H or 0)) < 0.5 then
    return false
  end
  self.s, self.W, self.H = s, W, H
  self:Layout()
  return true
end

-- Drawing: header and tabs ---------------------------------------------------------------

function S:DrawHeader(category)
  local spec = S.SPEC
  local version = lib.VersionOf(category.id)
  S.Fit(self.title, S.L("TITLE"), spec.NAME_SIZE, 620, S.COLOR.gold)
  if self.logo and category.icon then pcall(self.logo.SetTexture, self.logo, category.icon) end
  S.Show(self.logo, category.icon ~= nil)
  S.Fit(self.subtitle, version and S.L("SUBTITLE", category.label, version) or category.label, spec.SUB_SIZE,
    self.W - spec.NAME_X - self.safe * 2 - 360, S.COLOR.title)
end

function S:DrawTabs(categories)
  local spec, color = S.SPEC, self.Client.SPEC.COLOR
  local count = table.getn(categories)
  local room = self.H - spec.NAV_TOP - spec.NAV_BOTTOM
  local height = math.floor((room - (count - 1) * spec.NAV_GAP) / math.max(count, 1))
  height = math.max(spec.NAV_MIN, math.min(spec.TOUCH, height))
  local n
  for n = 1, count do
    local tab, info = self:Tab(n), categories[n]
    if tab then
      tab.usSubject = info
      S.At(tab, self.navX, spec.NAV_TOP, spec.NAV_WIDTH, height)
      local selected = self.category == info.id
      self.Client.SetSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
      self.Client.PlaceSlices(tab.slices, tab, S.S(height))
      if tab.icon then
        pcall(tab.icon.SetTexture, tab.icon, info.icon)
        local c = info.coords or { 0, 1, 0, 1 }
        pcall(tab.icon.SetTexCoord, tab.icon, c[1], c[2], c[3], c[4])
        S.At(tab.icon, spec.NAV_ICON_X, (height - spec.NAV_ICON) / 2, spec.NAV_ICON, spec.NAV_ICON, tab)
        self.Client.SetColor(tab.icon, { 1, 1, 1, selected and 1 or 0.75 })
        S.Show(tab.icon, info.icon ~= nil)
      end
      S.FitShrink(tab.label, info.label or info.id, spec.NAV_SIZE, spec.TAB_MIN_SIZE,
        spec.NAV_WIDTH - spec.NAV_TEXT_X - 12, selected and color.tabSelected or color.tab)
      S.Pin(tab.label, "LEFT", tab, "LEFT", spec.NAV_TEXT_X, spec.NAV_TEXT_Y)
    end
  end
  n = count + 1
  while self.tabs[n] do
    self.Client.HideObject(self.tabs[n])
    n = n + 1
  end

  local nav, pitch = self.navScroll, height + spec.NAV_GAP
  self.tabCount, self.tabHeight = count, height
  nav.maxOffset = math.max(0, count * pitch - spec.NAV_GAP - room)
  -- On opening, the selected tab is brought into view.
  if self.revealTab then
    self.revealTab = nil
    for n = 1, count do
      if categories[n].id == self.category then
        local top = (n - 1) * pitch
        nav.offset = math.max(top + height - room, math.min(nav.offset, top))
      end
    end
  end
  S.Show(self.navTop, nav.maxOffset > 0.5)
  S.Show(self.navBottom, nav.maxOffset > 0.5)
  self:PlaceTabs()
end

-- Tabs at the menu's offset; one fully out hides, one half out goes on under
-- the header or a menu cover.
function S:PlaceTabs()
  local spec, journal = S.SPEC, self.Client.SPEC
  local nav, height = self.navScroll, self.tabHeight or 0
  nav.offset = math.max(0, math.min(nav.offset, nav.maxOffset))
  local n
  for n = 1, (self.tabCount or 0) do
    local tab = self.tabs[n]
    if tab then
      local top = spec.NAV_TOP + (n - 1) * (height + spec.NAV_GAP) - nav.offset
      if top + height <= journal.PANEL_TOP or top >= self.H - journal.PANEL_BOTTOM then
        self.Client.HideObject(tab)
      else
        self.Client.Place(tab, "TOPLEFT", self.root, "TOPLEFT", S.S(self.navX), -S.S(top))
        self.Client.ShowObject(tab)
      end
    end
  end
end

function S.navScroll:ScrollTo(offset)
  offset = math.max(0, math.min(offset, self.maxOffset))
  if math.abs(offset - self.offset) < 0.01 then return false end
  self.offset = offset
  S:PlaceTabs()
  return true
end

-- Drawing: rows ------------------------------------------------------------------------

-- Text of a row's description, with the reload note under it.
function S:DescText(item)
  local text = item.desc
  if item.reload and item.kind ~= "action" then
    local note = S.ACCENT .. S.L("RELOAD_TAG") .. "|r"
    text = text and (text .. "\n" .. note) or note
  end
  return text
end

-- Height of the title + description block at `width` (labels left set up).
function S:TextBlock(row, item, width)
  local spec = S.SPEC
  local height = S.Wrap(row.title, item.title or "", spec.TITLE_SIZE, width, S.COLOR.title)
  local desc = self:DescText(item)
  S.Show(row.desc, desc ~= nil)
  if desc then
    height = height + spec.TEXT_GAP + S.Wrap(row.desc, desc, spec.DESC_SIZE, width, S.COLOR.desc)
  end
  return height
end

-- Hides everything a pooled row shows besides its title.
function S:ClearRow(row, item)
  S.Show(row.stripe, false)
  S.Show(row.line, false)
  S.Show(row.desc, false)
  S.Show(row.mark, false)
  S.Show(row.switch, false)
  S.Show(row.state, false)
  S.Show(row.action, false)
  self:DrawStepper(row, item, nil, nil)
  self:DrawChoices(row, item, nil, nil)
  self:DrawInput(row, item, nil, nil)
end

-- Lays row `row` out for `item`; returns its height.
function S:DrawRow(row, item)
  local spec = S.SPEC
  local width = self.rowWidth
  local kind = item.kind
  row.usSubject = item
  if kind == "section" then
    S.Fit(row.title, item.text or "", spec.SECTION_SIZE, width, S.COLOR.heading)
    S.Pin(row.title, "BOTTOMLEFT", row, "BOTTOMLEFT", 4, spec.SECTION_RULE + 8)
    S.At(row.rule, -10, spec.SECTION - spec.SECTION_RULE, width + 20, spec.SECTION_RULE, row)
    return spec.SECTION
  end
  if kind == "pager" then
    self:ClearRow(row, item)
    self:DrawPager(row, item, self:Value(item), spec.TOUCH)
    return spec.TOUCH
  end

  local textX = spec.ROW_TEXT_X
  local control = 0
  if kind == "input" then
    control = spec.INPUT_WIDTH + spec.CONTROL_GAP
  elseif kind == "info" then control = item.status and (spec.INFO_WIDTH + spec.CONTROL_GAP) or 0
  elseif kind == "toggle" then control = spec.SWITCH_WIDTH + spec.CONTROL_GAP
  elseif kind == "action" then control = spec.ACTION_WIDTH + spec.CONTROL_GAP
  elseif kind == "stepper" then control = spec.STEP_BUTTON * 2 + spec.STEP_VALUE + spec.CONTROL_GAP end
  local textWidth = width - textX - control - spec.PAD_X / 2
  local text = self:TextBlock(row, item, textWidth)

  local height = spec.ROW_PAD_Y * 2 + text
  local block = 0
  if kind == "choice" then
    local lines = 1
    if item.columns then
      lines = math.max(1, math.ceil(table.getn(item.options or {}) / item.columns))
    end
    block = lines * spec.SEGMENT + (lines - 1) * spec.SEGMENT_GAP
    height = height + spec.TEXT_GAP * 2 + block
  end
  height = math.max(spec.TOUCH, height)

  local value = self:Value(item)
  local staged = item.key and self.pending[item.key] ~= nil

  S.Show(row.stripe, true)
  S.At(row.line, 10, height - 2, width - 20, 2, row)
  self.Client.SetColor(row.line, S.COLOR.line)

  local textTop = kind == "choice" and spec.ROW_PAD_Y or (height - text) / 2
  S.Pin(row.title, "TOPLEFT", row, "TOPLEFT", textX, -textTop)
  S.Pin(row.desc, "TOPLEFT", row.title, "BOTTOMLEFT", 0, -spec.TEXT_GAP)
  local enabled = self:Enabled(item)
  self.Client.SetColor(row.title, enabled and S.COLOR.title or S.COLOR.off)

  -- The diamond marks a value changed but not applied yet.
  S.Show(row.mark, staged)
  S.At(row.mark, spec.MARK_X, textTop + 6, spec.MARK, spec.MARK, row)

  S.Show(row.switch, kind == "toggle")
  S.Show(row.state, kind == "toggle")
  if kind == "toggle" then
    pcall(row.switch.SetTexture, row.switch, value and S.ART.toggleOn or S.ART.toggleOff)
    self.Client.SetColor(row.switch, enabled and { 1, 1, 1, 1 } or S.COLOR.dim)
    S.At(row.switch, width - spec.PAD_X / 2 - spec.SWITCH_WIDTH, (height - spec.SWITCH_HEIGHT) / 2,
      spec.SWITCH_WIDTH, spec.SWITCH_HEIGHT, row)
    -- ON in dark text on the gold pill, OFF in cream on the dark one.
    S.Fit(row.state, S.L(value and "ON" or "OFF"), spec.STATE_SIZE, spec.SWITCH_WIDTH - 20,
      value and self.Client.SPEC.COLOR.dark or S.COLOR.title)
    S.Pin(row.state, "CENTER", row.switch, "CENTER", 0, 1)
  end

  local action = row.action
  S.Show(action, kind == "action")
  if action and kind == "action" then
    action.usSubject = item
    S.At(action, width - spec.PAD_X / 2 - spec.ACTION_WIDTH, (height - spec.ACTION_HEIGHT) / 2,
      spec.ACTION_WIDTH, spec.ACTION_HEIGHT, row)
    self.Client.PlaceSlices(action.slices, action, S.S(spec.ACTION_HEIGHT))
    S.Tint(action.slices, enabled and 1 or 0.45)
    local color = not enabled and S.COLOR.off or (item.danger and S.COLOR.danger or self.Client.SPEC.COLOR.tabSelected)
    S.Fit(action.label, item.button or "", spec.ACTION_SIZE, spec.ACTION_WIDTH - 36, color)
    S.Pin(action.label, "CENTER", action, "CENTER", 0, 2)
  end

  self:DrawStepper(row, item, value, kind == "stepper" and height or nil)
  self:DrawChoices(row, item, value, kind == "choice" and (height - spec.ROW_PAD_Y - block) or nil)
  self:DrawInput(row, item, value, kind == "input" and height or nil)
  self:DrawPager(row, item, nil, nil)
  if kind == "info" and item.status then
    S.Show(row.value, true)
    local left = width - spec.PAD_X / 2 - spec.INFO_WIDTH
    S.Fit(row.value, item.status, spec.INFO_SIZE, spec.INFO_WIDTH, item.color or S.COLOR.desc)
    S.Pin(row.value, "CENTER", row, "TOPLEFT", left + spec.INFO_WIDTH / 2, -height / 2)
  end
  return height
end

-- A stepper's number in display units (stored value * scale, rounded).
function S.StepDisplay(item, value)
  local shown = (tonumber(value) or 0) * (item.scale or 1)
  return math.floor(shown + 0.5)
end

-- The stored value one step from `value` in `dir`, held inside min..max.
function S.StepValue(item, value, dir)
  local step = item.step or 1
  local shown = S.StepDisplay(item, value) + dir * step
  if item.min and shown < item.min then shown = item.min end
  if item.max and shown > item.max then shown = item.max end
  return shown / (item.scale or 1)
end

-- [-] value [+] at the row's right edge; `height` nil hides it.
function S:DrawStepper(row, item, value, height)
  local spec = S.SPEC
  local shown = height ~= nil
  S.Show(row.minus, shown)
  S.Show(row.plus, shown)
  S.Show(row.value, shown)
  if not shown then return end
  local display = S.StepDisplay(item, value)
  local right = self.rowWidth - spec.PAD_X / 2
  local top = (height - spec.STEP_HEIGHT) / 2
  local color = self.Client.SPEC.COLOR.tabSelected
  local buttons = { { row.minus, "-", right - spec.STEP_BUTTON * 2 - spec.STEP_VALUE,
                      not item.min or display > item.min },
                    { row.plus, "+", right - spec.STEP_BUTTON,
                      not item.max or display < item.max } }
  local n
  for n = 1, 2 do
    local button, text, x, enabled = buttons[n][1], buttons[n][2], buttons[n][3], buttons[n][4]
    if button then
      button.usSubject = item
      button.usDisabled = not enabled
      S.At(button, x, top, spec.STEP_BUTTON, spec.STEP_HEIGHT, row)
      self.Client.PlaceSlices(button.slices, button, S.S(spec.STEP_HEIGHT))
      S.Tint(button.slices, enabled and 1 or 0.45)
      S.Fit(button.label, text, spec.STEP_SIZE, spec.STEP_BUTTON - 20, enabled and color or S.COLOR.off)
      S.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
    end
  end
  S.Fit(row.value, tostring(display) .. (item.suffix or ""), spec.STEP_VALUE_SIZE,
    spec.STEP_VALUE - 12, S.COLOR.gold)
  S.Pin(row.value, "CENTER", row, "TOPLEFT",
    right - spec.STEP_BUTTON - spec.STEP_VALUE / 2, -height / 2 + 1)
end

-- Segments, `columns` a line: icon + label. `top` nil hides them.
function S:DrawChoices(row, item, value, top)
  local spec = S.SPEC
  local options = top and item.options or {}
  local count = table.getn(options)
  local gap, height = spec.SEGMENT_GAP, spec.SEGMENT
  local left = spec.ROW_TEXT_X
  local width = self.rowWidth - left - spec.PAD_X / 2
  local per = math.max(1, top and item.columns or count)
  local each = (width - (per - 1) * gap) / per
  local n
  for n = 1, count do
    local option, choice = options[n], self:Choice(row, n)
    if choice then
      choice.usSubject, choice.usOption = item, option
      local selected = value == option.value
      local line = math.floor((n - 1) / per)
      S.At(choice, left + (n - 1 - line * per) * (each + gap), top + line * (height + gap),
        each, height, row)
      self.Client.SetSlicesFamily(choice.slices, selected and "Row_Selected" or "Row_Normal")
      self.Client.PlaceSlices(choice.slices, choice, S.S(height))
      local iconWidth = option.icon and spec.SEGMENT_ICON + 12 or 0
      if option.icon then pcall(choice.icon.SetTexture, choice.icon, option.icon) end
      S.Show(choice.icon, option.icon ~= nil)
      local textWidth = S.FitShrink(choice.label, option.text or "", spec.SEGMENT_SIZE, 20,
        each - 28 - iconWidth, selected and S.COLOR.gold or self.Client.SPEC.COLOR.tab)
      local start = (each - textWidth - iconWidth) / 2
      if option.icon then
        S.At(choice.icon, start, (height - spec.SEGMENT_ICON * 0.75) / 2,
          spec.SEGMENT_ICON, spec.SEGMENT_ICON * 0.75, choice)
      end
      S.Pin(choice.label, "LEFT", choice, "LEFT", start + iconWidth, 2)
      self.Client.ShowObject(choice)
    end
  end
  n = count + 1
  while row.choices[n] do
    self.Client.HideObject(row.choices[n])
    n = n + 1
  end
end

-- Every row of the category is drawn once, one pooled frame per item, at
-- its place in the list (self.tops); scrolling only moves them (S:Place).
function S:DrawList(items)
  local spec = S.SPEC
  local total = table.getn(items)
  local tops, heights = {}, {}
  local y, count, n = 0, 0, 0
  for n = 1, total do
    local row = self:Row(n)
    if row then
      count = n
      local height = self:DrawRow(row, items[n])
      S.At(row, self.rowX, self.listTop, self.rowWidth, height, self.content)
      tops[n], heights[n] = y, height
      y = y + height + spec.ROW_GAP
      if items[n].kind == "section" then
        self:ClearRow(row, items[n])
        self:DrawPager(row, items[n], nil, nil)
        S.Show(row.rule, true)
        pcall(row.EnableMouse, row, false)
      else
        S.Show(row.rule, false)
        local kind = items[n].kind
        pcall(row.EnableMouse, row, kind ~= "info" and kind ~= "input" and kind ~= "pager")
      end
    end
  end
  n = count + 1
  while self.rows[n] do
    self:DrawInput(self.rows[n], nil, nil, nil)
    self.Client.HideObject(self.rows[n])
    n = n + 1
  end
  self.tops, self.heights, self.count = tops, heights, count
  self.total = math.max(0, y - spec.ROW_GAP)
  self.maxOffset = math.max(0, self.total - (self.listBottom - self.listTop))
  self.offset = self.offsets[self.listKey or self.category] or 0
  self:Place()
end

-- Rows at the current offset; one out of the list hides, one half out goes
-- on under the band or footer that covers it (see the file's head).
function S:Place()
  local offset = self.offset
  if offset > self.maxOffset then offset = self.maxOffset end
  if offset < 0 then offset = 0 end
  self.offset = offset
  self.offsets[self.listKey or self.category] = offset
  local room = self.listBottom - self.listTop
  local n
  for n = 1, (self.count or 0) do
    local row = self.rows[n]
    local top = self.tops[n] - offset
    if top + self.heights[n] <= 0 or top >= room then
      -- A field scrolled away must not keep the keys.
      if row.input and row.input.box then pcall(row.input.box.ClearFocus, row.input.box) end
      self.Client.HideObject(row)
    else
      self.Client.Place(row, "TOPLEFT", self.content, "TOPLEFT",
        S.S(self.rowX), -S.S(self.listTop + top))
      self.Client.ShowObject(row)
    end
  end
  self:DrawScrollbar()
end

-- Moves the list to `offset`; false when it was already there (or at an end).
function S:ScrollTo(offset)
  if offset > self.maxOffset then offset = self.maxOffset end
  if offset < 0 then offset = 0 end
  if math.abs(offset - self.offset) < 0.01 then return false end
  self.offset = offset
  self:Place()
  return true
end

function S:DrawScrollbar()
  local J = self.Client.SPEC
  local bar, panel = self.bar, self.content
  local top, bottom = self.listTop, self.listBottom
  local x, width = self.scrollX, J.SCROLL_WIDTH
  local centre = x + width / 2
  local hit, arrowHeight = J.SCROLL_ARROW_HIT, J.SCROLL_ARROW_HEIGHT
  local overflow = self.maxOffset > 0.5
  local arrows = {
    { bar.up, top, self.offset > 0.5 },
    { bar.down, bottom - arrowHeight, self.offset < self.maxOffset - 0.5 },
  }
  local n
  for n = 1, 2 do
    local button = arrows[n][1]
    if button then
      S.At(button, centre - hit / 2, arrows[n][2] + arrowHeight / 2 - hit / 2, hit, hit, panel)
      self.Client.SetObjectSize(button.art, S.S(J.SCROLL_ARROW_WIDTH), S.S(arrowHeight))
      self.Client.SetColor(button.art, { 1, 1, 1, arrows[n][3] and 1 or J.SCROLL_ARROW_DIM })
      S.Show(button, overflow)
    end
  end
  local parts = { bar.trackTop, bar.track, bar.trackBottom, bar.thumbTop, bar.thumb, bar.thumbBottom }
  for n = 1, 6 do
    if parts[n] then S.Show(parts[n], overflow) end
  end
  if not overflow then return end
  local trackTop = top + arrowHeight + J.SCROLL_ARROW_GAP
  local trackBottom = bottom - arrowHeight - J.SCROLL_ARROW_GAP
  local trackLength = trackBottom - trackTop
  local cap = J.SCROLL_CAP
  S.At(bar.trackTop, x, trackTop, width, cap, panel)
  S.At(bar.track, x, trackTop + cap, width, trackLength - cap * 2, panel)
  S.At(bar.trackBottom, x, trackBottom - cap, width, cap, panel)
  local room = bottom - top
  local length = math.min(math.max(trackLength * room / self.total, J.SCROLL_THUMB_MIN), trackLength)
  local thumbTop = trackTop + (trackLength - length) * self.offset / self.maxOffset
  local bottomCap = J.SCROLL_THUMB_BOTTOM
  S.At(bar.thumbTop, x, thumbTop, width, J.SCROLL_THUMB_TOP, panel)
  S.At(bar.thumb, x, thumbTop + J.SCROLL_THUMB_TOP, width,
    length - J.SCROLL_THUMB_TOP - bottomCap + J.SCROLL_THUMB_FADE, panel)
  S.At(bar.thumbBottom, x, thumbTop + length - bottomCap, width, bottomCap, panel)
end

-- Drawing: content header and footer ----------------------------------------------------

function S:DrawHead(category, page)
  local spec = S.SPEC
  local width = self.contentWidth - spec.PAD_X * 2
  local pages = category.pages
  local titleWidth = S.Fit(self.headTitle, category.label or "", spec.HEAD_TITLE_SIZE,
    pages and width * 0.3 or width, S.COLOR.gold)
  S.Pin(self.headTitle, "LEFT", self.content, "TOPLEFT", spec.PAD_X,
    pages and -(spec.HEAD - spec.RULE) / 2 or (-spec.HEAD_TITLE_Y - 12))
  S.Show(self.headSub, not pages)
  if not pages then
    S.Fit(self.headSub, category.sub or "", spec.HEAD_SUB_SIZE, width, S.COLOR.desc)
    S.Pin(self.headSub, "LEFT", self.content, "TOPLEFT", spec.PAD_X, -spec.HEAD_SUB_Y - 6)
  end
  S.At(self.headRule, spec.PAD_X - 10, spec.HEAD - spec.RULE, width + 20, spec.RULE, self.content)
  self:DrawPages(pages, page, width - titleWidth - spec.PAGE_TITLE_GAP)
end

function S:PageTab(n)
  if self.pageTabs[n] then return self.pageTabs[n] end
  local tab = self:FacedButton("Page" .. n, self.head, "Tab_Normal")
  if not tab then return nil end
  tab.usAction = "page"
  self.pageTabs[n] = tab
  return tab
end

-- The category's pages as buttons at the band's right, sharing `room`.
function S:DrawPages(pages, current, room)
  local spec, color = S.SPEC, self.Client.SPEC.COLOR
  local count = pages and table.getn(pages) or 0
  local each = count > 0 and math.min(spec.PAGE_WIDTH, (room - (count - 1) * spec.PAGE_GAP) / count) or 0
  local x = self.contentWidth - spec.PAD_X - count * each - (count - 1) * spec.PAGE_GAP
  local top = (spec.HEAD - spec.RULE - spec.PAGE_HEIGHT) / 2
  local n
  for n = 1, count do
    local tab, info = self:PageTab(n), pages[n]
    if tab then
      tab.usSubject = info
      local selected = info == current
      S.At(tab, x + (n - 1) * (each + spec.PAGE_GAP), top, each, spec.PAGE_HEIGHT, self.content)
      self.Client.SetSlicesFamily(tab.slices, selected and "Tab_Selected" or "Tab_Normal")
      self.Client.PlaceSlices(tab.slices, tab, S.S(spec.PAGE_HEIGHT))
      S.FitShrink(tab.label, info.label or info.id, spec.PAGE_SIZE, spec.TAB_MIN_SIZE,
        each - 28, selected and color.tabSelected or color.tab)
      S.Pin(tab.label, "CENTER", tab, "CENTER", 0, 2)
      self.Client.ShowObject(tab)
    end
  end
  n = count + 1
  while self.pageTabs[n] do
    self.Client.HideObject(self.pageTabs[n])
    n = n + 1
  end
end

function S:DrawFoot()
  local spec, color = S.SPEC, self.Client.SPEC.COLOR
  local top = self.contentHeight - spec.FOOT
  S.At(self.footRule, spec.PAD_X - 10, top, self.contentWidth - spec.PAD_X * 2 + 20, spec.RULE, self.content)

  local count, reload = self:PendingCount()
  local notice, noticeColor
  if count > 0 then
    notice = S.L(reload and "PENDING_RELOAD" or "PENDING", count)
    noticeColor = S.COLOR.title
  elseif self.reloadNeeded then
    notice = S.L(self.reloadBlocked and "RELOAD_TYPE" or "RELOAD_NEEDED")
    noticeColor = S.COLOR.gold
  end

  local buttonTop = self.contentHeight - spec.BUTTON_BOTTOM - spec.BUTTON_HEIGHT
  local applyX = self.contentWidth - spec.PAD_X - spec.BUTTON_WIDTH
  local cancelX = applyX - spec.BUTTON_GAP - spec.BUTTON_WIDTH
  local applyMode = count > 0 and "apply" or (self.reloadNeeded and "reload" or nil)

  local buttons = {
    { self.cancel, cancelX, S.L("CANCEL"), true },
    { self.apply, applyX, applyMode == "reload" and S.L("RELOAD") or S.L("APPLY"), applyMode ~= nil },
  }
  local n
  for n = 1, 2 do
    local button, x, text, enabled = buttons[n][1], buttons[n][2], buttons[n][3], buttons[n][4]
    if button then
      S.At(button, x, buttonTop, spec.BUTTON_WIDTH, spec.BUTTON_HEIGHT, self.content)
      self.Client.PlaceSlices(button.slices, button, S.S(spec.BUTTON_HEIGHT))
      S.Tint(button.slices, enabled and 1 or 0.45)
      button.usEnabled = enabled
      -- Apply's gold face keeps the dark text while disabled (user request).
      local textColor = n == 2 and color.dark or (enabled and color.tabSelected or S.COLOR.off)
      S.Fit(button.label, text, spec.BUTTON_SIZE, spec.BUTTON_WIDTH - 40, textColor)
      S.Pin(button.label, "CENTER", button, "CENTER", 0, 2)
      self.Client.ShowObject(button)
    end
  end
  if self.apply then self.apply.usSubject = applyMode end

  S.Show(self.notice, notice ~= nil)
  if notice then
    local width = cancelX - spec.PAD_X - spec.BUTTON_GAP
    local height = S.Wrap(self.notice, notice, spec.NOTICE_SIZE, width, noticeColor)
    S.Pin(self.notice, "TOPLEFT", self.content, "TOPLEFT", spec.PAD_X,
      -(buttonTop + (spec.BUTTON_HEIGHT - height) / 2))
  end
end

function S:CategoryInfo(categories)
  local n
  for n = 1, table.getn(categories) do
    if categories[n].id == self.category then return categories[n] end
  end
  self.category = categories[1] and categories[1].id
  return categories[1]
end

-- The page shown of a category with pages: the one picked, else the first.
function S:CurrentPage(category)
  local pages = category.pages
  if not pages then return nil end
  local n
  for n = 1, table.getn(pages) do
    if pages[n].id == self.subpages[category.id] then return pages[n] end
  end
  return pages[1]
end

function S:Refresh()
  if not self.shown or not self.root then return end
  self.refreshedAt = self.Client.Now() or 0
  self.dirty = false
  self:UpdateScale()
  local categories = lib.TouchCategories()
  local category = self:CategoryInfo(categories)
  if not category then return end
  local page = self:CurrentPage(category)
  local source = page or category
  self.listKey = source.id
  local items = {}
  if source.Items then
    local ok, list = pcall(source.Items)
    if ok and type(list) == "table" then
      items = list
    else
      lib.ReportError(list)
    end
  end
  self:DrawHeader(category)
  self:DrawTabs(categories)
  self:DrawHead(category, page)
  self:DrawList(items)
  self:DrawFoot()
  -- Laid out again for a changed scale.
  if self.asking then self:DrawConfirm() end
end

-- Touch ------------------------------------------------------------------------------

-- A finger on the rows or the menu moves them by its own distance; only the
-- cursor follows a moving touch and a lifted finger sends nothing
-- (mobile-client.md "Touch input"), so the finger counts as lifted once the
-- cursor stops for RELEASE_GAP, and a fast one leaves the list gliding.
-- A scroller is S (the rows) or S.navScroll (the menu).
function S:StepTouch(now)
  local x, y = self.Client.GetCursorPixels()
  if not x then return end
  if self.asking then
    self.cursorX, self.cursorY, self.touch, self.velocity = x, y, nil, 0
    self.navScroll.velocity = 0
    return
  end
  if x == self.cursorX and y == self.cursorY then
    local touch = self.touch
    if touch and now - (self.movedAt or 0) > S.RELEASE_GAP then
      self.touch = nil
      local v = touch.velocity
      if math.abs(v) >= S.FLING_MIN and now - touch.at < S.RELEASE_GAP * 2 then
        if v > S.FLING_MAX then v = S.FLING_MAX elseif v < -S.FLING_MAX then v = -S.FLING_MAX end
        touch.scroller.velocity = v
      end
    end
    return
  end
  local first = self.cursorX == nil
  local gap = now - (self.movedAt or 0)
  self.cursorX, self.cursorY, self.movedAt = x, y, now
  if first then return end
  -- Screen pixels per design unit.
  local px = S.S(1) * (self.Client.GetObjectEffectiveScale(self.root) or 1)
  if px <= 0 then return end
  local touch = self.touch
  local delta = touch and (y - touch.lastY) / px or 0
  if not touch or gap > S.TOUCH_GAP or math.abs(delta) > S.JUMP then
    -- A new touch: on the rows or a scrollable menu it catches that list
    -- (a glide stops). A menu that fits never turns a tap into a drag.
    local scroller
    if self.Client.IsCursorOnObject(self.area, x, y) then
      scroller = self
    elseif self.navScroll.maxOffset > 0.5 and self.Client.IsCursorOnObject(self.navArea, x, y) then
      scroller = self.navScroll
    end
    self.touch = scroller and { scroller = scroller, lastY = y, at = now, velocity = 0 }
    if scroller and scroller.velocity ~= 0 then
      scroller.velocity = 0
      scroller.caughtAt = now
    end
    return
  end
  local scroller = touch.scroller
  touch.lastY = y
  -- Finger up (cursor y grows) pulls the rows up: a larger offset.
  if math.abs(delta) > 0.5 then scroller.draggedAt = now end
  local dt = now - touch.at
  if dt < 0.008 then dt = 0.008 end
  touch.at = now
  touch.velocity = touch.velocity * 0.35 + (delta / dt) * 0.65
  if not scroller:ScrollTo(scroller.offset + delta) then touch.velocity = 0 end
end

-- A flick's or an arrow's glide, slowing by FRICTION.
function S:StepGlide(dt)
  self:Glide(self, dt)
  self:Glide(self.navScroll, dt)
end

function S:Glide(scroller, dt)
  if scroller.velocity == 0 or (self.touch and self.touch.scroller == scroller) then return end
  local moved = scroller:ScrollTo(scroller.offset + scroller.velocity * dt)
  scroller.velocity = scroller.velocity * math.exp(-S.FRICTION * dt)
  if not moved or math.abs(scroller.velocity) < S.GLIDE_STOP then scroller.velocity = 0 end
end

-- A tap that lands while the list moves, or just after a drag, only stops it
-- (a touch that drags may still end in a click).
function S:TapBlocked(scroller)
  local now = self.Client.Now() or 0
  if scroller.velocity ~= 0 then
    scroller.velocity = 0
    return true
  end
  return now - (scroller.draggedAt or -10) < S.TAP_GUARD or now - (scroller.caughtAt or -10) < S.TAP_GUARD
end

function S:OnTap(button)
  local action = button and button.usAction
  if not action or not self.shown then return end
  local subject = button.usSubject
  self:ClearFocus()
  -- While the question box is up, only its own buttons answer.
  if self.asking then
    if action ~= "confirm" then return end
    self:Answer(subject)
    self.dirty = true
    if self.shown then self:Refresh() end
    return
  end
  if (action == "row" or action == "choose" or action == "action" or action == "step" or
      action == "page") and self:TapBlocked(self) then
    return
  end
  if action == "tab" and self:TapBlocked(self.navScroll) then return end
  if action == "close" or action == "cancel" then
    self:Leave(function() S:Close() end)
    return
  elseif action == "tab" and subject then
    self.category = subject.id
    self.velocity, self.touch, self.navScroll.velocity = 0, nil, 0
  elseif action == "page" and subject then
    self.subpages[self.category] = subject.id
    self.velocity, self.touch = 0, nil
  elseif action == "row" and subject then
    S.Press(button)
    if subject.kind == "toggle" then
      if not self:Enabled(subject) then return end
      self:Stage(subject, not self:Value(subject))
    elseif subject.kind == "action" then
      self:RunAction(subject)
      return
    end
  elseif action == "choose" and subject then
    local option = button.usOption
    if type(option.run) == "function" then
      S.Try(option.run)
    else
      self:Stage(subject, option.value)
    end
  elseif action == "step" and subject then
    if button.usDisabled then return end
    S.Press(button)
    self:Stage(subject, S.StepValue(subject, self:Value(subject), button.usStep or 0))
  elseif action == "action" and subject then
    self:RunAction(subject)
    return
  elseif action == "scroll" then
    -- A glide rather than a jump; taps add up.
    local v = self.velocity
    if v * (subject or 0) < 0 then v = 0 end
    self.velocity = v + (subject or 0) * S.ARROW_SPEED
    return
  elseif action == "apply" then
    if subject == "apply" then
      self:Apply()
    elseif subject == "reload" then
      self:Reload()
    else
      return
    end
  end
  self.dirty = true
  self:Refresh()
end

-- Open and close ---------------------------------------------------------------------

function S:EnsureBuilt()
  if self.built then return true end
  if self.buildFailed then return false end
  local ok, built = pcall(self.Build, self)
  if not ok or not built then
    self.buildFailed = true
    if not ok then lib.ReportError(built) end
    if self.root then self.Client.HideObject(self.root) end
    return false
  end
  self.built = true
  return true
end

function S:Open(category)
  if not self:EnsureBuilt() then return false end
  if category then
    -- A category's id, or one of its pages'.
    local found, page = lib.TouchFind(category)
    if not found then return false end
    if page then self.subpages[found.id] = page end
    self.category, self.revealTab = found.id, true
  elseif table.getn(lib.TouchCategories()) == 0 then
    return false
  end
  if not self.shown then
    self.shown = true
    self.pending = {}
    self.Client.ShowObject(self.root)
    self.Client.RaiseRoot(self.root)
    self.s = nil
    self.cursorX, self.touch, self.velocity = nil, nil, 0
    self.navScroll.velocity, self.revealTab = 0, true
  end
  S.Try(self.Refresh, self)
  return true
end

function S:Close()
  if not self.shown then return end
  self.shown = false
  self.touch, self.velocity, self.navScroll.velocity = nil, 0, 0
  self.pending = {}
  self.asking = nil
  self:DrawConfirm()
  self:ClearFocus()
  self.Client.HideObject(self.root)
end

-- On the mobile client the calls the addons make go to this window. The desktop one stays
-- the way out for a page without rows here, or when this one cannot be built.
local desktop = { Changed = lib.Changed, IsShown = lib.IsShown, CloseSettings = lib.CloseSettings,
  RefreshSettingsPage = lib.RefreshSettingsPage }

function lib.Changed()
  S.dirty = true
  desktop.Changed()
end

function lib.IsShown() return S.shown or desktop.IsShown() end

function lib.OpenSettingsPage(id) return S:Open(id) or lib.Open(id) end

-- Without keepOpen an open window closes, as unrealUI's call does.
function lib.OpenSettings(keepOpen)
  if lib.IsShown() then return keepOpen and true or lib.CloseSettings() end
  return S:Open() or lib.Open()
end

function lib.CloseSettings()
  if not S.shown then return desktop.CloseSettings() end
  S:Leave(function() S:Close() end)
  return true
end

function lib.RefreshSettingsPage(id)
  if not S.shown then return desktop.RefreshSettingsPage(id) end
  S.dirty = true
  return true
end

S.ticker = CreateFrame("Frame")
S.ticker:SetScript("OnUpdate", function()
  if not S.shown or not S.built then return end
  local now = S.Client.Now() or 0
  local dt = now - (S.frameAt or now)
  S.frameAt = now
  if dt > 0.1 then dt = 0.1 end
  S.Try(S.PollInputs, S)
  -- Every frame: the finger and the glide only move rows (S:Place).
  S.Try(S.StepTouch, S, now)
  if dt > 0 and not S.Try(S.StepGlide, S, dt) then S.velocity, S.navScroll.velocity = 0, 0 end
  -- Pressed shades fade a moment after the tap.
  local n
  for n = 1, table.getn(S.rows) do
    local row = S.rows[n]
    if row.pressedAt and now - row.pressedAt > 0.15 then
      row.pressedAt = nil
      S.Show(row.shade, false)
    end
  end
  if now - (S.ticker.last or 0) < S.REFRESH_INTERVAL then return end
  S.ticker.last = now
  -- A full redraw measures every row: never while the list moves.
  if S.touch or S.velocity ~= 0 or S.navScroll.velocity ~= 0 then return end
  if S.dirty or now - (S.refreshedAt or 0) >= S.IDLE_REFRESH then
    S.Try(S.Refresh, S)
  end
end)
