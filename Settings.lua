--[[
unrealMap / Settings.lua

The options pages, and which window draws them. Same contract as
UnrealQuest's Core/Settings.lua, scaled down to two pages: General, and Packs
(the launcher data packs and whether each one is installed).

  * If unrealUI is installed, the pages are registered with its settings window
    (U.RegisterSettingsTab) and use its shared checkbox component, so they look
    and open like every other unrealUI page.
  * Otherwise unrealMap builds its own small window and hands the same builder
    its content frame, both sections stacked on one page, with a button beside
    the minimap to open it.

Neither addon depends on the other. unrealUI is detected by POLLING for the
UnrealUI global and type-checking RegisterSettingsTab, not by load order,
IsAddOnLoaded or ADDON_LOADED, none of which has a probed record here. The host
is decided once and never changes during the session.

Nothing here touches map textures; the page only writes unrealMapDB and calls
the unrealMap API.

Language (Locale.lua) follows the same split: under unrealUI the page is drawn
in unrealUI's language and has no selector; standalone, the window header
carries an EN / CN / RU flag row. The same poll settles both decisions.
Every label is translated when it is built; a language change asks for a
/reload instead of rebuilding anything.
]]

local L = unrealMapLocale.L

-- Under unrealUI the addon is a settings group (its own "Unreal Map" category
-- in unrealUI's Game Settings window) holding the General and Packs pages.
local TAB_ID = "unrealmap"
local TAB_LABEL = "UnrealMap"
local GENERAL_PAGE_ID = TAB_ID .. ".general"
local PACKS_PAGE_ID = TAB_ID .. ".packs"

-- The display name and description of each launcher pack. A pack missing
-- here is listed by its folder name alone.
local PACK_INFO = {
  unrealMap_World = { name = "PACK_WORLD_NAME", note = "PACK_WORLD_NOTE" },
  unrealMap_Unexplored = { name = "PACK_UNEXPLORED_NAME", note = "PACK_UNEXPLORED_NOTE" },
  unrealMap_Instances = { name = "PACK_INSTANCES_NAME", note = "PACK_INSTANCES_NOTE" },
}

-- Packs page icons (manifest ui.packicons), bound only when the page is built.
local UI_TEXTURES = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\"
local PACK_ICON_INSTALLED = UI_TEXTURES .. "unrealmap-pack-installed"
local PACK_ICON_MISSING = UI_TEXTURES .. "unrealmap-pack-missing"
local PACK_ICON_NOTICE = UI_TEXTURES .. "unrealmap-pack-notice"

-- Never the name of the global API table below: CreateFrame assigns the
-- frame to a global of its name, which would replace that table.
local WINDOW_NAME = "unrealMapSettingsWindow"
local MINIMAP_BUTTON_NAME = "unrealMapMinimapButton"
local LOGO_TEXTURE = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\uM_logo"
local PLAIN_TEXTURE = "Interface\\Buttons\\WHITE8X8"

-- Standalone window metrics, the same header/footer/padding UnrealQuest uses.
local HEADER_HEIGHT = 32
local FOOTER_HEIGHT = 46
local PADDING = 12
local CONTENT_WIDTH = 440
local CONTENT_HEIGHT = 152
local TEXT_WIDTH = CONTENT_WIDTH - 12
local PACK_HEADER_GAP = 12
local PACK_ROW_HEIGHT = 46
local PACK_ICON_SIZE = 18
local PACK_NOTICE_SIZE = 16
local PACK_STATUS_WIDTH = 92
local PACK_STATUS_LEFT = TEXT_WIDTH - PACK_STATUS_WIDTH - PACK_ICON_SIZE - 6
local PACK_COUNT_WIDTH = 200
local NOTE_INDENT = 20
local CHECKBOX_SIZE = 14
-- The stock round minimap button: a 33 unit frame, a 21 unit face under the
-- 52 unit tracking ring. Its centre sits rimOffset outside the map's edge, at
-- `angle` degrees counter-clockwise from the right.
local MINIMAP_RING = {
  size = 33,
  faceSize = 21,
  faceX = 6,
  faceY = -5,
  ringSize = 52,
  ring = "Interface\\Minimap\\MiniMap-TrackingBorder",
  highlight = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight",
  rimOffset = 10,
  angle = 160,
  -- Mobile client: its own minimap buttons are larger, and the angle clears
  -- the zoom buttons.
  mobileScale = 1.5,
  mobileAngle = 140,
  -- The face sits higher and further left to centre in the ring as the mobile
  -- client draws it (in-game screenshot).
  mobileFaceX = 4.5,
  mobileFaceY = -4,
}
local TITLE_LOGO_SIZE = 20
local TITLE_LOGO_GAP = 5

-- Standalone language flags, unrealUI/UnrealQuest's header row: opacity alone
-- marks the selection (full when active, dim when idle, near-full on hover).
local FLAG_WIDTH = 18
local FLAG_HEIGHT = 14
local FLAG_GAP = 3
local FLAG_RIGHT_INSET = 12
local FLAG_SHADE_SELECTED = 1
local FLAG_SHADE_IDLE = 0.3
local FLAG_SHADE_HOVER = 0.95

-- IsAndroidClient is the only mobile build check the client documents.
local function IsMobileClient()
  if type(IsAndroidClient) ~= "function" then return false end
  local ok, mobile = pcall(IsAndroidClient)
  return ok and mobile and mobile ~= 0 and true or false
end

-- Mobile header: doubled flags in a taller bar, and a square close button in
-- the top right corner, overlapping the frame border, that the flags make room
-- for (0: no such button).
local HEADER_CLOSE_SIZE = 0
-- How far that button reaches past the window's top and right edges.
local HEADER_CLOSE_OVERHANG = 12
if IsMobileClient() then
  HEADER_HEIGHT = 44
  HEADER_CLOSE_SIZE = 44
  FLAG_WIDTH, FLAG_HEIGHT, FLAG_GAP = FLAG_WIDTH * 2, FLAG_HEIGHT * 2, FLAG_GAP * 2
  FLAG_RIGHT_INSET = HEADER_CLOSE_SIZE - HEADER_CLOSE_OVERHANG + FLAG_RIGHT_INSET
end

-- The square red close X of SupportPopup.lua's button atlas (512x2048): the
-- normal and pushed cells. Hover takes the atlas's bar glow, inset by
-- glowInset as on the popup's buttons.
local CLOSE_ATLAS = {
  path = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\unrealmap-popup-button",
  aspect = 112 / 119,
  normal = { 299 / 512, 418 / 512, 529 / 2048, 641 / 2048 },
  pushed = { 299 / 512, 418 / 512, 789 / 2048, 901 / 2048 },
  highlight = { 15 / 512, 424 / 512, 418 / 2048, 490 / 2048 },
  glowInset = 4,
}

-- The checkbox sheet of SupportPopup.lua's art set: the empty box and the gold
-- tick on 64x64 (UnrealUI M.foreverWow.control.checkbox).
local CHECKBOX_ATLAS = {
  path = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\unrealmap-popup-checkmark",
  box = { 1 / 64, 31 / 64, 1 / 64, 30 / 64 },
  tick = { 1 / 64, 31 / 64, 32 / 64, 61 / 64 },
}

local HOST_POLL_INTERVAL = 0.5
local HOST_POLL_SECONDS = 15

local ACCENT = { 0.96, 0.68, 0.04, 1.00 }
local ACCENT_HEX = "f5ae0a"
local INSTALLED = { 0.36, 0.84, 0.28 }
local INSTALLED_HEX = "5cd648"
local RULE = { 0.24, 0.24, 0.24, 1.00 }
local BACKGROUND = { 0.06, 0.06, 0.06 }
local BORDER = { 0.16, 0.16, 0.16, 1.00 }
local NOTE_GREY = 0.70

local DEFAULTS = {
  revealFog = true,
  minimapButton = true,
  hideMarkersOnMove = false,
}

local host            -- nil while undecided, then "unrealui" or "standalone"
local hostPageId      -- the page unrealUI opens: the group's page or the tab
local Close, Toggle   -- defined with the window lifecycle below
local hostWaited = 0
local window, content
local page            -- the standalone page: { widgets = {}, refresh = fn }
local chrome = {}     -- standalone window parts shown/hidden explicitly
local flagButtons = {} -- standalone language flags, created once with the window
local minimapButton

-- Saved settings ------------------------------------------------------------

-- Read at call time, never cached at file scope: the saved table may be
-- assigned after this file runs.
local function Setting(key)
  local db = _G["unrealMapDB"]
  if type(db) == "table" and db[key] ~= nil then return db[key] end
  return DEFAULTS[key]
end

local function Store(key, value)
  if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
  unrealMapDB[key] = value
end

-- Every chat line: the white/accent wordmark, then grey text.
local function Print(text)
  local frame = _G["DEFAULT_CHAT_FRAME"]
  if frame and type(frame.AddMessage) == "function" then
    pcall(frame.AddMessage, frame,
      "|cffffffffUnreal |cff" .. ACCENT_HEX
        .. "Map|r |cffb3b3b3: " .. text .. "|r")
  end
end

local function PageTitle()
  local version = unrealMap and unrealMap.version or "?"
  return "|cffffffffUnreal |cff" .. ACCENT_HEX .. "Map|r |cff888888v"
    .. tostring(version) .. "|r"
end

-- unrealUI's namespace, only if it carries the function this needs.
local function UnrealUI()
  local found = _G["UnrealUI"]
  if type(found) ~= "table" or type(found.RegisterSettingsTab) ~= "function" then
    return nil
  end
  return found
end

-- Small widget helpers ------------------------------------------------------

local function Show(object, shown)
  if not object then return end
  if shown then
    if type(object.Show) == "function" then pcall(object.Show, object) end
  elseif type(object.Hide) == "function" then
    pcall(object.Hide, object)
  end
end

-- Shows one page region, including unrealUI composite controls, which carry
-- their own parts. Parent visibility is not relied on to reach children.
local function SetRegionShown(region, shown)
  if not region then return end
  if type(region.uuiSetShown) == "function" then
    region.uuiSetShown(shown)
    return
  end
  if region.uuiParts then
    local i
    for i = 1, table.getn(region.uuiParts) do
      SetRegionShown(region.uuiParts[i], shown)
    end
    return
  end
  Show(region, shown)
  Show(region.label, shown)
end

local function Solid(parent, layer, r, g, b, a)
  local ok, texture = pcall(parent.CreateTexture, parent, nil, layer)
  if not ok or not texture then return nil end
  pcall(texture.SetTexture, texture, PLAIN_TEXTURE)
  pcall(texture.SetVertexColor, texture, r, g, b, a or 1)
  return texture
end

-- 1px edges drawn as textures; this client does not rasterize fractional
-- backdrop edges.
local function FontString(parent, template, x, y, width, text, grey)
  local ok, label = pcall(parent.CreateFontString, parent, nil, "OVERLAY", template)
  if not ok or not label then return nil end
  pcall(label.SetPoint, label, "TOPLEFT", parent, "TOPLEFT", x, y)
  pcall(label.SetJustifyH, label, "LEFT")
  if width then pcall(label.SetWidth, label, width) end
  pcall(label.SetShadowOffset, label, 0, 0)
  if grey then pcall(label.SetTextColor, label, grey, grey, grey) end
  pcall(label.SetText, label, text or "")
  return label
end

-- The standalone checkbox: the Modern WoW box and gold tick. Twice the size
-- on mobile.
local function CreateFlatCheckbox(parent, name, text, x, y, width, onChange)
  local ok, box = pcall(CreateFrame, "Button", name, parent)
  if not ok or not box then return nil end
  local scale = IsMobileClient() and 2 or 1
  pcall(box.SetWidth, box, CHECKBOX_SIZE * scale)
  pcall(box.SetHeight, box, CHECKBOX_SIZE * scale)
  pcall(box.SetPoint, box, "TOPLEFT", parent, "TOPLEFT", x, y)
  pcall(box.EnableMouse, box, true)
  pcall(box.RegisterForClicks, box, "LeftButtonUp")
  local function Piece(layer, cell)
    local made, texture = pcall(box.CreateTexture, box, nil, layer)
    if not made or not texture then return nil end
    pcall(texture.SetTexture, texture, CHECKBOX_ATLAS.path)
    pcall(texture.SetTexCoord, texture, cell[1], cell[2], cell[3], cell[4])
    pcall(texture.SetAllPoints, texture, box)
    return texture
  end
  Piece("BACKGROUND", CHECKBOX_ATLAS.box)
  local mark = Piece("OVERLAY", CHECKBOX_ATLAS.tick)
  local label = FontString(parent, "GameFontHighlightSmall", 0, 0, width, text)
  if label then
    pcall(label.ClearAllPoints, label)
    pcall(label.SetPoint, label, "LEFT", box, "RIGHT", 6, 0)
    pcall(label.SetTextColor, label, 1, 1, 1)
  end
  box.label = label

  local control = { box = box, label = label, value = false }
  control.SetValue = function(value)
    control.value = value and true or false
    Show(mark, control.value)
  end
  pcall(box.SetScript, box, "OnClick", function()
    control.SetValue(not control.value)
    onChange(control.value)
  end)
  return control
end

-- The page ------------------------------------------------------------------
--
-- unrealUI's contract (modules/settings.lua, RegisterSettingsTab):
-- build(parent) returns the regions the page owns and a refresh function run
-- on every open. The standalone window honours the same contract.
--
-- sections selects what the page holds: { general = true, packs = true }.
-- The third return value is the page's bottom offset, used to size the
-- standalone window.

local function BuildPage(parent, standalone, sections)
  local widgets, syncs = {}, {}
  local y = standalone and -10 or 0
  -- Where option notes start and how tall an option row is; both grow with
  -- the standalone checkbox (see CreateFlatCheckbox).
  local noteIndent, rowHeight = NOTE_INDENT, 18

  local function Add(region)
    if region then table.insert(widgets, region) end
    return region
  end

  -- One bound option. Uses unrealUI's shared checkbox when it hosts the page.
  local function Checkbox(key, text, onChange)
    local function Changed(checked)
      if type(onChange) == "function" then
        onChange(checked)
      else
        Store(key, checked and true or false)
      end
    end
    local hostUI = not standalone and UnrealUI() or nil
    local control
    if hostUI and type(hostUI.CreateCheckbox) == "function" then
      local ok, created = pcall(hostUI.CreateCheckbox, parent, {
        name = WINDOW_NAME .. key,
        text = text,
        textWidth = TEXT_WIDTH - NOTE_INDENT,
        value = Setting(key) and true or false,
        onChange = Changed,
      })
      if ok and created then
        control = created
        control.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
        Add(control)
      end
    end
    if not control then
      if IsMobileClient() then
        noteIndent, rowHeight = NOTE_INDENT + CHECKBOX_SIZE, 18 + CHECKBOX_SIZE
      end
      control = CreateFlatCheckbox(parent, WINDOW_NAME .. key, text, 0, y,
        TEXT_WIDTH - noteIndent, Changed)
      if not control then return end
      Add(control.box)
    end
    y = y - rowHeight
    table.insert(syncs, function() control.SetValue(Setting(key) and true or false) end)
  end

  -- A wrapped label's height, or fallback before the client can measure it.
  local function Measured(label, fallback)
    if label and type(label.GetHeight) == "function" then
      local ok, measured = pcall(label.GetHeight, label)
      if ok and type(measured) == "number" and measured > 0 then return measured end
    end
    return fallback
  end

  local function Note(text)
    local label = Add(FontString(parent, "GameFontHighlightSmall", noteIndent, y,
      TEXT_WIDTH - noteIndent, text, NOTE_GREY))
    y = y - Measured(label, 26) - 12
  end

  local function Heading(text)
    local heading = Add(FontString(parent, "GameFontNormal", 0, y, nil, text))
    if heading then pcall(heading.SetTextColor, heading, ACCENT[1], ACCENT[2], ACCENT[3]) end
    y = y - 22
  end

  -- A 1px separator across the text column at the current offset.
  local function Rule()
    local rule = Add(Solid(parent, "ARTWORK", RULE[1], RULE[2], RULE[3], RULE[4]))
    if rule then
      pcall(rule.SetPoint, rule, "TOPLEFT", parent, "TOPLEFT", 0, y)
      pcall(rule.SetWidth, rule, TEXT_WIDTH)
      pcall(rule.SetHeight, rule, 1)
    end
    y = y - 1
  end

  local function Icon(path, x, top, size)
    local ok, icon = pcall(parent.CreateTexture, parent, nil, "ARTWORK")
    if not ok or not icon then return nil end
    pcall(icon.SetTexture, icon, path)
    pcall(icon.SetWidth, icon, size)
    pcall(icon.SetHeight, icon, size)
    pcall(icon.SetPoint, icon, "TOPLEFT", parent, "TOPLEFT", x, top)
    return Add(icon)
  end

  local function PackInstalled(pack)
    return unrealMap and type(unrealMap.IsPackInstalled) == "function"
      and unrealMap.IsPackInstalled(pack) and true or false
  end

  -- One launcher pack: its display name, a description below it, and its
  -- install state on the right, read again on every open. A separator
  -- closes the row.
  local function PackRow(pack)
    local info = PACK_INFO[pack]
    local top = y
    local textWidth = PACK_STATUS_LEFT - 8
    local packName = info and L(info.name) or pack
    local title = Add(FontString(parent, "GameFontHighlight", 0, top - 8, textWidth, packName))
    local height = PACK_ROW_HEIGHT
    if info then
      local note = Add(FontString(parent, "GameFontHighlightSmall", NOTE_INDENT, top - 26,
        textWidth - NOTE_INDENT, L(info.note), NOTE_GREY))
      local needed = 26 + Measured(note, 12) + 9
      if needed > height then height = needed end
    end
    -- Whole pixels, so the icon is not resampled between screen pixels.
    local middle = math.floor(top - height / 2)
    local icon = Icon(PACK_ICON_MISSING, PACK_STATUS_LEFT, middle + PACK_ICON_SIZE / 2,
      PACK_ICON_SIZE)
    local status = Add(FontString(parent, "GameFontHighlightSmall", 0, 0, PACK_STATUS_WIDTH, ""))
    if status then
      pcall(status.ClearAllPoints, status)
      pcall(status.SetPoint, status, "LEFT", parent, "TOPLEFT",
        PACK_STATUS_LEFT + PACK_ICON_SIZE + 6, middle)
    end
    y = top - height
    Rule()
    table.insert(syncs, function()
      local installed = PackInstalled(pack)
      if title then
        -- The installed pack's version after its name, in the note grey.
        local version = installed and unrealMap and type(unrealMap.GetPackVersion) == "function"
          and unrealMap.GetPackVersion(pack)
        pcall(title.SetText, title, version
          and packName .. "  |cffb3b3b3" .. L("PACK_VERSION", version) .. "|r" or packName)
      end
      if icon then
        pcall(icon.SetTexture, icon, installed and PACK_ICON_INSTALLED or PACK_ICON_MISSING)
      end
      if not status then return end
      if installed then
        pcall(status.SetText, status, L("PACK_INSTALLED"))
        pcall(status.SetTextColor, status, INSTALLED[1], INSTALLED[2], INSTALLED[3])
      else
        pcall(status.SetText, status, L("PACK_NOT_INSTALLED"))
        pcall(status.SetTextColor, status, NOTE_GREY, NOTE_GREY, NOTE_GREY)
      end
    end)
  end

  if sections.general then
    Heading(L("SETTINGS_HEADING_WORLD_MAP"))

    Checkbox("revealFog", L("SETTINGS_REVEAL_FOG"), function(checked)
      if unrealMap and type(unrealMap.SetFogRevealEnabled) == "function" then
        unrealMap.SetFogRevealEnabled(checked)
      else
        Store("revealFog", checked and true or false)
      end
    end)
    Note(L("SETTINGS_REVEAL_FOG_NOTE"))

    -- Read by MapZoom.lua's W.ZoomMarkersHidden on every map frame.
    Checkbox("hideMarkersOnMove", L("SETTINGS_HIDE_MARKERS_ON_MOVE"))
    Note(L("SETTINGS_HIDE_MARKERS_ON_MOVE_NOTE"))

    if standalone then
      Checkbox("minimapButton", L("SETTINGS_MINIMAP_BUTTON"), function(checked)
        Store("minimapButton", checked and true or false)
        Show(minimapButton, checked)
      end)
    end
  end

  if sections.packs then
    -- Gap above the header: clear of the host's title rule on its own page,
    -- or of the General options when stacked below them.
    if sections.general then y = y - 14 else y = y - PACK_HEADER_GAP end
    local packs = unrealMap and type(unrealMap.GetPacks) == "function"
      and unrealMap.GetPacks() or {}
    local total = table.getn(packs)

    -- Header: the heading on the left, "N of M packs installed" on the right.
    local count = Add(FontString(parent, "GameFontHighlightSmall",
      TEXT_WIDTH - PACK_COUNT_WIDTH, y - 2, PACK_COUNT_WIDTH, "", NOTE_GREY))
    if count then pcall(count.SetJustifyH, count, "RIGHT") end
    Heading(L("SETTINGS_HEADING_PACKS"))
    Rule()
    table.insert(syncs, function()
      if not count then return end
      local installed, i = 0
      for i = 1, total do
        if PackInstalled(packs[i]) then installed = installed + 1 end
      end
      pcall(count.SetText, count, L("SETTINGS_PACKS_COUNT",
        "|cff" .. INSTALLED_HEX .. installed .. "|r", total))
    end)

    local i
    for i = 1, total do PackRow(packs[i]) end

    -- Footer: a notice icon and the install hint, left-aligned.
    y = y - 12
    Icon(PACK_ICON_NOTICE, 0, y + 3, PACK_NOTICE_SIZE)
    local hint = Add(FontString(parent, "GameFontHighlightSmall", PACK_NOTICE_SIZE + 6, y,
      TEXT_WIDTH - PACK_NOTICE_SIZE - 6, L("SETTINGS_PACKS_NOTE"), NOTE_GREY))
    y = y - Measured(hint, 12) - 12
  end

  local function Refresh()
    local i
    for i = 1, table.getn(syncs) do syncs[i]() end
  end
  return widgets, Refresh, y
end

-- Standalone window ---------------------------------------------------------

local function ApplyStoredPosition()
  local point, x, y = Setting("settingsPoint"), Setting("settingsX"), Setting("settingsY")
  if type(point) ~= "string" or type(x) ~= "number" or type(y) ~= "number" then
    point, x, y = "CENTER", 0, 0
  end
  pcall(window.ClearAllPoints, window)
  pcall(window.SetPoint, window, point, UIParent, point, x, y)
end

local function CapturePosition()
  local ok, point, _, _, x, y = pcall(window.GetPoint, window)
  if ok and type(point) == "string" and type(x) == "number" and type(y) == "number" then
    Store("settingsPoint", point)
    Store("settingsX", x)
    Store("settingsY", y)
  end
end

-- Language flags --------------------------------------------------------------
--
-- Standalone window only: with unrealUI installed the language is set there,
-- and a second selector would be two controls writing one value. A flag whose
-- artwork will not load keeps its ASCII badge, so the way back to a readable
-- language is always visible.

local function ShadeFlag(button, shade, selected)
  if button.unrealMapIcon then
    pcall(button.unrealMapIcon.SetVertexColor, button.unrealMapIcon, 1, 1, 1, shade)
  end
  local badge = button.unrealMapBadge
  if badge then
    if selected then
      pcall(badge.SetTextColor, badge, ACCENT[1], ACCENT[2], ACCENT[3])
    else
      pcall(badge.SetTextColor, badge, 0.6, 0.6, 0.6)
    end
  end
end

local function RefreshLanguageFlags()
  local active = unrealMapLocale.GetLanguage()
  local i
  for i = 1, table.getn(flagButtons) do
    local button = flagButtons[i]
    button.unrealMapSelected = button.unrealMapLanguage == active
    ShadeFlag(button, button.unrealMapSelected and FLAG_SHADE_SELECTED or FLAG_SHADE_IDLE,
      button.unrealMapSelected)
  end
end

local function BuildLanguageFlags(frame)
  if unrealMapLocale.IsFollowingUnrealUI() then return end
  local languages = unrealMapLocale.GetLanguages()
  local count = table.getn(languages)
  local level = 0
  local levelOk, frameLevel = pcall(frame.GetFrameLevel, frame)
  if levelOk and type(frameLevel) == "number" then level = frameLevel end
  local i
  for i = 1, count do
    local entry = languages[i]
    local code, label = entry.code, entry.label
    local ok, button = pcall(CreateFrame, "Button", WINDOW_NAME .. "Language" .. code, frame)
    if ok and button then
      pcall(button.SetWidth, button, FLAG_WIDTH)
      pcall(button.SetHeight, button, FLAG_HEIGHT)
      pcall(button.SetPoint, button, "TOPRIGHT", frame, "TOPRIGHT",
        -FLAG_RIGHT_INSET - (count - i) * (FLAG_WIDTH + FLAG_GAP),
        -(HEADER_HEIGHT - FLAG_HEIGHT) / 2)
      pcall(button.SetFrameLevel, button, level + 20)
      pcall(button.EnableMouse, button, true)
      pcall(button.RegisterForClicks, button, "LeftButtonUp")

      local iconOk, icon = pcall(button.CreateTexture, button, nil, "ARTWORK")
      if iconOk and icon and pcall(icon.SetTexture, icon, unrealMapLocale.FlagTexture(code)) then
        pcall(icon.SetAllPoints, icon, button)
        button.unrealMapIcon = icon
      else
        if iconOk and icon then pcall(icon.Hide, icon) end
        local badge = FontString(button, "GameFontHighlightSmall", 0, 0, nil, entry.short)
        if badge then
          pcall(badge.ClearAllPoints, badge)
          pcall(badge.SetPoint, badge, "CENTER", button, "CENTER", 0, 0)
          button.unrealMapBadge = badge
        end
      end

      button.unrealMapLanguage = code
      pcall(button.SetScript, button, "OnClick", function()
        if not unrealMapLocale.SetLanguage(code) then return end
        RefreshLanguageFlags()
        -- Printed in the language just chosen: an unreadable line is the
        -- fastest sign the client font lacks its glyphs.
        Print(L("SETTINGS_LANGUAGE_CHANGED", label))
        Print(L("SETTINGS_LANGUAGE_RELOAD"))
      end)
      pcall(button.SetScript, button, "OnEnter", function()
        if not button.unrealMapSelected then ShadeFlag(button, FLAG_SHADE_HOVER, false) end
      end)
      pcall(button.SetScript, button, "OnLeave", function()
        if not button.unrealMapSelected then ShadeFlag(button, FLAG_SHADE_IDLE, false) end
      end)
      table.insert(flagButtons, button)
      table.insert(chrome, button)
    end
  end
  RefreshLanguageFlags()
end

-- Mobile drag: the window follows the cursor from press to release, without
-- waiting for the client's drag events.
local function AttachTouchDrag(handle, frame)
  local function Cursor()
    if type(GetCursorPosition) ~= "function" then return nil end
    local ok, x, y = pcall(GetCursorPosition)
    local scaleOk, scale = pcall(frame.GetEffectiveScale, frame)
    if not ok or type(x) ~= "number" or type(y) ~= "number" then return nil end
    if not scaleOk or type(scale) ~= "number" or scale <= 0 then return nil end
    return x / scale, y / scale
  end

  local dragging = false
  local function Stop()
    if not dragging then return end
    dragging = false
    pcall(handle.SetScript, handle, "OnUpdate", nil)
  end

  pcall(handle.SetScript, handle, "OnMouseDown", function()
    local startX, startY = Cursor()
    if not startX then return end
    local point, x, y = Setting("settingsPoint"), Setting("settingsX"), Setting("settingsY")
    if type(point) ~= "string" or type(x) ~= "number" or type(y) ~= "number" then
      point, x, y = "CENTER", 0, 0
    end
    dragging = true
    pcall(handle.SetScript, handle, "OnUpdate", function()
      local cursorX, cursorY = Cursor()
      if not cursorX then return end
      Store("settingsPoint", point)
      Store("settingsX", x + cursorX - startX)
      Store("settingsY", y + cursorY - startY)
      ApplyStoredPosition()
    end)
  end)
  pcall(handle.SetScript, handle, "OnMouseUp", Stop)
  pcall(handle.SetScript, handle, "OnHide", Stop)
end

local function BuildWindow()
  if window then return window end
  local ok, frame = pcall(CreateFrame, "Frame", WINDOW_NAME, UIParent)
  if not ok or not frame then
    Print(L("SETTINGS_WINDOW_FAILED"))
    return nil
  end
  window = frame
  pcall(frame.SetFrameStrata, frame, "HIGH")
  pcall(frame.EnableMouse, frame, true)
  pcall(frame.SetWidth, frame, CONTENT_WIDTH + PADDING * 2)
  pcall(frame.SetHeight, frame, CONTENT_HEIGHT + HEADER_HEIGHT + FOOTER_HEIGHT)

  -- The diamond-metal housing of SupportPopup.lua.
  local createMetal = unrealMap and unrealMap.CreateMetalFrame
  if createMetal then
    createMetal(frame, CONTENT_WIDTH + PADDING * 2,
      CONTENT_HEIGHT + HEADER_HEIGHT + FOOTER_HEIGHT)
  end
  -- The header and footer rules stop at the metal border.
  local RULE_INSET = 8
  local rules = { { "TOP", -HEADER_HEIGHT }, { "BOTTOM", FOOTER_HEIGHT } }
  local i
  for i = 1, 2 do
    local rule = Solid(frame, "ARTWORK", BORDER[1], BORDER[2], BORDER[3], 1)
    if rule then
      pcall(rule.SetPoint, rule, rules[i][1] .. "LEFT", frame, rules[i][1] .. "LEFT", RULE_INSET, rules[i][2])
      pcall(rule.SetPoint, rule, rules[i][1] .. "RIGHT", frame, rules[i][1] .. "RIGHT", -RULE_INSET, rules[i][2])
      pcall(rule.SetHeight, rule, 1)
    end
  end
  local titleLeft = 2 + PADDING
  local logoOk, logo = pcall(frame.CreateTexture, frame, nil, "OVERLAY")
  if logoOk and logo and pcall(logo.SetTexture, logo, LOGO_TEXTURE) then
    pcall(logo.SetWidth, logo, TITLE_LOGO_SIZE)
    pcall(logo.SetHeight, logo, TITLE_LOGO_SIZE)
    pcall(logo.SetPoint, logo, "LEFT", frame, "TOPLEFT", titleLeft,
      -HEADER_HEIGHT / 2)
    titleLeft = titleLeft + TITLE_LOGO_SIZE + TITLE_LOGO_GAP
  elseif logoOk and logo then
    pcall(logo.Hide, logo)
  end
  local title = FontString(frame, "GameFontNormal", 0, 0, nil, PageTitle())
  if title then
    pcall(title.ClearAllPoints, title)
    pcall(title.SetPoint, title, "LEFT", frame, "TOPLEFT", titleLeft,
      -HEADER_HEIGHT / 2)
  end

  -- Drag handle over the header: a Button child raised by frame level, never
  -- by strata, moved with the warm-up StartMoving/StopMovingOrSizing pair
  -- (frames.movable_drag_requires_button_handle).
  -- The handle stops short of the flag row so the flags stay clickable; when
  -- unrealUI owns the language there is no row and it spans the header.
  local handleInset = HEADER_CLOSE_SIZE > 0
    and HEADER_CLOSE_SIZE - HEADER_CLOSE_OVERHANG or 0
  if not unrealMapLocale.IsFollowingUnrealUI() then
    handleInset = FLAG_RIGHT_INSET
      + table.getn(unrealMapLocale.GetLanguages()) * (FLAG_WIDTH + FLAG_GAP)
  end
  local handleOk, handle = pcall(CreateFrame, "Button", WINDOW_NAME .. "Handle", frame)
  if handleOk and handle then
    pcall(handle.SetPoint, handle, "TOPLEFT", frame, "TOPLEFT", 0, 0)
    pcall(handle.SetPoint, handle, "TOPRIGHT", frame, "TOPRIGHT", -handleInset, 0)
    pcall(handle.SetHeight, handle, HEADER_HEIGHT)
    local levelOk, level = pcall(frame.GetFrameLevel, frame)
    if levelOk and type(level) == "number" then
      pcall(handle.SetFrameLevel, handle, level + 10)
    end
    pcall(handle.EnableMouse, handle, true)
    pcall(handle.RegisterForClicks, handle, "LeftButtonUp")
    if IsMobileClient() then
      AttachTouchDrag(handle, frame)
    else
      pcall(handle.RegisterForDrag, handle, "LeftButton")
      pcall(handle.SetScript, handle, "OnDragStart", function()
        pcall(frame.SetMovable, frame, true)
        pcall(frame.StartMoving, frame)
        pcall(frame.StopMovingOrSizing, frame)
        if not pcall(frame.StartMoving, frame) then
          Print(L("SETTINGS_WINDOW_NOT_MOVABLE"))
        end
      end)
      pcall(handle.SetScript, handle, "OnDragStop", function()
        pcall(frame.StopMovingOrSizing, frame)
        CapturePosition()
      end)
    end
    table.insert(chrome, handle)
  end
  BuildLanguageFlags(frame)

  if HEADER_CLOSE_SIZE > 0 then
    local crossOk, cross = pcall(CreateFrame, "Button", WINDOW_NAME .. "HeaderClose", frame)
    if crossOk and cross then
      pcall(cross.SetWidth, cross, HEADER_CLOSE_SIZE)
      pcall(cross.SetHeight, cross, HEADER_CLOSE_SIZE * CLOSE_ATLAS.aspect)
      pcall(cross.SetPoint, cross, "TOPRIGHT", frame, "TOPRIGHT",
        HEADER_CLOSE_OVERHANG, HEADER_CLOSE_OVERHANG)
      local levelOk, level = pcall(frame.GetFrameLevel, frame)
      if levelOk and type(level) == "number" then
        pcall(cross.SetFrameLevel, cross, level + 20)
      end
      pcall(cross.EnableMouse, cross, true)
      pcall(cross.RegisterForClicks, cross, "LeftButtonUp")
      local function Piece(layer, cell)
        local made, texture = pcall(cross.CreateTexture, cross, nil, layer)
        if not made or not texture then return nil end
        pcall(texture.SetTexture, texture, CLOSE_ATLAS.path)
        pcall(texture.SetTexCoord, texture, cell[1], cell[2], cell[3], cell[4])
        pcall(texture.SetAllPoints, texture, cross)
        return texture
      end
      local face = Piece("ARTWORK", CLOSE_ATLAS.normal)
      local glow = Piece("OVERLAY", CLOSE_ATLAS.highlight)
      if glow then
        local inset = CLOSE_ATLAS.glowInset
        pcall(glow.ClearAllPoints, glow)
        pcall(glow.SetPoint, glow, "TOPLEFT", cross, "TOPLEFT", inset, -inset)
        pcall(glow.SetPoint, glow, "BOTTOMRIGHT", cross, "BOTTOMRIGHT", -inset, inset)
        pcall(glow.SetBlendMode, glow, "ADD")
        pcall(glow.Hide, glow)
      end
      local function Paint(cell, over)
        if face then
          pcall(face.SetTexCoord, face, cell[1], cell[2], cell[3], cell[4])
        end
        Show(glow, over)
      end
      pcall(cross.SetScript, cross, "OnEnter", function() Paint(CLOSE_ATLAS.normal, true) end)
      pcall(cross.SetScript, cross, "OnLeave", function() Paint(CLOSE_ATLAS.normal, false) end)
      pcall(cross.SetScript, cross, "OnMouseDown", function() Paint(CLOSE_ATLAS.pushed, false) end)
      pcall(cross.SetScript, cross, "OnMouseUp", function() Paint(CLOSE_ATLAS.normal, false) end)
      pcall(cross.SetScript, cross, "OnClick", function() Close() end)
      table.insert(chrome, cross)
    end
  end

  -- The red three-slice face of SupportPopup.lua.
  local createRed = unrealMap and unrealMap.CreateRedButton
  local close = createRed and createRed(frame, L("COMMON_CLOSE"), 100,
    function() Close() end, WINDOW_NAME .. "Close")
  if close then
    pcall(close.SetPoint, close, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING, 10)
    table.insert(chrome, close)
  end

  local contentOk, frameContent = pcall(CreateFrame, "Frame", WINDOW_NAME .. "Content", frame)
  if contentOk and frameContent then
    content = frameContent
    pcall(content.SetPoint, content, "TOPLEFT", frame, "TOPLEFT", PADDING, -HEADER_HEIGHT)
    pcall(content.SetPoint, content, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING, FOOTER_HEIGHT)
    pcall(content.EnableMouse, content, false)
  end

  ApplyStoredPosition()
  pcall(frame.Hide, frame)
  return frame
end

local function SetPageShown(shown)
  local i
  if page then
    for i = 1, table.getn(page.widgets) do SetRegionShown(page.widgets[i], shown) end
  end
  for i = 1, table.getn(chrome) do Show(chrome[i], shown) end
end

-- Minimap button ------------------------------------------------------------
--
-- Standalone only; unrealUI already has a settings button that opens the
-- window holding this page. A ringed round button on the minimap's rim.

local function DefaultMinimapAngle()
  return IsMobileClient() and MINIMAP_RING.mobileAngle or MINIMAP_RING.angle
end

-- angle: degrees counter-clockwise from the right; nil reads the saved spot.
local function PlaceMinimapButton(button, angle)
  local minimap = _G["Minimap"]
  if not minimap then return false end
  if type(angle) ~= "number" then angle = Setting("minimapAngle") end
  if type(angle) ~= "number" then angle = DefaultMinimapAngle() end
  pcall(button.ClearAllPoints, button)
  local ok, width = pcall(minimap.GetWidth, minimap)
  if not ok or type(width) ~= "number" or width <= 0 then return false end
  local ratio = 1
  local mapOk, mapScale = pcall(minimap.GetEffectiveScale, minimap)
  local ownOk, ownScale = pcall(button.GetEffectiveScale, button)
  if mapOk and ownOk and type(mapScale) == "number" and type(ownScale) == "number"
      and ownScale > 0 then
    ratio = mapScale / ownScale
  end
  local radians = angle * math.pi / 180
  local radius = (width / 2 + MINIMAP_RING.rimOffset) * ratio
  return pcall(button.SetPoint, button, "CENTER", minimap, "CENTER",
    math.cos(radians) * radius, math.sin(radians) * radius)
end

-- The cursor's angle around the minimap's centre, both in screen pixels: the
-- map's own-unit edges times its effective scale against GetCursorPosition.
local function CursorAngleAroundMinimap()
  local minimap = _G["Minimap"]
  if not minimap or type(GetCursorPosition) ~= "function" then return nil end
  local okLeft, left = pcall(minimap.GetLeft, minimap)
  local okBottom, bottom = pcall(minimap.GetBottom, minimap)
  local okWidth, width = pcall(minimap.GetWidth, minimap)
  local okHeight, height = pcall(minimap.GetHeight, minimap)
  local okScale, scale = pcall(minimap.GetEffectiveScale, minimap)
  local okCursor, x, y = pcall(GetCursorPosition)
  if not (okLeft and okBottom and okWidth and okHeight and okScale and okCursor) then
    return nil
  end
  if type(left) ~= "number" or type(bottom) ~= "number" or type(width) ~= "number"
      or type(height) ~= "number" or type(scale) ~= "number" or scale <= 0
      or type(x) ~= "number" or type(y) ~= "number" then
    return nil
  end
  local dx = x - (left + width / 2) * scale
  local dy = y - (bottom + height / 2) * scale
  if dx == 0 and dy == 0 then return nil end
  local degrees = math.atan2(dy, dx) * 180 / math.pi
  if degrees < 0 then degrees = degrees + 360 end
  return degrees
end

-- No documented mouse-button query: a missing one reads "still held" and
-- OnMouseUp ends the drag.
local function LeftButtonHeld()
  if type(IsMouseButtonDown) ~= "function" then return true end
  local ok, down = pcall(IsMouseButtonDown, "LeftButton")
  if not ok then return true end
  return down and down ~= 0 and true or false
end

-- Press and drag moves the button around the rim; the release saves the
-- angle. Not the client's drag events: the button is a UIParent child, and
-- OnDragStart is only proven for a Button handle parented to what it moves.
-- OnUpdate stays set and is gated by `pressed`, since clearing a script is
-- unreliable here. On mobile a press only arrives with its release, so a tap
-- stays a tap and the button does not drag there.
local MINIMAP_DRAG_THRESHOLD = 6

local function AttachMinimapDrag(button)
  local pressed, moved, startX, startY, angle = false, false, nil, nil, nil
  local function Stop()
    if not pressed then return end
    pressed = false
    if moved and type(angle) == "number" then
      Store("minimapAngle", math.floor(angle + 0.5))
    end
  end
  pcall(button.SetScript, button, "OnMouseDown", function()
    if type(GetCursorPosition) ~= "function" then return end
    local ok, x, y = pcall(GetCursorPosition)
    if not ok or type(x) ~= "number" or type(y) ~= "number" then return end
    pressed, moved, startX, startY, angle = true, false, x, y, nil
  end)
  pcall(button.SetScript, button, "OnMouseUp", Stop)
  pcall(button.SetScript, button, "OnHide", Stop)
  pcall(button.SetScript, button, "OnUpdate", function()
    if not pressed then return end
    if not LeftButtonHeld() then Stop() return end
    if not moved then
      local ok, x, y = pcall(GetCursorPosition)
      if not ok or type(x) ~= "number" or type(y) ~= "number" then return end
      if math.abs(x - startX) < MINIMAP_DRAG_THRESHOLD
          and math.abs(y - startY) < MINIMAP_DRAG_THRESHOLD then
        return
      end
      moved = true
      local tooltip = _G["GameTooltip"]
      if tooltip then pcall(tooltip.Hide, tooltip) end
    end
    local degrees = CursorAngleAroundMinimap()
    if degrees then
      angle = degrees
      PlaceMinimapButton(button, degrees)
    end
  end)
  -- The release that ends a drag is not a click.
  return function()
    if moved then
      moved = false
      return true
    end
    return false
  end
end

local function EnsureMinimapButton()
  if minimapButton then return minimapButton end
  local ok, button = pcall(CreateFrame, "Button", MINIMAP_BUTTON_NAME, UIParent)
  if not ok or not button then return nil end
  minimapButton = button
  local mobile = IsMobileClient()
  local scale = mobile and MINIMAP_RING.mobileScale or 1
  pcall(button.SetWidth, button, MINIMAP_RING.size * scale)
  pcall(button.SetHeight, button, MINIMAP_RING.size * scale)
  pcall(button.SetFrameStrata, button, "MEDIUM")
  local minimap = _G["Minimap"]
  if minimap then
    local levelOk, level = pcall(minimap.GetFrameLevel, minimap)
    if levelOk and type(level) == "number" then
      pcall(button.SetFrameLevel, button, level + 5)
    end
  end
  pcall(button.EnableMouse, button, true)
  pcall(button.RegisterForClicks, button, "LeftButtonUp")

  local iconOk, icon = pcall(button.CreateTexture, button, nil, "BACKGROUND")
  if iconOk and icon then
    pcall(icon.SetTexture, icon, LOGO_TEXTURE)
    pcall(icon.SetWidth, icon, MINIMAP_RING.faceSize * scale)
    pcall(icon.SetHeight, icon, MINIMAP_RING.faceSize * scale)
    pcall(icon.SetPoint, icon, "TOPLEFT", button, "TOPLEFT",
      (mobile and MINIMAP_RING.mobileFaceX or MINIMAP_RING.faceX) * scale,
      (mobile and MINIMAP_RING.mobileFaceY or MINIMAP_RING.faceY) * scale)
  end
  local ringOk, ring = pcall(button.CreateTexture, button, nil, "OVERLAY")
  if ringOk and ring then
    pcall(ring.SetTexture, ring, MINIMAP_RING.ring)
    pcall(ring.SetWidth, ring, MINIMAP_RING.ringSize * scale)
    pcall(ring.SetHeight, ring, MINIMAP_RING.ringSize * scale)
    pcall(ring.SetPoint, ring, "TOPLEFT", button, "TOPLEFT", 0, 0)
  end
  local glowOk, glow = pcall(button.CreateTexture, button, nil, "OVERLAY")
  if not glowOk then glow = nil end
  if glow then
    pcall(glow.SetTexture, glow, MINIMAP_RING.highlight)
    pcall(glow.SetBlendMode, glow, "ADD")
    pcall(glow.SetAllPoints, glow, button)
    pcall(glow.Hide, glow)
  end

  if not PlaceMinimapButton(button) then
    pcall(button.SetPoint, button, "TOPRIGHT", UIParent, "TOPRIGHT", -8, -36)
  end

  local consumeDrag = AttachMinimapDrag(button)
  pcall(button.SetScript, button, "OnClick", function()
    if consumeDrag() then return end
    Toggle()
  end)
  pcall(button.SetScript, button, "OnEnter", function()
    if glow then pcall(glow.Show, glow) end
    local tooltip = _G["GameTooltip"]
    if tooltip then
      pcall(tooltip.SetOwner, tooltip, button, "ANCHOR_LEFT")
      pcall(tooltip.SetText, tooltip, TAB_LABEL, ACCENT[1], ACCENT[2], ACCENT[3])
      pcall(tooltip.AddLine, tooltip, L("MINIMAP_TOOLTIP"), 0.7, 0.7, 0.7)
      pcall(tooltip.AddLine, tooltip, L("MINIMAP_DRAG_HINT"), 0.7, 0.7, 0.7)
      pcall(tooltip.Show, tooltip)
    end
  end)
  pcall(button.SetScript, button, "OnLeave", function()
    if glow then pcall(glow.Hide, glow) end
    local tooltip = _G["GameTooltip"]
    if tooltip then pcall(tooltip.Hide, tooltip) end
  end)

  Show(button, Setting("minimapButton") ~= false)
  return button
end

-- Host resolution -----------------------------------------------------------

-- A group with General and Packs pages where unrealUI supports groups;
-- unrealUI lists a group registered as "unrealmap" as its own category. An
-- older unrealUI without groups gets a single row holding both sections.
local function RegisterWithUnrealUI(hostUI)
  local function Build(parent) return BuildPage(parent, false, { general = true }) end
  local function BuildPacks(parent) return BuildPage(parent, false, { packs = true }) end
  local function BuildAll(parent)
    return BuildPage(parent, false, { general = true, packs = true })
  end
  if type(hostUI.RegisterSettingsGroup) == "function" then
    local ok, group = pcall(hostUI.RegisterSettingsGroup, TAB_ID, TAB_LABEL,
      { after = "profiles", defaultPage = GENERAL_PAGE_ID, icon = LOGO_TEXTURE })
    if not ok or not group then return false end
    local pageOk, entry = pcall(hostUI.RegisterSettingsTab, GENERAL_PAGE_ID,
      L("SETTINGS_PAGE_GENERAL"), Build, { parent = TAB_ID, after = TAB_ID })
    if not pageOk or not entry then return false end
    -- Informational page; General stays registered if unrealUI refuses it.
    pcall(hostUI.RegisterSettingsTab, PACKS_PAGE_ID, L("SETTINGS_PAGE_PACKS"),
      BuildPacks, { parent = TAB_ID, after = GENERAL_PAGE_ID })
    hostPageId = GENERAL_PAGE_ID
    return true
  end
  local ok, entry = pcall(hostUI.RegisterSettingsTab, TAB_ID, TAB_LABEL, BuildAll,
    { after = "profiles", icon = LOGO_TEXTURE })
  if not ok or not entry then return false end
  hostPageId = TAB_ID
  return true
end

local function ResolveHost(force)
  if host then return host end
  local hostUI = UnrealUI()
  if hostUI then
    if RegisterWithUnrealUI(hostUI) then
      host = "unrealui"
      Show(minimapButton, false)
    else
      host = "standalone"
      Print(L("SETTINGS_HOST_REFUSED"))
      EnsureMinimapButton()
    end
  elseif force then
    host = "standalone"
    EnsureMinimapButton()
  end
  return host
end

-- One poll frame, stopped as soon as the host and the language are decided
-- (both within the same grace period). It creates nothing map-related; the first standalone tick shows the minimap button straight
-- away instead of after the full grace period.
local function Now()
  if type(GetTime) ~= "function" then return 0 end
  local ok, value = pcall(GetTime)
  return ok and type(value) == "number" and value or 0
end

local poll = CreateFrame("Frame", "unrealMapSettingsPoll", UIParent)
local pollStarted, pollLast
-- SetScript(type, nil) does not detach a script on this client (UnrealQuest's
-- bootstrap), so the handler also gates itself once both are decided.
local pollDone
poll:SetScript("OnUpdate", function()
  if pollDone then return end
  local now = Now()
  if not pollStarted then
    pollStarted = now
    Print(L("CHAT_LOADED", tostring(unrealMap and unrealMap.version or "?")))
  elseif now - pollLast < HOST_POLL_INTERVAL then
    return
  end
  pollLast = now
  hostWaited = now - pollStarted
  local expired = hostWaited >= HOST_POLL_SECONDS
  if not ResolveHost(expired) and not minimapButton then
    EnsureMinimapButton()
  end
  if host and unrealMapLocale.Resolve(expired) then
    pollDone = true
    poll:SetScript("OnUpdate", nil)
    poll:Hide()
  end
end)

-- Opening and closing -------------------------------------------------------

local function Open()
  local resolved = ResolveHost(true)
  -- Final before any label or the flag row is built.
  unrealMapLocale.Resolve(true)
  if resolved == "unrealui" then
    local hostUI = UnrealUI()
    if hostUI and type(hostUI.OpenSettingsPage) == "function" then
      local ok, opened = pcall(hostUI.OpenSettingsPage, hostPageId)
      if ok and opened then return true end
    end
    if hostUI and type(hostUI.OpenSettings) == "function"
        and pcall(hostUI.OpenSettings, true) then
      return true
    end
    Print(L("SETTINGS_IN_UNREALUI"))
    return false
  end

  if not BuildWindow() or not content then return false end
  if not page then
    local widgets, refresh, bottom = BuildPage(content, true, { general = true, packs = true })
    page = { widgets = widgets or {}, refresh = refresh }
    -- Grows the window to fit both stacked sections, never below its base size.
    local height = CONTENT_HEIGHT
    if type(bottom) == "number" and PADDING - bottom > height then height = PADDING - bottom end
    pcall(window.SetHeight, window, height + HEADER_HEIGHT + FOOTER_HEIGHT)
  end
  SetPageShown(true)
  if type(page.refresh) == "function" then page.refresh() end
  Show(window, true)
  return true
end

local function IsWindowShown()
  if not window or type(window.IsShown) ~= "function" then return false end
  local ok, shown = pcall(window.IsShown, window)
  return ok and shown and true or false
end

Close = function()
  if host == "unrealui" or not window then return false end
  SetPageShown(false)
  Show(window, false)
  return true
end

Toggle = function()
  if host ~= "unrealui" and IsWindowShown() then return Close() end
  return Open()
end

unrealMapSettings = {
  Open = Open,
  Close = Close,
  Toggle = Toggle,
  GetHost = function() return host end,
}

-- Slash command -------------------------------------------------------------

SLASH_UNREALMAP1 = "/umap"
SLASH_UNREALMAP2 = "/unrealmap"
SlashCmdList["UNREALMAP"] = function(message)
  local _, _, command, value = string.find(string.lower(message or ""), "^%s*(%S*)%s*(%S*)")
  if command == "fog" then
    local enabled
    if value == "on" then
      enabled = true
    elseif value == "off" then
      enabled = false
    else
      enabled = Setting("revealFog") ~= true
    end
    if unrealMap and type(unrealMap.SetFogRevealEnabled) == "function" then
      unrealMap.SetFogRevealEnabled(enabled)
    else
      Store("revealFog", enabled)
    end
    if page and type(page.refresh) == "function" then page.refresh() end
    Print(L(enabled and "CHAT_FOG_REMOVED" or "CHAT_FOG_RESTORED"))
  elseif command == "minimap" then
    local shown = Setting("minimapButton") == false
    Store("minimapButton", shown)
    Show(minimapButton, shown)
    Print(L(shown and "CHAT_MINIMAP_SHOWN" or "CHAT_MINIMAP_HIDDEN"))
  elseif command == "ragefire" then
    local enabled = value ~= "off"
    if unrealMap and type(unrealMap.SetRagefireMapActive) == "function" then
      local ok, result = unrealMap.SetRagefireMapActive(enabled)
      Print(result or L(ok and "CHAT_RAGEFIRE_UPDATED" or "CHAT_RAGEFIRE_FAILED"))
    else
      Print(L("CHAT_RAGEFIRE_UNAVAILABLE"))
    end
  elseif command == "dungeon" then
    if unrealMap and type(unrealMap.SetDungeonMapActive) == "function" then
      local ok, result = unrealMap.SetDungeonMapActive(value)
      Print(result or L(ok and "DUNGEON_ENABLED" or "DUNGEON_UNKNOWN", value))
    else
      Print(L("CHAT_RAGEFIRE_UNAVAILABLE"))
    end
  elseif command == "raid" then
    if unrealMap and type(unrealMap.SetRaidMapActive) == "function" then
      local ok, result = unrealMap.SetRaidMapActive(value)
      Print(result or L(ok and "RAID_ENABLED" or "RAID_UNKNOWN", value))
    else
      Print(L("RAID_UNAVAILABLE"))
    end
  elseif command == "bench" then
    local W = unrealMap and unrealMap.MapWindow
    if W and type(W.BenchCommand) == "function" then
      Print(L(W.BenchCommand(value)))
    else
      Print(L("BENCH_UNAVAILABLE"))
    end
  elseif command == "" or command == "config" or command == "settings" then
    Open()
  else
    Print(L("CHAT_HELP"))
  end
end
