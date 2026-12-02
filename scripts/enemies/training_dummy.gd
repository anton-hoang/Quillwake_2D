class_name TrainingDummy
extends CharacterBody2D
## Simple knockback-responsive target dummy for testing player melee attacks.

@export var gravity: float = 900.0
@export var friction: float = 650.0

var hit_count: int = 0
var _flash_timer: float = 0.0
var _base_color: Color = Color(0.76, 0.34, 0.38, 1.0)

@onready var _visual: ColorRect = $Visual
@onready var _hit_label: Label = $HitLabel


func _ready() -> void:
	collision_layer = 4 # Layer 3: enemy
	collision_mask = 1  # Layer 1: world
	if _visual != null:
		_base_color = _visual.color
	_update_label()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	velocity.x = move_toward(velocity.x, 0.0, friction * delta)
	move_and_slide()

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _visual != null:
			_visual.color = _base_color


## Invoked by Player's MeleeHitbox when struck.
func take_damage(_amount: int, knockback: Vector2, _source_position: Vector2) -> void:
	hit_count += 1
	velocity = knockback
	_flash_timer = 0.1
	if _visual != null:
		_visual.color = Color(1.0, 1.0, 1.0, 1.0)
	_update_label()


func _update_label() -> void:
	if _hit_label != null:
		_hit_label.text = "Dummy (%d)" % hit_count
