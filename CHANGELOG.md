# Changelog

Player-visible unrealMap changes, newest first. Keep every bullet short, clear and focused on what changes for the player.

## [Unreleased]

## [1.2.0] - 2026-12-28

### Added

- World map: Simplified Chinese place names with the new optional `unrealMap_World_zhCN` data pack.
- A window tells you to update when a guild or group member has a newer unrealMap.
- Settings: without unrealUI, one window like its own now lists all your Unreal addons.

#### Mobile

- World map: pinch to zoom in and out. An on-map hint shows the gesture.

### Changed

- The like reminder and the missing data pack notice are easier to read, and liking opens Unreal Map's page.
- Like reminders: only one Unreal addon asks per login, each in turn.
- Like reminder: a close button at the top right, to decide later.

#### Desktop

- World map: the "Zoom" hint sits at the left of the header, no longer over the buttons.

#### Mobile

- World map: the Layers menu groups its options by addon, with each addon's icon.

### Fixed

- World map: with fog kept, Ironforge, Stormwind or Thunder Bluff could vanish from their zone's map.

#### Desktop

- World map: opening it with the right button held zoomed out on release.
- Minimap button: after a /reload, it could go back to its first place.

#### Mobile

- World map: the back arrow sometimes failed to leave the displayed map.

## [1.1.7] - 2026-12-15

### Added

- Dungeon maps: a chat tip names the command when a dungeon is not recognised.

### Fixed

- Dungeon maps: some dungeons, like Scarlet Monastery's Library, opened no map.
- Dungeon maps: dungeons were not recognised on French, German, Spanish, Korean or Taiwanese clients.
- Dungeon maps: Russian names written with other capital letters were not recognised.
- Raid maps: Blackwing Lair opened no map when entered from Upper Blackrock Spire.
- Chat: /umap dungeon and /umap raid accepted only one-word names.

## [1.1.6] - 2026-12-14

### Added

#### Mobile

- World map: controller panning, zoom, zone selection and player centering with UnrealUI.

### Fixed

- Dungeon maps: since the latest game update, the map no longer opened inside dungeons and raids.
- Dungeon maps: the player arrow sat at a wrong spot; it is now hidden there.

## [1.1.5] - 2026-12-11

### Changed

- World map: less work each frame while open, for a steadier frame rate.

### Fixed

#### Mobile

- World map: the top of the map was hidden under the header before you zoomed in.

## [1.1.4] - 2026-12-07

### Fixed

- Dungeon maps: in Chinese and Russian, Ragefire Chasm did not show its HD map when entered from Orgrimmar.
- Dungeon maps: chat messages showed dungeon and raid names in English instead of your game's language.

#### Mobile

- World map: in Chinese and Russian, tapping some zones on a continent map did not open them.

## [1.1.3] - 2026-12-06

### Changed

- Data packs: a pack disabled in the addon list is no longer used, and the settings page shows it as Disabled.
- World map: on mobile, opening a zone for the first time is now about 3 times smoother when the fog of war is removed.
- Data packs: World and Unexplored take about 220 MB less disk space; World is a larger download.

### Fixed

- World map: on mobile, Badlands opened from the zone list kept showing the continent map instead of the zone.

## [1.1.2] - 2026-11-30

### Fixed

- World map: on mobile, the zone list was cut off at the right edge of narrow screens.

## [1.1.1] - 2026-11-30

### Added

- World map: on mobile with unrealQuest, the layers button opens a menu to show or hide its quest markers and map filters.

### Changed

- Settings: without Unreal UI, new design with General and Packs tabs and a language list; full screen on mobile.
- World map: smoother and lighter on performance while it is open.
- Minimap: drag the settings button to move it around the minimap; its spot is remembered.

### Fixed

- World map: on mobile, the movement stick stopped working after closing the map.
- World map: on mobile, a zoomed map could only be dragged from some parts of the screen.

## [1.1.0] - 2026-11-28

### Added

- World map: new full-screen layout on the mobile client, with big round buttons; zooming in fills the whole screen.
- World map: tap the continent > zone bar on the mobile client to pick any continent and zone.
- World map: on mobile, the locate button opens your zone and centres the map on you.

### Changed

- World map: continent and zone lists open on the Modern WoW dropdown menu.
- World map: on mobile, + and - need a third as many taps to zoom in or out; hold them to keep zooming.
- World map: on mobile, a quick swipe keeps the map gliding, as on PC.
- World map: no zone hover highlight on the mobile client.
- Options: much shorter descriptions.
- Options: bigger checkboxes and flags, and a top close button, on the mobile client.
- Options: new metal window frame, checkboxes and red Close buttons.
- Minimap: without Unreal UI, the settings button is a round logo on the map's edge.

## [1.0.0] - 2026-11-27

### Added

- World map: minimize it to a small window you can move and resize while you keep playing.
- World map: smooth zoom with + and - or the mouse wheel, with a "Zoom" hint; drag and fling to look around the zone, which stays centred.
- World map: zoom in on a zone to fade smoothly into its real 3D terrain, up to 14x.
- World map: every classic zone now has the themed unexplored look, not just five.
- Settings: the Packs page shows the installed version of each data pack.
- Data packs: update unrealMap_World to 1.1.0 for the terrain view.
- Data packs: update unrealMap_Unexplored to 1.0.0 for the new unexplored zones.

### Changed

- World map: with Unreal UI installed, its zone names and cursor coordinates stay on the map.
- Support popup: answer "I already liked it" to stop it, or "OK, I will add a like".
- Support popup: shown side by side with other Unreal addons' popups instead of on top.
- Support popup: clearer wording.
