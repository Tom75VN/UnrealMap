local TILE_COUNT = 12
local MAX_OVERLAY_TILES = 64
local DRIVER_INTERVAL = 0.1
local ADDON_ROOT = "Interface\\AddOns\\"

-- HD textures ship as separate launcher data packs, one addon folder each.
-- Every pack folder starts with this prefix, which marks an HD binding.
local PACK_PREFIX = ADDON_ROOT .. "unrealMap_"
local UNEXPLORED_CATEGORY = "World_Unexplored"
local CATEGORY_PACKS = {
  Battlegrounds = "unrealMap_World",
  Capitals = "unrealMap_World",
  Continents = "unrealMap_World",
  Terrain = "unrealMap_World",
  World = "unrealMap_World",
  World_Unexplored = "unrealMap_Unexplored",
  Dungeons = "unrealMap_Instances",
  Raids = "unrealMap_Instances",
}
-- Every data pack, in the order the settings page lists them.
local PACKS = {
  "unrealMap_World", "unrealMap_World_zhCN", "unrealMap_Unexplored", "unrealMap_Instances",
}

-- The optional Simplified Chinese edition of unrealMap_World. While it is
-- installed and enabled its maps replace the English ones, with or without
-- unrealMap_World. Every file is its English counterpart's name behind the
-- prefix (the client resolves textures by basename). unexplored: the bases
-- with place names; the others hold no text and stay in unrealMap_Unexplored.
-- Keep in sync with tools/map_geometry.py.
local CHINESE = {
  pack = "unrealMap_World_zhCN",
  prefix = "zhCN_",
  categories = {
    Battlegrounds = true, Capitals = true, Continents = true, Terrain = true, World = true,
  },
  unexplored = {
    Arathi = true, Ashenvale = true, Badlands = true, Barrens = true,
    BlastedLands = true, BurningSteppes = true, DeadwindPass = true, Duskwood = true,
    Dustwallow = true, Elwynn = true, Feralas = true, Mulgore = true,
    Silverpine = true, ThousandNeedles = true, Tirisfal = true, Westfall = true,
  },
}

local MAP_CATEGORIES = {
  AlteracValley = "Battlegrounds",
  ArathiBasin = "Battlegrounds",
  Azeroth = "Continents",
  Darnassis = "Capitals",
  Ironforge = "Capitals",
  Kalimdor = "Continents",
  Ogrimmar = "Capitals",
  Stormwind = "Capitals",
  ThunderBluff = "Capitals",
  Undercity = "Capitals",
  WarsongGulch = "Battlegrounds",
  World = "Continents",
}

-- true: in every unrealMap_Unexplored release; a version: the first pack
-- release that ships that zone (older packs keep the standard base).
local UNEXPLORED_BASE_MAPS = {
  Alterac = true,
  Arathi = true,
  Ashenvale = true,
  Aszhara = "1.0.0",
  Badlands = "1.0.0",
  Barrens = "1.0.0",
  BlastedLands = "1.0.0",
  BurningSteppes = "1.0.0",
  Darkshore = "1.0.0",
  DeadwindPass = "1.0.0",
  Desolace = "1.0.0",
  DunMorogh = "1.0.0",
  Durotar = true,
  Duskwood = "1.0.0",
  Dustwallow = "1.0.0",
  EasternPlaguelands = "1.0.0",
  Elwynn = true,
  Felwood = "1.0.0",
  Feralas = "1.0.0",
  Hilsbrad = "1.0.0",
  Hinterlands = "1.0.0",
  LochModan = "1.0.0",
  Moonglade = "1.0.0",
  Mulgore = "1.0.0",
  Redridge = "1.0.0",
  SearingGorge = "1.0.0",
  Silithus = "1.0.0",
  Silverpine = "1.0.0",
  StonetalonMountains = "1.0.0",
  Stranglethorn = "1.0.0",
  SwampOfSorrows = "1.0.0",
  Tanaris = "1.0.0",
  Teldrassil = "1.0.0",
  ThousandNeedles = "1.0.0",
  Tirisfal = "1.0.0",
  UngoroCrater = "1.0.0",
  WesternPlaguelands = "1.0.0",
  Westfall = "1.0.0",
  Wetlands = "1.0.0",
  Winterspring = "1.0.0",
}

local MAP_OVERLAYS = {
  AlteracValley = {
    "DunBaldar1", "DunBaldar2", "FrostwolfKeep1", "FrostwolfKeep2",
    "IcebloodGarrison1", "IcebloodGarrison2", "IcebloodGarrison3",
    "IcebloodGarrison4",
  },
  ArathiBasin = {},
  Azeroth = {},
  Darnassis = {},
  Ironforge = {},
  Kalimdor = {},
  Ogrimmar = {},
  Stormwind = {},
  ThunderBluff = {},
  Undercity = {},
  WarsongGulch = {},
  World = {},
}

local DUNGEON_MAP_DEFAULT = {}
local DUNGEON_NAME_MAP = {}
local RAID_MAP_DEFAULT = {}
local RAID_NAME_MAP = {}

local function LowerAccented(c)
  return "\195" .. string.char(string.byte(c) + 32)
end

local function LowerCyrillicLow(c)
  return "\208" .. string.char(string.byte(c) + 32)
end

local function LowerCyrillicHigh(c)
  return "\209" .. string.char(string.byte(c) - 32)
end

-- string.lower folds ASCII only, so the client's "Monastère Écarlate" or
-- "Огненная Пропасть" would miss an alias written in another case. Folds
-- UTF-8 Latin-1 capitals (À-Þ) and Cyrillic (А-Я, Ё) too, and drops the
-- typographic apostrophe (U+2019) as [%p] drops the ASCII one.
local function DungeonTextKey(value)
  if type(value) ~= "string" then return nil end
  local key = string.lower(value)
  key = string.gsub(key, "\195([\128-\158])", LowerAccented)
  key = string.gsub(key, "\208([\160-\175])", LowerCyrillicHigh)
  key = string.gsub(key, "\208([\144-\159])", LowerCyrillicLow)
  key = string.gsub(key, "\208\129", "\209\145")
  key = string.gsub(key, "\226\128\153", "")
  key = string.gsub(key, "[%s%p]", "")
  return key
end

do
  local familyIndex
  for familyIndex = 1, table.getn(unrealMapRaidData) do
    local family = unrealMapRaidData[familyIndex]
    local mapIndex
    for mapIndex = 1, table.getn(family.maps) do
      local mapName = family.maps[mapIndex]
      MAP_CATEGORIES[mapName] = "Raids"
      MAP_OVERLAYS[mapName] = {}
      RAID_MAP_DEFAULT[mapName] = family.default
      RAID_NAME_MAP[DungeonTextKey(mapName)] = mapName
    end
    local aliasIndex
    for aliasIndex = 1, table.getn(family.aliases) do
      RAID_NAME_MAP[DungeonTextKey(family.aliases[aliasIndex])] = family.default
    end
  end
end

do
  local familyIndex
  for familyIndex = 1, table.getn(unrealMapDungeonData) do
    local family = unrealMapDungeonData[familyIndex]
    local mapIndex
    for mapIndex = 1, table.getn(family.maps) do
      local mapName = family.maps[mapIndex]
      MAP_CATEGORIES[mapName] = "Dungeons"
      MAP_OVERLAYS[mapName] = {}
      DUNGEON_MAP_DEFAULT[mapName] = family.default
      DUNGEON_NAME_MAP[DungeonTextKey(mapName)] = mapName
    end
    local aliasIndex
    for aliasIndex = 1, table.getn(family.aliases) do
      DUNGEON_NAME_MAP[DungeonTextKey(family.aliases[aliasIndex])] = family.default
    end
  end
end

local OVERLAY_EXCLUSIONS = {
  DeadwindPass = {
    karazhan1 = true, karazhan2 = true, thevice1 = true, thevice2 = true,
    thevice3 = true, thevice4 = true,
  },
}

