-- UnrealSettings, the "a new version is available" window of the Unreal addons, and the
-- messages that tell them so. unrealUI has its own (core/versioncheck.lua,
-- modules/updatepopup.lua) and draws this one when it is there. See Widgets.lua.
--
--   WatchUpdates(id, { version, language, noticed, remember, prefix })
--     version()          the installed version
--     language()         the addon's language code, nil for the game's
--     noticed()          the version its window last showed, from the addon's saved table
--     remember(version)  saves it: one window per version
--     prefix             also asks the guild and the group for newer versions
--   AnnounceUpdate(id, version)  a newer version is known: its window opens once nothing
--     else is open and the player is out of combat; one addon after the other
--   ShowUpdate(id, version)      opens it now and remembers nothing (a test)
--
-- An addon cannot read a website here: other players' versions are the only source.
-- Messages, by SendAddonMessage to GUILD, PARTY or RAID
-- (comm.addon_message_group_delivery, BEHAVIOR_PARTIALLY_TESTED), are <kind>:<version>:
--   H hello  once after a load, and on joining a group
--   R reply  of a newer version that heard an older hello
-- Only one's own version is sent. A reply waits a time of its own, is dropped when another
-- player told that channel first, and comes at least REPLY_GAP seconds after the last one.
local lib = UnrealSettings
if type(lib) ~= "table" or not lib.loading then return end

local draw = lib.draw
local COLOR, Read, Number, Frame, Label = draw.COLOR, draw.Read, draw.Number, draw.Frame, draw.Label

local NAME = "UnrealSettingsUpdate"
local CHANNELS = { "GUILD", "PARTY", "RAID" }
local KNOWN = { GUILD = true, PARTY = true, RAID = true }
local STEP = 0.25
local LOGIN_WAIT, GROUP_WAIT = 15, 3
local REPLY_WAIT, REPLY_SLOTS, REPLY_GAP = 1, 32, 20
local MAX_LENGTH = 24

-- Accents are left out of the French and Spanish ones, as in Widgets.lua.
local TEXT = {
  enUS = {
    NEW = "A new version is available.", YOURS = "Your version: %s", LATEST = "New version: %s",
    HOWTO = "Update %s from the launcher.", CLOSE = "Close",
    CHAT = "version |cffffff00%s|r is available (you have %s). Update it from the launcher.",
  },
  frFR = {
    NEW = "Une nouvelle version est disponible.", YOURS = "Votre version : %s", LATEST = "Nouvelle version : %s",
    HOWTO = "Mettez %s a jour depuis le launcher.", CLOSE = "Fermer",
    CHAT = "la version |cffffff00%s|r est disponible (vous avez la %s). Mettez-le a jour depuis le launcher.",
  },
  esES = {
    NEW = "Hay una nueva version disponible.", YOURS = "Tu version: %s", LATEST = "Nueva version: %s",
    HOWTO = "Actualiza %s desde el launcher.", CLOSE = "Cerrar",
    CHAT = "la version |cffffff00%s|r esta disponible (tienes la %s). Actualizalo desde el launcher.",
  },
  ruRU = {
    NEW = "Доступна новая версия.", YOURS = "Ваша версия: %s", LATEST = "Новая версия: %s",
    HOWTO = "Обновите %s в лаунчере.", CLOSE = "Закрыть",
    CHAT = "доступна версия |cffffff00%s|r (у вас %s). Обновите аддон в лаунчере.",
  },
  zhCN = {
    NEW = "有新版本可用。", YOURS = "当前版本：%s", LATEST = "新版本：%s",
    HOWTO = "请在启动器中更新 %s。", CLOSE = "关闭",
    CHAT = "新版本 |cffffff00%s|r 已发布（当前版本 %s）。请在启动器中更新。",
  },
}

-- Kept when a newer copy takes over.
lib.updates = lib.updates or { addons = {} }
local state = lib.updates
local addons = state.addons -- by id

local function Global(name, argument)
  local fn = _G[name]
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, argument)
  if ok then return value end
  return nil
end

local function Ask(addon, name)
  if type(addon[name]) ~= "function" then return nil end
  local ok, value = pcall(addon[name])
  if ok then return value end
  lib.ReportError(value)
  return nil
end

local function Text(addon, key, a, b)
  local code = Ask(addon, "language")
  local words = TEXT[code or ""] or TEXT[lib.Language()]
  if a == nil then return words[key] end
  return string.format(words[key], a, b)
end

-- Versions --------------------------------------------------------------------------

