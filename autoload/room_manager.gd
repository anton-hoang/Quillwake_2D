extends Node
## Handles room loading/unloading, screen fades, player spawning, Camera2D limits,
## minimap visited-room tracking, and area name banners.
##
## Registered as the `RoomManager` autoload singleton. Rooms expose entry points
## by placing SpawnPoint/Marker2D (or Checkpoint) nodes into `"spawn_points"`.

const DEFAULT_FADE_DURATION: float = 0.25
const FADE_CANVAS_LAYER: int = 100
const SPAWN_POINT_GROUP: StringName = &"spawn_points"
const PLAYER_GROUP: StringName = &"player"
const PLAYER_SCENE_PATH: String = "res://scenes/player/Player.tscn"
const AREA_BANNER_SCENE_PATH: String = "res://scenes/ui/AreaBanner.tscn"
const GAME_UI_SCENE_PATH: String = "res://scenes/ui/GameUI.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/ui/MainMenu.tscn"

## Color used by the full-screen transition fade overlay.
var fade_color: Color = Color(0.03, 0.05, 0.05, 1.0)

## True while a room transition fade/load sequence is actively running.
var is_transitioning: bool = false

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _area_banner: AreaBanner
var _game_ui: GameUI
var _player_scene: PackedScene
var _last_area_key: String = ""


func _ready() -> void:
	# Keep transitions responsive even if gameplay is temporarily paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_fade_overlay()
	_build_area_banner()
	_build_game_ui()
	_preload_player_scene()
	EventBus.return_to_main_menu_requested.connect(_on_return_to_main_menu_requested)
	# Ensure the initial scene spawns/places the player after the scene tree settles.
	call_deferred("_initialize_starting_room")


## Unloads the current room, loads `room_path` with a fade overlay, spawns the
## player at `spawn_point_id`, updates Camera2D limits, records minimap data,
## and shows the AreaBanner if entering a new area.
func change_room(
	room_path: String,
	spawn_point_id: StringName = GameState.DEFAULT_SPAWN_ID,
	fade_duration: float = DEFAULT_FADE_DURATION
) -> void:
	if is_transitioning:
		return

	if not ResourceLoader.exists(room_path):
		push_error("RoomManager: Room scene does not exist at '%s'." % room_path)
		return

	is_transitioning = true
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_set_player_control_enabled(false)

	await _fade_to(1.0, fade_duration)

	var previous_scene: Node = get_tree().current_scene
	var change_err: Error = get_tree().change_scene_to_file(room_path)
	if change_err != OK:
		push_error("RoomManager: Failed to change scene to '%s' (error %d)." % [
			room_path,
			change_err,
		])
		await _fade_to(0.0, fade_duration)
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_player_control_enabled(true)
		is_transitioning = false
		return

	# `change_scene_to_file()` completes deferred; wait until the new room is active.
	while get_tree().current_scene == previous_scene or get_tree().current_scene == null:
		await get_tree().process_frame

	var new_scene: Node = get_tree().current_scene
	var player: Node2D = _spawn_player_at(spawn_point_id)
	_apply_room_setup(new_scene, player, room_path)
	if _game_ui != null:
		_game_ui.set_gameplay_active(true)

	GameState.current_room = room_path
	GameState.current_spawn_id = spawn_point_id
	EventBus.room_entered.emit(room_path, spawn_point_id)

	await _fade_to(0.0, fade_duration)

	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_player_control_enabled(true)
	is_transitioning = false

	_maybe_show_area_banner(new_scene)


## Restores full HP, restores minimum energy floor, and transitions back to the active checkpoint.
func respawn_at_checkpoint(fade_duration: float = 0.45) -> void:
	GameState.current_hp = GameState.max_hp
	GameState.current_hp_exact = float(GameState.max_hp)
	GameState.energy = maxf(GameState.energy, GameState.DEFAULT_STARTING_ENERGY)
	EventBus.player_health_changed.emit(GameState.current_hp, GameState.max_hp)
	EventBus.player_energy_changed.emit(GameState.energy, GameState.max_energy)
	await change_room(GameState.checkpoint_room, GameState.checkpoint_spawn_id, fade_duration)


