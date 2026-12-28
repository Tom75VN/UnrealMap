--[[
unrealMap / Settings.lua

The options pages, and which window draws them. Same contract as
UnrealQuest's Core/Settings.lua, scaled down to two pages: General, and Packs
(the launcher data packs and whether each one is installed).

  * If unrealUI is installed, the pages are registered with its settings window
    (U.RegisterSettingsTab) and use its shared controls, so they look and open
    like every other unrealUI page.
  * Otherwise they are registered the same way with the settings window the
    Unreal addons share, a copy of unrealUI's (libs/UnrealSettings, the global
    UnrealSettings), which lists the other Unreal addons beside this one. On
    the mobile client that window is a touch one, with the rows of
    SettingsTouch.lua. A button beside the minimap opens it.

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
  unrealMap_World_zhCN = { name = "PACK_CHINESE_NAME", note = "PACK_CHINESE_NOTE" },
  unrealMap_Unexplored = { name = "PACK_UNEXPLORED_NAME", note = "PACK_UNEXPLORED_NOTE" },
  unrealMap_Instances = { name = "PACK_INSTANCES_NAME", note = "PACK_INSTANCES_NOTE" },
}

-- Packs page icons (manifest ui.packicons), bound only when the page is built.
local UI_TEXTURES = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\"
local PACK_ICON_INSTALLED = UI_TEXTURES .. "unrealmap-pack-installed"
local PACK_ICON_MISSING = UI_TEXTURES .. "unrealmap-pack-missing"
local PACK_ICON_NOTICE = UI_TEXTURES .. "unrealmap-pack-notice"

local CONTROL_NAME = "unrealMapSettings"
local MINIMAP_BUTTON_NAME = "unrealMapMinimapButton"
local LOGO_TEXTURE = "Interface\\AddOns\\unrealMap\\Media\\Textures\\UI\\uM_logo"
local PLAIN_TEXTURE = "Interface\\Buttons\\WHITE8X8"

local TEXT_WIDTH = 428
local PACK_HEADER_GAP = 12
local PACK_ROW_HEIGHT = 46
local PACK_ICON_SIZE = 18
local PACK_NOTICE_SIZE = 16
local PACK_STATUS_WIDTH = 92
local PACK_COUNT_WIDTH = 200
local NOTE_INDENT = 20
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

-- IsAndroidClient is the only mobile build check the client documents.
local function IsMobileClient()
  if type(IsAndroidClient) ~= "function" then return false end
  local ok, mobile = pcall(IsAndroidClient)
  return ok and mobile and mobile ~= 0 and true or false
end

local HOST_POLL_INTERVAL = 0.5
-- unrealUI may still be starting this long after the first frame.
local HOST_POLL_SECONDS = 15
-- Every addon file has run by the first frame: with no unrealUI table by then,
-- there is none to wait for.
local HOST_ABSENT_SECONDS = 3

local ACCENT = { 0.96, 0.68, 0.04, 1.00 }
local ACCENT_HEX = "f5ae0a"
local INSTALLED = { 0.36, 0.84, 0.28 }
local INSTALLED_HEX = "5cd648"
local RULE = { 0.24, 0.24, 0.24, 1.00 }
local NOTE_GREY = 0.70

local DEFAULTS = {
  revealFog = true,
  minimapButton = true,
  hideMarkersOnMove = false,
}

local host            -- nil while undecided, then "unrealui" or "standalone"
local hostTable       -- the window's calls: unrealUI's or the shared one's
local hostPageId      -- the page it opens: the group's page or the tab
local Toggle          -- defined with opening and closing below
local SetMinimapButtonShown -- defined with host resolution below
local hostWaited = 0
local minimapButton

-- Saved settings ------------------------------------------------------------

-- Read at call time, never cached at file scope: the saved table may be
-- assigned after this file runs.
local function Setting(key)
  local db = _G["unrealMapDB"]
  if type(db) == "table" and db[key] ~= nil then return db[key] end
  return DEFAULTS[key]
end

local function Saved()
  if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
  return unrealMapDB