local function Parts(text)
  if type(text) ~= "string" or string.len(text) > 14 then return nil end
  local _, _, a, b, c = string.find(text, "^(%d+)%.(%d+)%.(%d+)$")
  return tonumber(a), tonumber(b), tonumber(c)
end

-- 1 when a is newer than b, -1 when older, 0 when equal, nil when one is unreadable.
local function Compare(a, b)
  local a1, a2, a3 = Parts(a)
  local b1, b2, b3 = Parts(b)
  if not a1 or not b1 then return nil end
  if a1 ~= b1 then return a1 > b1 and 1 or -1 end
  if a2 ~= b2 then return a2 > b2 and 1 or -1 end
  if a3 ~= b3 then return a3 > b3 and 1 or -1 end
  return 0
end

-- The window ------------------------------------------------------------------------

local window

local function Close() window.panel:Hide() end

-- unrealUI's update window (its modules/updatepopup.lua and mobile/updatepopup.lua), same
-- sizes, art and texts: a band with the addon's emblem, its name and the first line; the
-- two versions beside an arrow, the new one gold; then what to do.
local DESKTOP = {
  width = 440, height = 270, band = 88, inset = 8, emblem = 56, emblemX = 24, emblemY = -20,
  textX = 92, textRight = 16, title = -38, lines = { -60, -121, -139, -188 },
  icon = 36, iconX = 34, iconY = -130,
}
-- Reference units of a 1500x800 screen.
local TOUCH = {
  width = 760, height = 462, band = 132, emblem = 84, emblemX = 36, emblemY = -26,
  textX = 148, textRight = 32, title = -48, lines = { -90, -176, -216, -294 },
  icon = 68, iconX = 44, iconY = -196,
}

-- Title(), Line(gold, index): new labels. `k`: the size of a unit.
local function BuildContent(panel, size, k, inset, layer, Title, Line)
  local lines, i = {}
  local mark = draw.Header(panel, size.width * k, size.band * k, inset, size.emblem * k,
    size.emblemX * k, size.emblemY * k, layer)
  draw.Picture(panel, lib.MEDIA .. "unrealsettings-update", size.icon * k, "LEFT", size.iconX * k, size.iconY * k)
  local title = Title()
  title:SetPoint("LEFT", panel, "TOPLEFT", size.textX * k, size.title * k)
  for i = 1, table.getn(size.lines) do
    lines[i] = Line(i)
    lines[i]:SetPoint("LEFT", panel, "TOPLEFT", size.textX * k, size.lines[i] * k)
  end
  return { panel = panel, title = title, lines = lines, Mark = mark,
    room = (size.width - size.textX - size.textRight) * k }
end

local function BuildPanel(width, height)
  local panel = Frame("Frame", NAME, UIParent)
  panel:Hide()
  panel:SetFrameStrata("DIALOG")
  panel:SetWidth(width)
  panel:SetHeight(height)
  panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  panel:EnableMouse(true)
  return panel
end

local function BuildDesktop()
  local panel = BuildPanel(DESKTOP.width, DESKTOP.height)
  draw.Metal(panel)
  local built = BuildContent(panel, DESKTOP, 1, DESKTOP.inset, nil,
    function() return Label(panel, "GameFontNormalLarge") end,
    function(i)
      if i == 3 then return Label(panel, "GameFontNormal") end
      return Label(panel, "GameFontHighlight", i < 4 and COLOR.ivory or nil)
    end)
  local button = lib.CreateButton(panel, { name = NAME .. "OK", width = 200, height = 34, onClick = Close })
  button:SetPoint("BOTTOM", panel, "BOTTOM", 0, 16)
  -- White whatever the state, unlike the other red buttons: a label of its own.
  button.label:Hide()
  local label = Label(button, "GameFontNormal", COLOR.white, "", nil, "CENTER")
  label:SetPoint("CENTER", button, "CENTER", 0, 0)
  draw.CloseButton(panel, NAME .. "Close", 20, Close)
  built.button = label
  return built
end

-- FontString:SetFont can draw larger than a font object at the same number: the factor is
-- measured once.
local function FontFactor(panel)
  local path, factor = "Fonts\\FRIZQT__.TTF", 1
  pcall(function()
    local sample = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sample:Hide()
    sample:SetText("Inventory")
    local own, base = sample:GetFont()
    base = tonumber(base)
    if type(own) == "string" and string.find(string.lower(own), "fonts[\\/]") then path = own end
    if not base or base <= 0 then return end
    local before = tonumber(sample:GetStringWidth()) or 0
    sample:SetFont(path, base * 2)
    local after = tonumber(sample:GetStringWidth()) or 0
    if before > 0 and after > before * 1.05 then factor = before * 2 / after end
  end)
  return path, factor
