class_name CraneYardArena
extends "res://scripts/systems/room.gd"
## Dynamic Boss #2 Arena ("CraneYardArena.tscn") for The Gantry Warden.
##
## Manages entrance/exit ArenaDoors (both close on boss_started and open on
## boss_defeated), Phase 2 crumbling platforms + red-amber flicker + denser steam,
## Phase 3 collapsing center pit + creeping wall roots + dim_amber_red RoomMood,
## and an exported debug helper `apply_arena_phase(phase)` for instant testing.

const DEFAULT_BOSS_BGM: String = "res://assets/audio/bgm_cinder_warden_p3.mp3"

@export_group("Arena References")
@export var boss_path: NodePath = NodePath("Props/BossArena/GantryWarden")
@export var safe_tile_left: Vector2 = Vector2(272.0, 214.0)
@export var safe_tile_right: Vector2 = Vector2(448.0, 214.0)
@export var pit_damage: int = 1
@export var arena_camera_zoom: Vector2 = Vector2(0.9, 0.9)
@export var boss_bgm: AudioStream = null
@export var boss_bgm_layer: AudioStream = null

@export_group("Debug State Preview")
@export_range(1, 3, 1) var debug_preview_phase: int = 1
@export var debug_apply_on_ready: bool = false

var current_arena_phase: int = 1
var _pit_cooldown: float = 0.0
var _zoom_tween: Tween = null

@onready var _boss: Node = get_node_or_null(boss_path)
@onready var _west_door: ArenaDoor = $Props/BossArena/WestArenaDoor
@onready var _east_door: ArenaDoor = $Props/BossArena/EastArenaDoor
@onready var _wood_platforms: Array = [
	$Props/RottingWoodPlatform1 as CrumblingPlatform,
	$Props/RottingWoodPlatform2 as CrumblingPlatform,
]
@onready var _overhead_lights: Array = [
	$Props/OverheadLightLeft/LightFlicker as LightFlicker,
	$Props/OverheadLightCenter/LightFlicker as LightFlicker,
	$Props/OverheadLightRight/LightFlicker as LightFlicker,
]
@onready var _vent_particles: Array = [
	$Props/FloorVent1/SteamEmitter as CPUParticles2D,
	$Props/FloorVent2/SteamEmitter as CPUParticles2D,
	$Props/FloorVent3/SteamEmitter as CPUParticles2D,
]
@onready var _center_floor_shape: CollisionShape2D = $Props/Geometry/CenterFloorShape
@onready var _center_floor_visual: Node2D = $Props/Geometry/CenterFloorVisual
@onready var _center_pit_area: Area2D = $Props/CenterPitHazard
@onready var _wall_roots_left: Node2D = $Props/WallRootsLeft
@onready var _wall_roots_right: Node2D = $Props/WallRootsRight


func _ready() -> void:
	super._ready()

	if _center_pit_area != null:
		_center_pit_area.collision_layer = 0
		_center_pit_area.collision_mask = 2
		_center_pit_area.body_entered.connect(_on_center_pit_body_entered)

	if _boss != null:
		_boss.phase_changed.connect(_on_boss_phase_changed)
		_boss.intro_lamp_ignited.connect(_on_intro_lamp_ignited)

	if boss_bgm == null and ResourceLoader.exists(DEFAULT_BOSS_BGM):
		boss_bgm = load(DEFAULT_BOSS_BGM) as AudioStream

	EventBus.boss_started.connect(_on_boss_started)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.player_damaged.connect(_on_player_damaged)

	if debug_apply_on_ready:
		apply_arena_phase(debug_preview_phase)
	else:
		apply_arena_phase(1)

	call_deferred("_tween_camera_zoom", arena_camera_zoom, 0.45)


func _exit_tree() -> void:
	_tween_camera_zoom(Vector2.ONE, 0.2)


