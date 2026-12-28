-- UnrealSettings, the window asking the player to like an addon on its web page. The same
-- in every Unreal addon; unrealUI, unrealMap and unrealQuest draw their own
-- (SupportPopup), side by side with these. See Widgets.lua.
--
--   WatchLike(id, { url, language, dismissed, dismiss, busy, turn, remember })
--     url          the addon's page
--     language()   the addon's language code, nil for the game's
--     dismissed()  true: not shown at this login; asked when the window is due
--     dismiss()    saves that the player already liked it: never shown again
--     busy()       true: another window of that addon is open, wait
--     turn()       the two numbers remember(turn, at) saved, for the turns below
--   ShowLike(id)   opens it now, whatever was answered (a test)
--   LikesShown()   true while the window of any Unreal addon asks for a like
--   JoinLikeTurn(id, turn, at, asks), IsLikeTurn(id), TakeLikeTurn(): the turns, for the
--     addons that draw their own window
--
-- An addon cannot like by itself: the page opens in the player's browser
-- (api.launch_url_opens_browser) and the player presses the heart.
local lib = UnrealSettings
if type(lib) ~= "table" or not lib.loading then return end

local draw = lib.draw
local COLOR, Read, Number, Frame, Label = draw.COLOR, draw.Read, draw.Number, draw.Frame, draw.Label

local NAME = "UnrealSettingsLike"
-- Seconds after the first frame; a long frame of the loading counts for one STEP.
local JOIN, DELAY, STEP, GAP = 3, 6, 0.5, 12

-- Accents are left out of the French and Spanish ones, as in Widgets.lua.
local TEXT = {
  enUS = {
    QUESTION = "Do you like it?", MESSAGE = "Press the heart on its page to add your like.",
    THANKS = "THANKS FOR YOUR SUPPORT!", LIKED = "I already liked it", LIKE = "OK, I will add a like",
  },
  frFR = {
    QUESTION = "Vous l'aimez ?", MESSAGE = "Appuyez sur le coeur de sa page pour mettre votre like.",
    THANKS = "MERCI POUR VOTRE SOUTIEN !", LIKED = "J'ai deja mis un like", LIKE = "OK, je mets un like",
  },
  esES = {
    QUESTION = "Te gusta?", MESSAGE = "Pulsa el corazon de su pagina para dejar tu like.",
    THANKS = "GRACIAS POR TU APOYO!", LIKED = "Ya le di un like", LIKE = "OK, le doy un like",
  },
  ruRU = {
    QUESTION = "Вам нравится?", MESSAGE = "Нажмите на сердечко на его странице, чтобы поставить лайк.",
    THANKS = "СПАСИБО ЗА ПОДДЕРЖКУ!", LIKED = "Я уже поставил лайк", LIKE = "ОК, поставлю лайк",
  },
  zhCN = {
    QUESTION = "喜欢吗？", MESSAGE = "请在插件页面点击爱心来点赞。",
    THANKS = "感谢您的支持！", LIKED = "我已经点赞了", LIKE = "好的，我会去点赞",
  },
}

-- From the top: a band of 88, 16, the message, 8, the thanks, 16, the buttons, 16. The
-- heart's middle is at 52, as the emblem's; every text starts at 92. The fonts of the
-- mobile client are half as large again.
local DESKTOP = {
  width = 368, title = -38, question = -60, line = 16, buttonWidth = 164, buttonHeight = 34,
  close = 20,
}
local TOUCH = {
  width = 420, title = -35, question = -62, line = 22, buttonWidth = 388, buttonHeight = 40, stacked = true,
  close = 36,
}
local BAND, INSET, MARGIN, SPACE, TEXT_X, ROW = 88, 8, 16, 8, 92, 52

-- Kept when a newer copy takes over.
lib.likes = lib.likes or { addons = {} }
local state = lib.likes
local addons = state.addons -- by id

local function Ask(addon, name)
  if type(addon[name]) ~= "function" then return nil end
  local ok, value = pcall(addon[name])
  if ok then return value end
  lib.ReportError(value)
  return nil
end

local function IsUp(frame)
  local shown = type(frame) == "table" and Read(frame, "IsShown")
  return shown and shown ~= 0 and true or false
end

-- Turns -------------------------------------------------------------------------------