end

local function BuildTouch()
  local Client = lib.TouchKit
  local scale = Number(UIParent, "GetEffectiveScale") or 1
  local width, height = Number(UIParent, "GetWidth") or 1366, Number(UIParent, "GetHeight") or 768
  if scale <= 0 then scale = 1 end
  local k = math.min(width / 1500, height / 800) / scale
  local light, gold, ink = { 0.96, 0.92, 0.82 }, { 1, 0.82, 0 }, { 0.20, 0.12, 0.04 }
  local panel = BuildPanel(TOUCH.width * k, TOUCH.height * k)
  local path, factor = FontFactor(panel)
  Client.LayFrameArt(Client.BuildFrameArt(panel, "ARTWORK", "Content_Tile"), panel, 0.7 * k)

  local function Size(size) return math.max(8, math.floor(size * k * factor + 0.5)) end
  local function Line(parent, size, color, justify)
    local label = Label(parent, "GameFontNormal", nil, "", nil, justify)
    pcall(label.SetFont, label, path, Size(size))
    label:SetTextColor(color[1], color[2], color[3])
    return label
  end
  -- The band is over the frame's fill and under its border.
  local built = BuildContent(panel, TOUCH, k, Client.border.FILL_INSET * 0.7 * k, "BORDER",
    function() return Line(panel, 38, light) end,
    function(i) return Line(panel, 28, i == 3 and gold or light) end)

  local button = Client.CreateButton(NAME .. "OK", panel, nil, Close)
  button:SetWidth(300 * k)
  button:SetHeight(76 * k)
  button:SetPoint("BOTTOM", panel, "BOTTOM", 0, 34 * k)
  local face = Client.BuildSlices(button, "BACKGROUND", "Button_Dark")
  Client.PlaceSlices(face, button, 76 * k)
  local label = Line(button, 28, light, "CENTER")
  label:SetPoint("CENTER", button, "CENTER", 0, 0)
  local function Press(down)
    Client.SetSlicesFamily(face, down and "Button_Gold" or "Button_Dark")
    pcall(label.SetShadowColor, label, 0, 0, 0, down and 0 or 1)
    Client.SetColor(label, down and ink or light)
  end
  button:SetScript("OnMouseDown", function() Press(true) end)
  local _, release
  for _, release in pairs({ "OnMouseUp", "OnLeave", "OnHide" }) do
    button:SetScript(release, function() Press(false) end)
  end

  local close = Client.CreateButton(NAME .. "Close", panel, (Number(panel, "GetFrameLevel") or 1) + 6, Close)
  close:SetWidth(76 * k)
  close:SetHeight(76 * k)
  close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14 * k, -12 * k)
  close.uuiPadClose = true -- unrealUI: the controller's B presses it
  local cross, unit = Client.AddArt(close, "ARTWORK", "Close"), 76 * k / 128
  cross:SetPoint("TOPLEFT", close, "TOPLEFT", 4 * unit, -8 * unit)
  cross:SetPoint("BOTTOMRIGHT", close, "BOTTOMRIGHT", -5 * unit, 8 * unit)
  close:SetScript("OnMouseDown", function() cross:SetVertexColor(0.7, 0.7, 0.7) end)
  for _, release in pairs({ "OnMouseUp", "OnLeave", "OnHide" }) do
    close:SetScript(release, function() cross:SetVertexColor(1, 1, 1) end)
  end
  built.button = label
  return built
end

-- With unrealUI, its own code draws the window, in the player's theme; without it, or with
-- a version older than that, the copy above.
local function Build()
  local host = _G["UnrealUI"]
  if type(host) == "table" and type(host.BuildUpdateWindow) == "function" then
    local ok, frame = pcall(host.BuildUpdateWindow, NAME)
    if ok and type(frame) == "table" and frame.title and type(frame.lines) == "table" then
      return { panel = frame, title = frame.title, lines = frame.lines }
    end
    if not ok then lib.ReportError(frame) end
  end
  local built = lib.mobile and lib.TouchKit and BuildTouch() or BuildDesktop()
  -- Escape closes it.
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAME) end
  return built
end

