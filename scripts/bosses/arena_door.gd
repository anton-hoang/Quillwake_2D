class_name ArenaDoor
extends StaticBody2D
## Sliding thorny root gate that seals a boss arena on start and opens on victory.

@export var slide_distance: float = 52.0
@export var slide_duration: float = 0.35
@export var start_closed: bool = false

var _closed_position: Vector2 = Vector2.ZERO
var _open_position: Vector2 = Vector2.ZERO
var _tween: Tween = null

@onready var _collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	collision_layer = 1 # Layer 1: world
	collision_mask = 0
	_closed_position = position
	_open_position = position + Vector2(0.0, -slide_distance)

	if start_closed:
		position = _closed_position
		_collision.disabled = false
	else:
		position = _open_position
		_collision.disabled = true


## Seals the doorway immediately with a downward slam tween.
func close_door() -> void:
	_collision.set_deferred(&"disabled", false)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "position", _closed_position, slide_duration) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)


## Opens the doorway smoothly and disables blocking collision.
func open_door() -> void:
	_collision.set_deferred(&"disabled", true)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "position", _open_position, slide_duration * 1.25) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)
