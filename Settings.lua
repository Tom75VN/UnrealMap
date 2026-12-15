--[[
unrealMap / Settings.lua

The options pages, and which window draws them. Same contract as
UnrealQuest's Core/Settings.lua, scaled down to two pages: General, and Packs
(the launcher data packs and whether each one is installed).

  * If unrealUI is installed, the pages are registered with its settings window
    (U.RegisterSettingsTab) and use its shared checkbox component, so they look
    and open like every other unrealUI page.
  * Otherwise unrealMap builds its own window, the one UnrealQuest builds
    without unrealUI (user request, 2026-11-30): the metal housing around
    unrealUI's settings surfaces, General and Packs as tabs, and on the mobile
    client the whole screen. A button beside the minimap opens it.

Neither addon depends on the other. unrealUI is detected by POLLING for the
UnrealUI global and type-checking RegisterSettingsTab, not by load order,
IsAddOnLoaded or ADDON_LOADED, none of which has a probed record here. The host
is decided once and never changes during the session.

Nothing here touches map textures; the page only writes unrealMapDB and calls
the unrealMap API.

Language (Locale.lua) follows the same split: under unrealUI the page is drawn
in unrealUI's language and has no selector; standalone, the General tab ends
with a language dropdown. The same poll settles both decisions.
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

-- Standalone window metrics, UnrealQuest's: its header (38, mobile 53), footer
-- and padding. WINDOW_INSET is the metal housing's border, where the page's
-- plate starts; HOUSING_INSET its inner edge, where the visible header starts.
local HEADER_HEIGHT = 38
local FOOTER_HEIGHT = 46
local PADDING = 12
local CONTENT_WIDTH = 496
local CONTENT_HEIGHT = 180
local WINDOW_INSET = 8
local HOUSING_INSET = 5
local TEXT_MARGIN = 12
-- The page's text width under unrealUI; the standalone page takes its own
-- window's (standaloneLayout).
local TEXT_WIDTH = 428
local PACK_HEADER_GAP = 12
local PACK_ROW_HEIGHT = 46
local PACK_ICON_SIZE = 18
local PACK_NOTICE_SIZE = 16
local PACK_STATUS_WIDTH = 92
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
local TITLE_LOGO_SIZE = 26
local TITLE_LOGO_GAP = 6

-- The standalone tab strip and language dropdown, UnrealQuest's.
local TAB_TOP = 7
local TAB_HEIGHT = 20
local TAB_GAP = 6
local TAB_BOTTOM = 12
local DROPDOWN = {
  path = UI_TEXTURES .. "unrealmap-dropdown-menu",
  sheet = 512,
  width = 200, height = 22, rowHeight = 20,
  iconWidth = 16, iconHeight = 12, iconGap = 5,
  -- common-dropdown-c-button states, in texels, and its stretched caps.
  normal = { 431, 509, 1, 79 },
  hover = { 401, 479, 85, 163 },
  open = { 1, 79, 425, 503 },
  cap = 22,
  -- The bed's drawn height over the button's (Forever: 39 around 25).
  bedRatio = 39 / 25,
  arrow = { 321, 345, 165, 175 },
  arrowWidth = 12, arrowHeight = 5, arrowY = -5,
  textInset = 10, rowInset = 6, menuGap = 4, levelRaise = 40,
  textColor = { 1.00, 0.82, 0.00 },
  rowHover = { 0.35, 0.55, 1.0, 0.16 },
  rowSelectedAlpha = 0.16,
}

-- unrealUI's settings surfaces: the panel fill and Forever's
-- Options_InnerFrame recessed plate, a nine-slice of its rims, corners and
-- page field (manifest ui.settingsplate).
local PANEL_FILL = { 0.110, 0.153, 0.188, 0.95 }
local PLATE = {
  path = UI_TEXTURES .. "unrealmap-options-plate",
  sheet = 1024,
  originX = 1, originY = 150,
  width = 886, height = 618,
  left = 8, fieldLeft = 210, right = 30,
  top = 8, bottom = 8,
}

-- Mobile: the window covers the screen and the page is laid out up to twice
-- as big, held to what the screen's height allows; touch controls a little
-- bigger still. designHeight is the tallest tab in desktop units.
local MOBILE_LAYOUT = {
  maxScale = 2,
  controlBoost = 1.1,
  designHeight = 320,
  footer = 12,
  padding = 40,
  tabHeight = 28, tabMinHeight = 48,
  tabText = 13, tabMinText = 22,
}

-- IsAndroidClient is the only mobile build check the client documents.
local function IsMobileClient()
  if type(IsAndroidClient) ~= "function" then return false end
  local ok, mobile = pcall(IsAndroidClient)
  return ok and mobile and mobile ~= 0 and true or false
end

-- Mobile header: a square close button in the top right corner, overlapping
-- the frame border (0: no such button). The full-screen window has no room
-- past its edges: the X fills the header's visible band instead (BuildWindow).
local HEADER_CLOSE_SIZE = 0
-- How far that button reaches past the window's top and right edges.
local HEADER_CLOSE_OVERHANG = 12
if IsMobileClient() then
  HEADER_HEIGHT = 53
  HEADER_CLOSE_SIZE = 44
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
local TAB_FILL = { 0.06, 0.06, 0.06, 0.85 }
local TAB_BORDER = { 0.16, 0.16, 0.16, 1.00 }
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
-- The standalone page: { refresh, groups = { id = widgets }, tabs = { id = tab } }.
local page
local chrome = {}     -- standalone window parts shown/hidden explicitly
local activeTab = "general"
local fullScreen = false -- the mobile window covering the screen
-- The standalone page's width and scale, set with the window (BuildWindow).
local standaloneLayout = { textWidth = CONTENT_WIDTH - TEXT_MARGIN, scale = 1, control = 1 }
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

-- The mobile full-screen page's text: `scale` times each template's desktop
-- size, on its own face. FontString:SetFont first, then a Font object of its
-- own (fonts.setfont_silent_failure). nil: every label keeps its template.
local pageText = {
  scale = nil,
  count = 0,
  sizes = { GameFontNormal = 12, GameFontHighlight = 12,
            GameFontNormalSmall = 10, GameFontHighlightSmall = 10 },
}

local function SizeLabel(label, height)
  if not label then return end
  height = math.floor(height + 0.5)
  local path = "Fonts\\FRIZQT__.TTF"
  if type(label.GetFont) == "function" then
    local ok, read = pcall(label.GetFont, label)
    if ok and type(read) == "string" and string.find(string.lower(read), "^fonts[\\/]") then
      path = read
    end
  end
  if type(label.SetFont) == "function" then
    local ok, accepted = pcall(label.SetFont, label, path, height)
    if ok and accepted ~= false then return end
  end
  if type(CreateFont) ~= "function" or type(label.SetFontObject) ~= "function" then return end
  pageText.count = pageText.count + 1
  local ok, font = pcall(CreateFont, "unrealMapSettingsFont" .. pageText.count)
  if ok and font and pcall(font.SetFont, font, path, height) then
    pcall(label.SetFontObject, label, font)
  end
end

local function FontString(parent, template, x, y, width, text, grey)
  local ok, label = pcall(parent.CreateFontString, parent, nil, "OVERLAY", template)
  if not ok or not label then return nil end
  -- Before any text is set or measured: the page reads its height.
  if pageText.scale then
    SizeLabel(label, (pageText.sizes[template] or 10) * pageText.scale)
  end
  pcall(label.SetPoint, label, "TOPLEFT", parent, "TOPLEFT", x, y)
  pcall(label.SetJustifyH, label, "LEFT")
  if width then pcall(label.SetWidth, label, width) end
  pcall(label.SetShadowOffset, label, 0, 0)
  if grey then pcall(label.SetTextColor, label, grey, grey, grey) end
  pcall(label.SetText, label, text or "")
  return label
end

-- The standalone checkbox: the Modern WoW box and gold tick. Bigger on the
-- mobile page (standaloneLayout).
local function CreateFlatCheckbox(parent, name, text, x, y, width, onChange)
  local ok, box = pcall(CreateFrame, "Button", name, parent)
  if not ok or not box then return nil end
  local size = math.floor(CHECKBOX_SIZE * standaloneLayout.control + 0.5)
  pcall(box.SetWidth, box, size)
  pcall(box.SetHeight, box, size)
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
-- startY is the standalone tab's first offset. The third return value is the
-- page's bottom offset, used to size the standalone window.

local CreateDropdown -- defined with the standalone widgets below

local function BuildPage(parent, standalone, sections, startY)
  local widgets, syncs = {}, {}
  local y = startY or 0
  local scale = standalone and standaloneLayout.scale or 1
  local textWidth = standalone and standaloneLayout.textWidth or TEXT_WIDTH
  local function S(value) return math.floor(value * scale + 0.5) end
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
        textWidth = textWidth - NOTE_INDENT,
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
      if standalone then
        noteIndent = math.floor(CHECKBOX_SIZE * standaloneLayout.control + 0.5) + 6
        rowHeight = S(18)
      end
      control = CreateFlatCheckbox(parent, WINDOW_NAME .. key, text, 0, y,
        textWidth - noteIndent, Changed)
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
      textWidth - noteIndent, text, NOTE_GREY))
    y = y - Measured(label, S(26)) - S(12)
  end

  local function Heading(text)
    local heading = Add(FontString(parent, "GameFontNormal", 0, y, nil, text))
    if heading then pcall(heading.SetTextColor, heading, ACCENT[1], ACCENT[2], ACCENT[3]) end
    y = y - S(22)
  end

  -- A 1px separator across the text column at the current offset.
  local function Rule()
    local rule = Add(Solid(parent, "ARTWORK", RULE[1], RULE[2], RULE[3], RULE[4]))
    if rule then
      pcall(rule.SetPoint, rule, "TOPLEFT", parent, "TOPLEFT", 0, y)
      pcall(rule.SetWidth, rule, textWidth)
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
    local iconSize, statusWidth = S(PACK_ICON_SIZE), S(PACK_STATUS_WIDTH)
    local statusLeft = textWidth - statusWidth - iconSize - 6
    local nameWidth = statusLeft - 8
    local packName = info and L(info.name) or pack
    local title = Add(FontString(parent, "GameFontHighlight", 0, top - S(8), nameWidth, packName))
    local height = S(PACK_ROW_HEIGHT)
    if info then
      local note = Add(FontString(parent, "GameFontHighlightSmall", S(NOTE_INDENT), top - S(26),
        nameWidth - S(NOTE_INDENT), L(info.note), NOTE_GREY))
      local needed = S(26) + Measured(note, S(12)) + S(9)
      if needed > height then height = needed end
    end
    -- Whole pixels, so the icon is not resampled between screen pixels.
    local middle = math.floor(top - height / 2)
    local icon = Icon(PACK_ICON_MISSING, statusLeft, middle + iconSize / 2, iconSize)
    local status = Add(FontString(parent, "GameFontHighlightSmall", 0, 0, statusWidth, ""))
    if status then
      pcall(status.ClearAllPoints, status)
      pcall(status.SetPoint, status, "LEFT", parent, "TOPLEFT",
        statusLeft + iconSize + 6, middle)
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
      -- Switched off in the addon list: its textures are not used.
      local disabled = installed and unrealMap and type(unrealMap.IsPackDisabled) == "function"
        and unrealMap.IsPackDisabled(pack)
      if icon then
        pcall(icon.SetTexture, icon,
          installed and not disabled and PACK_ICON_INSTALLED or PACK_ICON_MISSING)
      end
      if not status then return end
      if disabled then
        pcall(status.SetText, status, L("PACK_DISABLED"))
        pcall(status.SetTextColor, status, NOTE_GREY, NOTE_GREY, NOTE_GREY)
      elseif installed then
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

      -- Standalone only: with unrealUI the language is set there. Each entry
      -- starts with its ASCII code, so a player in a language the client font
      -- cannot draw still finds the way back.
      if not unrealMapLocale.IsFollowingUnrealUI() then
        y = y - S(8)
        local label = Add(FontString(parent, "GameFontHighlightSmall", 0, y, textWidth,
          L("SETTINGS_LANGUAGE"), NOTE_GREY))
        y = y - Measured(label, S(13)) - S(6)
        local items, languages, i = {}, unrealMapLocale.GetLanguages()
        for i = 1, table.getn(languages) do
          local entry = languages[i]
          items[i] = { value = entry.code, text = entry.short .. "  " .. entry.label,
                       icon = unrealMapLocale.FlagTexture(entry.code) }
        end
        local control = CreateDropdown(parent, WINDOW_NAME .. "Language", items, 0, y,
          function(code)
            if not unrealMapLocale.SetLanguage(code) then return end
            -- Printed in the language just chosen: an unreadable line is the
            -- fastest sign the client font lacks its glyphs.
            Print(L("SETTINGS_LANGUAGE_CHANGED", unrealMapLocale.GetLanguageLabel(code)))
            Print(L("SETTINGS_LANGUAGE_RELOAD"))
          end)
        if control then
          Add(control)
          y = y - control.height - S(8)
          table.insert(syncs, function() control.SetValue(unrealMapLocale.GetLanguage()) end)
        end
      end
    end
  end

  if sections.packs then
    -- Gap above the header: clear of the host's title rule on its own page,
    -- or of the General options when stacked below them. The standalone tab
    -- strip leaves its own.
    if sections.general then
      y = y - 14
    elseif not standalone then
      y = y - PACK_HEADER_GAP
    end
    local packs = unrealMap and type(unrealMap.GetPacks) == "function"
      and unrealMap.GetPacks() or {}
    local total = table.getn(packs)

    -- Header: the heading on the left, "N of M packs installed" on the right.
    local countWidth = S(PACK_COUNT_WIDTH)
    local count = Add(FontString(parent, "GameFontHighlightSmall",
      textWidth - countWidth, y - 2, countWidth, "", NOTE_GREY))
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
    y = y - S(12)
    local noticeSize = S(PACK_NOTICE_SIZE)
    Icon(PACK_ICON_NOTICE, 0, y + S(3), noticeSize)
    local hint = Add(FontString(parent, "GameFontHighlightSmall", noticeSize + 6, y,
      textWidth - noticeSize - 6, L("SETTINGS_PACKS_NOTE"), NOTE_GREY))
    y = y - Measured(hint, S(12)) - S(12)
  end

  local function Refresh()
    local i
    for i = 1, table.getn(syncs) do syncs[i]() end
  end
  return widgets, Refresh, y