end

local function Store(key, value)
  Saved()[key] = value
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

-- unrealUI's namespace, only if it carries the function this needs.
local function UnrealUI()
  local found = _G["UnrealUI"]
  if type(found) ~= "table" or type(found.RegisterSettingsTab) ~= "function" then
    return nil
  end
  return found
end

-- The window the Unreal addons share. Looked up on each use: a newer copy of
-- the library, in an addon loaded later, may have taken it over.
local function SharedWindow()
  local found = _G["UnrealSettings"]
  return type(found) == "table" and type(found.RegisterSettingsTab) == "function" and found or nil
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

local function Solid(parent, layer, r, g, b, a)
  local ok, texture = pcall(parent.CreateTexture, parent, nil, layer)
  if not ok or not texture then return nil end
  pcall(texture.SetTexture, texture, PLAIN_TEXTURE)
  pcall(texture.SetVertexColor, texture, r, g, b, a or 1)
  return texture
end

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

-- The page ------------------------------------------------------------------
--
-- unrealUI's contract (modules/settings.lua, RegisterSettingsTab):
-- build(parent) returns the regions the page owns and a refresh function run
-- on every open. The shared window honours the same contract.
--
-- sections selects what the page holds: { general = true, packs = true }.

-- standalone: without unrealUI, which has its own language and settings button.
-- controls: the calls of the window holding the page.
local function BuildPage(parent, controls, standalone, sections)
  local widgets, syncs = {}, {}
  local y = 0
  local textWidth = TEXT_WIDTH

  local function Add(region)
    if region then table.insert(widgets, region) end
    return region
  end

  -- One bound option, drawn with the host's shared checkbox.
  local function Checkbox(key, text, onChange)
    local function Changed(checked)
      if type(onChange) == "function" then
        onChange(checked)
      else
        Store(key, checked and true or false)
      end
    end
    -- An unrealUI without the component: the shared window's.
    local shared = SharedWindow()
    local create = controls.CreateCheckbox or shared and shared.CreateCheckbox
    if type(create) ~= "function" then return end
    local ok, control = pcall(create, parent, {
      name = CONTROL_NAME .. key,
      text = text,
      textWidth = textWidth - NOTE_INDENT,
      value = Setting(key) and true or false,
      onChange = Changed,
    })
    if not ok or not control then return end
    control.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    Add(control)
    y = y - 18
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
    local label = Add(FontString(parent, "GameFontHighlightSmall", NOTE_INDENT, y,
      textWidth - NOTE_INDENT, text, NOTE_GREY))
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
    local iconSize, statusWidth = PACK_ICON_SIZE, PACK_STATUS_WIDTH
    local statusLeft = textWidth - statusWidth - iconSize - 6
    local nameWidth = statusLeft - 8
    local packName = info and L(info.name) or pack
    local title = Add(FontString(parent, "GameFontHighlight", 0, top - 8, nameWidth, packName))
    local height = PACK_ROW_HEIGHT
    if info then
      local note = Add(FontString(parent, "GameFontHighlightSmall", NOTE_INDENT, top - 26,
        nameWidth - NOTE_INDENT, L(info.note), NOTE_GREY))
      local needed = 26 + Measured(note, 12) + 9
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
      Checkbox("minimapButton", L("SETTINGS_MINIMAP_BUTTON"), SetMinimapButtonShown)

      -- Standalone only: with unrealUI the language is set there. Each entry
      -- starts with its ASCII code, so a player in a language the client font
      -- cannot draw still finds the way back.
      if not unrealMapLocale.IsFollowingUnrealUI() then
        y = y - 8
        local label = Add(FontString(parent, "GameFontHighlightSmall", 0, y, textWidth,
          L("SETTINGS_LANGUAGE"), NOTE_GREY))
        y = y - Measured(label, 13) - 6
        local items, languages, i = {}, unrealMapLocale.GetLanguages()
        for i = 1, table.getn(languages) do
          local entry = languages[i]
          items[i] = { value = entry.code, text = entry.short .. "  " .. entry.label,
                       icon = unrealMapLocale.FlagTexture(entry.code) }
        end
        local ok, control = pcall(controls.CreateDropdown, parent, {
          name = CONTROL_NAME .. "Language", items = items, value = unrealMapLocale.GetLanguage(),
          onChange = function(code)
            if not unrealMapLocale.SetLanguage(code) then return end
            -- Printed in the language just chosen: an unreadable line is the
            -- fastest sign the client font lacks its glyphs.
            Print(L("SETTINGS_LANGUAGE_CHANGED", unrealMapLocale.GetLanguageLabel(code)))
            Print(L("SETTINGS_LANGUAGE_RELOAD"))
          end,
        })
        if ok and control then
          control.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
          Add(control)
          y = y - (tonumber(control.height) or 22) - 8
          table.insert(syncs, function() control.SetValue(unrealMapLocale.GetLanguage()) end)
        end
      end
    end
  end

  if sections.packs then
    -- Gap above the header: clear of the host's title rule on its own page,
    -- or of the General options when stacked below them.
    y = y - (sections.general and 14 or PACK_HEADER_GAP)
    local packs = unrealMap and type(unrealMap.GetPacks) == "function"
      and unrealMap.GetPacks() or {}
    local total = table.getn(packs)

    -- Header: the heading on the left, "N of M packs installed" on the right.
    local countWidth = PACK_COUNT_WIDTH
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
    y = y - 12
    local noticeSize = PACK_NOTICE_SIZE
    Icon(PACK_ICON_NOTICE, 0, y + 3, noticeSize)
    local hint = Add(FontString(parent, "GameFontHighlightSmall", noticeSize + 6, y,
      textWidth - noticeSize - 6, L("SETTINGS_PACKS_NOTE"), NOTE_GREY))
    y = y - Measured(hint, 12) - 12
  end

  local function Refresh()
    local i
    for i = 1, table.getn(syncs) do syncs[i]() end
  end
  return widgets, Refresh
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
local RestoreMinimapButton -- set with the button's drag below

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
  -- Back to the saved spot, unless the player is holding the button.
  RestoreMinimapButton = function()
    if pressed or PlaceMinimapButton(button) then return end
    pcall(button.SetPoint, button, "TOPRIGHT", UIParent, "TOPRIGHT", -8, -36)
  end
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

  local consumeDrag = AttachMinimapDrag(button)
  RestoreMinimapButton()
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