do
  local mapName, encoded
  for mapName, encoded in pairs(unrealMapOverlayData) do
    if mapName ~= "AlteracValley" then
      MAP_CATEGORIES[mapName] = "World"
      local names = {}
      local excluded = OVERLAY_EXCLUSIONS[mapName] or {}
      local i
      for i = 1, table.getn(encoded) do
        local _, _, stem, width, height = string.find(
          encoded[i], "^(%w+):(%d+):(%d+):%d+:%d+$")
        width, height = tonumber(width), tonumber(height)
        if stem and width and height then
          local wide = math.floor((width + 255) / 256)
          local tall = math.floor((height + 255) / 256)
          local piece
          for piece = 1, wide * tall do
            local name = stem .. piece
            if not excluded[string.lower(name)] then
              table.insert(names, name)
            end
          end
        end
      end
      table.insert(names, mapName .. "Highlight")
      MAP_OVERLAYS[mapName] = names
    end
  end
end

-- Emberveil can report corrected or legacy map keys that differ from the
-- shipped asset catalog names.
local MAP_ASSET_NAMES = {
  BlackfathomDeeps = "BlackFathomDeeps",
  Blastedlands = "BlastedLands",
  Deadmines = "TheDeadmines",
  Darnassus = "Darnassis",
  HinterLands = "Hinterlands",
  Orgrimmar = "Ogrimmar",
  TheBlastedLands = "BlastedLands",
  TheHinterlands = "Hinterlands",
  TheStockades = "TheStockade",
  TheTempleofAtalHakkar = "TheTempleOfAtalHakkar",
  RuinsOfAhnQiraj = "RuinsofAhnQiraj",
  SunkenTemple = "TheTempleOfAtalHakkar",
  UnGoroCrater = "UngoroCrater",
}

-- Case-only variants are matched without a listing each: GetMapInfo returned
-- "BadLands" on the Android client, so Badlands kept the continent's HD tiles
-- (user report and emulator capture 2026-12-02). One lowercase key per
-- catalog map, built on the first miss.
local mapNameByLower

local function AssetMapName(mapName)
  local alias = MAP_ASSET_NAMES[mapName]
  if alias then return alias end
  if type(mapName) ~= "string" or MAP_CATEGORIES[mapName] then return mapName end
  if not mapNameByLower then
    mapNameByLower = {}
    local name
    for name in pairs(MAP_CATEGORIES) do mapNameByLower[string.lower(name)] = name end
  end
  return mapNameByLower[string.lower(mapName)] or mapName
end

-- SetTexture cannot detect a missing file (textures.gettexture_echoes_missing_path),
-- so a map binds only when the pack it reads from is installed. The client
-- lists addons once per session; the cache holds one entry per pack.
local packInstalled = {}
local packReported = {}

local function IsPackInstalled(pack)
  if packInstalled[pack] == nil then
    local ok, name = false, nil
    if type(GetAddOnInfo) == "function" then ok, name = pcall(GetAddOnInfo, pack) end
    packInstalled[pack] = ok and type(name) == "string" and name ~= ""
  end
  return packInstalled[pack]
end

-- A pack switched off in the addon list still has its files on disk, and the
-- client reads textures from a disabled addon's folder, so the HD maps kept
-- showing (user report 2026-12-02). A disabled pack is used as if missing.
-- GetAddOnInfo's sixth return is the reason token, "DISABLED" for a pack off
-- for this character (DOCUMENTED_NOT_RUNTIME_VERIFIED; the same slot in the
-- Vanilla order). No answer reads as enabled, the previous behavior.
local packDisabled = {}

local function IsPackDisabled(pack)
  if not IsPackInstalled(pack) then return false end
  if packDisabled[pack] == nil then
    local ok, reason = false, nil
    if type(GetAddOnInfo) == "function" then
      local _
      ok, _, _, _, _, _, reason = pcall(GetAddOnInfo, pack)
    end
    packDisabled[pack] = ok and reason == "DISABLED" or false
  end
  return packDisabled[pack]
end

-- Installed and not switched off: the pack's textures may be bound.
local function IsPackUsable(pack)
  return IsPackInstalled(pack) and not IsPackDisabled(pack)
end

-- The pack a category's maps are read from.
local function CategoryPack(category)
  if CHINESE.categories[category] and IsPackUsable(CHINESE.pack) then return CHINESE.pack end
  return CATEGORY_PACKS[category]
end

-- What a pack puts before each of its file names.
local function PackFilePrefix(pack)
  return pack == CHINESE.pack and CHINESE.prefix or ""
end

local function AssetRoot(mapName)
  local assetMapName = AssetMapName(mapName)
  local category = MAP_CATEGORIES[assetMapName]
  if not category then return nil end
  return ADDON_ROOT .. CategoryPack(category) .. "\\" .. category .. "\\" .. assetMapName
end

-- Files added to a pack after its first release are bound only when the
-- installed pack is at least that version (.claude/rules/release.md).
-- GetAddOnMetadata is DOCUMENTED_NOT_RUNTIME_VERIFIED: no answer reads as too
-- old, so those files stay unbound rather than blank. One entry per pack.
local packVersion = {}

local function VersionNumber(text)
  if type(text) ~= "string" then return nil end
  local _, _, major, minor, patch = string.find(text, "^(%d+)%.(%d+)%.?(%d*)")
  if not major then return nil end
  return tonumber(major) * 1000000 + tonumber(minor) * 1000 + (tonumber(patch) or 0)
end

-- The installed pack's .toc Version text, or nil when missing or unreadable.
local function GetPackVersion(pack)
  if not IsPackInstalled(pack) then return nil end
  if packVersion[pack] == nil then
    local ok, text = false, nil
    if type(GetAddOnMetadata) == "function" then
      ok, text = pcall(GetAddOnMetadata, pack, "Version")
    end
    packVersion[pack] = ok and VersionNumber(text) and text or false
  end
  return packVersion[pack] or nil
end

local function PackAtLeast(pack, minimum)
  if not IsPackUsable(pack) then return false end
  local have = VersionNumber(GetPackVersion(pack))
  local need = VersionNumber(minimum)
  return have ~= nil and need ~= nil and have >= need
end

