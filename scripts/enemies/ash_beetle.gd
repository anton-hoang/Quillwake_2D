class_name AshBeetle
extends "res://scripts/enemies/BaseEnemy.gd"
## Ashen Canopy armored ember-beetle that patrols ledges and charges at high speed when spotting the player.

@export_group("Ash Beetle Movement")
@export var patrol_speed: float = 54.0
@export var charge_speed: float = 165.0
@export var windup_duration: float = 0.38
@export var charge_duration: float = 0.48
@export var recover_duration: float = 0.35
@export var vertical_detect_tolerance: float = 36.0

var _anim_timer: float = 0.0
var _phase_timer: float = 0.0
var _attack_phase: int = 0 # 0 = windup, 1 = charging, 2 = recover
var _turn_cooldown: float = 0.0
var _spark_timer: float = 0.0

@onready var _sprite: Sprite2D = $Visual/Sprite
@onready var _probes: Node2D = $Probes
@onready var _ledge_ray: RayCast2D = $Probes/LedgeRay
@onready var _wall_ray: RayCast2D = $Probes/WallRay


func _on_enemy_ready() -> void:
	telegraph_marker_offset = Vector2(0.0, -24.0)
	_on_facing_changed(facing_direction)


func _on_facing_changed(new_facing: int) -> void:
	super._on_facing_changed(new_facing)
	if _probes != null:
		_probes.scale.x = float(new_facing)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _sprite != null and current_state != State.DEAD:
		var rate: float = 12.0 if (current_state == State.ATTACK and _attack_phase == 1) else 5.5
		_anim_timer += delta * rate
		_sprite.frame = int(_anim_timer) % maxi(_sprite.hframes, 1)


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.ATTACK:
			_attack_phase = 0
			_phase_timer = windup_duration
			_attack_cooldown_timer = attack_cooldown
			velocity.x = 0.0
			_face_player()
			play_telegraph(windup_duration, Color(1.0, 0.56, 0.18, 1.0))
			if _sprite != null:
				_sprite.modulate = Color(1.35, 0.88, 0.65, 1.0)
		State.PATROL, State.CHASE, State.HURT:
			if _sprite != null:
				_sprite.modulate = Color.WHITE


func _state_patrol(delta: float) -> void:
	_turn_cooldown = maxf(_turn_cooldown - delta, 0.0)
	if is_on_floor() and _should_turn_around():
		set_facing_direction(-facing_direction)
		_turn_cooldown = 0.16
	velocity.x = float(facing_direction) * patrol_speed

	if _can_see_player() and _attack_cooldown_timer <= 0.0:
		change_state(State.ATTACK)


func _state_chase(delta: float) -> void:
	_state_patrol(delta)


func _state_attack(delta: float) -> void:
	_phase_timer -= delta
	if _attack_phase == 0:
		velocity.x = 0.0
		if _phase_timer <= 0.0:
			_attack_phase = 1
			_phase_timer = charge_duration
			_spark_timer = 0.0
			Juice.spawn_ring_burst(get_parent(), global_position + Vector2(0.0, -8.0), Color(1.0, 0.58, 0.22, 0.85), 3.0, 14.0, 0.4, 0.18)
	elif _attack_phase == 1:
		velocity.x = float(facing_direction) * charge_speed
		_spark_timer += delta
		if _spark_timer >= 0.08:
			_spark_timer = 0.0
			_spawn_ember_spark()
		if _should_turn_around() or _phase_timer <= 0.0:
			_attack_phase = 2
			_phase_timer = recover_duration
			velocity.x = 0.0
			if _sprite != null:
				_sprite.modulate = Color.WHITE
	else:
		velocity.x = move_toward(velocity.x, 0.0, 320.0 * delta)
		if _phase_timer <= 0.0:
			change_state(State.PATROL)


func _can_see_player() -> bool:
	if target_player == null or not is_instance_valid(target_player):
		return false
	var diff: Vector2 = target_player.global_position - global_position
	return absf(diff.x) <= chase_range and absf(diff.y) <= vertical_detect_tolerance


func _face_player() -> void:
	if target_player == null or not is_instance_valid(target_player):
		return
	var dx: float = target_player.global_position.x - global_position.x
	if absf(dx) > 4.0:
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


func _spawn_ember_spark() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var p: ColorRect = ColorRect.new()
	p.size = Vector2(2.0, 2.0)
	p.color = Color(1.0, 0.62, 0.20, 0.92)
	p.global_position = (global_position + Vector2(-float(facing_direction) * 8.0, -4.0)).round()
	p.z_index = 6
	host.add_child(p)
	var t: Tween = p.create_tween()
	t.set_parallel(true)
	t.tween_property(p, "position:y", p.position.y - 8.0, 0.22)
	t.tween_property(p, "modulate:a", 0.0, 0.22)
	t.set_parallel(false)
	t.tween_callback(p.queue_free)