-- A group with General and Packs pages where the host supports groups; both
-- unrealUI and the shared window list a group registered as "unrealmap" as its
-- own category. An older unrealUI without groups gets a single row holding
-- both sections.
local function Register(target, standalone)
  local function Build(parent) return BuildPage(parent, target, standalone, { general = true }) end
  local function BuildPacks(parent) return BuildPage(parent, target, standalone, { packs = true }) end
  local function BuildAll(parent)
    return BuildPage(parent, target, standalone, { general = true, packs = true })
  end
  if type(target.RegisterSettingsGroup) == "function" then
    local ok, group = pcall(target.RegisterSettingsGroup, TAB_ID, TAB_LABEL,
      { after = "profiles", defaultPage = GENERAL_PAGE_ID, icon = LOGO_TEXTURE,
        language = unrealMapLocale.ChosenLanguage, saved = Saved })
    if not ok or not group then return false end
    local pageOk, entry = pcall(target.RegisterSettingsTab, GENERAL_PAGE_ID,
      L("SETTINGS_PAGE_GENERAL"), Build, { parent = TAB_ID, after = TAB_ID })
    if not pageOk or not entry then return false end
    -- Informational page; General stays registered if unrealUI refuses it.
    pcall(target.RegisterSettingsTab, PACKS_PAGE_ID, L("SETTINGS_PAGE_PACKS"),
      BuildPacks, { parent = TAB_ID, after = GENERAL_PAGE_ID })
    hostPageId = GENERAL_PAGE_ID
    return true
  end
  local ok, entry = pcall(target.RegisterSettingsTab, TAB_ID, TAB_LABEL, BuildAll,
    { after = "profiles", icon = LOGO_TEXTURE })
  if not ok or not entry then return false end
  hostPageId = TAB_ID
  return true
