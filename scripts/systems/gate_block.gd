class_name GateBlock
extends StaticBody2D
## Ability-gated barrier that blocks passage until a required ability is unlocked.
##
## Removes itself immediately on load if `GameState.has_ability(required_ability)`
## is already true, or dissolves live if unlocked while inside the same room.

## Ability name checked against `GameState.has_ability(...)` (e.g., "dash", "double_jump").
@export var required_ability: StringName = &"dash"
## Optional override label shown on the gate; defaults to uppercase ability name.
@export var label_override: String = ""
## Tint color of the barrier visual.
@export var gate_color: Color = Color(0.28, 0.76, 0.72, 0.9)

var _dissolving: bool = false

@onready var _collision: CollisionShape2D = $CollisionShape2D
@onready var _visual: ColorRect = $Visual
@onready var _label: Label = $Label


func _ready() -> void:
	collision_layer = 1 # Layer 1: world
	collision_mask = 0

	if GameState.has_ability(required_ability):
		queue_free()
		return

	if _visual != null:
		_visual.color = gate_color
	if _label != null:
		_label.text = label_override if not label_override.is_empty() else String(required_ability).to_upper()

	EventBus.ability_unlocked.connect(_on_ability_unlocked)


func _on_ability_unlocked(ability_name: StringName) -> void:
	if ability_name == required_ability and not _dissolving:
		_dissolve_and_remove()


func _dissolve_and_remove() -> void:
	_dissolving = true
	if _collision != null:
		_collision.set_deferred(&"disabled", true)

	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	await tween.finished
	queue_free()