-- Read every map frame (MapTerrain.lua, MapZoom.lua's zoom stops) and on each
-- binding check. Pack presence and version are fixed for the session, so each
-- answer is kept: one entry per pack and minimum version the code asks for.
local packAtLeast = {}

local function IsPackAtLeast(pack, minimum)
  if type(pack) ~= "string" or type(minimum) ~= "string" then
    return PackAtLeast(pack, minimum)
  end
  local byMinimum = packAtLeast[pack]
  if not byMinimum then
    byMinimum = {}
    packAtLeast[pack] = byMinimum
  end
  local result = byMinimum[minimum]
  if result == nil then
    result = PackAtLeast(pack, minimum) and true or false
    byMinimum[minimum] = result
  end
  return result
end

-- The terrain page path up to its row and column (MapTerrain.lua), or nil
-- without a pack that has them: any Chinese one, unrealMap_World from 1.1.0.
local TERRAIN_SINCE = "1.1.0"

local function TerrainPageRoot()
  local pack = CategoryPack("Terrain")
  if pack ~= CHINESE.pack and not IsPackAtLeast(pack, TERRAIN_SINCE) then return nil end
  return ADDON_ROOT .. pack .. "\\Terrain\\Azeroth\\" .. PackFilePrefix(pack) .. "TerrainClassic"
end

local function RequirePack(pack)
  if IsPackUsable(pack) then return true end
  -- Switched off on purpose: no reminder to install it.
  if not packReported[pack] and not IsPackDisabled(pack) then
    packReported[pack] = true
    local frame = _G["DEFAULT_CHAT_FRAME"]
    if frame and type(frame.AddMessage) == "function" then
      -- Settings.lua's chat style; the pack name stands out in the accent.
      pcall(frame.AddMessage, frame, "|cffffffffUnreal |cfff5ae0aMap|r |cffb3b3b3: "
        .. unrealMapLocale.L("PACK_MISSING", "|cfff5ae0a" .. pack .. "|cffb3b3b3") .. "|r")
    end
  end
  return false
end

local function MapPacksInstalled(mapName)
  local category = MAP_CATEGORIES[AssetMapName(mapName)]
  return category ~= nil and RequirePack(CategoryPack(category))
end

-- A zone with a themed unexplored master keeps its standard base in
-- unrealMap_World. The optional unrealMap_Unexplored pack adds a second base,
-- <Map>_Unexplored1..12, used instead when installed; overlays are shared.
local function UsesUnexploredBase(assetMapName)
  local since = UNEXPLORED_BASE_MAPS[assetMapName]
  local pack = CATEGORY_PACKS[UNEXPLORED_CATEGORY]
  if since == true then return IsPackUsable(pack) end
  return type(since) == "string" and IsPackAtLeast(pack, since)
end

-- unrealMap_Unexplored turns the unexplored bases on; one with place names is
-- then read from the Chinese pack while that pack is usable.
local function UnexploredPack(assetMapName)
  if CHINESE.unexplored[assetMapName] and IsPackUsable(CHINESE.pack) then return CHINESE.pack end
  return CATEGORY_PACKS[UNEXPLORED_CATEGORY]
end

local function IsFogRevealEnabled()
  local db = _G["unrealMapDB"]
  return type(db) ~= "table" or db.revealFog ~= false
end

-- With the fog of war removed, a zone draws <Map>_Explored1..12 from
-- unrealMap_World 1.2.0: its base and every overlay baked into 12 tiles, so
-- no overlay is bound (GetNumMapOverlays below). About 37 textures become 12:
-- the worst zone-open frame went from 112 to 61 ms on the Android client
-- (emulator, 2026-12-02, user report of the open-map frame drop). Every
-- release of the Chinese pack has them.
local EXPLORED_BASE_SINCE = "1.2.0"

local function UsesExploredBase(assetMapName)
  return MAP_CATEGORIES[assetMapName] == "World" and IsFogRevealEnabled()
    and (IsPackUsable(CHINESE.pack)
      or IsPackAtLeast(CATEGORY_PACKS.World, EXPLORED_BASE_SINCE))
end

local function AssetTileRoot(mapName)
  local assetMapName = AssetMapName(mapName)
  if UsesExploredBase(assetMapName) then return AssetRoot(assetMapName) end
  if UsesUnexploredBase(assetMapName) then
    return ADDON_ROOT .. UnexploredPack(assetMapName) .. "\\" .. UNEXPLORED_CATEGORY
      .. "\\" .. assetMapName
  end
  return AssetRoot(assetMapName)
end

local function AssetTileStem(mapName)
  local assetMapName = AssetMapName(mapName)
  local category = MAP_CATEGORIES[assetMapName]
  if category == "Dungeons" then return "Dungeon" .. assetMapName end
  if category == "Raids" then return "Raid" .. assetMapName end
  if not UsesExploredBase(assetMapName) and UsesUnexploredBase(assetMapName) then
    return PackFilePrefix(UnexploredPack(assetMapName)) .. assetMapName .. "_Unexplored"
  end
  local stem = PackFilePrefix(CategoryPack(category)) .. assetMapName
  return UsesExploredBase(assetMapName) and stem .. "_Explored" or stem
end

local function IsDungeonMap(mapName)
  local assetMapName = mapName and AssetMapName(mapName) or nil
  return assetMapName ~= nil and MAP_CATEGORIES[assetMapName] == "Dungeons"
end

local function IsRaidMap(mapName)
  local assetMapName = mapName and AssetMapName(mapName) or nil
  return assetMapName ~= nil and MAP_CATEGORIES[assetMapName] == "Raids"
end

local function IsInstanceMap(mapName)
  return IsDungeonMap(mapName) or IsRaidMap(mapName)
end

local function InstanceTypeForMap(mapName)
  if IsDungeonMap(mapName) then return "party" end
  if IsRaidMap(mapName) then return "raid" end
  return nil
end

-- The client resolves addon texture paths by basename alone (probe
-- mapbasename.v1), so overlay stems shared with another shipped file carry
-- their map name on disk. Keep in sync with map_geometry.RUNTIME_PREFIXED.
local OVERLAY_FILE_PREFIXED = {
  BlastedLands = { altarofstorms = true },
  BurningSteppes = { altarofstorms = true },
  DunMorogh = { ironforge = true },
  EasternPlaguelands = { thondrorilriver = true },
  Elwynn = { stormwind = true },
  Mulgore = { thunderbluff = true },
  WesternPlaguelands = { thondrorilriver = true },
}

-- Keep only the active map's basename lookup. The geometry catalog is bounded,
-- but duplicating every overlay name at startup wastes memory for maps that
-- are not being viewed. Per lowercase native basename: the HD path, and that
-- path normalized (NormalizePath's form) for comparing against GetTexture.
-- overlayBound: the HD paths as GetTexture echoes them ("/" for "\", case
-- kept; textures.gettexture_echoes_missing_path), so a region already bound
-- is recognized: without normalizing its texture, and when a prefixed file's
-- own basename is no overlay name.
-- Built once per map switch into the same three tables.
local overlayLookupMap
local overlayPath, overlayPathNorm, overlayBound = {}, {}, {}
local function OverlayPaths(mapName)
  if overlayLookupMap == mapName then return overlayPath, overlayPathNorm, overlayBound end
  local key
  for key in pairs(overlayPath) do
    overlayPath[key] = nil
    overlayPathNorm[key] = nil
  end
  for key in pairs(overlayBound) do overlayBound[key] = nil end
  local names = MAP_OVERLAYS[mapName] or {}
  local prefixed = OVERLAY_FILE_PREFIXED[mapName]
  local root = AssetRoot(mapName)
  local filePrefix = PackFilePrefix(CategoryPack(MAP_CATEGORIES[mapName]))
  local i
  for i = 1, table.getn(names) do
    local key = string.lower(names[i])
    local stem = string.gsub(key, "%d+$", "")
    local file = names[i]
    if prefixed and prefixed[stem] then file = mapName .. file end
    file = filePrefix .. file
    if root then
      local path = root .. "\\" .. file
      local slash = string.gsub(path, "\\", "/")
      overlayPath[key] = path
      overlayPathNorm[key] = string.lower(slash)
      overlayBound[slash] = true
    end
  end
  overlayLookupMap = mapName
  return overlayPath, overlayPathNorm, overlayBound
end

local activeMap
local presentationActive = false
local overlayReplacementEnabled = true
local driver
local driverLastTick = 0
local driverStartedAt = 0
local driverAwaitingTextures = false
local tilesConcealed = false
local revealTicks = 0
local worldMap = _G["WorldMapFrame"]
local activeDungeonMap
local lastOutdoorWasOrgrimmar = false
local pendingDungeonMap
local activeRaidMap
local pendingRaidMap
-- The party dungeon left for another instance, and when (Now()).
local leftDungeonMap
local leftDungeonAt = 0
-- An unrecognised instance's chat hint was printed since it was entered.
local instanceHinted = false
local dungeonWorldLayerBaseline

-- These belong to the native world/continent interaction layer, not to the
-- 12-tile artwork. Dungeon maps replace the artwork while the client may still
-- believes it is showing the cosmic map, so the hit target, hover label,
-- highlight, landmarks and navigation controls must be suspended together.
local DUNGEON_WORLD_LAYER_OBJECTS = {
  "WorldMapButton",
  "WorldMapHighlight",
  "WorldMapFrameAreaLabel",
  "WorldMapFrameAreaDescription",
  "WorldMapTooltip",
  "WorldMapContinentDropDown",
  "WorldMapZoneDropDown",
  "WorldMapZoomOutButton",
  "WorldMapMagnifyingGlassButton",
}

-- Hover state: never re-shown on restore, the native updater shows it on demand.
local DUNGEON_WORLD_LAYER_TRANSIENT = {
  WorldMapHighlight = true,
  WorldMapTooltip = true,
}

local function Now()
  if type(GetTime) ~= "function" then return 0 end
  local ok, value = pcall(GetTime)
  return ok and type(value) == "number" and value or 0
end

local function NormalizePath(path)
  if type(path) ~= "string" then return nil end
  return string.lower(string.gsub(path, "\\", "/"))
end

-- prefix: one of the normalized constants below.
local function HasPrefix(path, prefix)
  path = NormalizePath(path)
  return path and string.sub(path, 1, string.len(prefix)) == prefix
end

-- Normalized once: the binding checks run several times a second.
local PATH_PREFIX = {
  pack = NormalizePath(PACK_PREFIX),
  native = NormalizePath("Interface\\WorldMap\\"),
}

-- The client's tile and overlay regions, looked up by a name built once.
-- Tiles exist with the map; overlays are created by the native updater as
-- a map needs them, so a missing one is looked up again later. Regions are
-- never destroyed: at most TILE_COUNT + MAX_OVERLAY_TILES entries.
local mapRegions = { tiles = nil, overlays = {}, overlayNames = {} }
do
  local i
  for i = 1, MAX_OVERLAY_TILES do
    mapRegions.overlayNames[i] = "WorldMapOverlay" .. i
  end
end

local function OverlayRegion(i)
  local region = mapRegions.overlays[i]
  if not region then
    region = _G[mapRegions.overlayNames[i]]
    if region then mapRegions.overlays[i] = region end
  end
  return region
end

-- The asset map's twelve HD tile paths, their normalized form, and the form
-- GetTexture echoes ("/" for "\", case kept), built once per map switch into
-- the same three arrays. Pack presence and version are fixed for the
-- session, so the paths depend on the map alone.
local tilePaths = { map = nil, explored = false, path = {}, norm = {}, echo = {} }
local function TilePaths(assetMapName)
  -- The fog setting picks the explored base: part of the key.
  local explored = UsesExploredBase(assetMapName)
  if tilePaths.map ~= assetMapName or tilePaths.explored ~= explored then
    local root = AssetTileRoot(assetMapName) .. "\\" .. AssetTileStem(assetMapName)
    local i
    for i = 1, TILE_COUNT do
      local path = root .. i
      local echo = string.gsub(path, "\\", "/")
      tilePaths.path[i] = path
      tilePaths.norm[i] = string.lower(echo)
      tilePaths.echo[i] = echo
    end
    tilePaths.map, tilePaths.explored = assetMapName, explored
  end
  return tilePaths.path, tilePaths.norm, tilePaths.echo
end

local function TextureBasename(path)
  local normalized = NormalizePath(path)
  if not normalized then return nil end
  return string.match(normalized, "([^/]+)$")
end

local function SafeTexture(region)
  if not region or type(region.GetTexture) ~= "function" then return nil end
  local ok, value = pcall(region.GetTexture, region)
  return ok and value or nil
end

-- True when the region's texture is the path: as GetTexture echoes it (the
-- usual case, no string work) or in normalized form.
local function HoldsPath(region, echo, norm)
  local current = SafeTexture(region)
  return current == echo or NormalizePath(current) == norm
end

local function IsShown(object)
  if not object or type(object.IsShown) ~= "function" then return false end
  local ok, shown = pcall(object.IsShown, object)
  return ok and shown and true or false
end

-- GetPlayerMapPosition reads 0, 0 inside an instance, and the client then
-- leaves its player arrow (turning with the character) wherever it last drew
-- it outdoors. Parked off screen, in the stock call's form; the next stock
-- placement brings it back.
local function ParkPlayerArrow()
  local place, read = _G["PositionWorldMapArrowFrame"], _G["GetPlayerMapPosition"]
  if type(place) ~= "function" or type(read) ~= "function" then return end
  local ok, x, y = pcall(read, "player")
  if ok and x == 0 and y == 0 then
    pcall(place, "CENTER", "WorldMapDetailFrame", "TOPLEFT", -5000, -5000)
  end
end

local function SuspendDungeonWorldLayer()
  if not dungeonWorldLayerBaseline then
    dungeonWorldLayerBaseline = {}
    local i
    for i = 1, table.getn(DUNGEON_WORLD_LAYER_OBJECTS) do
      local name = DUNGEON_WORLD_LAYER_OBJECTS[i]
      local object = _G[name]
      dungeonWorldLayerBaseline[name] = {
        object = object,
        shown = not DUNGEON_WORLD_LAYER_TRANSIENT[name] and IsShown(object),
      }
    end
  end

  local name, saved
  for name, saved in pairs(dungeonWorldLayerBaseline) do
    if saved.object and type(saved.object.Hide) == "function" then
      pcall(saved.object.Hide, saved.object)
    end
  end
  ParkPlayerArrow()
end

local function RestoreDungeonWorldLayer()
  if not dungeonWorldLayerBaseline then return end
  local _, saved
  for _, saved in pairs(dungeonWorldLayerBaseline) do
    if saved.object then
      if saved.shown and type(saved.object.Show) == "function" then
        pcall(saved.object.Show, saved.object)
      elseif not saved.shown and type(saved.object.Hide) == "function" then
        pcall(saved.object.Hide, saved.object)
      end
    end
  end
  dungeonWorldLayerBaseline = nil
end

-- Read-only for callers; built once all twelve tiles exist.
local function ResolveTiles()
  if mapRegions.tiles then return mapRegions.tiles end
  local tiles = {}
  local i
  for i = 1, TILE_COUNT do
    local tile = _G["WorldMapDetailTile" .. i]
    if not tile or type(tile.SetTexture) ~= "function" then
      return nil
    end
    tiles[i] = tile
  end
  mapRegions.tiles = tiles
  return tiles
end

local function CurrentMapName()
  if type(GetMapInfo) ~= "function" then return nil end
  local ok, name = pcall(GetMapInfo)
  if ok and type(name) == "string" then return name end
  -- GetMapInfo is nil on the world view. The tile is no evidence there while
  -- the native update redirects (redirect.Update): it still holds the
  -- previous map's HD path, so the back button from a continent redrew that
  -- continent (user report 2026-11-28). An open map at 0:0 is the world.
  if type(GetCurrentMapContinent) == "function" and
     type(GetCurrentMapZone) == "function" and worldMap and
     type(worldMap.IsVisible) == "function" then
    local okC, continent = pcall(GetCurrentMapContinent)
    local okZ, zone = pcall(GetCurrentMapZone)
    local okV, visible = pcall(worldMap.IsVisible, worldMap)
    if okC and okZ and okV and visible and continent == 0 and zone == 0 then
      return "World"
    end
  end
  local texture = NormalizePath(SafeTexture(_G["WorldMapDetailTile1"]))
  if texture and (string.find(texture, "/world/world1$")
      or string.find(texture, "/world/zhcn_world1$")) then
    return "World"
  end
  return nil
end

local function Database()
  if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
  return unrealMapDB
end

local function CurrentInstance()
  if type(IsInInstance) ~= "function" then return false, nil end
  local ok, inside, instanceType = pcall(IsInInstance)
  if not ok then return false, nil end
  -- 1 / nil since the 2026-12-08 client update, a boolean before it.
  return inside == true or inside == 1, instanceType
end

local LOCATION_FUNCTIONS = {
  "GetZoneText", "GetRealZoneText", "GetMinimapZoneText", "GetSubZoneText",
}

-- The location texts, read once per check into reused arrays: each raw
-- text (nil when unreadable) and its lowercase form (nil when blank).
local locationText, locationLower = {}, {}

local function ReadLocationTexts()
  local i
  for i = 1, table.getn(LOCATION_FUNCTIONS) do
    local fn = _G[LOCATION_FUNCTIONS[i]]
    local text
    if type(fn) == "function" then
      local ok, value = pcall(fn)
      if ok then text = value end
    end
    locationText[i] = text
    if type(text) == "string" and text ~= "" then
      locationLower[i] = string.lower(text)
    else
      locationLower[i] = nil
    end
  end
end

-- The instance map a client text names, from one name table. A text that is
-- no exact name is searched against every alias (~100), and the open map
-- reads the same few texts on every rebind tick, so each text's answer is
-- kept. The tables never change, so a kept answer is the one a new search
-- would give. At most NAME_MEMO_MAX texts per table, then it starts over.
local NAME_MEMO_MAX = 64

local function NewNameMemo()
  return { count = 0, answers = {} }
end

local function SearchInstanceName(nameMap, value)
  local key = DungeonTextKey(value)
  if not key or key == "" then return nil end
  local exact = nameMap[key]
  if exact then return exact end
  -- The longest contained name wins: "Ahn'Qiraj" is part of "Ruins of
  -- Ahn'Qiraj", and pairs() has no order.
  local alias, mapName
  local best, bestLength = nil, 0
  for alias, mapName in pairs(nameMap) do
    local length = string.len(alias)
    if length > bestLength and string.find(key, alias, 1, true) then
      best, bestLength = mapName, length
    end
  end
  return best
end

local function MatchInstanceName(memo, nameMap, value)
  if type(value) ~= "string" then return nil end
  local answer = memo.answers[value]
  if answer == nil then
    answer = SearchInstanceName(nameMap, value) or false
    if memo.count >= NAME_MEMO_MAX then
      local text
      for text in pairs(memo.answers) do memo.answers[text] = nil end
      memo.count = 0
    end
    memo.answers[value] = answer
    memo.count = memo.count + 1
  end
  return answer or nil
end

-- A name the player typed: an exact or contained name as for client texts,
-- else a name that holds what was typed, 4 letters or more ("scarlet").
local function TypedInstanceName(nameMap, value)
  local found = SearchInstanceName(nameMap, value)
  if found then return found end
  local key = DungeonTextKey(value)
  if not key or string.len(key) < 4 then return nil end
  local alias, mapName
  for alias, mapName in pairs(nameMap) do
    if string.find(alias, key, 1, true) then return mapName end
  end
  return nil
end

local dungeonNameMemo = NewNameMemo()

local function DungeonMapFromText(value)
  return MatchInstanceName(dungeonNameMemo, DUNGEON_NAME_MAP, value)
end

local function DungeonMapFromContext()
  local current = AssetMapName(CurrentMapName())
  if IsDungeonMap(current) then return current end

  if type(GetInstanceInfo) == "function" then
    local ok, name = pcall(GetInstanceInfo)
    if ok then
      local mapName = DungeonMapFromText(name)
      if mapName then return mapName end
    end
  end

  local i
  for i = 1, table.getn(LOCATION_FUNCTIONS) do
    local fn = _G[LOCATION_FUNCTIONS[i]]
    if type(fn) == "function" then
      local ok, text = pcall(fn)
      if ok then
        local mapName = DungeonMapFromText(text)
        if mapName then return mapName end
      end
    end
  end
  return nil
end

local raidNameMemo = NewNameMemo()

local function RaidMapFromText(value)
  return MatchInstanceName(raidNameMemo, RAID_NAME_MAP, value)
end

local function RaidMapFromContext()
  local current = AssetMapName(CurrentMapName())
  if IsRaidMap(current) then return current end

  if type(GetInstanceInfo) == "function" then
    local ok, name = pcall(GetInstanceInfo)
    if ok then
      local mapName = RaidMapFromText(name)
      if mapName then return mapName end
    end
  end

  local i
  for i = 1, table.getn(LOCATION_FUNCTIONS) do
    local fn = _G[LOCATION_FUNCTIONS[i]]
    if type(fn) == "function" then
      local ok, text = pcall(fn)
      if ok then
        local mapName = RaidMapFromText(text)
        if mapName then return mapName end
      end
    end
  end
  return nil
end

-- Zoning fires events whose instance state and location texts can be blank or
-- already name Ragefire before IsInInstance turns true. Only a named
-- non-Orgrimmar location may clear the entry memory.
--
-- Location texts are the client's own localized names, so English fragments
-- never match on a ruRU or zhCN client (Ragefire entry was not remembered on
-- zhCN). Orgrimmar is listed per language (ASCII lowercase, since
-- ReadLocationTexts lowercases ASCII only; the rest in exact UTF-8), and
-- Ragefire goes through the dungeon alias list, which carries every language.
local ORGRIMMAR_NAMES = {
  "orgrimmar", "ogrimmar", "Оргриммар", "奥格瑞玛", "奧格瑞瑪",
}

-- Both read the texts ReadLocationTexts last stored.
local function LocationIsOrgrimmarOrRagefire()
  local count = table.getn(LOCATION_FUNCTIONS)
  local i, j
  for i = 1, table.getn(ORGRIMMAR_NAMES) do
    for j = 1, count do
      local text = locationLower[j]
      if text and string.find(text, ORGRIMMAR_NAMES[i], 1, true) then return true end
    end
  end
  for j = 1, count do
    if DungeonMapFromText(locationText[j]) == "Ragefire" then return true end
  end
  return false
end

local function AnyLocationText()
  local j
  for j = 1, table.getn(LOCATION_FUNCTIONS) do
    if locationLower[j] then return true end
  end
  return false
end

-- Inside an instance the location texts are blank or name the room the
-- player stands in (zone.indoor_room_promoted_to_zone_subzone_empties), so
-- the entrance seen outside names the dungeon. It is kept until a named place
-- outside names none: a time limit (30 s) lost it when the group waited or
-- walked to another wing (Scarlet Monastery Library, user report 2026-12-15).
local function RememberOutdoorContext()
  local dungeonMap = DungeonMapFromContext()
  ReadLocationTexts()
  if dungeonMap then
    pendingDungeonMap = DUNGEON_MAP_DEFAULT[dungeonMap] or dungeonMap
  elseif AnyLocationText() then
    pendingDungeonMap = nil
  end
  if LocationIsOrgrimmarOrRagefire() then
    lastOutdoorWasOrgrimmar = true
  elseif AnyLocationText() then
    lastOutdoorWasOrgrimmar = false
  end
end

-- The instance maps SelectedMap last read. Reading them scans every location
-- text against every instance name, so the open map's per-frame driver uses
-- this copy; it is read again on each rebind tick (DRIVER_INTERVAL), map
-- update and map open, and after any stored change (Store*Map).
local instanceContext = { valid = false, dungeon = nil, raid = nil }

local function StoreDungeonMap(mapName)
  if mapName and not IsDungeonMap(mapName) then return false end
  instanceContext.valid = false
  activeDungeonMap = mapName
  Database().activeDungeonMap = mapName
  return true
end

local function RememberOutdoorRaidContext()
  local raidMap = RaidMapFromContext()
  if raidMap then
    pendingRaidMap = RAID_MAP_DEFAULT[raidMap] or raidMap
  else
    ReadLocationTexts()
    if AnyLocationText() then pendingRaidMap = nil end
  end
end

local function StoreRaidMap(mapName)
  if mapName and not IsRaidMap(mapName) then return false end
  instanceContext.valid = false
  activeRaidMap = mapName
  Database().activeRaidMap = mapName
  return true
end

local function RefreshDungeonContext()
  local inside, instanceType = CurrentInstance()
  if not inside then instanceHinted = false end
  if not inside or instanceType ~= "party" then
    if activeDungeonMap then
      leftDungeonMap = activeDungeonMap
      leftDungeonAt = Now()
    end
    StoreDungeonMap(nil)
    -- Inside another instance the texts name its rooms, not a place outside.
    if inside then
      pendingDungeonMap = nil
    else
      RememberOutdoorContext()
    end
    return nil
  end

  local detected = DungeonMapFromContext()
  if detected then
    StoreDungeonMap(detected)
    return activeDungeonMap
  end

  if IsDungeonMap(activeDungeonMap) then return activeDungeonMap end
  local saved = Database().activeDungeonMap
  if IsDungeonMap(saved) then
    activeDungeonMap = saved
    return activeDungeonMap
  end

  if pendingDungeonMap then
    StoreDungeonMap(pendingDungeonMap)
    pendingDungeonMap = nil
    return activeDungeonMap
  end
  if lastOutdoorWasOrgrimmar then
    StoreDungeonMap("Ragefire")
    return activeDungeonMap
  end
  return nil
end

-- Raids entered from inside a party dungeon, never from outside.
local RAID_FROM_DUNGEON = {
  BlackrockSpire = "BlackwingLair",
  BlackrockDepths = "MoltenCore",
}

local function RefreshRaidContext()
  local inside, instanceType = CurrentInstance()
  if not inside or instanceType ~= "raid" then
    StoreRaidMap(nil)
    if inside then
      pendingRaidMap = nil
    else
      RememberOutdoorRaidContext()
    end
    return nil
  end

  local detected = RaidMapFromContext()
  if detected then
    StoreRaidMap(detected)
    return activeRaidMap
  end

  if IsRaidMap(activeRaidMap) then return activeRaidMap end
  local saved = Database().activeRaidMap
  if IsRaidMap(saved) then
    activeRaidMap = saved
    return activeRaidMap
  end

  if pendingRaidMap then
    StoreRaidMap(pendingRaidMap)
    pendingRaidMap = nil
    return activeRaidMap
  end
  -- Upper Blackrock Spire's last door opens on Blackwing Lair: no outside
  -- place is seen between them.
  local linked = leftDungeonMap and RAID_FROM_DUNGEON[DUNGEON_MAP_DEFAULT[leftDungeonMap] or leftDungeonMap]
  local now = Now()
  if linked and (leftDungeonAt <= 0 or now <= 0 or now - leftDungeonAt <= 120) then
    leftDungeonMap = nil
    StoreRaidMap(linked)
    return activeRaidMap
  end
  return nil
end

local function IsSupportedMap(name)
  local assetMapName = name and AssetMapName(name) or nil
  return assetMapName ~= nil and MAP_OVERLAYS[assetMapName] ~= nil
    and MAP_CATEGORIES[assetMapName] ~= nil
end

local function HasActiveOverlayTexture()
  local i
  for i = 1, MAX_OVERLAY_TILES do
    local texture = SafeTexture(OverlayRegion(i))
    if type(texture) == "string" and texture ~= "" then return true end
  end
  return false
end

local function HasHDBaseTile()
  return HasPrefix(SafeTexture(_G["WorldMapDetailTile1"]), PATH_PREFIX.pack)
end

-- refresh: read the instance context again instead of the cached copy.
local function SelectedMap(refresh)
  local context = instanceContext
  if refresh or not context.valid then
    local dungeonMap = RefreshDungeonContext()
    context.dungeon = dungeonMap
    context.raid = not dungeonMap and RefreshRaidContext() or nil
    context.valid = true
  end
  if context.dungeon then return context.dungeon end
  if context.raid then return context.raid end
  local name = CurrentMapName()
  if IsSupportedMap(name) then return name end
  -- Only an unreadable map keeps the bound one; a named map without HD art is
  -- another map, which the previous map's tiles must not cover (2026-12-02).
  if not name and activeMap and not IsInstanceMap(activeMap) and HasHDBaseTile() then
    return activeMap
  end
  return nil
end

-- A map whose pack is missing stays native.
local function BindingMap(refresh)
  local mapName = SelectedMap(refresh)
  if mapName and MapPacksInstalled(mapName) then return mapName end
  return nil
end

-- Opening the map inside an instance no name identifies: tell the player once
-- per visit how to pick its map, instead of showing nothing.
local function HintUnknownInstance()
  if instanceHinted then return end
  local inside, instanceType = CurrentInstance()
  if not inside or (instanceType ~= "party" and instanceType ~= "raid") then return end
  if SelectedMap() then return end
  instanceHinted = true
  local frame = _G["DEFAULT_CHAT_FRAME"]
  if frame and type(frame.AddMessage) == "function" then
    pcall(frame.AddMessage, frame, "|cffffffffUnreal |cfff5ae0aMap|r |cffb3b3b3: "
      .. unrealMapLocale.L(instanceType == "raid" and "RAID_NOT_RECOGNISED"
        or "DUNGEON_NOT_RECOGNISED") .. "|r")
  end
end

local function IsWorldMapVisible()
  if not worldMap or type(worldMap.IsVisible) ~= "function" then return false end
  local ok, visible = pcall(worldMap.IsVisible, worldMap)
  return ok and visible and true or false
end

-- Overlay textures are the verified open-map signal; maps without overlays
-- (cities) fall back to a bound base tile. A zone with nothing explored and
-- fog kept draws no overlay, so it uses the base tile while the map is visible.
-- Run every frame of the open map: the base tile (two reads) is tried before
-- the scan of up to MAX_OVERLAY_TILES overlays. Both are plain reads, so the
-- order does not change the answer.
local function IsPresented(mapName)
  local overlays = mapName and MAP_OVERLAYS[AssetMapName(mapName)] or nil
  if overlays and (table.getn(overlays) == 0 or IsWorldMapVisible()) then
    local texture = SafeTexture(_G["WorldMapDetailTile1"])
    if type(texture) == "string" and texture ~= "" then return true end
  end
  return HasActiveOverlayTexture()
end

local function ConcealCityTiles(mapName)
  local assetMapName = mapName and AssetMapName(mapName) or nil
  if not assetMapName or table.getn(MAP_OVERLAYS[assetMapName]) > 0 then return end
  local tiles = ResolveTiles()
  if not tiles then return end
  local i
  for i = 1, TILE_COUNT do
    if type(tiles[i].Hide) == "function" then pcall(tiles[i].Hide, tiles[i]) end
  end
  tilesConcealed = true
  revealTicks = 1
end

local function CityTilesReady(mapName)
  local assetMapName = mapName and AssetMapName(mapName) or nil
  if not assetMapName or table.getn(MAP_OVERLAYS[assetMapName]) > 0 then
    return true
  end
  local tiles = ResolveTiles()
  if not tiles then return false end
  local _, norms, echoes = TilePaths(assetMapName)
  local i
  for i = 1, TILE_COUNT do
    if not HoldsPath(tiles[i], echoes[i], norms[i]) then return false end
  end
  return true
end

local function RevealTiles()
  revealTicks = 0
  if not tilesConcealed then return end
  local tiles = ResolveTiles()
  local i
  if tiles then
    for i = 1, TILE_COUNT do
      if type(tiles[i].Show) == "function" then pcall(tiles[i].Show, tiles[i]) end
    end
  end
  tilesConcealed = false
end

local function ClearBindings(keepConcealed)
  local tiles = ResolveTiles()
  local i
  if tiles then
    for i = 1, TILE_COUNT do
      if HasPrefix(SafeTexture(tiles[i]), PATH_PREFIX.pack) then
        pcall(tiles[i].SetTexture, tiles[i], "")
      end
    end
  end

  for i = 1, MAX_OVERLAY_TILES do
    local overlay = OverlayRegion(i)
    if overlay and type(overlay.SetTexture) == "function"
        and HasPrefix(SafeTexture(overlay), PATH_PREFIX.pack) then
      pcall(overlay.SetTexture, overlay, "")
    end
  end
  RestoreDungeonWorldLayer()
  activeMap = nil
  if not keepConcealed then RevealTiles() end
end

local function ApplyOverlays(mapName, clearStale)
  if not overlayReplacementEnabled then return 0 end
  local paths, norms, alreadyBound = OverlayPaths(AssetMapName(mapName))
  local bound = 0
  local i
  for i = 1, MAX_OVERLAY_TILES do
    local overlay = OverlayRegion(i)
    if overlay and type(overlay.SetTexture) == "function" then
      local raw = SafeTexture(overlay)
      if raw and alreadyBound[raw] then
        bound = bound + 1
      else
        local current = NormalizePath(raw)
        local basename = current and string.match(current, "([^/]+)$")
        local path = basename and paths[basename] or nil
        if path then
          if current ~= norms[basename] then
            pcall(overlay.SetTexture, overlay, path)
          end
          bound = bound + 1
        elseif clearStale and HasPrefix(raw, PATH_PREFIX.pack) then
          -- Left over from the previous map: this slot has no piece here.
          pcall(overlay.SetTexture, overlay, "")
        end
      end
    end
  end
  return bound
end

local function ApplyReplacement(force)
  if not presentationActive and not force then return false end
  local mapName = BindingMap(true)
  if not mapName then
    ClearBindings()
    return false
  end
  -- Map switch: drop the previous map's bindings left in hidden overlay
  -- slots the native updater did not reuse. Tiles and shown overlays already
  -- hold the new map (the update redirect, below) or are rebound here.
  if activeMap and activeMap ~= mapName then
    local i
    for i = 1, MAX_OVERLAY_TILES do
      local overlay = OverlayRegion(i)
      if overlay and type(overlay.SetTexture) == "function" and not IsShown(overlay)
          and HasPrefix(SafeTexture(overlay), PATH_PREFIX.pack) then
        pcall(overlay.SetTexture, overlay, "")
      end
    end
    RestoreDungeonWorldLayer()
  end

  local tiles = ResolveTiles()
  if not tiles then
    RevealTiles()
    return false
  end

  local assetMapName = AssetMapName(mapName)
  local paths, norms, echoes = TilePaths(assetMapName)
  local i
  for i = 1, TILE_COUNT do
    if not HoldsPath(tiles[i], echoes[i], norms[i]) then
      pcall(tiles[i].SetTexture, tiles[i], paths[i])
    end
  end
  ApplyOverlays(mapName, activeMap ~= nil and activeMap ~= mapName)
  activeMap = mapName
  local inside, instanceType = CurrentInstance()
  if IsInstanceMap(assetMapName)
      and inside and instanceType == InstanceTypeForMap(assetMapName) then
    SuspendDungeonWorldLayer()
  else
    RestoreDungeonWorldLayer()
  end
  if tilesConcealed then revealTicks = 1 end
  return true
end

local function StopDriver(clear)
  presentationActive = false
  driverAwaitingTextures = false
  driverStartedAt = 0
  if driver then
    driver:SetScript("OnUpdate", nil)
    driver:Hide()
  end
  if clear then ClearBindings() end
end

local function DriverUpdate()
  local now = Now()
  if driverStartedAt <= 0 then driverStartedAt = now end
  local mapName = BindingMap()
  if not mapName then
    StopDriver(true)
    return
  end
  if not IsPresented(mapName) then
    if driverAwaitingTextures and now - driverStartedAt < 2 then return end
    StopDriver(true)
    return
  end
  driverAwaitingTextures = false
  if not CityTilesReady(mapName) then
    ConcealCityTiles(mapName)
  end
  if tilesConcealed and revealTicks > 0 then
    if CityTilesReady(mapName) then
      revealTicks = revealTicks - 1
      if revealTicks == 0 then RevealTiles() end
    else
      revealTicks = 1
    end
  end
  if now - driverLastTick < DRIVER_INTERVAL then return end
  driverLastTick = now
  ApplyReplacement()
end

local function StartDriver(deferApply)
  if deferApply then
    -- The instance context is read again when the map opens.
    local mapName = BindingMap(not presentationActive)
    -- Tiles the update redirect already bound to HD need no concealing.
    if not CityTilesReady(mapName) then ConcealCityTiles(mapName) end
    -- Suspend before the first driver tick so no continent hover can flash.
    if IsInstanceMap(mapName) then SuspendDungeonWorldLayer() end
  end
  if presentationActive then
    if deferApply then
      driverAwaitingTextures = true
      driverStartedAt = Now()
      driverLastTick = 0
    else
      ApplyReplacement()
    end
    return
  end
  if not driver then
    driver = CreateFrame("Frame", "unrealMapBindingDriver",
      _G["WorldFrame"] or UIParent)
  end
  presentationActive = true
  driverAwaitingTextures = deferApply and true or false
  driverStartedAt = 0
  driverLastTick = 0
  driver:Show()
  driver:SetScript("OnUpdate", DriverUpdate)
  if not deferApply then ApplyReplacement() end
end

-- For a map change this addon's own code made (MapMobile.lua's taps, back
-- button and menu), after the client's update has run: binds the HD textures
-- in the same frame instead of on the driver's next tick, so the native tiles
-- are never drawn (user report 2026-11-28: a blank flash on each zone opened
-- on the mobile client, where loading a map takes ~100 ms per frame). Binds
-- nothing extra: the same tiles the driver would bind one tick later.
local function BindNow()
  if not presentationActive then return end
  local mapName = BindingMap()
  if not mapName or not IsPresented(mapName) then return end
  driverAwaitingTextures = false
  driverLastTick = Now()
  ApplyReplacement()
  if tilesConcealed and CityTilesReady(mapName) then RevealTiles() end
end

-- Native texture requests, redirected. While the client's map update runs
-- on an open map with HD textures, the native tile and overlay paths it sets
-- become the HD paths ApplyReplacement would bind a moment later. The native
-- textures are then never requested: no native map drawn while the HD files
-- load (user report 2026-11-28: a native-map flicker on each zone opened on
-- the mobile client) and no native texture memory for the map. Each tile and
-- overlay region is wrapped once (at most TILE_COUNT + MAX_OVERLAY_TILES);
-- outside the update every call passes through unchanged.
-- updating: inside the client's update. overlayRead: GetMapOverlayInfo ran
-- there, so the driver starts once after it instead of once per overlay.
local redirect = { map = nil, wrapped = {}, updating = false, overlayRead = false }

-- Either slash: the fog reveal's own overlay paths use "/" (GetMapOverlayInfo
-- below), and missing them drew the native unexplored pieces first (user
-- report 2026-11-28: a flicker on zone open with fog of war off).
function redirect.IsNative(path)
  return HasPrefix(path, PATH_PREFIX.native)
