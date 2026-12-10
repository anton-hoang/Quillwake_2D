class_name CrumblingPlatform
extends StaticBody2D
## A fragile canopy platform that shakes when stepped on, collapses, and respawns.

enum State {
	INTACT,
	SHAKING,
	COLLAPSED,
}

## Whether stepping on the platform triggers crumbling (can be toggled per boss phase).
@export var crumbling_enabled: bool = true
## Time in seconds the platform shakes before collapsing.
@export_range(0.15, 2.5, 0.05) var shake_duration: float = 0.55
## Time in seconds before the collapsed platform reforms.
@export_range(0.5, 8.0, 0.25) var respawn_duration: float = 3.0
## Width of the platform in pixels.
@export var platform_width: float = 64.0

var _state: State = State.INTACT
var _timer: float = 0.0
var _base_visual_pos: Vector2 = Vector2.ZERO

@onready var _collision: CollisionShape2D = $CollisionShape2D
@onready var _detector: Area2D = $StepDetector
@onready var _visual: Node2D = $Visual
@onready var _sprite: Sprite2D = get_node_or_null("Visual/StoneSprite") as Sprite2D
@onready var _dust: CPUParticles2D = get_node_or_null("Visual/DustParticles") as CPUParticles2D


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	if _visual != null:
		_base_visual_pos = _visual.position
	if _detector != null:
		_detector.body_entered.connect(_on_step_detector_body_entered)
	_apply_biome_tint()


func _apply_biome_tint() -> void:
	if _sprite == null:
		return
	var scene: Node = get_tree().current_scene
	if scene != null and "mood" in scene:
		var m: String = String(scene.get("mood"))
		match m:
			"dim_amber_red":
				_sprite.modulate = Color(0.96, 0.78, 0.72, 1.0)
			"glow_dark":
				_sprite.modulate = Color(0.84, 0.94, 1.0, 1.0)
			_:
				_sprite.modulate = Color(0.94, 0.96, 0.86, 1.0)


func _process(delta: float) -> void:
	match _state:
		State.SHAKING:
			_timer -= delta
			if _visual != null:
				_visual.position = _base_visual_pos + Vector2(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5))
			if _timer <= 0.0:
				_collapse()
		State.COLLAPSED:
			_timer -= delta
			if _timer <= 0.0:
				_respawn()


func _on_step_detector_body_entered(body: Node2D) -> void:
	if not crumbling_enabled or _state != State.INTACT:
		return
	if body is Player:
		_state = State.SHAKING
		_timer = shake_duration
		if _dust != null:
			_dust.emitting = true


## Toggles crumbling behavior and restores platform if disabled.
func set_crumbling_enabled(enabled: bool) -> void:
	crumbling_enabled = enabled
	if not enabled and _state != State.INTACT:
		_timer = 0.0
		_respawn()


func _collapse() -> void:
	_state = State.COLLAPSED
	_timer = respawn_duration
	if _dust != null:
		_dust.emitting = false
	if _collision != null:
		_collision.set_deferred("disabled", true)
	if _visual != null:
		_visual.position = _base_visual_pos
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(_visual, "position:y", _base_visual_pos.y + 18.0, 0.22)
		tween.tween_property(_visual, "modulate:a", 0.0, 0.22)
	if Juice != null:
		Juice.screen_shake(2.0, 0.12)


func _respawn() -> void:
	_state = State.INTACT
	if _dust != null:
		_dust.emitting = false
	if _collision != null:
		_collision.set_deferred("disabled", false)
	if _visual != null:
		_visual.position = _base_visual_pos
		_visual.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_property(_visual, "modulate:a", 1.0, 0.25)