end

-- Standalone window ---------------------------------------------------------

local function ApplyStoredPosition()
  -- The full-screen window covers the screen; the saved spot is left alone.
  if fullScreen then
    pcall(window.ClearAllPoints, window)
    pcall(window.SetPoint, window, "CENTER", UIParent, "CENTER", 0, 0)
    return
  end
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

-- Standalone widgets ----------------------------------------------------------

-- One tab of the strip: a flat box whose outline, wash and label turn to the
-- accent while selected, the outline alone on hover.
local function CreateTab(parent, name, text, x, y, width, height, onClick)
  local ok, button = pcall(CreateFrame, "Button", name, parent)
  if not ok or not button then return nil end
  pcall(button.SetWidth, button, width)
  pcall(button.SetHeight, button, height)
  pcall(button.SetPoint, button, "TOPLEFT", parent, "TOPLEFT", x, y)
  pcall(button.EnableMouse, button, true)
  pcall(button.RegisterForClicks, button, "LeftButtonUp")
  local fill = Solid(button, "BACKGROUND", TAB_FILL[1], TAB_FILL[2], TAB_FILL[3], TAB_FILL[4])
  if fill then pcall(fill.SetAllPoints, fill, button) end
  -- 1px edges drawn as textures; this client does not rasterize fractional
  -- backdrop edges.
  local sides = { { "TOPLEFT", "TOPRIGHT", "SetHeight" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
                  { "TOPLEFT", "BOTTOMLEFT", "SetWidth" }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" } }
  local edges, i = {}
  for i = 1, 4 do
    local edge = Solid(button, "BORDER", TAB_BORDER[1], TAB_BORDER[2], TAB_BORDER[3], 1)
    if edge then
      pcall(edge.SetPoint, edge, sides[i][1], button, sides[i][1], 0, 0)
      pcall(edge.SetPoint, edge, sides[i][2], button, sides[i][2], 0, 0)
      pcall(edge[sides[i][3]], edge, 1)
      table.insert(edges, edge)
    end
  end
  local label = FontString(button, "GameFontHighlightSmall", 0, 0, nil, text)
  if label then
    if fullScreen then
      SizeLabel(label, math.max(MOBILE_LAYOUT.tabText * standaloneLayout.scale,
        MOBILE_LAYOUT.tabMinText))
    end
    pcall(label.ClearAllPoints, label)
    pcall(label.SetPoint, label, "CENTER", button, "CENTER", 0, -2)
    pcall(label.SetJustifyH, label, "CENTER")
  end
  local tab = { button = button, selected = false }
  local function Paint(over)
    local outline = (tab.selected or over) and ACCENT or TAB_BORDER
    local wash = tab.selected and ACCENT or TAB_FILL
    local k
    for k = 1, table.getn(edges) do
      pcall(edges[k].SetVertexColor, edges[k], outline[1], outline[2], outline[3], 1)
    end
    if fill then
      pcall(fill.SetVertexColor, fill, wash[1], wash[2], wash[3],
        tab.selected and 0.10 or TAB_FILL[4])
    end
    if label then
      if tab.selected then
        pcall(label.SetTextColor, label, 0.95, 0.78, 0.12)
      else
        pcall(label.SetTextColor, label, 0.90, 0.90, 0.90)
      end
    end
  end
  tab.SetSelected = function(selected)
    tab.selected = selected and true or false
    Paint(false)
  end
  pcall(button.SetScript, button, "OnEnter", function() Paint(true) end)
  pcall(button.SetScript, button, "OnLeave", function() Paint(false) end)
  pcall(button.SetScript, button, "OnClick", function() onClick() end)
  Paint(false)
  return tab
end

-- The recessed plate the page sits on, between the header and the footer.
-- left / top / right / bottom: its insets from the frame's edges.
local function DrawPlate(frame, left, top, right, bottom)
  local t = PLATE
  local function U(texel) return (t.originX + texel) / t.sheet end
  local function V(texel) return (t.originY + texel) / t.sheet end
  local columns = {
    { U(0), U(t.left), "LEFT", left, "LEFT", left + t.left },
    { U(t.fieldLeft), U(t.width - t.right), "LEFT", left + t.left, "RIGHT", -(right + t.right) },
    { U(t.width - t.right), U(t.width), "RIGHT", -(right + t.right), "RIGHT", -right },
  }
  local rows = {
    { V(0), V(t.top), "TOP", -top, "TOP", -(top + t.top) },
    { V(t.top), V(t.height - t.bottom), "TOP", -(top + t.top), "BOTTOM", bottom + t.bottom },
    { V(t.height - t.bottom), V(t.height), "BOTTOM", bottom + t.bottom, "BOTTOM", bottom },
  }
  local column, row
  for column = 1, 3 do
    for row = 1, 3 do
      local c, r = columns[column], rows[row]
      local ok, piece = pcall(frame.CreateTexture, frame, nil, "ARTWORK")
      if ok and piece then
        pcall(piece.SetTexture, piece, t.path)
        pcall(piece.SetTexCoord, piece, c[1], c[2], r[1], r[2])
        pcall(piece.SetPoint, piece, "TOPLEFT", frame, r[3] .. c[3], c[4], r[4])
        pcall(piece.SetPoint, piece, "BOTTOMRIGHT", frame, r[5] .. c[5], c[6], r[6])
      end
    end
  end
end

-- The language dropdown: Forever's settings dropdown face over a list of rows
-- on its menu bed, owned regions only. items: { value, text, icon }, the icon
-- (a flag) drawn before the text. SetRegionShown drives it through
-- uuiSetShown; parent visibility is not relied on.
CreateDropdown = function(parent, name, items, x, y, onSelect)
  local ok, face = pcall(CreateFrame, "Button", name, parent)
  if not ok or not face then return nil end
  local menuOk, menu = pcall(CreateFrame, "Frame", name .. "Menu", parent)
  if not menuOk or not menu then return nil end
  local art = DROPDOWN
  local function C(value) return math.floor(value * standaloneLayout.control + 0.5) end
  local width, height, rowHeight = C(art.width), C(art.height), C(art.rowHeight)
  local iconWidth, iconHeight, iconGap = C(art.iconWidth), C(art.iconHeight), C(art.iconGap)
  pcall(face.SetWidth, face, width)
  pcall(face.SetHeight, face, height)
  pcall(face.SetPoint, face, "TOPLEFT", parent, "TOPLEFT", x, y)
  pcall(face.EnableMouse, face, true)
  pcall(face.RegisterForClicks, face, "LeftButtonUp")
  local control = { button = face, height = height, rows = {}, open = false, shown = true,
                    over = false }

  local function Piece(layer)
    local made, texture = pcall(face.CreateTexture, face, nil, layer)
    if not made or not texture then return nil end
    pcall(texture.SetTexture, texture, art.path)
    return texture
  end
  local function Cut(texture, x0, x1, y0, y1)
    if texture then
      pcall(texture.SetTexCoord, texture, x0 / art.sheet, x1 / art.sheet,
        y0 / art.sheet, y1 / art.sheet)
    end
  end
  local bed = height * art.bedRatio
  local overhang = (bed - height) / 2
  local cap = art.cap * bed / (art.normal[4] - art.normal[3])
  local left, middle, right = Piece("BACKGROUND"), Piece("BACKGROUND"), Piece("BACKGROUND")
  pcall(function()
    left:SetWidth(cap)
    left:SetHeight(bed)
    left:SetPoint("TOPLEFT", face, "TOPLEFT", -overhang, overhang)
    right:SetWidth(cap)
    right:SetHeight(bed)
    right:SetPoint("TOPRIGHT", face, "TOPRIGHT", overhang, overhang)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
  end)
  local arrow = Piece("OVERLAY")
  Cut(arrow, art.arrow[1], art.arrow[2], art.arrow[3], art.arrow[4])
  pcall(function()
    local scale = height / 25
    arrow:SetWidth(art.arrowWidth * scale)
    arrow:SetHeight(art.arrowHeight * scale)
    arrow:SetPoint("BOTTOM", face, "BOTTOM", 0, art.arrowY * scale)
    arrow:Hide()
  end)

  -- A flag and a label on a button; returns the painter for an item and the
  -- label.
  local function Entry(button, inset, template)
    local made, icon = pcall(button.CreateTexture, button, nil, "OVERLAY")
    if not made then icon = nil end
    if icon then
      pcall(icon.SetWidth, icon, iconWidth)
      pcall(icon.SetHeight, icon, iconHeight)
      pcall(icon.SetPoint, icon, "LEFT", button, "LEFT", inset, 0)
    end
    local label = FontString(button, template, 0, 0, nil, "")
    local function Set(item)
      local drawn = icon and item.icon and pcall(icon.SetTexture, icon, item.icon)
      Show(icon, drawn)
      if not label then return end
      pcall(label.ClearAllPoints, label)
      pcall(label.SetPoint, label, "LEFT", button, "LEFT",
        drawn and inset + iconWidth + iconGap or inset, 0)
      pcall(label.SetText, label, item.text)
    end
    return Set, label
  end
  local SetFace, faceLabel = Entry(face, art.textInset, "GameFontNormalSmall")
  if faceLabel then
    pcall(faceLabel.SetTextColor, faceLabel, art.textColor[1], art.textColor[2], art.textColor[3])
  end

  pcall(menu.SetWidth, menu, width)
  pcall(menu.SetHeight, menu, table.getn(items) * rowHeight)
  pcall(menu.SetPoint, menu, "TOPLEFT", face, "BOTTOMLEFT", 0, -art.menuGap)
  pcall(menu.EnableMouse, menu, false)
  local menuArt
  if unrealMap and type(unrealMap.MenuNineSlice) == "function" then
    menuArt = unrealMap.MenuNineSlice(menu, menu, 0.5)
  end

  local function Paint()
    local cell = art.normal
    if control.open then cell = art.open elseif control.over then cell = art.hover end
    Cut(left, cell[1], cell[1] + art.cap, cell[3], cell[4])
    Cut(middle, cell[1] + art.cap, cell[2] - art.cap, cell[3], cell[4])
    Cut(right, cell[2] - art.cap, cell[2], cell[3], cell[4])
    Show(arrow, control.shown and (control.open or control.over))
    local i
    for i = 1, table.getn(control.rows) do
      local row = control.rows[i]
      local selected = row.item.value == control.value
      Show(row.bar, selected)
      if row.label then
        if selected then
          pcall(row.label.SetTextColor, row.label, ACCENT[1], ACCENT[2], ACCENT[3])
        else
          pcall(row.label.SetTextColor, row.label, 1, 1, 1)
        end
      end
      if selected then SetFace(row.item) end
    end
  end

  local function ShowMenu()
    local shown = control.open and control.shown
    Show(menu, shown)
    Show(menuArt, shown)
    local i
    for i = 1, table.getn(control.rows) do Show(control.rows[i].button, shown) end
  end

  local function SetOpen(open)
    control.open = open and true or false
    if control.open then
      -- Over the options below it, the bed one level under its rows.
      local levelOk, level = pcall(face.GetFrameLevel, face)
      if levelOk and type(level) == "number" then
        level = level + art.levelRaise
        pcall(menu.SetFrameLevel, menu, level - 2)
        if menuArt then pcall(menuArt.SetFrameLevel, menuArt, level - 1) end
        local i
        for i = 1, table.getn(control.rows) do
          pcall(control.rows[i].button.SetFrameLevel, control.rows[i].button, level)
        end
      end
    end
    Paint()
    ShowMenu()
  end

  local i
  for i = 1, table.getn(items) do
    local item = items[i]
    local rowOk, button = pcall(CreateFrame, "Button", name .. "Item" .. i, parent)
    if rowOk and button then
      pcall(button.SetWidth, button, width)
      pcall(button.SetHeight, button, rowHeight)
      pcall(button.SetPoint, button, "TOPLEFT", menu, "TOPLEFT", 0, -(i - 1) * rowHeight)
      pcall(button.EnableMouse, button, true)
      pcall(button.RegisterForClicks, button, "LeftButtonUp")
      local row = { button = button, item = item }
      row.bar = Solid(button, "BORDER", ACCENT[1], ACCENT[2], ACCENT[3], art.rowSelectedAlpha)
      if row.bar then pcall(row.bar.SetAllPoints, row.bar, button) end
      local glow = Solid(button, "ARTWORK", art.rowHover[1], art.rowHover[2], art.rowHover[3],
        art.rowHover[4])
      if glow then pcall(glow.SetAllPoints, glow, button) end
      Show(glow, false)
      local SetRow
      SetRow, row.label = Entry(button, art.rowInset, "GameFontHighlightSmall")
      SetRow(item)
      pcall(button.SetScript, button, "OnEnter", function() Show(glow, true) end)
      pcall(button.SetScript, button, "OnLeave", function() Show(glow, false) end)
      pcall(button.SetScript, button, "OnClick", function()
        local changed = control.value ~= item.value
        control.value = item.value
        Show(glow, false)
        SetOpen(false)
        if changed then onSelect(item.value) end
      end)
      table.insert(control.rows, row)
    end
  end

  -- The face, menu and rows as wide as the longest entry, up to `width`.
  local function Fit()
    local widest, k = 0
    for k = 1, table.getn(control.rows) do
      local label = control.rows[k].label
      if label and type(label.GetStringWidth) == "function" then
        local measured, value = pcall(label.GetStringWidth, label)
        if measured and type(value) == "number" and value > widest then widest = value end
      end
    end
    if widest <= 0 then return end
    local fitted = math.ceil(widest + iconWidth + iconGap + art.textInset * 2 + 4)
    if fitted > width then fitted = width end
    pcall(face.SetWidth, face, fitted)
    pcall(menu.SetWidth, menu, fitted)
    for k = 1, table.getn(control.rows) do
      pcall(control.rows[k].button.SetWidth, control.rows[k].button, fitted)
    end
  end

  pcall(face.SetScript, face, "OnEnter", function()
    control.over = true
    Paint()
  end)
  pcall(face.SetScript, face, "OnLeave", function()
    control.over = false
    Paint()
  end)
  pcall(face.SetScript, face, "OnClick", function() SetOpen(not control.open) end)
  control.SetValue = function(value)
    control.value = value
    Fit()
    Paint()
  end
  control.uuiSetShown = function(shown)
    control.shown = shown and true or false
    if not control.shown then control.open, control.over = false, false end
    Show(face, control.shown)
    Paint()
    ShowMenu()
  end
  ShowMenu()
  return control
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

-- UIParent's size in its own units; nil while it cannot be read.
local function ScreenSize()
  local function Read(method)
    local ok, value = pcall(function() return UIParent[method](UIParent) end)
    return ok and tonumber(value) or nil
  end
  local left, right = Read("GetLeft"), Read("GetRight")
  local top, bottom = Read("GetTop"), Read("GetBottom")
  local width, height
  if left and right and top and bottom then
    width, height = right - left, top - bottom
  else
    width, height = Read("GetWidth"), Read("GetHeight")
  end
  if not width or not height or width <= 0 or height <= 0 then return nil end
  return width, height
end

local function BuildWindow()
  if window then return window end
  local width = CONTENT_WIDTH + PADDING * 2
  local height = CONTENT_HEIGHT + HEADER_HEIGHT + FOOTER_HEIGHT
  local footer, padding = FOOTER_HEIGHT, PADDING
  -- Mobile: the window covers the whole screen, without a footer (its corner
  -- X closes it), and the page is laid out bigger. A screen that cannot be
  -- measured, or is no bigger than the desktop window, keeps the latter.
  if IsMobileClient() then
    local mobile = MOBILE_LAYOUT
    local screenWidth, screenHeight = ScreenSize()
    if screenWidth and screenWidth > width and screenHeight > height then
      local contentHeight = math.floor(screenHeight) - HEADER_HEIGHT - mobile.footer
      local scale = math.min(mobile.maxScale, contentHeight / mobile.designHeight)
      if scale > 1 then
        fullScreen = true
        width, height = math.floor(screenWidth), math.floor(screenHeight)
        footer, padding = mobile.footer, mobile.padding
        standaloneLayout = { textWidth = width - padding * 2, scale = scale,
                             control = scale * mobile.controlBoost }
        -- The X fills the header's visible band, the housing's inner edge to
        -- the plate.
        HEADER_CLOSE_SIZE = (HEADER_HEIGHT - HOUSING_INSET) / CLOSE_ATLAS.aspect
        HEADER_CLOSE_OVERHANG = -HOUSING_INSET
      end
    end
  end

  local ok, frame = pcall(CreateFrame, "Frame", WINDOW_NAME, UIParent)
  if not ok or not frame then
    Print(L("SETTINGS_WINDOW_FAILED"))
    return nil
  end
  window = frame
  -- The highest strata below TOOLTIP: over the mobile HUD and other dialogs.
  pcall(frame.SetFrameStrata, frame, "FULLSCREEN_DIALOG")
  pcall(frame.EnableMouse, frame, true)
  pcall(frame.SetWidth, frame, width)
  pcall(frame.SetHeight, frame, height)

  -- The diamond-metal housing of SupportPopup.lua around unrealUI's settings
  -- surfaces: the blue-grey fill and the recessed plate under the page.
  local createMetal = unrealMap and unrealMap.CreateMetalFrame
  if createMetal then createMetal(frame, width, height, PANEL_FILL) end
  DrawPlate(frame, WINDOW_INSET, HEADER_HEIGHT, WINDOW_INSET, footer)
  -- Centred in the header's visible band, under the housing's inner edge.
  local titleY = -(HOUSING_INSET + (HEADER_HEIGHT - HOUSING_INSET) / 2)
  local titleLeft = 2 + PADDING
  local logoOk, logo = pcall(frame.CreateTexture, frame, nil, "OVERLAY")
  if logoOk and logo and pcall(logo.SetTexture, logo, LOGO_TEXTURE) then
    pcall(logo.SetWidth, logo, TITLE_LOGO_SIZE)
    pcall(logo.SetHeight, logo, TITLE_LOGO_SIZE)
    pcall(logo.SetPoint, logo, "LEFT", frame, "TOPLEFT", titleLeft, titleY)
    titleLeft = titleLeft + TITLE_LOGO_SIZE + TITLE_LOGO_GAP
  elseif logoOk and logo then
    pcall(logo.Hide, logo)
  end
  local title = FontString(frame, "GameFontNormalLarge", 0, 0, nil, PageTitle())
  if title then
    pcall(title.ClearAllPoints, title)
    pcall(title.SetPoint, title, "LEFT", frame, "TOPLEFT", titleLeft, titleY)
  end

  -- Drag handle over the header: a Button child raised by frame level, never
  -- by strata, moved with the warm-up StartMoving/StopMovingOrSizing pair
  -- (frames.movable_drag_requires_button_handle).
  -- The handle stops short of the corner close button. A full-screen window
  -- has nowhere to go and no handle.
  local handleInset = HEADER_CLOSE_SIZE > 0
    and HEADER_CLOSE_SIZE - HEADER_CLOSE_OVERHANG or 0
  local handleOk, handle
  if not fullScreen then
    handleOk, handle = pcall(CreateFrame, "Button", WINDOW_NAME .. "Handle", frame)
  end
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

  -- The red three-slice face of SupportPopup.lua, in the desktop footer.
  local createRed = unrealMap and unrealMap.CreateRedButton
  local close = not fullScreen and createRed and createRed(frame, L("COMMON_CLOSE"), 100,
    function() Close() end, WINDOW_NAME .. "Close")
  if close then
    pcall(close.SetPoint, close, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING, 10)
    table.insert(chrome, close)
  end

  local contentOk, frameContent = pcall(CreateFrame, "Frame", WINDOW_NAME .. "Content", frame)
  if contentOk and frameContent then
    content = frameContent
    pcall(content.SetPoint, content, "TOPLEFT", frame, "TOPLEFT", padding, -HEADER_HEIGHT)
    pcall(content.SetPoint, content, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -padding, footer)
    pcall(content.EnableMouse, content, false)
  end
  -- From here on, only the page's labels are made.
  if fullScreen then pageText.scale = standaloneLayout.scale end

  ApplyStoredPosition()
  pcall(frame.Hide, frame)
  return frame
end

-- The shown tab's widgets only.
local function ApplyTab()
  local id, tab, widgets, i
  for id, widgets in pairs(page.groups) do
    for i = 1, table.getn(widgets) do SetRegionShown(widgets[i], id == activeTab) end
  end
  for id, tab in pairs(page.tabs) do tab.SetSelected(id == activeTab) end
end

local function SetPageShown(shown)
  local id, tab, widgets, i
  if page then
    for id, tab in pairs(page.tabs) do Show(tab.button, shown) end
    if shown then
      ApplyTab()
    else
      for id, widgets in pairs(page.groups) do
        for i = 1, table.getn(widgets) do SetRegionShown(widgets[i], false) end
      end
    end
  end
  for i = 1, table.getn(chrome) do Show(chrome[i], shown) end
end

-- The standalone page: the tab strip, then each section at the same offset.
-- The desktop window grows to fit the taller one, never below its base size.
local function EnsurePage()
  if page then return page end
  local scale, textWidth = standaloneLayout.scale, standaloneLayout.textWidth
  local tabHeight = TAB_HEIGHT
  if fullScreen then
    tabHeight = math.max(math.floor(MOBILE_LAYOUT.tabHeight * scale), MOBILE_LAYOUT.tabMinHeight)
  end
  page = { groups = {}, tabs = {} }
  local refreshes = {}
  local specs = { { "general", "SETTINGS_PAGE_GENERAL" }, { "packs", "SETTINGS_PAGE_PACKS" } }
  local count = table.getn(specs)
  local tabWidth = math.floor((textWidth - TAB_GAP * (count - 1)) / count)
  local tabTop = -math.floor(TAB_TOP * scale)
  local top = tabTop - tabHeight - math.floor(TAB_BOTTOM * scale)
  local lowest, i = 0
  for i = 1, count do
    local id = specs[i][1]
    page.tabs[id] = CreateTab(content, WINDOW_NAME .. "Tab" .. i, L(specs[i][2]),
      (i - 1) * (tabWidth + TAB_GAP), tabTop, tabWidth, tabHeight, function()
        activeTab = id
        ApplyTab()
      end)
    local widgets, refresh, bottom = BuildPage(content, true, { [id] = true }, top)
    page.groups[id] = widgets
    table.insert(refreshes, refresh)
    if type(bottom) == "number" and bottom < lowest then lowest = bottom end
  end
  page.refresh = function()
    local k
    for k = 1, table.getn(refreshes) do refreshes[k]() end
  end
  if not fullScreen then
    pcall(window.SetHeight, window,
      math.max(CONTENT_HEIGHT, PADDING - lowest) + HEADER_HEIGHT + FOOTER_HEIGHT)
  end
  return page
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
  -- Final before any label or the language dropdown is built.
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
  EnsurePage()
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
  -- The value is the rest of the line: dungeon names have several words.
  local _, _, command, value = string.find(string.lower(message or ""), "^%s*(%S*)%s*(.-)%s*$")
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
      Print(result or L(ok and "CHAT_DUNGEON_UPDATED" or "CHAT_DUNGEON_FAILED"))
    else
      Print(L("CHAT_DUNGEON_UNAVAILABLE"))
    end
  elseif command == "dungeon" then
    if unrealMap and type(unrealMap.SetDungeonMapActive) == "function" then
      local ok, result = unrealMap.SetDungeonMapActive(value)
      Print(result or L(ok and "DUNGEON_ENABLED" or "DUNGEON_UNKNOWN", value))
    else
      Print(L("CHAT_DUNGEON_UNAVAILABLE"))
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