end

function redirect.Tile(path, index)
  local mapName = redirect.map
  if not mapName or not redirect.IsNative(path) then return path end
  local paths = TilePaths(AssetMapName(mapName))
  return paths[index] or path
end

function redirect.Overlay(path)
  local mapName = redirect.map
  if not mapName or not overlayReplacementEnabled or not redirect.IsNative(path) then
    return path
  end
  local basename = TextureBasename(path)
  local paths = OverlayPaths(AssetMapName(mapName))
  return basename and paths[basename] or path
end

function redirect.Wrap(region, map, index)
  if not region or redirect.wrapped[region] or type(region.SetTexture) ~= "function" then
    return
  end
  local original = region.SetTexture
  redirect.wrapped[region] = true
  region.SetTexture = function(self, path, ...)
    return original(self, map(path, index), ...)
  end
end

function redirect.WrapRegions()
  local i
  for i = 1, TILE_COUNT do
    redirect.Wrap(_G["WorldMapDetailTile" .. i], redirect.Tile, i)
  end
  for i = 1, MAX_OVERLAY_TILES do
    redirect.Wrap(OverlayRegion(i), redirect.Overlay, nil)
  end
end

-- Runs the client's update with the redirect on for the map it draws.
function redirect.Update(update)
  redirect.WrapRegions()
  -- A map update may change the instance context (a dungeon map opened).
  redirect.map = IsWorldMapVisible() and BindingMap(true) or nil
  redirect.updating, redirect.overlayRead = true, false
  local ok, failure = pcall(update)
  redirect.map, redirect.updating = nil, false
  -- Overlay regions the update created are wrapped for the next one.
  redirect.WrapRegions()
  if redirect.overlayRead then
    redirect.overlayRead = false
    redirect.StartForOverlays()
  end
  if not ok then error(failure, 0) end
