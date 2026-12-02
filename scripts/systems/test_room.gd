extends Node2D
## Configures checkpoint and camera bounds for the Mosswake player test room.

@export var room_bounds: Rect2i = Rect2i(0, 0, 768, 320)


func _ready() -> void:
	# Point checkpoint respawn back to this test room when testing death.
	if not scene_file_path.is_empty():
		GameState.checkpoint_room = scene_file_path
		GameState.checkpoint_spawn_id = &"default"

	EventBus.room_entered.connect(_on_room_entered)
	call_deferred("_configure_player_camera")


func _on_room_entered(_room_path: String, _spawn_id: StringName) -> void:
	call_deferred("_configure_player_camera")


func _configure_player_camera() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP)
	if players.is_empty():
		return
	var player: Player = players[0] as Player
	if player == null:
		return
	var camera: Camera2D = player.get_camera()
	if camera == null:
		return

	camera.limit_left = room_bounds.position.x
	camera.limit_top = room_bounds.position.y
	camera.limit_right = room_bounds.end.x
	camera.limit_bottom = room_bounds.end.y
	camera.limit_smoothed = true
