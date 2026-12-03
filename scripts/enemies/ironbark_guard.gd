class_name IronbarkGuard
extends BaseEnemy
## Armored mossy sentinel carrying a frontal ironbark tower shield.
##
## Normal melee attacks from the front are blocked with a metallic clang.
## Break the shield with Ember Crescent, Skyfall Talon (overhead slam), or heavy
## hits (`amount >= 2`), or flank from behind to deal full damage.

@export_group("Guard Movement & Shield")
@export var patrol_speed: float = 28.0
@export var chase_speed: float = 44.0
@export var bash_speed: float = 148.0
@export var bash_windup: float = 0.38
@export var bash_duration: float = 0.26
@export var vertical_chase_tolerance: float = 40.0
@export var shield_block_sfx: AudioStream = null
@export var shield_break_sfx: AudioStream = null

const DEFAULT_SHIELD_BLOCK_SFX: String = "res://assets/audio/sfx/sfx_shield_block.wav"
const DEFAULT_SHIELD_BREAK_SFX: String = "res://assets/audio/sfx/sfx_shield_break.wav"

var shield_intact: bool = true
var _turn_cooldown: float = 0.0
var _bash_phase: int = 0 # 0=windup, 1=charging
var _phase_timer: float = 0.0

@onready var _probes: Node2D = $Probes
@onready var _ledge_ray: RayCast2D = $Probes/LedgeRay
@onready var _wall_ray: RayCast2D = $Probes/WallRay
@onready var _shield_badge: ColorRect = get_node_or_null("Visual/ShieldGlow") as ColorRect
@onready var _sprite: AnimatedSprite2D = get_node_or_null("Visual/Sprite") as AnimatedSprite2D


func _on_enemy_ready() -> void:
	knockback_resistance = 0.65
	telegraph_marker_offset = Vector2(0.0, -34.0)
	if shield_block_sfx == null and ResourceLoader.exists(DEFAULT_SHIELD_BLOCK_SFX):
		shield_block_sfx = load(DEFAULT_SHIELD_BLOCK_SFX) as AudioStream
	if shield_break_sfx == null and ResourceLoader.exists(DEFAULT_SHIELD_BREAK_SFX):
		shield_break_sfx = load(DEFAULT_SHIELD_BREAK_SFX) as AudioStream
	_on_facing_changed(facing_direction)
	_play_anim(&"walk")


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


func _on_facing_changed(new_facing: int) -> void:
	super._on_facing_changed(new_facing)
	if _probes != null:
		_probes.scale.x = float(new_facing)


## Shatters the frontal shield (called by Ember Crescent, Skyfall Talon, or heavy hits).
func break_shield() -> void:
	if not shield_intact or current_state == State.DEAD:
		return
	shield_intact = false
	knockback_resistance = 0.20
	if _shield_badge != null:
		_shield_badge.visible = false
	play_one_shot_sfx(shield_break_sfx, 0.0, 0.05)
	_spawn_shield_shatter_particles()
	Juice.spawn_ring_burst(get_parent(), global_position + Vector2(0.0, -14.0), Color(1.0, 0.78, 0.36, 0.95), 5.0, 24.0, 0.85, 0.26)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -32.0), "BREAK!", Color(1.0, 0.76, 0.28, 1.0))
	Juice.hit_stop(0.06)
	Juice.screen_shake(2.6, 0.16)
	_trigger_hit_flash(Color(1.0, 0.72, 0.28, 1.0), 0.22)
	_hurt_timer = 0.35
	change_state(State.HURT)


func take_damage(amount: int, knockback: Vector2 = Vector2.ZERO, source_position: Vector2 = Vector2.ZERO) -> void:
	if amount <= 0 or current_state == State.DEAD:
		return

	if shield_intact:
		var from_above: bool = source_position != Vector2.ZERO and source_position.y < global_position.y - 18.0
		var from_front: bool = true
		if source_position != Vector2.ZERO:
			var dx: float = source_position.x - global_position.x
			from_front = (dx * float(facing_direction)) >= -4.0

		# Overhead plunges (Skyfall Talon) or heavy skill hits shatter the shield immediately.
		if from_above or amount >= 2:
			break_shield()
			super.take_damage(amount, knockback, source_position)
			return

		# Standard frontal strikes are blocked with metallic clang + recoil.
		if from_front:
			play_one_shot_sfx(shield_block_sfx, -1.0, 0.06)
			_trigger_hit_flash(Color(0.86, 0.92, 1.0, 1.0), 0.10)
			Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -28.0), "BLOCKED", Color(0.76, 0.84, 0.94, 1.0))
			velocity.x = -float(facing_direction) * 32.0
			Juice.screen_shake(1.2, 0.08)
			return

	super.take_damage(amount, knockback, source_position)


func _enter_state(state: State, _previous_state: State) -> void:
	match state:
		State.PATROL:
			_play_anim(&"walk", 0.9)
		State.CHASE:
			_play_anim(&"walk", 1.3)
		State.ATTACK:
			_bash_phase = 0
			_phase_timer = bash_windup
			_attack_cooldown_timer = attack_cooldown
			velocity.x = 0.0
			_play_anim(&"attack", 1.0)
			play_telegraph(bash_windup, Color(1.0, 0.82, 0.30, 1.0))
		State.HURT:
			_play_anim(&"hurt", 1.0)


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

	var dx: float = target_player.global_position.x - global_position.x
	if absf(dx) > 6.0:
		set_facing_direction(1 if dx > 0.0 else -1)

	if is_on_floor() and _should_turn_around():
		velocity.x = 0.0
	else:
		velocity.x = float(facing_direction) * chase_speed

	if get_distance_to_player() <= attack_range and _attack_cooldown_timer <= 0.0:
		change_state(State.ATTACK)


func _state_attack(delta: float) -> void:
	_phase_timer -= delta
	if _bash_phase == 0:
		velocity.x = move_toward(velocity.x, 0.0, 380.0 * delta)
		if _phase_timer <= 0.0:
			_bash_phase = 1
			_phase_timer = bash_duration
			if is_on_floor() and _ledge_ray != null and _ledge_ray.is_colliding():
				velocity.x = float(facing_direction) * bash_speed
	else:
		if is_on_floor() and _ledge_ray != null and not _ledge_ray.is_colliding():
			velocity.x = 0.0
		else:
			velocity.x = move_toward(velocity.x, 0.0, 260.0 * delta)
		if _phase_timer <= 0.0:
			change_state(State.CHASE if _can_see_player() else State.PATROL)


func _should_turn_around() -> bool:
	if _turn_cooldown > 0.0:
		return false
	if is_on_wall() or (_wall_ray != null and _wall_ray.is_colliding()):
		return true
	if _ledge_ray != null and not _ledge_ray.is_colliding():
		return true
	return false


func _can_see_player() -> bool:
	if target_player == null or not is_instance_valid(target_player):
		return false
	if get_distance_to_player() > chase_range:
		return false
	return absf(target_player.global_position.y - global_position.y) <= vertical_chase_tolerance


func _spawn_shield_shatter_particles() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var burst: CPUParticles2D = CPUParticles2D.new()
	burst.global_position = global_position + Vector2(float(facing_direction) * 10.0, -14.0)
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = 16
	burst.lifetime = 0.48
	burst.spread = 160.0
	burst.initial_velocity_min = 55.0
	burst.initial_velocity_max = 135.0
	burst.gravity = Vector2(0.0, 280.0)
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 4.0
	burst.color = Color(0.84, 0.62, 0.36, 1.0)
	host.add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)