end

local nativeUpdate = _G["WorldMapFrame_Update"]
if type(nativeUpdate) == "function" then
  _G["WorldMapFrame_Update"] = function()
    redirect.Update(nativeUpdate)
    local mapName = BindingMap()
    if mapName and (presentationActive or IsPresented(mapName)) then
      -- Let the native click/update transaction finish before rebinding tiles.
      StartDriver(true)
    elseif presentationActive then
      StopDriver(true)
    end
  end
end

-- Fog of war. With the revealFog setting on, the overlay enumeration also
-- reports the current zone's unexplored overlays (unrealMapOverlayData), after
-- the explored ones. The native updater then draws them with its own texture
-- pool, geometry and texcoords, and the HD binding rebinds them by basename
-- like any explored piece. Only the map being drawn is parsed, into reused
-- arrays capped at REVEAL_MAX entries.
local REVEAL_MAX = 64
local nativeGetNumMapOverlays = _G["GetNumMapOverlays"]
local nativeGetMapOverlayInfo = _G["GetMapOverlayInfo"]
local revealEnabled, revealMap, revealNative
local revealCount = 0
local revealName, revealWidth, revealHeight, revealX, revealY = {}, {}, {}, {}, {}
local exploredNames = {}

local function NativeOverlayCount()
  if type(nativeGetNumMapOverlays) ~= "function" then return 0 end
  local ok, count = pcall(nativeGetNumMapOverlays)
  return ok and type(count) == "number" and count or 0