end

SetMinimapButtonShown = function(shown)
  Store("minimapButton", shown and true or false)
  Show(minimapButton, shown)
end

-- Labels are translated here, so the language is settled first.
local function UseSharedWindow()
  host = "standalone"
  EnsureMinimapButton()
  unrealMapLocale.Resolve(true)
  local shared = SharedWindow()
  if not shared or not Register(shared, true) then return end
  hostTable = shared
  if type(shared.RegisterTouchCategory) == "function" then
    pcall(shared.RegisterTouchCategory, TAB_ID, function()
      return unrealMap.TouchCategory(SetMinimapButtonShown)
    end)
  end
  unrealMap.StartSettingsSiblings(shared)
end

local function ResolveHost(force)
  if host then return host end
  local hostUI = UnrealUI()
  if hostUI then
    if Register(hostUI, false) then
      host, hostTable = "unrealui", hostUI
      Show(minimapButton, false)
    else
      Print(L("SETTINGS_HOST_REFUSED"))
      UseSharedWindow()
    end
  elseif force then
    UseSharedWindow()
  end
  return host
end

-- One poll frame, stopped as soon as the host and the language are decided
-- (both within the same grace period). It creates nothing map-related; the first
-- standalone tick shows the minimap button straight away.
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
    or hostWaited >= HOST_ABSENT_SECONDS and type(_G["UnrealUI"]) ~= "table"
      and type(_G["UnrealUIMobile"]) ~= "table"
  if not ResolveHost(expired) and not minimapButton then
    EnsureMinimapButton()
  end
  -- The place set while the UI loads does not always hold, so the saved one is
  -- applied again on each of these first ticks.
  if minimapButton and host ~= "unrealui" then RestoreMinimapButton() end
  if host and unrealMapLocale.Resolve(expired) then
    pollDone = true
    poll:SetScript("OnUpdate", nil)
    poll:Hide()
  end
end)

-- Opening and closing -------------------------------------------------------

local function Open()
  ResolveHost(true)
  if type(hostTable) == "table" then
    if type(hostTable.OpenSettingsPage) == "function" then
      local ok, opened = pcall(hostTable.OpenSettingsPage, hostPageId)
      if ok and opened then return true end
    end
    if host == "unrealui" and type(hostTable.OpenSettings) == "function"
        and pcall(hostTable.OpenSettings, true) then
      return true
    end
  end
  Print(L(host == "unrealui" and "SETTINGS_IN_UNREALUI" or "SETTINGS_WINDOW_FAILED"))
  return false
end

-- Whether the window without unrealUI is open.
local function IsWindowShown()
  if host == "unrealui" or type(hostTable) ~= "table"
      or type(hostTable.IsShown) ~= "function" then
    return false
  end
  local ok, shown = pcall(hostTable.IsShown)
  return ok and shown and true or false
end

local function Close()
  if not IsWindowShown() or type(hostTable.CloseSettings) ~= "function" then return false end
  return pcall(hostTable.CloseSettings)
end

Toggle = function()
  if IsWindowShown() then return Close() end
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
    if type(hostTable) == "table" and type(hostTable.RefreshSettingsPage) == "function" then
      pcall(hostTable.RefreshSettingsPage, hostPageId)
    end
    Print(L(enabled and "CHAT_FOG_REMOVED" or "CHAT_FOG_RESTORED"))
  elseif command == "minimap" then
    local shown = Setting("minimapButton") == false
    SetMinimapButtonShown(shown)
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
  elseif command == "like" then
    -- A test: the reminder of SupportPopup.lua.
    if unrealMap and type(unrealMap.ShowSupportPopup) == "function" then unrealMap.ShowSupportPopup() end
  elseif command == "" or command == "config" or command == "settings" then
    Open()
  else
    Print(L("CHAT_HELP"))
  end
end
