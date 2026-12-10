class_name ArcDrone
extends "res://scripts/enemies/BaseEnemy.gd"
## Hovering foundry arc-lamp sentinel patrolling the Iron Scaffold airspace.
## Maintains altitude, telegraphs an electric charge, and fires fast cyan arc-bolts.

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/enemies/EnemySporeProjectile.tscn")

@export_group("Arc Drone")
@export var hover_amplitude: Vector2 = Vector2(36.0, 10.0)
@export var hover_speed: float = 2.2
@export var windup_duration: float = 0.38
@export var recover_duration: float = 0.32
@export var projectile_speed: float = 152.0

var _home_pos: Vector2 = Vector2.ZERO
var _hover_time: float = 0.0
var _anim_timer: float = 0.0
var _phase_timer: float = 0.0
var _fired: bool = false

@onready var _sprite: Sprite2D = $Visual/Sprite


func _on_enemy_ready() -> void:
	uses_gravity = false
	_home_pos = global_position
	telegraph_marker_offset = Vector2(0.0, -24.0)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _sprite != null and current_state != State.DEAD:
		_anim_timer += delta * 8.5
		_sprite.frame = int(_anim_timer) % maxi(_sprite.hframes, 1)


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.ATTACK:
			_fired = false
			_phase_timer = windup_duration
			_attack_cooldown_timer = attack_cooldown
			play_telegraph(windup_duration, Color(0.42, 0.94, 1.0, 1.0))
			if _sprite != null:
				_sprite.modulate = Color(0.85, 1.25, 1.4, 1.0)
		State.PATROL, State.CHASE, State.HURT:
			if _sprite != null:
				_sprite.modulate = Color.WHITE


func _state_patrol(delta: float) -> void:
	_apply_hover_orbit(delta)
	if get_distance_to_player() <= chase_range:
		change_state(State.CHASE)


func _state_chase(delta: float) -> void:
	_apply_hover_orbit(delta * 1.2)
	if get_distance_to_player() > chase_range * 1.3:
		change_state(State.PATROL)
		return
	if target_player != null and is_instance_valid(target_player):
		var dx: float = target_player.global_position.x - global_position.x
		if absf(dx) > 4.0:
			set_facing_direction(1 if dx > 0.0 else -1)
	if _attack_cooldown_timer <= 0.0:
		change_state(State.ATTACK)


func _state_attack(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 260.0 * delta)
	_phase_timer -= delta
	if not _fired:
		if _phase_timer <= 0.0:
			_fired = true
			_phase_timer = recover_duration
			_fire_arc_bolt()
			if _sprite != null:
				_sprite.modulate = Color.WHITE
	elif _phase_timer <= 0.0:
		change_state(State.CHASE if get_distance_to_player() <= chase_range else State.PATROL)


func _apply_hover_orbit(delta: float) -> void:
	_hover_time += delta * hover_speed
	var desired: Vector2 = _home_pos + Vector2(
		cos(_hover_time) * hover_amplitude.x,
		sin(_hover_time * 1.5) * hover_amplitude.y
	)
	velocity = (desired - global_position) * 4.8


func _fire_arc_bolt() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var aim_dir: Vector2 = Vector2(float(facing_direction), 0.1).normalized()
	if target_player != null and is_instance_valid(target_player):
		var to_player: Vector2 = (target_player.global_position + Vector2(0.0, -10.0)) - global_position
		if to_player.length() > 4.0:
			aim_dir = to_player.normalized()

	var proj: Node2D = PROJECTILE_SCENE.instantiate() as Node2D
	if proj == null:
		return
	proj.global_position = global_position + aim_dir * 8.0
	proj.modulate = Color(0.45, 0.94, 1.0, 1.0)
	host.add_child(proj)
	if proj.has_method(&"launch"):
		proj.call(&"launch", aim_dir, projectile_speed)
	Juice.spawn_ring_burst(host, global_position, Color(0.45, 0.94, 1.0, 0.85), 3.0, 14.0, 0.18, 0.18)
