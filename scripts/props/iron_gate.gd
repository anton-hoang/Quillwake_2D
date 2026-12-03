class_name IronGate
extends StaticBody2D
## Rusted iron portcullis gate that slides open or closed when its linked `gate_flag` toggles.

@export var gate_flag: StringName = &"foundry_gate_opened"
@export var lift_height: float = 44.0
@export var lift_duration: float = 0.55

var _opened: bool = false
var _closed_pos: Vector2 = Vector2.ZERO
var _gate_tween: Tween = null

@onready var _collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	collision_layer = 1 # Layer 1: world
	collision_mask = 0
	_closed_pos = position
	EventBus.flag_changed.connect(_on_flag_changed)

	if not String(gate_flag).is_empty() and GameState.get_flag(gate_flag):
		_opened = true
		position = _closed_pos + Vector2(0.0, -lift_height)
		if _collision != null:
			_collision.set_deferred(&"disabled", true)


func _on_flag_changed(flag_name: StringName, value: bool) -> void:
	if flag_name != gate_flag or value == _opened:
		return
	_set_gate_opened(value)


func _set_gate_opened(open_now: bool) -> void:
	_opened = open_now
	if _collision != null:
		_collision.set_deferred(&"disabled", open_now)

	if _gate_tween != null and _gate_tween.is_valid():
		_gate_tween.kill()

	var target_y: float = _closed_pos.y - lift_height if open_now else _closed_pos.y
	Juice.screen_shake(2.0, 0.22)
	_gate_tween = create_tween()
	_gate_tween.tween_property(self, "position:y", target_y, lift_duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)