end

-- Rebuilds the unexplored list only when the map, the explored count or the
-- setting changed since the last call.
local function EnsureReveal(nativeCount)
  local enabled = IsFogRevealEnabled()
  local mapName = enabled and CurrentMapName() or nil
  if enabled == revealEnabled and mapName == revealMap
      and nativeCount == revealNative then
    return
  end
  revealEnabled, revealMap, revealNative = enabled, mapName, nativeCount
  revealCount = 0
  local dataMapName = mapName and AssetMapName(mapName) or nil
  local data = dataMapName and type(unrealMapOverlayData) == "table"
    and unrealMapOverlayData[dataMapName] or nil
  if type(data) ~= "table" or type(nativeGetMapOverlayInfo) ~= "function" then
    return
  end

  local key
  for key in pairs(exploredNames) do exploredNames[key] = nil end
  local i
  for i = 1, nativeCount do
    local ok, path = pcall(nativeGetMapOverlayInfo, i)
    local basename = ok and TextureBasename(path) or nil
    if basename then exploredNames[basename] = true end
  end

  for i = 1, table.getn(data) do
    local _, _, name, width, height, x, y =
      string.find(data[i], "^(%w+):(%d+):(%d+):(%d+):(%d+)$")
    if name and not exploredNames[string.lower(name)]
        and revealCount < REVEAL_MAX then
      revealCount = revealCount + 1
      revealName[revealCount] = name
      revealWidth[revealCount] = tonumber(width)
      revealHeight[revealCount] = tonumber(height)
      revealX[revealCount] = tonumber(x)
      revealY[revealCount] = tonumber(y)
    end
  end