## Transitions to whichever room and spawn point are currently stored in GameState
## (typically called immediately after `SaveManager.load_game(slot)`).
func load_from_game_state(fade_duration: float = DEFAULT_FADE_DURATION) -> void:
	_last_area_key = ""
	await change_room(GameState.current_room, GameState.current_spawn_id, fade_duration)


## Fades smoothly back to the Main Menu and disables in-game HUD/Pause UI.
func go_to_main_menu(fade_duration: float = DEFAULT_FADE_DURATION) -> void:
	if is_transitioning or not ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		return

	is_transitioning = true
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_set_player_control_enabled(false)

	await _fade_to(1.0, fade_duration)

	if _game_ui != null:
		_game_ui.set_gameplay_active(false)
	_last_area_key = ""

	var previous_scene: Node = get_tree().current_scene
	var err: Error = get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	if err == OK:
		while get_tree().current_scene == previous_scene or get_tree().current_scene == null:
			await get_tree().process_frame

	await _fade_to(0.0, fade_duration)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	is_transitioning = false


func _on_return_to_main_menu_requested() -> void:
	go_to_main_menu()


## Creates the programmatic CanvasLayer + ColorRect used for screen fades.
func _build_fade_overlay() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "FadeOverlayLayer"
	_fade_layer.layer = FADE_CANVAS_LAYER
	add_child(_fade_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(fade_color.r, fade_color.g, fade_color.b, 0.0)
	_fade_layer.add_child(_fade_rect)


## Instantiates the AreaBanner overlay scene if present.
func _build_area_banner() -> void:
	if not ResourceLoader.exists(AREA_BANNER_SCENE_PATH):
		return
	var packed: Resource = ResourceLoader.load(AREA_BANNER_SCENE_PATH)
	if packed is PackedScene:
		var instance: Node = (packed as PackedScene).instantiate()
		if instance is AreaBanner:
			_area_banner = instance as AreaBanner
			add_child(_area_banner)


## Instantiates the persistent GameUI layer (HUD, ItemPopup, BossHealthBar, PauseMenu).
func _build_game_ui() -> void:
	if not ResourceLoader.exists(GAME_UI_SCENE_PATH):
		return
	var packed: Resource = ResourceLoader.load(GAME_UI_SCENE_PATH)
	if packed is PackedScene:
		var instance: Node = (packed as PackedScene).instantiate()
		if instance is GameUI:
			_game_ui = instance as GameUI
			add_child(_game_ui)
			_game_ui.set_gameplay_active(false)


## Loads the player PackedScene if present on disk.
func _preload_player_scene() -> void:
	if ResourceLoader.exists(PLAYER_SCENE_PATH):
		var loaded: Resource = ResourceLoader.load(PLAYER_SCENE_PATH)
		if loaded is PackedScene:
			_player_scene = loaded as PackedScene


## Initializes whichever room scene is loaded directly on startup or editor F6.
func _initialize_starting_room() -> void:
	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return

	var spawn_nodes: Array[Node] = get_tree().get_nodes_in_group(SPAWN_POINT_GROUP)
	if spawn_nodes.is_empty():
		if _game_ui != null:
			_game_ui.set_gameplay_active(false)
		return

	var scene_path: String = current_scene.scene_file_path
	if not scene_path.is_empty():
		GameState.current_room = scene_path
		if GameState.checkpoint_room.is_empty():
			GameState.checkpoint_room = scene_path

	var player: Node2D = _spawn_player_at(GameState.current_spawn_id)
	_apply_room_setup(current_scene, player, GameState.current_room)
	if _game_ui != null:
		_game_ui.set_gameplay_active(true)
	EventBus.room_entered.emit(GameState.current_room, GameState.current_spawn_id)
	_maybe_show_area_banner(current_scene)


## Applies Camera2D limits and records the room in GameState minimap exploration data.
func _apply_room_setup(scene_node: Node, player: Node2D, room_path: String) -> void:
	if scene_node is Room:
		var room: Room = scene_node as Room
		var camera: Camera2D = _resolve_player_camera(player)
		if camera != null:
			room.apply_camera_limits(camera)

		GameState.mark_room_visited(
			room.get_room_identifier(),
			room_path,
			room.area_name,
			room.subarea_name,
			room.minimap_coords
		)
	elif not room_path.is_empty():
		GameState.mark_room_visited(room_path, room_path)


## Displays the centered AreaBanner if this room belongs to a new named area.
func _maybe_show_area_banner(scene_node: Node) -> void:
	if _area_banner == null or not (scene_node is Room):
		return

	var room: Room = scene_node as Room
	var area_key: String = room.get_area_key()
	if area_key == "|" or area_key == _last_area_key:
		return

	_last_area_key = area_key
	_area_banner.show_area(room.area_name, room.subarea_name)


func _resolve_player_camera(player: Node2D) -> Camera2D:
	if player == null:
		return null
	if player.has_method("get_camera"):
		return player.call("get_camera") as Camera2D
	return player.get_node_or_null("Camera2D") as Camera2D


## Finds or instantiates the player and moves them to the matching spawn point.
func _spawn_player_at(spawn_point_id: StringName) -> Node2D:
	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return null

	var spawn_marker: Node2D = _find_spawn_point(spawn_point_id)
	var player: Node2D = _get_or_create_player(current_scene)
	if player == null:
		return null

	if spawn_marker != null:
		player.global_position = spawn_marker.global_position
		if spawn_marker.has_method("get_facing_direction") and player.has_method("set_facing_direction"):
			var facing: int = int(spawn_marker.call("get_facing_direction"))
			player.call("set_facing_direction", facing)
	else:
		push_warning("RoomManager: No spawn point '%s' found in '%s'; using origin." % [
			String(spawn_point_id),
			current_scene.name,
		])
		player.global_position = Vector2.ZERO

	return player


## Searches `"spawn_points"` group nodes for a matching `spawn_id` or node name.
func _find_spawn_point(spawn_point_id: StringName) -> Node2D:
	var candidates: Array[Node] = get_tree().get_nodes_in_group(SPAWN_POINT_GROUP)
	var fallback_marker: Node2D = null

	for candidate: Node in candidates:
		if not (candidate is Node2D):
			continue
		var marker: Node2D = candidate as Node2D
		if fallback_marker == null:
			fallback_marker = marker

		# Support SpawnPoint/Checkpoint scripts with `spawn_id`, or plain Marker2D names.
		if "spawn_id" in marker:
			if StringName(marker.get("spawn_id")) == spawn_point_id:
				return marker
		if marker.name == spawn_point_id:
			return marker

	return fallback_marker


## Returns the existing player in the current scene, or instantiates PLAYER_SCENE_PATH.
func _get_or_create_player(current_scene: Node) -> Node2D:
	var existing_players: Array[Node] = get_tree().get_nodes_in_group(PLAYER_GROUP)
	for node: Node in existing_players:
		if node is Node2D:
			return node as Node2D

	if _player_scene == null:
		_preload_player_scene()
	if _player_scene == null:
		push_warning("RoomManager: Player scene not found at '%s'." % PLAYER_SCENE_PATH)
		return null

	var player_instance: Node = _player_scene.instantiate()
	if not (player_instance is Node2D):
		push_error("RoomManager: Root node of '%s' must inherit Node2D." % PLAYER_SCENE_PATH)
		player_instance.queue_free()
		return null

	current_scene.add_child(player_instance)
	return player_instance as Node2D


## Toggles player physics/input handling during fade transitions.
func _set_player_control_enabled(enabled: bool) -> void:
	for node: Node in get_tree().get_nodes_in_group(PLAYER_GROUP):
		if node.has_method("set_input_enabled"):
			node.call("set_input_enabled", enabled)
		else:
			node.set_physics_process(enabled)


## Tweens the fade ColorRect alpha smoothly to `target_alpha`.
func _fade_to(target_alpha: float, duration: float) -> void:
	var target_color: Color = Color(fade_color.r, fade_color.g, fade_color.b, clampf(target_alpha, 0.0, 1.0))
	if duration <= 0.0:
		_fade_rect.color = target_color
		return

	var tween: Tween = create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_fade_rect, "color:a", target_color.a, duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)
	await tween.finished
