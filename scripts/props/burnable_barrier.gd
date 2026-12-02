class_name BurnableBarrier
extends StaticBody2D
## Rotten wooden barrier in group `"burnable"` that ignites and clears when `burn()` is called
## (e.g., by the Ember Crescent special skill).

## Emitted once when the barrier starts burning.
signal burned(barrier_id: StringName)

## Optional GameState flag ID so the barrier remains burned across room reloads and saves.
@export var barrier_id: StringName = &""
## Total seconds the wooden planks burn and dissolve before disappearing.
@export_range(0.2, 2.0, 0.05) var burn_duration: float = 0.55
## Delay in seconds after ignition before collision disables so the player can pass.
@export_range(0.05, 1.0, 0.05) var disable_collision_delay: float = 0.22
## Screen shake strength triggered when the barrier catches fire.
@export_range(0.0, 6.0, 0.25) var burn_shake_strength: float = 2.0
@export_range(0.0, 0.5, 0.02) var burn_shake_duration: float = 0.16

var _is_burning: bool = false

@onready var _visual_root: Node2D = $VisualRoot
@onready var _collision: CollisionShape2D = $CollisionShape2D
@onready var _flames: GPUParticles2D = $FlameParticles
@onready var _burn_light: LampFlicker = $BurnLight


func _ready() -> void:
	if not is_in_group(&"burnable"):
		add_to_group(&"burnable")

	if not String(barrier_id).is_empty() and GameState.get_flag(barrier_id):
		queue_free()
		return

	if _flames != null:
		_flames.emitting = false
	if _burn_light != null:
		_burn_light.enabled = false
		_burn_light.base_energy = 0.0


## Ignites the barrier, spawns amber flames, disables collision, and persists destruction.
func burn() -> void:
	if _is_burning:
		return
	_is_burning = true

	if not String(barrier_id).is_empty():
		GameState.set_flag(barrier_id, true)
	burned.emit(barrier_id)

	if _flames != null:
		_flames.emitting = true
	if _burn_light != null:
		_burn_light.enabled = true
		_burn_light.base_energy = 0.78

	Juice.screen_shake(burn_shake_strength, burn_shake_duration)

	var tween: Tween = create_tween()
	if _visual_root != null:
		tween.tween_property(_visual_root, "modulate", Color(1.65, 0.78, 0.30, 1.0), burn_duration * 0.3)
		tween.tween_property(_visual_root, "modulate", Color(0.22, 0.12, 0.08, 0.0), burn_duration * 0.7)

	get_tree().create_timer(disable_collision_delay).timeout.connect(_disable_collision)
	get_tree().create_timer(burn_duration).timeout.connect(_finish_burn)


func _disable_collision() -> void:
	if _collision != null and is_instance_valid(_collision):
		_collision.set_deferred(&"disabled", true)
	collision_layer = 0


func _finish_burn() -> void:
	if _flames != null and is_instance_valid(_flames):
		_flames.emitting = false
	if _burn_light != null and is_instance_valid(_burn_light):
		var light_tween: Tween = create_tween()
		light_tween.tween_property(_burn_light, "base_energy", 0.0, 0.25)
	get_tree().create_timer(0.55).timeout.connect(queue_free)
