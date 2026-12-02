class_name MossCrawler
extends BaseEnemy
## Ground-patrolling beetle/moss crawler that turns at platform ledges and walls.

@export_group("Crawler Movement")
@export var patrol_speed: float = 42.0
@export var chase_speed: float = 68.0
@export var lunge_speed: float = 135.0
@export var ledge_turn_cooldown: float = 0.15
@export var vertical_chase_tolerance: float = 28.0

var _turn_cooldown_timer: float = 0.0
var _lunging: bool = false

@onready var _ledge_ray: RayCast2D = $Probes/LedgeRay
@onready var _wall_ray: RayCast2D = $Probes/WallRay
@onready var _probes: Node2D = $Probes
@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _sprite: AnimatedSprite2D = $Visual/Sprite


func _on_enemy_ready() -> void:
	_on_facing_changed(facing_direction)
	if _sprite != null:
		_sprite.play(&"walk")


func _on_facing_changed(new_facing: int) -> void:
	super._on_facing_changed(new_facing)
	if _probes != null:
		_probes.scale.x = float(new_facing)


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.PATROL:
			if _sprite != null:
				_sprite.speed_scale = 1.0
				_sprite.play(&"walk")
		State.CHASE:
			if _sprite != null:
				_sprite.speed_scale = 1.45
				_sprite.play(&"walk")
		State.ATTACK:
			_lunging = false
			velocity.x = 0.0
			_attack_cooldown_timer = attack_cooldown
			play_telegraph(0.22)
			if _sprite != null:
				_sprite.speed_scale = 1.0
				_sprite.play(&"attack")
			if _anim_player != null and _anim_player.has_animation(&"attack_lunge"):
				_anim_player.play(&"attack_lunge")
			else:
				_perform_lunge()
		State.HURT:
			_lunging = false
			if _anim_player != null:
				_anim_player.stop()
			if _sprite != null:
				_sprite.speed_scale = 1.0
				_sprite.play(&"hurt")
		State.DEAD:
			_lunging = false
			if _anim_player != null:
				_anim_player.stop()


func _on_death_started() -> bool:
	if _sprite == null or _sprite.sprite_frames == null or not _sprite.sprite_frames.has_animation(&"death"):
		return false
	_sprite.speed_scale = 1.0
	_sprite.play(&"death")
	_sprite.animation_finished.connect(_finalize_death, CONNECT_ONE_SHOT)
	return true


func _state_patrol(delta: float) -> void:
	_turn_cooldown_timer = maxf(_turn_cooldown_timer - delta, 0.0)

	if is_on_floor() and _should_turn_around():
		set_facing_direction(-facing_direction)
		_turn_cooldown_timer = ledge_turn_cooldown

	velocity.x = float(facing_direction) * patrol_speed

	if _can_see_player_on_platform():
		change_state(State.CHASE)


func _state_chase(delta: float) -> void:
	_turn_cooldown_timer = maxf(_turn_cooldown_timer - delta, 0.0)
	if not _can_see_player_on_platform():
		change_state(State.PATROL)
		return

	var dx: float = target_player.global_position.x - global_position.x
	if absf(dx) > 4.0:
		set_facing_direction(1 if dx > 0.0 else -1)

	# Stop at ledge edge instead of walking off into hazards.
	if is_on_floor() and _should_turn_around():
		velocity.x = 0.0
	else:
		velocity.x = float(facing_direction) * chase_speed

	if get_distance_to_player() <= attack_range and _attack_cooldown_timer <= 0.0:
		change_state(State.ATTACK)


func _state_attack(delta: float) -> void:
	if _lunging:
		if is_on_floor() and not _ledge_ray.is_colliding():
			velocity.x = 0.0
		else:
			velocity.x = move_toward(velocity.x, 0.0, 260.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 420.0 * delta)


## Invoked by AnimationPlayer `attack_lunge` track after telegraph windup.
func _perform_lunge() -> void:
	if current_state != State.ATTACK:
		return
	_lunging = true
	if is_on_floor() and _ledge_ray.is_colliding():
		velocity.x = float(facing_direction) * lunge_speed


## Invoked by AnimationPlayer at the end of `attack_lunge`.
func _finish_lunge() -> void:
	_lunging = false
	if current_state == State.ATTACK:
		change_state(State.CHASE if _can_see_player_on_platform() else State.PATROL)


func _should_turn_around() -> bool:
	if _turn_cooldown_timer > 0.0:
		return false
	if is_on_wall() or (_wall_ray != null and _wall_ray.is_colliding()):
		return true
	if _ledge_ray != null and not _ledge_ray.is_colliding():
		return true
	return false


func _can_see_player_on_platform() -> bool:
	if target_player == null or not is_instance_valid(target_player):
		return false
	if get_distance_to_player() > chase_range:
		return false
	return absf(target_player.global_position.y - global_position.y) <= vertical_chase_tolerance
