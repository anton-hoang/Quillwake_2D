class_name RoomDoor
extends Area2D
## Doorway Area2D that transitions the player into a connected room via RoomManager.

## Cardinal exit direction of this doorway (used for entry facing & visual hints).
enum Direction {
	LEFT,
	RIGHT,
	UP,
	DOWN,
}

## Destination room scene path to load when the player enters this doorway.
@export_file("*.tscn") var target_room_path: String = ""
## SpawnPoint ID inside `target_room_path` where the player will appear.
@export var target_spawn_id: StringName = &"default"
## Exit direction of this door (LEFT, RIGHT, UP, DOWN).
@export var direction: Direction = Direction.RIGHT
## Fade transition duration in seconds.
@export var fade_duration: float = RoomManager.DEFAULT_FADE_DURATION


func _ready() -> void:
	# Layer 7 (interactable = 64), Mask Layer 2 (player = 2).
	collision_layer = 64
	collision_mask = 2
	body_entered.connect(_on_body_entered)


## Returns the horizontal facing direction associated with entering through this door.
func get_exit_facing() -> int:
	if direction == Direction.LEFT:
		return -1
	if direction == Direction.RIGHT:
		return 1
	return 0


func _on_body_entered(body: Node2D) -> void:
	if RoomManager.is_transitioning:
		return
	if not body.is_in_group(RoomManager.PLAYER_GROUP):
		return
	if body is Player and (body as Player).current_state == Player.State.DEAD:
		return
	if target_room_path.is_empty():
		push_warning("RoomDoor '%s': target_room_path is not assigned." % name)
		return

	RoomManager.call_deferred(&"change_room", target_room_path, target_spawn_id, fade_duration)
