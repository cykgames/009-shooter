class_name ThemeConfig
extends Resource
## Per-theme visual configuration for campaign rooms (8 themes, 0..7).
##
## A theme tints the whole room (CanvasModulate), recolours lights and the
## background, and supplies a prop set for RoomDecorator. Themes are stored as
## .tres files under res://addons/top_down/resources/themes/theme_<n>.tres
## (created by the theme worker). LevelConfig.theme_id selects the theme.
##
## CONTRACT (theme worker fills the .tres files; LevelRoomBuilder reads them):
##   All fields are optional except theme_name; missing values fall back to
##   the defaults below (which match the current room_0 look).

@export var theme_name: String = "generic"

## CanvasModulate colour applied to the whole room (floor/wall tint).
@export var floor_tint: Color = Color(0.78, 0.76, 0.88)
## Ambient light colour (CanvasModulate on actors/lights).
@export var ambient_color: Color = Color(0.78, 0.76, 0.88)
## Scene background colour (BackgroundColorSetter).
@export var background_color: Color = Color(0.0196, 0.0353, 0.0784)
## Player/prop light colour.
@export var light_color: Color = Color(1.0, 0.96, 0.88)
## Player light energy.
@export var light_energy: float = 0.45
## Prop scenes for RoomDecorator (Sprite2D+Shadow props, no collision).
@export var prop_scenes: Array[PackedScene] = []
## Optional themed floor-detail tileset (null = reuse base floor tileset).
@export var floor_tileset: TileSet = null
## Optional themed wall tileset (null = reuse base wall tileset).
@export var wall_tileset: TileSet = null
## Screen-fog colour + energy (0 energy = no fog).
@export var fog_color: Color = Color(0, 0, 0, 0)
@export var fog_energy: float = 0.0
## Music track name for MusicSetter.
@export var music_track: String = "game"

const THEME_DIR := "res://addons/top_down/resources/themes"
const THEME_COUNT := 9

## Load theme by id (0..THEME_COUNT-1). Falls back to a neutral default
## ThemeConfig (never null) so callers can always apply it.
static func load_theme(theme_id: int) -> ThemeConfig:
	var idx: int = clampi(theme_id, 0, THEME_COUNT - 1)
	var path: String = "%s/theme_%d.tres" % [THEME_DIR, idx]
	if ResourceLoader.exists(path):
		var res: ThemeConfig = load(path)
		if res != null:
			return res
	var fallback := ThemeConfig.new()
	fallback.theme_name = "default"
	return fallback
