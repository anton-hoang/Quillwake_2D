class_name RustboundWarden
extends BaseEnemy
## Mini-Boss guarding the Rootsnare Shrine in Rust Foundry.
##
## Alternates between two telegraphed attacks:
## 1. Furnace Dash Slash: golden-red `!` windup -> high-speed horizontal rush.
## 2. Anvil Leap Slam: leaps toward player's X -> slams floor with twin ember shockwaves.

@export_group("Mini-Boss Config")
@export var miniboss_flag: StringName = &"miniboss_rustbound_warden_defeated"
@export var walk_speed: float = 54.0
@export var dash_speed: float = 215.0
@export var dash_windup: float = 0.45
@export var dash_duration: float = 0.34
@export var leap_windup: float = 0.40
@export var leap_velocity_y: float = -295.0
@export var shockwave_scene: PackedScene
@export var shockwave_speed: float = 128.0
@export var slam_sfx: AudioStream = null

const DEFAULT_SLAM_SFX: String = "res://assets/audio/sfx/sfx_skill_skyfall_impact.mp3"

var _attack_pattern: int = 0 # 0=dash, 1=leap_slam
var _attack_step: int = 0    # 0=windup, 1=active, 2=recover
var _step_timer: float = 0.0
var _engaged: bool = false
var _hp_bar_bg: ColorRect = null
var _hp_bar_fill: ColorRect = null

@onready var _sprite: AnimatedSprite2D = get_node_or_null("Visual/Sprite") as AnimatedSprite2D


func _on_enemy_ready() -> void:
	boss_immune = true
	knockback_resistance = 0.85
	telegraph_marker_offset = Vector2(0.0, -48.0)

	if not String(miniboss_flag).is_empty() and GameState.get_flag(miniboss_flag):
		queue_free()
		return

	if slam_sfx == null and ResourceLoader.exists(DEFAULT_SLAM_SFX):
		slam_sfx = load(DEFAULT_SLAM_SFX) as AudioStream

	_build_overhead_hp_bar()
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


func take_damage(amount: int, knockback: Vector2 = Vector2.ZERO, source_position: Vector2 = Vector2.ZERO) -> void:
	_engaged = true
	super.take_damage(amount, knockback, source_position)
	_update_overhead_hp_bar()


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.PATROL:
			_play_anim(&"idle", 1.0)
		State.CHASE:
			_play_anim(&"walk", 1.15)
		State.ATTACK:
			_attack_step = 0
			_attack_cooldown_timer = attack_cooldown
			velocity.x = 0.0
			var windup: float = dash_windup if _attack_pattern == 0 else leap_windup
			_step_timer = windup
			_play_anim(&"attack", 1.0)
			play_telegraph(windup, Color(1.0, 0.56, 0.24, 1.0))
		State.HURT:
			_play_anim(&"hurt", 1.0)


func _state_patrol(_delta: float) -> void:
	velocity.x = 0.0
	if get_distance_to_player() <= chase_range:
		_engaged = true
		_update_overhead_hp_bar()
		change_state(State.CHASE)


func _state_chase(_delta: float) -> void:
	if target_player == null or not is_instance_valid(target_player):
		change_state(State.PATROL)
		return
	if get_distance_to_player() > chase_range * 1.45:
		change_state(State.PATROL)
		return

	var dx: float = target_player.global_position.x - global_position.x
	if absf(dx) > 6.0:
		set_facing_direction(1 if dx > 0.0 else -1)

	velocity.x = float(facing_direction) * walk_speed
	if _attack_cooldown_timer <= 0.0 and get_distance_to_player() <= attack_range:
		change_state(State.ATTACK)


func _state_attack(delta: float) -> void:
	if _attack_pattern == 0:
		_update_dash_slash(delta)
	else:
		_update_leap_slam(delta)