-- Returns whether the window is on screen.
function lib.ShowUpdate(id, version)
  local addon = addons[id]
  if not addon then return false end
  if window == nil then
    local ok, built = pcall(Build)
    if not ok then lib.ReportError(built) end
    window = ok and built or false
  end
  if not window then return false end
  local mark, plain = lib.WordMark(id)
  window.title:SetText(mark)
  if window.Mark then window.Mark(id) end
  window.lines[1]:SetText(Text(addon, "NEW"))
  window.lines[2]:SetText(Text(addon, "YOURS", tostring(Ask(addon, "version") or "?")))
  window.lines[3]:SetText(Text(addon, "LATEST", tostring(version)))
  if window.room then draw.Wrap(window.lines[4], Text(addon, "HOWTO", plain), window.room)
  else window.lines[4]:SetText(Text(addon, "HOWTO", plain)) end
  if window.button then window.button:SetText(Text(addon, "CLOSE")) end
  window.panel:Show()
  return true
end

local function IsUp(frame)
  local shown = type(frame) == "table" and Read(frame, "IsShown")
  return shown and shown ~= 0 and true or false
end

-- Something else is open, or this is no moment for a window. The full screen map hides
-- UIParent.
local function Busy()
  if not IsUp(UIParent) or lib.IsShown() then return true end
  local fighting = Global("UnitAffectingCombat", "player")
  if fighting and fighting ~= 0 then return true end
  local i
  for i = 1, 4 do if IsUp(_G["StaticPopup" .. i]) then return true end end
  if IsUp(_G["GameMenuFrame"]) or IsUp(_G["TouchTutorialFrame"]) then return true end
  local special = _G["UISpecialFrames"]
  if lib.LikesShown() then return true end
  -- unrealUI's windows, its own update window and this one among them.
  if type(special) == "table" then
    for i = 1, table.getn(special) do if IsUp(_G[special[i]]) then return true end end
  end
  local host = _G["UnrealUI"]
  if type(host) == "table" and type(host.IsConfirmShown) == "function" then
    local ok, shown = pcall(host.IsConfirmShown)
    if ok and shown then return true end
  end
  return false
end

function lib.AnnounceUpdate(id, version)
  local addon = addons[id]
  if not addon or not Parts(version) or addon.announced == version
      or Ask(addon, "noticed") == version then
    return false
  end
  addon.announced, addon.pending = version, version
  state.ticker:Show()
  return true
end

-- Messages --------------------------------------------------------------------------

local function Count(name) return tonumber(Global(name)) or 0 end

local function GroupChannel()
  if Count("GetNumRaidMembers") > 0 then return "RAID" end
  if Count("GetNumPartyMembers") > 0 then return "PARTY" end
  return nil
end

local function CanSend(channel)
  if channel ~= "GUILD" then return GroupChannel() == channel end
  local member = Global("IsInGuild")
  return member and member ~= 0 and true or false
end

-- A delay of its own for each character: no random seed to share.
local function ReplyWait()
  local name, sum, i = Global("UnitName", "player"), 0
  if type(name) == "string" then
    for i = 1, string.len(name) do sum = sum + string.byte(name, i) * i end
  end
  return REPLY_WAIT + (sum - math.floor(sum / REPLY_SLOTS) * REPLY_SLOTS) * STEP
end

-- A waiting hello also carries the version, so it stands for a reply.
local function Queue(addon, channel, kind, wait)
  local entry = addon.queue[channel]
  if entry and (entry.kind == "H" or kind == "R") then return end
  addon.queue[channel] = { kind = kind, wait = wait }
  state.ticker:Show()
end

local function Send(addon, channel, kind, now)
  local version = Ask(addon, "version")
  if type(SendAddonMessage) ~= "function" or not Parts(version) or not CanSend(channel) then return end
  addon.toldAt[channel] = now
  pcall(SendAddonMessage, addon.prefix, kind .. ":" .. version, channel)
end

-- Sends what is due; returns whether something still waits.
local function StepMessages(addon, now)
  local waiting, i = false
  for i = 1, table.getn(CHANNELS) do
    local channel = CHANNELS[i]
    local entry = addon.queue[channel]
    if entry then
      -- Counted from a frame: GetTime() is 0 in the loading events
      -- (api.gettime_zero_at_entering_world).
      if not entry.at then
        entry.at = now + entry.wait
        local told = addon.toldAt[channel]
        if entry.kind == "R" and told then entry.at = math.max(now, told + REPLY_GAP) + entry.wait end
      end
      if now >= entry.at then
        addon.queue[channel] = nil
        Send(addon, channel, entry.kind, now)
      else
        waiting = true
      end
    end
  end
  return waiting
