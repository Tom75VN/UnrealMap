--[[
unrealMap / SettingsSiblings.lua

Lists versions of the other Unreal addons that do not know the settings window
used without unrealUI (libs/UnrealSettings) in it all the same (user request,
2026-12-24). A version carrying the library registers itself and is left alone
(UnrealSettings.copies); an older one only knows unrealUI and is brought in:

  UnrealQuest  registers its pages itself, handed this window in place of
               unrealUI. Its own Open / Close / Toggle then use this window.
  Warfront     looks unrealUI's window up through Warfront.Compat; that lookup
               is answered with this window.
  Homefront    has one option, its language: the page is drawn here.

No sibling file is changed and none is required. Nothing runs with unrealUI
installed: StartSettingsSiblings is only called without it. A sibling whose
code no longer has the calls used here keeps its own window.
]]

if type(unrealMap) ~= "table" then return end

local started = false

local function UnrealUIPresent()
  return type(_G["UnrealUI"]) == "table" or type(_G["UnrealUIMobile"]) == "table"
end

local function Report(text)
  local handler = type(geterrorhandler) == "function" and geterrorhandler() or nil
  if type(handler) == "function" then pcall(handler, "unrealMap settings: " .. text) end
end

local function Guarded(where, fn)
  local ok, value = pcall(fn)
  if not ok then
    Report(where .. ": " .. tostring(value))
    return nil
  end
  return value
end

-- A language choice, a page of its own. spec: { title, hint, codes,
-- Name(code), Get(), Set(code), note, reload }.
local function LanguagePage(host, spec)
  return function(parent)
    local width = host.SETTINGS_PAGE_WIDTH or 460
    local items, i = {}
    for i = 1, table.getn(spec.codes) do
      items[i] = { value = spec.codes[i], text = spec.Name(spec.codes[i]) }
    end
    local head = host.CreateSectionHeader(parent, { text = spec.title, width = width })
    local choice = host.CreateRadioGroup(parent, { items = items, value = spec.Get(),
      width = width, rowHeight = 22, onChange = spec.Set })
    choice.SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -28)
    local widgets = { head, choice }
    local y = -28 - table.getn(items) * 25 - 10
    if spec.hint then
      local hint = host.CreateSettingsLabel(parent, { width = width })
      hint:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
      hint:SetText(spec.hint)
      table.insert(widgets, hint)
      y = y - 44
    end
    if spec.reload then
      local reload = host.CreateButton(parent, { text = spec.reload, width = 220, height = 24,
        onClick = function() ReloadUI() end })
      reload:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
      table.insert(widgets, reload)
    end
    return widgets, function() choice.SetValue(spec.Get()) end
  end
end

-- UnrealQuest -----------------------------------------------------------------------

local function QuestSettings()
  local quest = _G["UnrealQuest"]
  if type(quest) ~= "table" or type(quest.GetModule) ~= "function" then return nil end
  local ok, settings = pcall(quest.GetModule, quest, "Settings")
  if not ok or type(settings) ~= "table" then return nil end
  return settings, quest
end

-- Whether UnrealQuest picks its own language, and the calls for it.
local function QuestLanguage()
  local settings, quest = QuestSettings()
  if not settings or type(quest.GetLanguages) ~= "function"
      or type(quest.SetLanguage) ~= "function" or type(quest.GetLanguage) ~= "function"
      or type(quest.IsLanguageFollowingUnrealUI) ~= "function"
      or quest.IsLanguageFollowingUnrealUI() then
    return nil
  end
  return quest
end

local function SetQuestLanguage(quest, code)
  if quest.SetLanguage(code) and type(quest.Print) == "function" then
    quest:Print(quest.L("SETTINGS_LANGUAGE_CHANGED", quest.GetLanguageLabel(code)))
    quest:Print(quest.L("SETTINGS_LANGUAGE_RELOAD"))
  end
end

-- UnrealQuest's Open, Close and Toggle, called by its minimap button and its
-- commands. The originals stay the way out when the page cannot be shown.
local function WrapQuest(settings, host)
  local open, close = settings.Open, settings.Close
  settings.Open = function(self)
    if not UnrealUIPresent() then
      local id = "unrealquest.general"
      if type(self.LastPageId) == "function" then
        local ok, last = pcall(self.LastPageId, self)
        if ok and type(last) == "string" then id = last end
      end
      local ok, opened = pcall(host.OpenSettingsPage, id)
      if ok and opened then return true end
    end
    return open(self)
  end
  local function Shown()
    if type(host.IsShown) ~= "function" then return false end
    local ok, shown = pcall(host.IsShown)
    return ok and shown and true or false
  end
  settings.Close = function(self)
    if Shown() then return pcall(host.CloseSettings) end
    return close(self)
  end
  settings.Toggle = function(self)
    if Shown() then return self:Close() end
    return self:Open()
  end
end

