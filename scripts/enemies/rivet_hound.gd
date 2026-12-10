class_name RivetHound
extends "res://scripts/enemies/BaseEnemy.gd"
## Fast rusted mechanical hound patrolling the Iron Scaffold.
## Telegraphs with a cyan optic spark, then leaps forward in a biting pounce.

@export_group("Rivet Hound")
@export var patrol_speed: float = 52.0
@export var chase_speed: float = 82.0
@export var pounce_speed_x: float = 175.0
@export var pounce_jump_y: float = -165.0
@export var windup_duration: float = 0.34
@export var recover_duration: float = 0.32
@export var vertical_chase_tolerance: float = 42.0

var _anim_timer: float = 0.0
var _phase_timer: float = 0.0
var _attack_phase: int = 0 # 0 = windup crouch, 1 = airborne pounce, 2 = recover
var _turn_cooldown: float = 0.0

@onready var _sprite: Sprite2D = $Visual/Sprite
@onready var _probes: Node2D = $Probes
@onready var _ledge_ray: RayCast2D = $Probes/LedgeRay
@onready var _wall_ray: RayCast2D = $Probes/WallRay


func _on_enemy_ready() -> void:
	knockback_resistance = 0.25
	telegraph_marker_offset = Vector2(0.0, -24.0)
	_on_facing_changed(facing_direction)


func _on_facing_changed(new_facing: int) -> void:
	super._on_facing_changed(new_facing)
	if _probes != null:
		_probes.scale.x = float(new_facing)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _sprite != null and current_state != State.DEAD:
		var moving: bool = absf(velocity.x) > 10.0
		_anim_timer += delta * (9.0 if moving else 3.0)
		_sprite.frame = int(_anim_timer) % maxi(_sprite.hframes, 1)


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.ATTACK:
			_attack_phase = 0
			_phase_timer = windup_duration
			_attack_cooldown_timer = attack_cooldown
			velocity.x = 0.0
			_face_player()
			play_telegraph(windup_duration, Color(0.45, 0.94, 1.0, 1.0))
			if _sprite != null:
				_sprite.modulate = Color(0.82, 1.18, 1.32, 1.0)
		State.PATROL, State.CHASE, State.HURT:
			if _sprite != null:
				_sprite.modulate = Color.WHITE


func _state_patrol(delta: float) -> void:
	_turn_cooldown = maxf(_turn_cooldown - delta, 0.0)
	if is_on_floor() and _should_turn_around():
		set_facing_direction(-facing_direction)
		_turn_cooldown = 0.18
	velocity.x = float(facing_direction) * patrol_speed
	if _can_see_player():
		change_state(State.CHASE)


func _state_chase(delta: float) -> void:
	_turn_cooldown = maxf(_turn_cooldown - delta, 0.0)
	if not _can_see_player():
		change_state(State.PATROL)
		return
	_face_player()
	var dist: float = get_distance_to_player()
	if dist <= attack_range and _attack_cooldown_timer <= 0.0 and is_on_floor():
		change_state(State.ATTACK)
		return
	if is_on_floor() and _should_turn_around():
		velocity.x = 0.0
	else:
		velocity.x = float(facing_direction) * chase_speed


func _state_attack(delta: float) -> void:
	_phase_timer -= delta
	match _attack_phase:
		0:
			velocity.x = move_toward(velocity.x, 0.0, 420.0 * delta)
			if _phase_timer <= 0.0:
				_attack_phase = 1
				_phase_timer = 0.55
				velocity.x = float(facing_direction) * pounce_speed_x
				velocity.y = pounce_jump_y
				Juice.spawn_ring_burst(get_parent(), global_position + Vector2(0.0, -6.0), Color(0.45, 0.94, 1.0, 0.8), 3.0, 14.0, 0.2, 0.2)
		1:
			if (is_on_floor() and velocity.y >= 0.0) or _phase_timer <= 0.0:
				_attack_phase = 2
				_phase_timer = recover_duration
				if _sprite != null:
					_sprite.modulate = Color.WHITE
		2:
			velocity.x = move_toward(velocity.x, 0.0, 380.0 * delta)
			if _phase_timer <= 0.0:
				change_state(State.CHASE if _can_see_player() else State.PATROL)


func _can_see_player() -> bool:
	if target_player == null or not is_instance_valid(target_player):
		return false
	if absf(target_player.global_position.y - global_position.y) > vertical_chase_tolerance:
		return false
	return get_distance_to_player() <= chase_range


func _face_player() -> void:
	if target_player == null or not is_instance_valid(target_player):
		return
	var dx: float = target_player.global_position.x - global_position.x
	if absf(dx) > 4.0:
		set_facing_direction(1 if dx > 0.0 else -1)


func _should_turn_around() -> bool:
	if _turn_cooldown > 0.0:
		return false
	if _wall_ray != null and _wall_ray.is_colliding():
		return true
	if _ledge_ray != null and not _ledge_ray.is_colliding():
		return true
	return false
