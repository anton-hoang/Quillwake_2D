class_name SporeSpitter
extends BaseEnemy
## Stationary rooted toxic blossom that telegraphs and fires aimed spore projectiles.

@export_group("Spitter Turret")
@export var projectile_scene: PackedScene
@export var projectile_speed: float = 96.0
@export var windup_duration: float = 0.42
@export var recover_duration: float = 0.25
@export_range(1, 3, 1) var volley_count: int = 1
@export var volley_spread_deg: float = 14.0

var _fired: bool = false
var _phase_timer: float = 0.0
var _sway_time: float = 0.0

@onready var _muzzle: Marker2D = $Muzzle
@onready var _sprite: AnimatedSprite2D = get_node_or_null("Visual/Sprite") as AnimatedSprite2D


func _on_enemy_ready() -> void:
	knockback_resistance = 1.0
	telegraph_marker_offset = Vector2(0.0, -30.0)
	_play_anim(&"idle")


func _play_anim(anim_name: StringName, speed: float = 1.0) -> void:
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(anim_name):
		_sprite.speed_scale = speed
		if _sprite.animation != anim_name or not _sprite.is_playing():
			_sprite.play(anim_name)


func _on_death_started() -> bool:
	if _sprite == null or _sprite.sprite_frames == null or not _sprite.sprite_frames.has_animation(&"death"):
		return false
	_sprite.speed_scale = 1.0
	_sprite.play(&"death")
	_sprite.animation_finished.connect(_finalize_death, CONNECT_ONE_SHOT)
	return true


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.PATROL, State.CHASE:
			_play_anim(&"idle", 1.2 if state == State.CHASE else 0.9)
		State.ATTACK:
			_fired = false
			_phase_timer = windup_duration
			_attack_cooldown_timer = attack_cooldown
			_play_anim(&"attack", 1.0)
			play_telegraph(windup_duration, Color(0.68, 1.0, 0.42, 1.0))
		State.HURT:
			_play_anim(&"hurt", 1.0)


func _state_patrol(delta: float) -> void:
	velocity.x = 0.0
	_sway_time += delta * 2.2
	if get_distance_to_player() <= chase_range:
		change_state(State.CHASE)


func _state_chase(_delta: float) -> void:
	velocity.x = 0.0
	if get_distance_to_player() > chase_range * 1.15:
		change_state(State.PATROL)
		return

	if target_player != null and is_instance_valid(target_player):
		var dx: float = target_player.global_position.x - global_position.x
		if absf(dx) > 4.0:
			set_facing_direction(1 if dx > 0.0 else -1)

	if _attack_cooldown_timer <= 0.0:
		change_state(State.ATTACK)


func _state_attack(delta: float) -> void:
	velocity.x = 0.0
	_phase_timer -= delta
	if not _fired:
		if _phase_timer <= 0.0:
			_fired = true
			_phase_timer = recover_duration
			_fire_volley()
	else:
		if _phase_timer <= 0.0:
			change_state(State.CHASE if get_distance_to_player() <= chase_range else State.PATROL)


func _fire_volley() -> void:
	if projectile_scene == null:
		return
	var host: Node = get_parent()
	if host == null:
		return

	var origin: Vector2 = _muzzle.global_position if _muzzle != null else (global_position + Vector2(float(facing_direction) * 8.0, -16.0))
	var base_aim: Vector2 = Vector2(float(facing_direction), -0.1)
	if target_player != null and is_instance_valid(target_player):
		base_aim = (target_player.global_position + Vector2(0.0, -10.0)) - origin
	if base_aim.is_zero_approx():
		base_aim = Vector2(float(facing_direction), 0.0)
	base_aim = base_aim.normalized()

	var count: int = maxi(volley_count, 1)
	var half: float = float(count - 1) * 0.5
	for i: int in range(count):
		var offset_rad: float = deg_to_rad((float(i) - half) * volley_spread_deg)
		var dir: Vector2 = base_aim.rotated(offset_rad)
		var shot: Node = projectile_scene.instantiate()
		if shot is EnemySporeProjectile:
			var proj: EnemySporeProjectile = shot as EnemySporeProjectile
			proj.global_position = origin
			proj.launch(dir, projectile_speed, 0.0)
		host.add_child(shot)