func _update_dash_slash(delta: float) -> void:
	_step_timer -= delta
	match _attack_step:
		0: # Windup
			velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
			if _step_timer <= 0.0:
				_attack_step = 1
				_step_timer = dash_duration
				if target_player != null and is_instance_valid(target_player):
					set_facing_direction(1 if target_player.global_position.x >= global_position.x else -1)
				velocity.x = float(facing_direction) * dash_speed
		1: # Dashing
			if is_on_wall() or _step_timer <= 0.0:
				_attack_step = 2
				_step_timer = 0.30
				velocity.x = 0.0
		_: # Recover
			velocity.x = move_toward(velocity.x, 0.0, 420.0 * delta)
			if _step_timer <= 0.0:
				_attack_pattern = 1
				change_state(State.CHASE)


func _update_leap_slam(delta: float) -> void:
	_step_timer -= delta
	match _attack_step:
		0: # Windup
			velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)
			if _step_timer <= 0.0:
				_attack_step = 1
				var jump_vx: float = float(facing_direction) * 95.0
				if target_player != null and is_instance_valid(target_player):
					var dx: float = target_player.global_position.x - global_position.x
					set_facing_direction(1 if dx >= 0.0 else -1)
					jump_vx = clampf(dx * 1.4, -145.0, 145.0)
				velocity = Vector2(jump_vx, leap_velocity_y)
		1: # Airborne until landing
			if velocity.y > 0.0 and is_on_floor():
				velocity = Vector2.ZERO
				_attack_step = 2
				_step_timer = 0.42
				play_one_shot_sfx(slam_sfx, -1.0, 0.05)
				Juice.screen_shake(3.4, 0.22)
				_spawn_ground_shockwaves()
		_: # Recover
			velocity.x = move_toward(velocity.x, 0.0, 420.0 * delta)
			if _step_timer <= 0.0:
				_attack_pattern = 0
				change_state(State.CHASE)


func _spawn_ground_shockwaves() -> void:
	if shockwave_scene == null:
		return
	var host: Node = get_parent()
	if host == null:
		return
	for dir_x: float in [-1.0, 1.0]:
		var wave_node: Node = shockwave_scene.instantiate()
		if wave_node is EnemySporeProjectile:
			var proj: EnemySporeProjectile = wave_node as EnemySporeProjectile
			proj.global_position = global_position + Vector2(dir_x * 16.0, -7.0)
			proj.modulate = Color(1.0, 0.56, 0.22, 1.0)
			proj.launch(Vector2(dir_x, 0.0), shockwave_speed, 0.0)
		host.add_child(wave_node)


func _finalize_death() -> void:
	if not String(miniboss_flag).is_empty():
		GameState.set_flag(miniboss_flag, true)
		if SaveManager != null:
			SaveManager.save_game(SaveManager.active_slot)
	Juice.hit_stop(0.10)
	Juice.screen_shake(4.0, 0.30)
	super._finalize_death()


func _build_overhead_hp_bar() -> void:
	_hp_bar_bg = ColorRect.new()
	_hp_bar_bg.name = "MiniBossHpBg"
	_hp_bar_bg.color = Color(0.08, 0.05, 0.05, 0.88)
	_hp_bar_bg.size = Vector2(36.0, 4.0)
	_hp_bar_bg.position = Vector2(-18.0, -48.0)
	_hp_bar_bg.visible = false
	add_child(_hp_bar_bg)

	_hp_bar_fill = ColorRect.new()
	_hp_bar_fill.name = "MiniBossHpFill"
	_hp_bar_fill.color = Color(0.95, 0.36, 0.18, 1.0)
	_hp_bar_fill.size = Vector2(34.0, 2.0)
	_hp_bar_fill.position = Vector2(1.0, 1.0)
	_hp_bar_bg.add_child(_hp_bar_fill)


func _update_overhead_hp_bar() -> void:
	if _hp_bar_bg == null or _hp_bar_fill == null:
		return
	_hp_bar_bg.visible = _engaged and health > 0
	var ratio: float = clampf(float(health) / float(maxi(max_health, 1)), 0.0, 1.0)
	_hp_bar_fill.size.x = roundf(34.0 * ratio)