end

local function Tell(id, addon, version)
  if not lib.AnnounceUpdate(id, version) then return end
  local chat = _G["DEFAULT_CHAT_FRAME"]
  if type(chat) ~= "table" or not chat.AddMessage then return end
  pcall(chat.AddMessage, chat, lib.WordMark(id) .. " |cffb3b3b3: "
    .. Text(addon, "CHAT", version, tostring(Ask(addon, "version"))) .. "|r")
end

local function Hear(prefix, message, channel, sender)
  local id, addon, found
  for id, addon in pairs(addons) do
    if addon.prefix and addon.prefix == prefix then found = id end
  end
  if not found then return end
  id, addon = found, addons[found]
  if type(message) ~= "string" or string.len(message) > MAX_LENGTH or not KNOWN[channel or ""]
      or sender == Global("UnitName", "player") then
    return
  end
  local _, _, kind, version = string.find(message, "^([HR]):([%d%.]+)$")
  local order = kind and Compare(version, Ask(addon, "version"))
  if not order then return end
  if order < 0 then
    if kind == "H" then Queue(addon, channel, "R", ReplyWait()) end
    return
  end
  -- The channel was just told at least what our reply would say.
  if addon.queue[channel] and addon.queue[channel].kind == "R" then addon.queue[channel] = nil end
  if kind == "R" then addon.toldAt[channel] = GetTime() end
  -- One notice per load: the next version waits for the next login.
  if order > 0 and not addon.announced then Tell(id, addon, version) end
end

-- PARTY_MEMBERS_CHANGED comes about once a second in a group: only a change of channel
-- goes further.
local function OnRoster()
  local channel = GroupChannel()
  if channel == state.group then return end
  state.group = channel
  if not channel then return end
  local _, addon
  for _, addon in pairs(addons) do
    if addon.prefix then Queue(addon, channel, "H", GROUP_WAIT) end
  end
end

-- Driver ------------------------------------------------------------------------------

-- The ticker is shown only while a message or a window waits.
local last = 0

local function Tick()
  local now = GetTime()
  if now <= 0 or (now - last < STEP and now >= last) then return end
  last = now
  local waiting, nextId, id, addon = false
  for id, addon in pairs(addons) do
    if addon.prefix and StepMessages(addon, now) then waiting = true end
    if addon.pending then
      waiting = true
      if not nextId or id < nextId then nextId = id end
    end
  end
  if nextId and not Busy() then
    addon = addons[nextId]
    local version = addon.pending
    addon.pending = nil
    lib.ShowUpdate(nextId, version)
    -- Also when it could not be built: the chat has told the player.
    if type(addon.remember) == "function" then
      local ok, err = pcall(addon.remember, version)
      if not ok then lib.ReportError(err) end
    end
  end
  if not waiting then state.ticker:Hide() end
end

local function OnEvent(_, event, a, b, c, d)
  if event == "CHAT_MSG_ADDON" then Hear(a, b, c, d) else OnRoster() end
end

-- Again when a newer copy takes over: same frames, its functions.
local function Wire()
  if not state.ticker then state.ticker = CreateFrame("Frame") end
  state.ticker:SetScript("OnUpdate", Tick)
  if state.events then state.events:SetScript("OnEvent", OnEvent) end
end
if state.ticker then Wire() end

function lib.WatchUpdates(id, options)
  if type(id) ~= "string" or type(options) ~= "table" then return false end
  Wire()
  local known, key, value = addons[id]
  local addon = known or { queue = {}, toldAt = {} }
  for key, value in pairs(options) do addon[key] = value end
  addons[id] = addon
  if known or not addon.prefix then return true end
  if not state.events then
    state.events = CreateFrame("Frame")
    state.events:SetScript("OnEvent", OnEvent)
    pcall(state.events.RegisterEvent, state.events, "CHAT_MSG_ADDON")
    pcall(state.events.RegisterEvent, state.events, "PARTY_MEMBERS_CHANGED")
    pcall(state.events.RegisterEvent, state.events, "RAID_ROSTER_UPDATE")
  end
  Queue(addon, "GUILD", "H", LOGIN_WAIT)
  state.group = GroupChannel()
  if state.group then Queue(addon, state.group, "H", LOGIN_WAIT) end
  return true
end

-- The touch window's two files go on only on the mobile client.
if not lib.mobile then lib.loading = nil end