-- One addon a login asks for a like, each in turn. A protocol the Unreal addons share:
-- before anyone decides, each one is in the global UnrealLikeTurns as
-- [id] = { turn, at, asks }: the number and the time of its last window, from its own saved
-- table, and whether it still asks. The lowest number shows its window and saves the
-- highest one plus 1. Nobody asks within SAME_SESSION seconds of the last window: that is a
-- /reload or another character.
local SAME_SESSION = 1800

local function Epoch()
  if type(time) ~= "function" then return 0 end
  local ok, value = pcall(time)
  return ok and tonumber(value) or 0
end

function lib.JoinLikeTurn(id, turn, at, asks)
  if type(UnrealLikeTurns) ~= "table" then UnrealLikeTurns = {} end
  UnrealLikeTurns[id] = { turn = tonumber(turn) or 0, at = tonumber(at) or 0, asks = asks and true or false }
end

function lib.IsLikeTurn(id)
  local own = type(UnrealLikeTurns) == "table" and UnrealLikeTurns[id]
  if not own or not own.asks then return false end
  local now, other, entry = Epoch()
  for other, entry in pairs(UnrealLikeTurns) do
    if entry.at > 0 and now >= entry.at and now - entry.at < SAME_SESSION then return false end
    if entry.asks and (entry.turn < own.turn or entry.turn == own.turn and other < id) then return false end
  end
  return true
end

-- What the addon whose turn it is saves: its new number, and the time.
function lib.TakeLikeTurn()
  local highest, _, entry = 0
  for _, entry in pairs(UnrealLikeTurns or {}) do highest = math.max(highest, entry.turn) end
  return highest + 1, Epoch()
end

-- Side by side ------------------------------------------------------------------------

-- A protocol the Unreal addons share: each like window is once in the global list
-- UnrealSupportPopups, and showing or hiding one places every shown one again in centred
-- rows.
local function Place()
  local shown, width, height, i = {}, 0, 0
  for i = 1, table.getn(UnrealSupportPopups) do
    local frame = UnrealSupportPopups[i]
    if IsUp(frame) then
      table.insert(shown, frame)
      width = math.max(width, Number(frame, "GetWidth") or 0)
      height = math.max(height, Number(frame, "GetHeight") or 0)
    end
  end
  local count, screen = table.getn(shown), Number(UIParent, "GetWidth") or 0
  if count == 0 then return end
  local perRow = count
  if screen > 0 and width > 0 then
    perRow = math.min(count, math.max(1, math.floor((screen - GAP) / (width + GAP))))
  end
  local rows = math.ceil(count / perRow)
  for i = 1, count do
    local row = math.floor((i - 1) / perRow)
    local column = i - 1 - row * perRow
    local inRow = math.min(perRow, count - row * perRow)
    shown[i]:ClearAllPoints()
    shown[i]:SetPoint("CENTER", UIParent, "CENTER", (column - (inRow - 1) / 2) * (width + GAP),
      ((rows - 1) / 2 - row) * (height + GAP))
  end
end

function lib.LikesShown()
  local list, i = _G["UnrealSupportPopups"]
  if type(list) ~= "table" then return false end
  for i = 1, table.getn(list) do if IsUp(list[i]) then return true end end
  return false
end

-- The window --------------------------------------------------------------------------

local function OpenPage(addon)
  if type(LaunchURL) ~= "function" then return end
  local ok, err = pcall(LaunchURL, addon.url)
  if not ok then lib.ReportError(err) end
end