end

if type(nativeGetNumMapOverlays) == "function" then
  _G["GetNumMapOverlays"] = function()
    -- The explored base already holds every overlay: the client's own map
    -- update draws none. Every other caller still reads the real count.
    if redirect.updating and redirect.map
        and UsesExploredBase(AssetMapName(redirect.map)) then
      return 0
    end
    if not IsFogRevealEnabled() then return nativeGetNumMapOverlays() end
    local count = NativeOverlayCount()
    EnsureReveal(count)
    return count + revealCount
  end
end

-- Reading overlays is a map being drawn: the driver starts for a supported
-- map. Inside the client's update this runs once, after it (redirect.Update).
function redirect.StartForOverlays()
  local currentMap = CurrentMapName()
  if IsSupportedMap(currentMap) and MapPacksInstalled(currentMap) then
    StartDriver(true)
  end
end

if type(nativeGetMapOverlayInfo) == "function" then
  _G["GetMapOverlayInfo"] = function(index)
    if redirect.updating then
      redirect.overlayRead = true
    else
      redirect.StartForOverlays()
    end
    if IsFogRevealEnabled() and type(index) == "number" then
      local nativeCount = NativeOverlayCount()
      EnsureReveal(nativeCount)
      local slot = index - nativeCount
      if slot >= 1 and slot <= revealCount then
        -- Same form as the native paths: Interface/WorldMap/<map>/<NAME>.
        return "Interface/WorldMap/" .. revealMap .. "/" .. revealName[slot],
          revealWidth[slot], revealHeight[slot], revealX[slot], revealY[slot],
          0, 0
      end
    end
    return nativeGetMapOverlayInfo(index)
  end