local function StartQuest(host)
  local settings = QuestSettings()
  if not settings or settings.registered or settings.host
      or type(settings.StartSharedHost) == "function"
      or type(settings.RegisterWithUnrealUI) ~= "function"
      or type(settings.Open) ~= "function" or type(settings.Close) ~= "function" then
    return
  end
  if not settings:RegisterWithUnrealUI(host) then return end
  -- Decided: UnrealQuest stops looking for unrealUI.
  settings.host = "standalone"
  WrapQuest(settings, host)
  if type(settings.EnsureMinimapButton) == "function" then settings:EnsureMinimapButton() end

  -- Its pages leave the language to the window's owner.
  local quest = QuestLanguage()
  if not quest then return end
  local languages, codes, names, i = quest.GetLanguages(), {}, {}
  for i = 1, table.getn(languages) do
    codes[i] = languages[i].code
    names[languages[i].code] = languages[i].short .. "  " .. languages[i].label
  end
  local title = quest.L("SETTINGS_LANGUAGE")
  host.RegisterSettingsTab("unrealquest.language", title, LanguagePage(host, {
    title = title, codes = codes,
    Name = function(code) return names[code] end,
    Get = function() return quest.GetLanguage() end,
    Set = function(code) SetQuestLanguage(quest, code) end,
  }), { parent = "unrealquest", after = "unrealquest.import", width = 460 })
end

-- Warfront ----------------------------------------------------------------------------

local function StartWarfront(host)
  local warfront = _G["Warfront"]
  local compat = type(warfront) == "table" and warfront.Compat
  local panel = type(warfront) == "table" and warfront.SettingsPanel
  if type(compat) ~= "table" or type(compat.SettingsHost) ~= "function"
      or type(panel) ~= "table" or type(panel.OpenInHost) ~= "function" then
    return
  end
  local original = compat.SettingsHost
  -- Its registration is private and runs from OpenInHost: called once with an
  -- opening call that shows nothing.
  local quiet = setmetatable({ OpenSettingsPage = function() return true end }, { __index = host })
  compat.SettingsHost = function() return quiet end
  Guarded("Warfront", function() return panel:OpenInHost() end)
  compat.SettingsHost = function()
    if UnrealUIPresent() then return original() end
    return host, true
  end
end

-- Homefront ----------------------------------------------------------------------------

local HOMEFRONT_PAGE = "homefront.language"
local HOMEFRONT_MEDIA = "Interface\\AddOns\\unrealHomefront\\media\\"

-- Homefront's namespace, when it has the language calls used here.
local function Homefront()
  local home = _G["UnrealHomefront"]
  if type(home) ~= "table" or type(home.LANGUAGES) ~= "table" or type(home.L) ~= "function"
      or type(home.ChosenLanguage) ~= "function" or type(home.ChooseLanguage) ~= "function" then
    return nil
  end
  return home
end

-- Homefront's gear opens this window, and its own page when that fails.
local function WrapHomefront(home, host)
  if type(home.OpenSettings) ~= "function" then return end
  local original = home.OpenSettings
  home.OpenSettings = function()
    if not UnrealUIPresent() then
      local ok, opened = pcall(host.OpenSettingsPage, HOMEFRONT_PAGE)
      if ok and opened then
        if type(home.Window) == "table" and type(home.Window.Close) == "function" then
          pcall(home.Window.Close)
        end
        return
      end
    end
    return original()
  end
end

local function StartHomefront(host)
  local home = Homefront()
  if not home or host.HasPage(HOMEFRONT_PAGE) then return end
  local L = home.L
  host.RegisterSettingsGroup("homefront", L("HOMEFRONT"),
    { defaultPage = HOMEFRONT_PAGE, icon = HOMEFRONT_MEDIA .. "logo" })
  host.RegisterSettingsTab(HOMEFRONT_PAGE, L("LANGUAGE"), LanguagePage(host, {
    title = L("LANGUAGE"), hint = L("LANGUAGE_HINT"), reload = L("RELOAD"),
    codes = home.LANGUAGES,
    Name = function(code)
      local name = L("LANG_" .. code)
      if type(home.GameLanguage) == "function" and code == home.GameLanguage() then
        name = name .. " - " .. L("LANGUAGE_GAME")
      end
      return name
    end,
    Get = home.ChosenLanguage, Set = home.ChooseLanguage,
  }), { parent = "homefront", width = 460 })
  WrapHomefront(home, host)
end

function unrealMap.StartSettingsSiblings(host)
  if started or UnrealUIPresent() or type(host.copies) ~= "table" then return end
  started = true
  local copies = host.copies
  if not copies.unrealQuest then Guarded("UnrealQuest", function() StartQuest(host) end) end
  if not copies.unrealWarfront then Guarded("Warfront", function() StartWarfront(host) end) end
  if not copies.unrealHomefront then Guarded("Homefront", function() StartHomefront(host) end) end
end
