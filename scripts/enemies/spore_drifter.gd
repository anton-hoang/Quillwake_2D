class_name SporeDrifter
extends BaseEnemy
## Flying fungal drifter that cruises along a sine wave and shoots slow spore orbs.

@export_group("Drifter Flight & Shooting")
@export var drift_speed: float = 34.0
@export var patrol_half_width: float = 56.0
@export var sine_amplitude: float = 14.0
@export var sine_frequency: float = 2.1
@export var projectile_scene: PackedScene
@export var projectile_speed: float = 78.0
@export var shoot_cooldown: float = 2.4

var _anchor_pos: Vector2 = Vector2.ZERO
var _sine_time: float = 0.0


@onready var _muzzle: Marker2D = $Muzzle
@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _sprite: AnimatedSprite2D = $Visual/Sprite


func _on_enemy_ready() -> void:
	uses_gravity = false
	_anchor_pos = global_position
	attack_cooldown = shoot_cooldown
	if _sprite != null:
		_sprite.play(&"float")


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.PATROL, State.CHASE:
			if _sprite != null:
				_sprite.play(&"float")
		State.ATTACK:
			velocity = Vector2.ZERO
			_attack_cooldown_timer = shoot_cooldown
			play_telegraph(0.28, Color(0.72, 1.0, 0.45, 1.0))
			if _sprite != null:
				_sprite.play(&"shoot")
			if _anim_player != null and _anim_player.has_animation(&"shoot"):
				_anim_player.play(&"shoot")
			else:
				_fire_spore_projectile()
				_finish_shoot()
		State.HURT:
			if _anim_player != null:
				_anim_player.stop()
			if _sprite != null:
				_sprite.play(&"hurt")
		State.DEAD:
			if _anim_player != null:
				_anim_player.stop()


func _on_death_started() -> bool:
	if _sprite == null or _sprite.sprite_frames == null or not _sprite.sprite_frames.has_animation(&"death"):
		return false
	_sprite.play(&"death")
	_sprite.animation_finished.connect(_finalize_death, CONNECT_ONE_SHOT)
	return true


func _state_patrol(delta: float) -> void:
	_apply_sine_flight(delta, 1.0)
	if get_distance_to_player() <= chase_range:
		change_state(State.CHASE)


func _state_chase(delta: float) -> void:
	if get_distance_to_player() > chase_range * 1.25:
		change_state(State.PATROL)
		return

	_apply_sine_flight(delta, 0.75)

	if target_player != null:
		var dx: float = target_player.global_position.x - global_position.x
		if absf(dx) > 4.0:
			set_facing_direction(1 if dx > 0.0 else -1)

	if _attack_cooldown_timer <= 0.0 and get_distance_to_player() <= chase_range:
		change_state(State.ATTACK)


func _state_attack(delta: float) -> void:
	# Gentle hover while telegraphing and shooting.
	_sine_time += delta * sine_frequency
	velocity = Vector2(0.0, cos(_sine_time) * sine_amplitude * 0.4)


func _apply_sine_flight(delta: float, speed_mult: float) -> void:
	_sine_time += delta * sine_frequency
	if global_position.x >= _anchor_pos.x + patrol_half_width:
		set_facing_direction(-1)
	elif global_position.x <= _anchor_pos.x - patrol_half_width:
		set_facing_direction(1)

	var target_y: float = _anchor_pos.y + sin(_sine_time) * sine_amplitude
	velocity.x = float(facing_direction) * drift_speed * speed_mult
	velocity.y = (target_y - global_position.y) * 5.0


## Invoked by AnimationPlayer `shoot` track after windup pulse.
func _fire_spore_projectile() -> void:
	if current_state != State.ATTACK or projectile_scene == null:
		return
	var parent_node: Node = get_parent()
	if parent_node == null:
		return

	var shot: Node = projectile_scene.instantiate()
	if shot is EnemySporeProjectile:
		var proj: EnemySporeProjectile = shot as EnemySporeProjectile
		var origin: Vector2 = _muzzle.global_position if _muzzle != null else global_position
		proj.global_position = origin
		var aim: Vector2 = Vector2(float(facing_direction), 0.2)
		if target_player != null and is_instance_valid(target_player):
			aim = (target_player.global_position + Vector2(0.0, -8.0)) - origin
		proj.launch(aim, projectile_speed, 0.0)
	parent_node.add_child(shot)


## Invoked by AnimationPlayer at the end of `shoot`.
func _finish_shoot() -> void:
	if current_state == State.ATTACK:
		change_state(State.CHASE if get_distance_to_player() <= chase_range else State.PATROL)
