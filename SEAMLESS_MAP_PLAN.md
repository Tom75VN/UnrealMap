# Seamless world map plan

Status on 2026-12-28: **planned, not started**. No code, texture or pack exists
for it. Everything below comes from source reading, the compatibility database
and offline calculations; nothing was tested in game.

Goal: pan and zoom from one zone into the next without switching maps, like
OpenMap does on WoW Forever and Retail.

## Decisions (user, 2026-12-28)

1. **Phase 1: current tiles side by side.** Draw the neighbouring zones with the
   textures already shipped. No new file, no new download. Visible edges and
   some doubled names are accepted.
2. **Phase 2: a separate seamless HD pack, full-resolution atlas.** About
   110 MB installed, optional, in its own launcher listing.

Not chosen:

- Half-resolution atlas (0.24 px per yard, 156 pages, about 27 MB installed):
  neighbours too soft up close.
- Double-resolution atlas (0.96 px per yard): about 440 MB installed.
- Adding the atlas to `unrealMap_World`: every player would download about
  280 MB again.
- Porting OpenMap: see below.

## Why OpenMap cannot be ported

Reference: `C:\Games\Azeroth Launcher\diagnostics\OpenMap-index` (v0.8.19.2, MIT
code; the map art is Blizzard's). The copy is the Retail build: it has no
WoW Forever data. Use it for ideas only.

How it works (`Map/Stitch.lua`): every zone is placed on one canvas in world
units, zone edges are blended with mask textures, layers fade by zoom (world,
continent, zone, city), and only art near the view is loaded.

| OpenMap needs | This client | Our answer |
|---|---|---|
| `CreateMaskTexture`, `AddMaskTexture` | Absent (`textures.setportraittotexture_draws_nothing_no_round_mask`) | Blend offline, inside the textures |
| `C_Map`, `C_MapExplorationInfo` | Not in the client documentation | `ZONES` in `MapTerrain.lua` |
| `SetClipsChildren` | Not in the client documentation; a ScrollFrame does not clip the map (`map.worldmap_zoom_scaled_canvas_unclipped`) | Hand cropping, as in `MapZoom.lua` |
| Exploration of any zone | `GetMapOverlayInfo` answers for the viewed map only | Start with the fog removed |

## What already exists

- `MapZoom.lua`: smooth zoom, drag, glide, hand cropping of tiles and overlays.
- `MapTerrain.lua`: `ZONES` (world bounds of the 40 zones, in yards),
  `CONTINENT_OFFSET`, and a fixed pool of 20 pages that binds only what crosses
  the window. Its atlas covers both continents at 0.48 px per yard.
- `unrealMap_World` 1.2.0: `<Map>_Explored1..12`, base and overlays baked
  together, opaque DXT1. These are the natural tiles for phase 1.
- `UnrealQuest/Map/ContinentPins.lua`: zone and continent rectangles, confirmed
  in game on the continent view.

Two limits in our own code stop the pan at the zone edge:

- `ClampAxis` and `ZoneBox` (`MapZoom.lua`) keep the window inside the zone.
- `W.ZoomWindow` clamps the visible window to 0..1, so `MapTerrain.lua` never
  asks for pages outside the zone.

Lifting both should also make the terrain view seamless with no new texture.
That is a cheap first check of phase 1, not a separate deliverable.

## Phase 1: current tiles side by side

Approach:

1. Keep one host zone, the map selected in the client. Labels, clicks, player
   arrow and quest markers keep working for it.
2. Let the window leave the host zone, up to the continent's edge.
3. Draw the neighbours' 12 tiles under the host zone, placed from `ZONES`.
4. When the view centre settles in another zone, make it the host with
   `SetMapZoom(continent, zone)`, then restore the same world position and scale
   so the picture does not move. Use only the documented continent and zone
   indices, never an internal map ID
   (`map.setmapzoom_unverified_internal_id_native_crash`).

Memory: one fixed pool, no object per navigation, cleared on close
(`.claude/rules/map-memory.md`). Calculated worst case, every overlapping zone
drawn, host zone included, 512x512 DXT1 tiles:

| Window width | Eastern Kingdoms | Kalimdor |
|---|---|---|
| 2000 yd | 34 tiles, 5.9 MB | 22 tiles, 3.8 MB |
| 3500 yd | 61 tiles, 10.7 MB | 35 tiles, 6.1 MB |
| 5000 yd | 86 tiles, 15.0 MB | 52 tiles, 9.1 MB |
| 10000 yd | 144 tiles, 25.2 MB | 100 tiles, 17.5 MB |

The pool therefore needs a cap: skip tiles fully hidden by a zone above, and
draw no neighbour when the window is too wide.

Known defects, accepted for this phase:

- Zone rectangles overlap on 38% (Eastern Kingdoms) and 52% (Kalimdor) of the
  covered area. Without masks, the rectangle on top hides the one below, with a
  straight edge and sometimes a doubled name.
- Paint style and coastlines can differ between two zones.

## Phase 2: separate seamless HD pack

- Content: one painted atlas per the terrain grid, 0.48 px per yard, 26x24 pages
  of 512x512, 624 pages, opaque DXT1 with mips.
- Size: about 110 MB installed. Download about 77 MB, estimated from the ratio
  of the `unrealMap_Unexplored` archive.
- The seams are blended offline: each zone owns its territory, and a feathered
  border joins its neighbour. This removes the straight edges of phase 1.
- Generator input: the registered PNG masters of
  `C:\Developement\unrealMap_data\#Maps\zones`, not the shipped BLP files.
- Runtime: page pool like `MapTerrain.lua`, with the same coordinates.
- Up close, the host zone keeps its current HD tiles.

Sharpness: a zone image is 2004 px wide today whatever the zone's real size, and
the atlas has one scale for all. 20 of the 40 zones lose nothing.

| Zone | Width | Today | In the atlas | Kept |
|---|---|---|---|---|
| Redridge (worst) | 2171 yd | 2004 px | 1042 px | 52% |
| Loch Modan | 2758 yd | 2004 px | 1324 px | 66% |
| Elwynn | 3471 yd | 2004 px | 1666 px | 83% |
| Wetlands | 4135 yd | 2004 px | 1985 px | 99% |
| The Barrens | 10133 yd | 2004 px | 4864 px | 100%, no added detail |

First step: blend Elwynn and Westfall offline and judge the seam before
generating both continents.

Wide views need a decision. Showing a whole continent at full resolution would
bind hundreds of pages, so either fade to the existing continent map or add
smaller pages to the pack.

New pack checklist (`release.md`, `map-zone-workflow.md`):

- A fifth launcher listing, optional, with its own version. Proposed name:
  `unrealMap_Seamless`.
- Add its category to `CATEGORY_PACKS` in `unrealMap.lua` and
  `tools/map_geometry.py`.
- `.toc` with `LoadOnDemand: 1` and exactly one of its `.blp` files listed.
- Unique basenames across the addon and all packs.
- Detect the pack and its minimum version before binding. Without it, the map
  falls back to phase 1.
- Declare the atlas in the asset manifest, and update the listing tables in both
  rule files.

## Test before building

1. Does changing the host zone during a pan stutter or flash? Cold zone opens
   measured 58 to 64 ms on the Android emulator with the baked tiles
   (`perf.map_open_cost_scales_with_texture_count`).
2. Does the picture stay still through that change, at several zoom levels?
3. Frame rate while panning with the neighbours drawn, desktop and mobile.
4. Does `UpdateMapHighlight` or a click act on the wrong zone outside the host
   rectangle?

The client cannot take chat commands while the fullscreen map is open: arm any
probe with the map closed.

## Open questions

- Fog of war on: draw no neighbour, or draw them unexplored? The simplest first
  version is seamless only when the fog is removed, the default setting.
- Player arrow: `GetPlayerMapPosition` answers for the viewed map only. When the
  host is not the player's zone, the position must come from the continent view
  or be hidden.
- Quest markers on several zones at once need a change in UnrealQuest, so an
  explicit cross-addon request.
- `MapZoom.lua` is shared with unrealUI: any change to shared behaviour goes to
  `modules/worldmapzoom.lua` in the same task. The HD drawing stays here.
- Capitals, battlegrounds and instances stay outside the seamless map.
