class_name CeilingDropper
extends BaseEnemy
## Ambush stalker that clings to ceilings and slams straight down when the player passes below.

enum DropPhase {
	PERCHED,
	TELEGRAPH,
	FALLING,
	RECOVERING,
	RETURNING,
}

@export_group("Ceiling Ambush")
@export var trigger_half_width: float = 34.0
@export var trigger_depth: float = 256.0
@export var telegraph_duration: float = 0.26
@export var drop_speed: float = 250.0
@export var grounded_recovery: float = 0.75
@export var return_speed: float = 70.0

var _perch_position: Vector2 = Vector2.ZERO
var _drop_phase: DropPhase = DropPhase.PERCHED
var _phase_timer: float = 0.0

@onready var _anim_player: AnimationPlayer = $AnimationPlayer


func _on_enemy_ready() -> void:
	uses_gravity = false
	_perch_position = global_position
	_drop_phase = DropPhase.PERCHED


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.ATTACK:
			_drop_phase = DropPhase.TELEGRAPH
			_phase_timer = telegraph_duration
			velocity = Vector2.ZERO
			play_telegraph(telegraph_duration)
			if _anim_player != null and _anim_player.has_animation(&"drop_telegraph"):
				_anim_player.speed_scale = 0.26 / maxf(telegraph_duration, 0.05)
				_anim_player.play(&"drop_telegraph")
		State.PATROL:
			_drop_phase = DropPhase.PERCHED
			velocity = Vector2.ZERO
			uses_gravity = false
		State.HURT, State.DEAD:
			if _anim_player != null:
				_anim_player.stop()


func _state_patrol(_delta: float) -> void:
	velocity = Vector2.ZERO
	if _attack_cooldown_timer <= 0.0 and _is_player_underneath():
		change_state(State.ATTACK)


func _state_chase(_delta: float) -> void:
	# Returning to ceiling perch uses CHASE state.
	uses_gravity = false
	var to_perch: Vector2 = _perch_position - global_position
	if to_perch.length() <= 3.0 or is_on_ceiling():
		global_position = _perch_position
		_attack_cooldown_timer = attack_cooldown
		change_state(State.PATROL)
		return
	velocity = to_perch.normalized() * return_speed


func _state_attack(delta: float) -> void:
	match _drop_phase:
		DropPhase.TELEGRAPH:
			velocity = Vector2.ZERO
			_phase_timer -= delta
			if _phase_timer <= 0.0:
				_begin_drop()
		DropPhase.FALLING:
			velocity = Vector2(0.0, drop_speed)
			if is_on_floor():
				velocity = Vector2.ZERO
				_drop_phase = DropPhase.RECOVERING
				_phase_timer = grounded_recovery
		DropPhase.RECOVERING:
			velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
			_phase_timer -= delta
			if _phase_timer <= 0.0:
				change_state(State.CHASE)


## Invoked when telegraph completes (can also be triggered by AnimationPlayer).
func _begin_drop() -> void:
	if current_state != State.ATTACK or _drop_phase != DropPhase.TELEGRAPH:
		return
	_drop_phase = DropPhase.FALLING
	velocity = Vector2(0.0, drop_speed)


func _is_player_underneath() -> bool:
	if target_player == null or not is_instance_valid(target_player):
		return false
	var diff: Vector2 = target_player.global_position - global_position
	return absf(diff.x) <= trigger_half_width and diff.y >= 8.0 and diff.y <= trigger_depth
