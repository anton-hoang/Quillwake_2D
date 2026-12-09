class_name BossArena
extends Node2D
## Coordinates a boss fight arena: trigger zone, sealing doors, Camera2D lock,
## persistent victory flag, and restoring normal room bounds after defeat.

@export var boss_flag: StringName = &"boss_rootmother_defeated"
@export var boss_path: NodePath
@export var trigger_zone_path: NodePath
@export var arena_door_paths: Array[NodePath] = []
## Camera2D rectangle locked while the boss encounter is active.
@export var arena_camera_limits: Rect2i = Rect2i(80, 0, 480, 272)
## Optional Boss BGM stream crossfaded in via MusicManager on encounter start.
@export var boss_bgm: AudioStream = null
## If true, fades out normal exploration BGM when entering this boss room (before encounter starts).
@export var silence_ambient_on_enter: bool = true

const DEFAULT_BOSS_BGM_PATH: String = "res://assets/audio/bgm_boss_rootmother.wav"

var _boss: Node = null
var _trigger_zone: Area2D = null
var _doors: Array[ArenaDoor] = []
var _encounter_started: bool = false
var _boss_music_active: bool = false


func _ready() -> void:
	_boss = get_node_or_null(boss_path)
	_trigger_zone = get_node_or_null(trigger_zone_path) as Area2D
	for path: NodePath in arena_door_paths:
		var door: ArenaDoor = get_node_or_null(path) as ArenaDoor
		if door != null:
			_doors.append(door)

	# If already defeated in this save, remove boss and leave arena open.
	if GameState.get_flag(boss_flag):
		if _boss != null:
			_boss.queue_free()
		if _trigger_zone != null:
			_trigger_zone.set_deferred(&"monitoring", false)
		return

	if silence_ambient_on_enter and MusicManager != null:
		MusicManager.stop_music(0.45)

	if _trigger_zone != null:
		_trigger_zone.collision_layer = 0
		_trigger_zone.collision_mask = 2 # Layer 2: player
		_trigger_zone.body_entered.connect(_on_trigger_entered)

	if boss_bgm == null and ResourceLoader.exists(DEFAULT_BOSS_BGM_PATH):
		boss_bgm = load(DEFAULT_BOSS_BGM_PATH) as AudioStream

	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.player_damaged.connect(_on_player_damaged_in_arena)


func _exit_tree() -> void:
	# If the player dies or leaves the arena room mid-fight (or before trigger), cleanly restore exploration BGM.
	if (_boss_music_active or silence_ambient_on_enter) and MusicManager != null:
		_boss_music_active = false
		MusicManager.play_default_music(1.0)


func _on_trigger_entered(body: Node2D) -> void:
	if _encounter_started or not (body is Player):
		return
	if _boss == null or not is_instance_valid(_boss):
		return

	_encounter_started = true
	if _trigger_zone != null:
		_trigger_zone.set_deferred(&"monitoring", false)

	for door: ArenaDoor in _doors:
		door.close_door()

	_lock_camera_to_arena(body as Player)
	if boss_bgm != null and MusicManager != null:
		_boss_music_active = true
		MusicManager.play_boss_music(boss_bgm, null, 0.45)
	if _boss.has_method(&"start_encounter"):
		_boss.call(&"start_encounter")


func _on_boss_defeated(defeated_id: StringName) -> void:
	if _boss != null and is_instance_valid(_boss) and "boss_id" in _boss and defeated_id != _boss.get(&"boss_id"):
		return

	GameState.set_flag(boss_flag, true)
	for door: ArenaDoor in _doors:
		door.open_door()

	if _boss_music_active and MusicManager != null:
		_boss_music_active = false
		MusicManager.play_default_music(1.4)

	_restore_room_camera_limits()


func _lock_camera_to_arena(player: Player) -> void:
	var camera: Camera2D = player.get_camera()
	if camera == null:
		return
	camera.limit_left = arena_camera_limits.position.x
	camera.limit_top = arena_camera_limits.position.y
	camera.limit_right = arena_camera_limits.end.x
	camera.limit_bottom = arena_camera_limits.end.y
	camera.limit_smoothed = true


func _restore_room_camera_limits() -> void:
	var room: Room = get_tree().current_scene as Room
	if room == null:
		return
	var players: Array[Node] = get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP)
	if players.is_empty() or not (players[0] is Player):
		return
	var camera: Camera2D = (players[0] as Player).get_camera()
	if camera != null:
		room.apply_camera_limits(camera)


func _on_player_damaged_in_arena(_amount: int, current_hp: int, _max_hp: int, _source: Vector2) -> void:
	if current_hp > 0 or not _encounter_started:
		return
	_encounter_started = false
	if _boss != null and is_instance_valid(_boss) and _boss.has_method(&"reset_boss"):
		_boss.call(&"reset_boss")
	for door: ArenaDoor in _doors:
		door.open_door()
	if _trigger_zone != null:
		_trigger_zone.set_deferred(&"monitoring", true)
	if _boss_music_active and MusicManager != null:
		_boss_music_active = false
		MusicManager.play_default_music(0.8)
