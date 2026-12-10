class_name CinderKnight
extends "res://scripts/enemies/BaseEnemy.gd"
## Elite Ashen Canopy sentinel guarding the approaches to The Cinder Warden.
## Guards frontal attacks while patrolling/chasing and executes fiery lunge cleaves.

@export_group("Cinder Knight")
@export var patrol_speed: float = 36.0
@export var chase_speed: float = 58.0
@export var lunge_speed: float = 155.0
@export var windup_duration: float = 0.42
@export var lunge_duration: float = 0.24
@export var recover_duration: float = 0.36
@export var vertical_chase_tolerance: float = 38.0

var _anim_timer: float = 0.0
var _phase_timer: float = 0.0
var _attack_phase: int = 0 # 0 = windup, 1 = lunge cleave, 2 = recover
var _turn_cooldown: float = 0.0

@onready var _sprite: Sprite2D = $Visual/Sprite
@onready var _probes: Node2D = $Probes
@onready var _ledge_ray: RayCast2D = $Probes/LedgeRay
@onready var _wall_ray: RayCast2D = $Probes/WallRay


func _on_enemy_ready() -> void:
	knockback_resistance = 0.6
	telegraph_marker_offset = Vector2(0.0, -34.0)
	_on_facing_changed(facing_direction)


func _on_facing_changed(new_facing: int) -> void:
	super._on_facing_changed(new_facing)
	if _probes != null:
		_probes.scale.x = float(new_facing)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _sprite != null and current_state != State.DEAD:
		var moving: bool = absf(velocity.x) > 8.0
		_anim_timer += delta * (6.5 if moving else 2.5)
		_sprite.frame = int(_anim_timer) % maxi(_sprite.hframes, 1)


## Reduces frontal damage while actively shielding (PATROL/CHASE); full damage from behind, above (pogo), or during recovery.
func take_damage(amount: int, knockback: Vector2 = Vector2.ZERO, source_position: Vector2 = Vector2.ZERO) -> void:
	var effective_damage: int = amount
	var is_shielding: bool = (current_state == State.PATROL or current_state == State.CHASE)
	if is_shielding and source_position != Vector2.ZERO:
		var from_front: bool = ((source_position.x - global_position.x) * float(facing_direction)) > 6.0
		var from_above: bool = (source_position.y < global_position.y - 18.0)
		if from_front and not from_above and amount > 1:
			effective_damage = maxi(1, int(ceil(float(amount) * 0.5)))
			Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -32.0), "GUARD", Color(0.98, 0.78, 0.42, 1.0))
	super.take_damage(effective_damage, knockback, source_position)


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.ATTACK:
			_attack_phase = 0
			_phase_timer = windup_duration
			_attack_cooldown_timer = attack_cooldown
			velocity.x = 0.0
			_face_player()
			play_telegraph(windup_duration, Color(1.0, 0.36, 0.22, 1.0))
			if _sprite != null:
				_sprite.modulate = Color(1.3, 0.85, 0.72, 1.0)
		State.PATROL, State.CHASE, State.HURT:
			if _sprite != null:
				_sprite.modulate = Color.WHITE


func _state_patrol(delta: float) -> void:
	_turn_cooldown = maxf(_turn_cooldown - delta, 0.0)
	if is_on_floor() and _should_turn_around():
		set_facing_direction(-facing_direction)
		_turn_cooldown = 0.2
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
	if dist <= attack_range and _attack_cooldown_timer <= 0.0:
		change_state(State.ATTACK)
		return
	if is_on_floor() and _should_turn_around():
		velocity.x = 0.0
	else:
		velocity.x = float(facing_direction) * chase_speed


func _state_attack(delta: float) -> void:
	_phase_timer -= delta
	if _attack_phase == 0:
		velocity.x = 0.0
		if _phase_timer <= 0.0:
			_attack_phase = 1
			_phase_timer = lunge_duration
			Juice.spawn_ring_burst(
				get_parent(),
				global_position + Vector2(float(facing_direction) * 14.0, -14.0),
				Color(1.0, 0.45, 0.18, 0.92),
				4.0,
				18.0,
				0.42,
				0.20
			)
	elif _attack_phase == 1:
		velocity.x = float(facing_direction) * lunge_speed
		if _should_turn_around() or _phase_timer <= 0.0:
			_attack_phase = 2
			_phase_timer = recover_duration
			velocity.x = 0.0
			if _sprite != null:
				_sprite.modulate = Color.WHITE
	else:
		velocity.x = move_toward(velocity.x, 0.0, 360.0 * delta)
		if _phase_timer <= 0.0:
			change_state(State.CHASE if _can_see_player() else State.PATROL)


func _can_see_player() -> bool:
	if target_player == null or not is_instance_valid(target_player):
		return false
	var diff: Vector2 = target_player.global_position - global_position
	return absf(diff.x) <= chase_range and absf(diff.y) <= vertical_chase_tolerance


func _face_player() -> void:
	if target_player == null or not is_instance_valid(target_player):
		return
	var dx: float = target_player.global_position.x - global_position.x
	if absf(dx) > 6.0:
		set_facing_direction(1 if dx > 0.0 else -1)


func _should_turn_around() -> bool:
	if _turn_cooldown > 0.0:
		return false
	if is_on_wall():
		return true
	if _wall_ray != null and _wall_ray.is_colliding():
		return true
	if is_on_floor() and _ledge_ray != null and not _ledge_ray.is_colliding():
		return true
	return false
