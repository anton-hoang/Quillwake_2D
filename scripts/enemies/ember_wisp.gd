class_name EmberWisp
extends "res://scripts/enemies/BaseEnemy.gd"
## Floating Ashen Canopy flame spirit that weaves in figure-8 flight and fires twin ember projectiles.

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/enemies/EnemySporeProjectile.tscn")

@export_group("Ember Wisp")
@export var hover_amplitude: Vector2 = Vector2(28.0, 12.0)
@export var hover_speed: float = 1.9
@export var windup_duration: float = 0.42
@export var recover_duration: float = 0.28
@export var projectile_speed: float = 115.0
@export var spread_deg: float = 12.0

var _home_pos: Vector2 = Vector2.ZERO
var _hover_time: float = 0.0
var _anim_timer: float = 0.0
var _phase_timer: float = 0.0
var _fired: bool = false

@onready var _sprite: Sprite2D = $Visual/Sprite


func _on_enemy_ready() -> void:
	uses_gravity = false
	_home_pos = global_position
	telegraph_marker_offset = Vector2(0.0, -22.0)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _sprite != null and current_state != State.DEAD:
		_anim_timer += delta * 7.5
		_sprite.frame = int(_anim_timer) % maxi(_sprite.hframes, 1)


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.ATTACK:
			_fired = false
			_phase_timer = windup_duration
			_attack_cooldown_timer = attack_cooldown
			play_telegraph(windup_duration, Color(1.0, 0.68, 0.22, 1.0))


func _state_patrol(delta: float) -> void:
	_apply_figure_eight_hover(delta)
	if get_distance_to_player() <= chase_range:
		change_state(State.CHASE)


func _state_chase(delta: float) -> void:
	_apply_figure_eight_hover(delta * 1.15)
	if get_distance_to_player() > chase_range * 1.25:
		change_state(State.PATROL)
		return
	if target_player != null and is_instance_valid(target_player):
		var dx: float = target_player.global_position.x - global_position.x
		if absf(dx) > 4.0:
			set_facing_direction(1 if dx > 0.0 else -1)
	if _attack_cooldown_timer <= 0.0:
		change_state(State.ATTACK)


func _state_attack(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 240.0 * delta)
	_phase_timer -= delta
	if not _fired:
		if _phase_timer <= 0.0:
			_fired = true
			_phase_timer = recover_duration
			_fire_twin_embers()
	elif _phase_timer <= 0.0:
		change_state(State.CHASE if get_distance_to_player() <= chase_range else State.PATROL)


func _apply_figure_eight_hover(delta: float) -> void:
	_hover_time += delta * hover_speed
	var desired: Vector2 = _home_pos + Vector2(
		sin(_hover_time) * hover_amplitude.x,
		sin(_hover_time * 2.0) * hover_amplitude.y
	)
	velocity = (desired - global_position) * 4.5


func _fire_twin_embers() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var aim_dir: Vector2 = Vector2(float(facing_direction), 0.15).normalized()
	if target_player != null and is_instance_valid(target_player):
		var to_player: Vector2 = (target_player.global_position + Vector2(0.0, -10.0)) - global_position
		if to_player.length() > 4.0:
			aim_dir = to_player.normalized()

	var offsets: Array[float] = [-spread_deg * 0.5, spread_deg * 0.5]
	for deg: float in offsets:
		var proj: Node2D = PROJECTILE_SCENE.instantiate() as Node2D
		if proj == null:
			continue
		proj.global_position = global_position + aim_dir * 8.0
		proj.modulate = Color(1.0, 0.48, 0.18, 1.0)
		host.add_child(proj)
		var dir: Vector2 = aim_dir.rotated(deg_to_rad(deg))
		if proj.has_method("launch"):
			proj.call("launch", dir, projectile_speed, 1)
	Juice.spawn_ring_burst(host, global_position, Color(1.0, 0.62, 0.22, 0.85), 3.0, 12.0, 0.4, 0.18)