local function Build(id, addon)
  local words = TEXT[Ask(addon, "language") or ""] or TEXT[lib.Language()]
  local size = lib.mobile and TOUCH or DESKTOP
  local name = NAME .. id
  local panel = Frame("Frame", name, UIParent)
  panel:Hide()
  panel:SetFrameStrata("DIALOG")
  panel:SetWidth(size.width)
  panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  panel:EnableMouse(true)

  draw.Header(panel, size.width, BAND, INSET, 56, 24, -20)(id)
  local function Text(template, color, text, y)
    local label = Label(panel, template, color, text)
    label:SetPoint("LEFT", panel, "TOPLEFT", TEXT_X, y)
    return label
  end
  Text("GameFontNormalLarge", nil, lib.WordMark(id), size.title)
  Text("GameFontHighlight", COLOR.ivory, words.QUESTION, size.question)

  local message = Label(panel, "GameFontHighlight", COLOR.ivory, "")
  local lines = draw.Wrap(message, words.MESSAGE, size.width - TEXT_X - MARGIN)
  local top, height = BAND + MARGIN, math.max(ROW, lines * size.line)
  message:SetPoint("LEFT", panel, "TOPLEFT", TEXT_X, -top - height / 2)
  draw.Picture(panel, lib.MEDIA .. "unrealsettings-like", 36, "LEFT", 34, -top - height / 2)
  top = top + height + SPACE
  Text("GameFontNormal", nil, words.THANKS, -top - size.line / 2)
  top = top + size.line + MARGIN
  local below = size.stacked and size.buttonHeight + SPACE or 0
  panel:SetHeight(top + below + size.buttonHeight + MARGIN)
  draw.Metal(panel)

  local function Close()
    panel:Hide()
    Place()
  end
  local function Button(key, onClick)
    local button = lib.CreateButton(panel, {
      name = name .. key, width = size.buttonWidth, height = size.buttonHeight,
      onClick = function()
        Close()
        onClick()
      end,
    })
    -- White whatever the state, unlike the other red buttons: a label of its own.
    button.label:Hide()
    Label(button, "GameFontNormal", COLOR.white, words[key], nil, "CENTER")
      :SetPoint("CENTER", button, "CENTER", key == "LIKE" and -8 or 0, 0)
    return button
  end
  Button("LIKED", function() Ask(addon, "dismiss") end)
    :SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", MARGIN, MARGIN + below)
  local like = Button("LIKE", function() OpenPage(addon) end)
  like:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -MARGIN, MARGIN)
  -- The arrow: this one opens a page.
  local arrow = like:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture(lib.MEDIA .. "unrealsettings-arrow")
  arrow:SetWidth(16)
  arrow:SetHeight(16)
  arrow:SetPoint("RIGHT", like, "RIGHT", -8, 0)
  -- No answer: asked again at a later login.
  draw.CloseButton(panel, name .. "Close", size.close, Close)
  return panel
end

-- Returns whether the window is on screen.
function lib.ShowLike(id)
  local addon = addons[id]
  if not addon then return false end
  if addon.panel == nil then
    local ok, panel = pcall(Build, id, addon)
    if not ok then lib.ReportError(panel) end
    addon.panel = ok and panel or false
  end
  if not addon.panel then return false end
  if type(UnrealSupportPopups) ~= "table" then UnrealSupportPopups = {} end
  local known, i = false
  for i = 1, table.getn(UnrealSupportPopups) do
    if UnrealSupportPopups[i] == addon.panel then known = true end
  end
  if not known then table.insert(UnrealSupportPopups, addon.panel) end
  addon.panel:Show()
  Place()
  return true
end

-- Driver --------------------------------------------------------------------------------

-- The ticker is shown only until the turn of this login is over.
local last
local waited, checked = 0, 0

local function Tick()
  local now = GetTime()
  if now <= 0 then return end
  waited = waited + math.min(now - (last or now), STEP)
  last = now
  if waited < JOIN then return end
  local id, addon
  for id, addon in pairs(addons) do
    if not addon.joined then
      addon.joined = true
      local turn, at
      if type(addon.turn) == "function" then
        local ok
        ok, turn, at = pcall(addon.turn)
        if not ok then
          lib.ReportError(turn)
          turn = nil
        end
      end
      lib.JoinLikeTurn(id, turn, at, not Ask(addon, "dismissed"))
    end
  end
  if waited < DELAY or waited - checked < STEP then return end
  checked = waited
  local fighting = type(UnitAffectingCombat) == "function" and UnitAffectingCombat("player")
  if fighting and fighting ~= 0 or not IsUp(UIParent) then return end
  local waiting = false
  for id, addon in pairs(addons) do
    if addon.due then
      if not lib.IsLikeTurn(id) or Ask(addon, "dismissed") then
        addon.due = nil
      elseif Ask(addon, "busy") then
        waiting = true
      else
        addon.due = nil
        if type(addon.remember) == "function" then
          local ok, err = pcall(addon.remember, lib.TakeLikeTurn())
          if not ok then lib.ReportError(err) end
        end
        lib.ShowLike(id)
      end
    end
  end
  if not waiting then state.ticker:Hide() end
end

-- Again when a newer copy takes over: same frame, its functions.
if state.ticker then state.ticker:SetScript("OnUpdate", Tick) end

function lib.WatchLike(id, options)
  if type(id) ~= "string" or type(options) ~= "table" or addons[id] then return false end
  addons[id] = options
  options.due = true
  if not state.ticker then
    state.ticker = CreateFrame("Frame")
    state.ticker:SetScript("OnUpdate", Tick)
  end
  state.ticker:Show()
  return true
end
