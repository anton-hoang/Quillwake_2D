class_name BossSporeOrb
extends Area2D
## Summoned glowing spore orb from The Rootmother (Phase 2 & 3).
##
## Briefly telegraphs in place, then slowly drifts toward the player.
## Can be dodged or slashed apart with a melee strike (`take_damage`).

@export var damage: int = 1
@export var windup_delay: float = 0.55
@export var drift_speed: float = 64.0
@export var homing_strength: float = 1.35
@export var lifetime: float = 5.5

var _velocity: Vector2 = Vector2.ZERO
var _age: float = 0.0
var _launched: bool = false
var _target: Node2D = null

const VFX_BURST_SCENE: PackedScene = preload("res://scenes/props/VfxBurst.tscn")

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	# Layer 5 (enemy_hitbox = 16) + Layer 3 (enemy = 4) so melee hitbox can slash orbs!
	collision_layer = 20
	collision_mask = 3 # Layer 1 (world) + Layer 2 (player)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		_burst_and_free()
		return

	if not _launched:
		var pulse: float = 0.8 + sin(_age * 16.0) * 0.2
		_visual.scale = Vector2(pulse, pulse)
		if _age >= windup_delay:
			_launched = true
			_visual.scale = Vector2.ONE
			_init_launch_direction()
		return

	_steer_toward_player(delta)
	global_position += _velocity * delta


## Allows the player's melee slash to destroy the spore orb mid-flight.
func take_damage(_amount: int, _knockback: Vector2 = Vector2.ZERO, _source_pos: Vector2 = Vector2.ZERO) -> void:
	_burst_and_free()


func _init_launch_direction() -> void:
	_find_player()
	if _target != null:
		var dir: Vector2 = (_target.global_position + Vector2(0.0, -8.0) - global_position).normalized()
		_velocity = dir * drift_speed
	else:
		_velocity = Vector2.LEFT * drift_speed


func _steer_toward_player(delta: float) -> void:
	_find_player()
	if _target == null:
		return
	var desired: Vector2 = (_target.global_position + Vector2(0.0, -8.0) - global_position).normalized()
	if not desired.is_zero_approx():
		var current_dir: Vector2 = _velocity.normalized()
		var steered: Vector2 = current_dir.lerp(desired, clampf(homing_strength * delta, 0.0, 1.0)).normalized()
		_velocity = steered * drift_speed


func _find_player() -> void:
	if _target != null and is_instance_valid(_target):
		return
	var players: Array[Node] = get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP)
	if not players.is_empty() and players[0] is Node2D:
		_target = players[0] as Node2D


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		(body as Player).take_damage(damage, global_position)
	_burst_and_free()


func _burst_and_free() -> void:
	var parent_node: Node = get_parent()
	if parent_node != null:
		var vfx: VfxBurst = VFX_BURST_SCENE.instantiate() as VfxBurst
		if vfx != null:
			vfx.global_position = global_position.round()
			vfx.setup(&"spore_burst")
			parent_node.add_child(vfx)
	queue_free()