func _process(delta: float) -> void:
	if _pit_cooldown > 0.0:
		_pit_cooldown = maxf(_pit_cooldown - delta, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_F5:
		apply_arena_phase(1)
	elif key_event.keycode == KEY_F6:
		apply_arena_phase(2)
	elif key_event.keycode == KEY_F7:
		apply_arena_phase(3)


## Exported debug function to test or force any arena state (Phase 1, 2, or 3).
func apply_arena_phase(phase: int) -> void:
	var target_phase: int = clampi(phase, 1, 3)
	current_arena_phase = target_phase

	# Reset / configure baseline for Phase 1
	var enable_crumble: bool = target_phase >= 2
	for plat: CrumblingPlatform in _wood_platforms:
		if plat != null:
			plat.set_crumbling_enabled(enable_crumble)

	for light: LightFlicker in _overhead_lights:
		if light == null:
			continue
		if target_phase >= 2:
			light.color = Color(1.0, 0.34, 0.16, 1.0)
			light.base_energy = 0.92
			light.flicker_amplitude = 0.24
			light.flicker_speed = 7.0
		else:
			light.color = Color(1.0, 0.85, 0.56, 1.0)
			light.base_energy = 0.84
			light.flicker_amplitude = 0.08
			light.flicker_speed = 2.8

	for emitter: CPUParticles2D in _vent_particles:
		if emitter != null:
			emitter.amount = 20 if target_phase >= 2 else 6
			emitter.speed_scale = 1.35 if target_phase >= 2 else 0.85
			emitter.emitting = true

	# Center floor collapse & pit hazard (Phase 3)
	var center_collapsed: bool = target_phase >= 3
	if _center_floor_shape != null:
		_center_floor_shape.set_deferred(&"disabled", center_collapsed)
	if _center_pit_area != null:
		_center_pit_area.set_deferred(&"monitoring", center_collapsed)
	if _center_floor_visual != null:
		if center_collapsed:
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(_center_floor_visual, "position:y", 24.0, 0.32)
			tw.tween_property(_center_floor_visual, "modulate:a", 0.0, 0.32)
		else:
			_center_floor_visual.position.y = 0.0
			_center_floor_visual.modulate.a = 1.0

	# Creeping wall roots (Phase 3)
	_set_wall_roots_active(center_collapsed)

	# RoomMood switch (Phase 1-2: cold industrial Iron Scaffold; Phase 3: molten forge dim_amber_red)
	if target_phase >= 3:
		mood = RoomMood.PRESET_DIM_AMBER_RED
		use_custom_ambient = false
	else:
		mood = RoomMood.PRESET_GLOW_DARK
		use_custom_ambient = true
		ambient_color = Color(0.74, 0.84, 0.92, 1.0)
	RoomMood.apply_to_room(self)


func _set_wall_roots_active(active: bool) -> void:
	for roots: Node2D in [_wall_roots_left, _wall_roots_right]:
		if roots == null:
			continue
		if active:
			roots.visible = true
			var tw := create_tween()
			tw.tween_property(roots, "scale:y", 1.0, 0.75).from(0.05).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		else:
			roots.visible = false
			roots.scale.y = 0.05


func _on_boss_phase_changed(new_phase: int) -> void:
	apply_arena_phase(new_phase)
	if MusicManager != null:
		MusicManager.set_boss_intensity(new_phase)


func _on_intro_lamp_ignited() -> void:
	_tween_camera_zoom(Vector2(1.06, 1.06), 0.22)
	var tw := create_tween()
	tw.tween_interval(0.45)
	tw.tween_callback(func() -> void:
		_tween_camera_zoom(arena_camera_zoom, 0.35)
	)


func _on_boss_started(boss_id: StringName, _boss_name: String, _max_hp: int) -> void:
	if boss_id != &"gantry_warden":
		return
	if _west_door != null:
		_west_door.close_door()
	if _east_door != null:
		_east_door.close_door()
	if MusicManager != null and boss_bgm != null:
		MusicManager.play_boss_music(boss_bgm, boss_bgm_layer, 0.85)
		MusicManager.set_boss_intensity(1)
	_tween_camera_zoom(arena_camera_zoom, 0.35)


func _on_boss_defeated(boss_id: StringName) -> void:
	if boss_id != &"gantry_warden":
		return
	if _west_door != null:
		_west_door.open_door()
	if _east_door != null:
		_east_door.open_door()
	if MusicManager != null:
		MusicManager.play_default_music(1.4)
	_tween_camera_zoom(Vector2.ONE, 0.6)


func _on_player_damaged(_amount: int, current_hp: int, _max_hp: int, _source: Vector2) -> void:
	if current_hp <= 0:
		apply_arena_phase(1)


func _on_center_pit_body_entered(body: Node2D) -> void:
	if _pit_cooldown > 0.0 or not (body is Player):
		return
	_pit_cooldown = 0.55
	var player: Player = body as Player
	if player.has_method("take_damage"):
		player.take_damage(pit_damage, _center_pit_area.global_position)
	# Respawn player on the nearest safe tile
	var dist_left: float = absf(player.global_position.x - safe_tile_left.x)
	var dist_right: float = absf(player.global_position.x - safe_tile_right.x)
	player.global_position = safe_tile_left if dist_left <= dist_right else safe_tile_right
	player.velocity = Vector2.ZERO


func _tween_camera_zoom(target_zoom: Vector2, duration: float) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var player: Player = tree.get_first_node_in_group(RoomManager.PLAYER_GROUP) as Player
	if player == null or not is_instance_valid(player):
		return
	var cam: Camera2D = player.get_camera()
	if cam == null:
		return
	if _zoom_tween != null and _zoom_tween.is_valid():
		_zoom_tween.kill()
	if duration <= 0.01:
		cam.zoom = target_zoom
		return
	_zoom_tween = create_tween()
	_zoom_tween.tween_property(cam, "zoom", target_zoom, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
