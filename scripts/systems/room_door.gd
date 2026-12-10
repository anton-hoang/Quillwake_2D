class_name RoomDoor
extends Area2D
## Doorway Area2D that transitions the player into a connected room via RoomManager.
## Set `require_interact = true` for mid-room side passages so walking past them
## does not accidentally warp the player.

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
## If true, the player must press `interact` ([E]) while overlapping to enter.
@export var require_interact: bool = false
## Prompt text displayed above the doorway when `require_interact` is true.
@export var interact_prompt: String = "[E] Enter"

var _player_in_range: Player = null
var _prompt_label: Label = null


func _ready() -> void:
	# Layer 7 (interactable = 64), Mask Layer 2 (player = 2).
	collision_layer = 64
	collision_mask = 2
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if require_interact:
		_build_prompt_label()


func _process(_delta: float) -> void:
	if not require_interact or _player_in_range == null:
		return
	if Input.is_action_just_pressed(&"interact"):
		_trigger_transition()


## Returns the horizontal facing direction associated with entering through this door.
func get_exit_facing() -> int:
	if direction == Direction.LEFT:
		return -1
	if direction == Direction.RIGHT:
		return 1
	return 0


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group(RoomManager.PLAYER_GROUP):
		return
	if body is Player and (body as Player).current_state == Player.State.DEAD:
		return
	if require_interact:
		_player_in_range = body as Player
		if _prompt_label != null:
			_prompt_label.visible = true
		return
	_trigger_transition()


func _on_body_exited(body: Node2D) -> void:
	if body == _player_in_range:
		_player_in_range = null
		if _prompt_label != null:
			_prompt_label.visible = false


func _trigger_transition() -> void:
	if RoomManager.is_transitioning:
		return
	if _player_in_range != null and _player_in_range.current_state == Player.State.DEAD:
		return
	if target_room_path.is_empty():
		push_warning("RoomDoor '%s': target_room_path is not assigned." % name)
		return
	RoomManager.call_deferred(&"change_room", target_room_path, target_spawn_id, fade_duration)


func _build_prompt_label() -> void:
	_prompt_label = Label.new()
	_prompt_label.name = "InteractPrompt"
	_prompt_label.text = interact_prompt
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override(&"font_size", 8)
	_prompt_label.add_theme_color_override(&"font_color", Color(0.98, 0.94, 0.72, 1.0))
	_prompt_label.add_theme_color_override(&"font_shadow_color", Color(0.02, 0.04, 0.04, 0.95))
	_prompt_label.add_theme_constant_override(&"shadow_offset_x", 1)
	_prompt_label.add_theme_constant_override(&"shadow_offset_y", 1)
	_prompt_label.position = Vector2(-56.0, -40.0)
	_prompt_label.size = Vector2(112.0, 14.0)
	_prompt_label.visible = false
	_prompt_label.z_index = 20
	add_child(_prompt_label)
