class_name Room
extends Node2D
## Base class for all Metroidvania room scenes in Mosswake.
##
## Provides TileMapLayer containers (`GroundLayer`, `DecorationLayer`), exported
## camera bounds (`camera_limits`), area banner metadata, minimap coordinates,
## and mood-driven atmosphere (`AtmosphereRig`).

@export_group("Room Identity")
## Unique identifier stored in `GameState.visited_rooms` (falls back to scene path if empty).
@export var room_id: StringName = &""
## Top-level region title displayed on the area banner (e.g., "THE WAKE").
@export var area_name: String = "THE WAKE"
## Sub-area title displayed below `area_name` on the area banner (e.g., "MOSSWAKE YARDS").
@export var subarea_name: String = "MOSSWAKE YARDS"
## Grid coordinate on the future world minimap.
@export var minimap_coords: Vector2i = Vector2i.ZERO

@export_group("Camera")
## Bounding rectangle (in world pixels) applied to the player's Camera2D upon entering.
@export var camera_limits: Rect2i = Rect2i(0, 0, 480, 270)

@export_group("Atmosphere")
## Mood preset controlling parallax grading, fog, particles, ambient tint, and glow.
@export_enum("warm_fog", "glow_dark", "dim_amber_red", "custom") var mood: String = "warm_fog"
## When true (or when mood == "custom"), `ambient_color` overrides the mood's default CanvasModulate tint.
@export var use_custom_ambient: bool = false
## Per-room ambient color applied to CanvasModulate.
@export var ambient_color: Color = Color(0.84, 0.86, 0.68, 1.0)
## Enables WorldEnvironment 2D glow and optional vignette post-processing.
@export var enable_post_process: bool = true
## Enables the subtle radial screen-edge vignette (requires `enable_post_process`).
@export var enable_vignette: bool = true
## Maximum simultaneous shadow-casting PointLight2D nodes allowed in this room.
@export_range(0, 6, 1) var max_shadow_casting_lights: int = 3
## Optional per-room PostFX grading override (uses global `PostFXSettings.tres` when null).
@export var post_fx_override: PostFXSettings = null

@export_group("Light Shafts")
## Applies the room's exported shaft color/angle/density to all LightShafts in warm_fog rooms.
@export var override_light_shafts: bool = true
## Sunbeam tint for this room's LightShaft ColorRects.
@export var light_shaft_color: Color = Color(0.96, 0.94, 0.64, 1.0)
## Sunbeam diagonal angle in degrees.
@export_range(-60.0, 60.0, 0.5) var light_shaft_angle: float = 18.0
## Sunbeam density / opacity.
@export_range(0.0, 1.0, 0.01) var light_shaft_density: float = 0.22

@onready var ground_layer: TileMapLayer = $GroundLayer
@onready var decoration_layer: TileMapLayer = $DecorationLayer
@onready var spawns_container: Node2D = $Spawns
@onready var doors_container: Node2D = $Doors
@onready var props_container: Node2D = $Props
@onready var atmosphere_rig: AtmosphereRig = $AtmosphereRig


func _ready() -> void:
	RoomMood.apply_to_room(self)
	if atmosphere_rig != null:
		call_deferred("_enforce_light_budget")
	_apply_room_light_shafts()


## Returns the stable room key used in GameState's visited_rooms dictionary.
func get_room_identifier() -> String:
	if not String(room_id).is_empty():
		return String(room_id)
	if not scene_file_path.is_empty():
		return scene_file_path
	return String(name)


## Returns a normalized key identifying this room's named area/subarea pair.
func get_area_key() -> String:
	return "%s|%s" % [area_name.strip_edges().to_upper(), subarea_name.strip_edges().to_upper()]


## Applies `camera_limits` to the player's Camera2D and snaps cleanly to integer pixels.
func apply_camera_limits(camera: Camera2D) -> void:
	if camera == null:
		return
	camera.limit_left = camera_limits.position.x
	camera.limit_top = camera_limits.position.y
	camera.limit_right = camera_limits.end.x
	camera.limit_bottom = camera_limits.end.y
	camera.limit_smoothed = false
	if camera is PixelSnapCamera:
		(camera as PixelSnapCamera).snap_to_target()
	else:
		camera.reset_smoothing()


func _enforce_light_budget() -> void:
	if atmosphere_rig != null:
		atmosphere_rig.enforce_shadow_light_budget(self, max_shadow_casting_lights)


func _apply_room_light_shafts() -> void:
	if not override_light_shafts or (mood != AtmosphereRig.MOOD_WARM_FOG and mood != RoomMood.PRESET_DIM_AMBER_RED):
		return
	if props_container == null:
		return
	for child: Node in props_container.get_children():
		if child is LightShaft:
			(child as LightShaft).apply_settings(
				light_shaft_color,
				light_shaft_angle,
				light_shaft_density
			)