end

-- Redraws an open map after the setting changed. A closed map is left alone:
-- running the updater while closed populates stale native paths.
local function RefreshOpenMap()
  if not IsWorldMapVisible() then return end
  -- Overlay slots the redraw stops using would keep their HD binding.
  ClearBindings()
  local update = _G["WorldMapFrame_Update"]
  if type(update) == "function" then pcall(update) end
end

-- The instance's name as the client shows it, in the player's language;
-- the map key only when the client gives none (Ragefire gives none).
local function ClientInstanceName(fallback)
  if type(GetInstanceInfo) == "function" then
    local ok, name = pcall(GetInstanceInfo)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  local i
  for i = 1, table.getn(LOCATION_FUNCTIONS) do
    local fn = _G[LOCATION_FUNCTIONS[i]]
    if type(fn) == "function" then
      local ok, text = pcall(fn)
      if ok and type(text) == "string" and text ~= "" then return text end
    end
  end
  return fallback
end

local function SetDungeonMapActive(mapName)
  if mapName == nil or mapName == "" or mapName == "off" then
    StoreDungeonMap(nil)
    pendingDungeonMap = nil
    RefreshOpenMap()
    return true, unrealMapLocale.L("DUNGEON_CLEARED")
  end

  local inside, instanceType = CurrentInstance()
  if not inside or instanceType ~= "party" then
    return false, unrealMapLocale.L("DUNGEON_NEEDS_INSTANCE")
  end
  local resolved = TypedInstanceName(DUNGEON_NAME_MAP, mapName)
  if not resolved then
    return false, unrealMapLocale.L("DUNGEON_UNKNOWN", mapName)
  end
  StoreDungeonMap(resolved)
  pendingDungeonMap = nil
  RefreshOpenMap()
  return true, unrealMapLocale.L("DUNGEON_ENABLED", ClientInstanceName(resolved))
end

local function SetRaidMapActive(mapName)
  if mapName == nil or mapName == "" or mapName == "off" then
    StoreRaidMap(nil)
    pendingRaidMap = nil
    RefreshOpenMap()
    return true, unrealMapLocale.L("RAID_CLEARED")
  end

  local inside, instanceType = CurrentInstance()
  if not inside or instanceType ~= "raid" then
    return false, unrealMapLocale.L("RAID_NEEDS_INSTANCE")
  end
  local resolved = TypedInstanceName(RAID_NAME_MAP, mapName)
  if not resolved then
    return false, unrealMapLocale.L("RAID_UNKNOWN", mapName)
  end
  StoreRaidMap(resolved)
  pendingRaidMap = nil
  RefreshOpenMap()
  return true, unrealMapLocale.L("RAID_ENABLED", ClientInstanceName(resolved))
end

local function SetRagefireMapActive(enabled)
  return SetDungeonMapActive(enabled and "Ragefire" or "off")
end

if worldMap and type(worldMap.GetScript) == "function"
    and type(worldMap.SetScript) == "function" then
  local nativeOnHide = worldMap:GetScript("OnHide")
  worldMap:SetScript("OnHide", function()
    if nativeOnHide then nativeOnHide() end
    StopDriver(true)
  end)
end

local nativeShowPanel = _G["ShowUIPanel"]
if worldMap and type(nativeShowPanel) == "function" then
  _G["ShowUIPanel"] = function(...)
    local frame = arg[1]
    nativeShowPanel(unpack(arg, 1, arg.n))
    if frame == worldMap then
      StartDriver(true)
      HintUnknownInstance()
    end
  end
end

local nativeHidePanel = _G["HideUIPanel"]
if worldMap and type(nativeHidePanel) == "function" then
  _G["HideUIPanel"] = function(...)
    local frame = arg[1]
    nativeHidePanel(unpack(arg, 1, arg.n))
    if frame == worldMap then StopDriver(true) end
  end
end

local nativeToggle = _G["ToggleWorldMap"]
if type(nativeToggle) == "function" then
  _G["ToggleWorldMap"] = function()
    local opening = not presentationActive
    nativeToggle()
    if opening then
      StartDriver(true)
      HintUnknownInstance()
    else
      StopDriver(true)
    end
  end
end

-- Keep the instance-map latches current without depending on the world map
-- being opened. Saved selections survive reloads or client restarts only
-- while the character remains inside the matching party or raid instance.
local dungeonContextFrame = CreateFrame("Frame", "unrealMapDungeonContext",
  _G["WorldFrame"] or UIParent)
local dungeonEvents = {
  "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
  "ZONE_CHANGED_NEW_AREA",
}
local dungeonEventIndex
for dungeonEventIndex = 1, table.getn(dungeonEvents) do
  pcall(dungeonContextFrame.RegisterEvent, dungeonContextFrame,
    dungeonEvents[dungeonEventIndex])
end
dungeonContextFrame:SetScript("OnEvent", function()
  local previousDungeon = activeDungeonMap
  local previousRaid = activeRaidMap
  RefreshDungeonContext()
  RefreshRaidContext()
  if previousDungeon ~= activeDungeonMap or previousRaid ~= activeRaidMap then
    RefreshOpenMap()
  end
end)
RefreshDungeonContext()
RefreshRaidContext()

unrealMap = {
  version = "1.2.0",
  ApplyReplacement = ApplyReplacement,
  BindNow = BindNow,
  ClearBindings = ClearBindings,
  GetFogRevealEnabled = IsFogRevealEnabled,
  GetPacks = function()
    return PACKS
  end,
  IsPackInstalled = IsPackInstalled,
  IsPackDisabled = IsPackDisabled,
  IsPackAtLeast = IsPackAtLeast,
  GetPackVersion = GetPackVersion,
  TerrainPageRoot = TerrainPageRoot,
  -- The map whose HD textures are bound now, as its asset name; nil while
  -- the map is native or closed.
  GetActiveMap = function()
    return activeMap and AssetMapName(activeMap) or nil
  end,
  GetOverlayReplacementEnabled = function()
    return overlayReplacementEnabled
  end,
  IsMapPresentationActive = function()
    return presentationActive
  end,
  GetActiveDungeonMap = function()
    return RefreshDungeonContext()
  end,
  GetActiveRaidMap = function()
    return RefreshRaidContext()
  end,
  SetDungeonMapActive = SetDungeonMapActive,
  SetRaidMapActive = SetRaidMapActive,
  SetRagefireMapActive = SetRagefireMapActive,
  SetFogRevealEnabled = function(enabled)
    if type(unrealMapDB) ~= "table" then unrealMapDB = {} end
    unrealMapDB.revealFog = enabled and true or false
    RefreshOpenMap()
    return unrealMapDB.revealFog
  end,
  SetOverlayReplacementEnabled = function(enabled)
    overlayReplacementEnabled = enabled and true or false
    return overlayReplacementEnabled
  end,
}
