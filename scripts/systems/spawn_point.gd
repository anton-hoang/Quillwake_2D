class_name SpawnPoint
extends Marker2D
## Marks a player entry position inside a room scene.
##
## Automatically registers in RoomManager's `"spawn_points"` group at runtime.

## Unique identifier matched by `RoomManager.change_room(room_path, spawn_id)`.
@export var spawn_id: StringName = &"default"

## Horizontal facing direction applied to the player on spawn (-1 = left, 1 = right).
@export_enum("Left:-1", "Right:1") var facing_direction: int = 1


func _ready() -> void:
	if not is_in_group(RoomManager.SPAWN_POINT_GROUP):
		add_to_group(RoomManager.SPAWN_POINT_GROUP)


## Returns the initial horizontal facing direction (-1 or 1).
func get_facing_direction() -> int:
	return facing_direction
