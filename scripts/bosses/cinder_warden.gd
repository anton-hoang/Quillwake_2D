class_name CinderWarden
extends "res://scripts/bosses/base_boss.gd"
## Boss #2: The Cinder Warden — Iron Stag Knight with flaming antlers, molten chest core,
## flaming halberd, and ember-runed shield.
##
## Phase 1 (100%..55% HP): HalberdCharge, EmberCleave, ShieldParry (-> CounterSlash or Stagger).
## Phase 2 (< 55% HP): Faster cadence + AntlerPyre (halberd slam + 3 telegraphed ember pillars).

enum BossState {
	INACTIVE,
	INTRO,
	IDLE,
	CHARGE_TELEGRAPH,
	CHARGE,
	CLEAVE_TELEGRAPH,
	CLEAVE_ACTIVE,
	PARRY_STANCE,
	COUNTER_SLASH,
	PYRE_TELEGRAPH,
	PYRE_ACTIVE,
	NOVA_TELEGRAPH,
	NOVA_ACTIVE,
	FINISHER_COMBO,
	STAGGER,
	RECOVER,
	PHASE_TRANSITION,
	DEAD,
}

enum AttackType {
	HALBERD_CHARGE,
	DOUBLE_CHARGE,
	EMBER_CLEAVE,
	SHIELD_PARRY,
	ANTLER_PYRE,
	EMBER_NOVA,
	FINISHER_COMBO,
}

const VFX_BURST_SCENE: PackedScene = preload("res://scenes/props/VfxBurst.tscn")
const DEFAULT_ROAR_SFX: String = "res://assets/audio/sfx/sfx_boss_roar.wav"
const SFX_PHASE_STING: String = "res://assets/audio/sfx/sfx_boss_phase_sting.wav"
const BGM_PHASE_1_2_PATH: String = "res://assets/audio/bgm_cinder_warden_p1_p2.mp3"
const BGM_PHASE_3_PATH: String = "res://assets/audio/bgm_cinder_warden_p3.mp3"
const SFX_SHIELD_BLOCK: String = "res://assets/audio/sfx/sfx_shield_block.wav"
const SFX_SHIELD_BREAK: String = "res://assets/audio/sfx/sfx_shield_break.wav"
const SFX_HALBERD_SWING: String = "res://assets/audio/sfx/sfx_attack_combo_2.mp3"
const SFX_EMBER_WAVE: String = "res://assets/audio/sfx/sfx_skill_ember_crescent.mp3"
const SFX_PYRE_SLAM: String = "res://assets/audio/sfx/sfx_skill_skyfall_impact.mp3"
const SFX_CORE_CRIT: String = "res://assets/audio/sfx/sfx_attack_hit.mp3"
const SFX_DASH_CHARGE: String = "res://assets/audio/sfx/sfx_dash.mp3"
const SFX_VICTORY_STINGER: String = "res://assets/audio/sfx/sfx_skill_unlock.wav"

@export_group("Vitals & Rewards")
@export var base_max_health: int = 36
@export var ember_shard_pickup_id: StringName = &"boss_cinder_warden_ember_shard"
@export var reward_moss_orbs: int = 50
@export_range(0.4, 0.85, 0.05) var phase2_hp_ratio: float = 0.65
@export_range(0.15, 0.55, 0.05) var phase3_hp_ratio: float = 0.30
@export_range(1.1, 2.5, 0.05) var crit_damage_multiplier: float = 1.5

@export_group("Arena Bounds")
@export var arena_left_x: float = 112.0
@export var arena_right_x: float = 560.0
@export var arena_floor_y: float = 224.0

@export_group("Combat Tuning")
@export var charge_speed: float = 340.0
@export var counter_lunge_speed: float = 390.0
@export var ember_wave_speed: float = 215.0
@export var parry_stance_duration: float = 1.0
@export var stagger_duration: float = 1.8

@export_group("Boss Audio")
@export var roar_sfx: AudioStream = null

var boss_state: BossState = BossState.INACTIVE

var _timer: float = 0.0
var _trail_timer: float = 0.0
var _substep: int = 0
var _last_attack: int = -1
var _consecutive_repeats: int = 0
var _invulnerable: bool = false
var _charges_remaining: int = 1
var _phase3_opener_done: bool = false
var _phase3_attack_counter: int = 0
var _finisher_step: int = 0
var _spawn_origin: Vector2 = Vector2.ZERO
var _death_slowmo_active: bool = false
var _spawned_hazards: Array[Node] = []

var _sfx_shield_block: AudioStream = null
var _sfx_shield_break: AudioStream = null
var _sfx_halberd_swing: AudioStream = null
var _sfx_ember_wave: AudioStream = null
var _sfx_pyre_slam: AudioStream = null
var _sfx_core_crit: AudioStream = null
var _sfx_dash_charge: AudioStream = null
var _sfx_victory_stinger: AudioStream = null
var _sfx_phase_sting: AudioStream = null
var _bgm_phase_1_2: AudioStream = null
var _bgm_phase_3: AudioStream = null
var _telegraph_nodes: Array[Node] = []

@onready var _visual: Node2D = $Visual
@onready var _sprite: AnimatedSprite2D = $Visual/Sprite
@onready var _halberd_hitbox: Area2D = $Visual/HalberdHitbox
@onready var _halberd_shape: CollisionShape2D = $Visual/HalberdHitbox/CollisionShape2D
@onready var _hurtbox_shape: CollisionShape2D = $Hurtbox/CollisionShape2D
@onready var _contact_shape: CollisionShape2D = $ContactDamageArea/CollisionShape2D
@onready var _aura_particles: CPUParticles2D = $EmberAuraParticles
@onready var _burst_particles: CPUParticles2D = $BurstParticles
@onready var _core_light: LightFlicker = $CoreLight


func _on_boss_ready() -> void:
	boss_id = &"cinder_warden"
	boss_display_name = "THE CINDER WARDEN"
	boss_flag = &"cinder_warden_defeated"

	uses_gravity = true
	gravity = 1100.0
	max_fall_speed = 420.0
	knockback_resistance = 1.0
	boss_immune = true
	outline_color = Color(0.08, 0.05, 0.05, 1.0)
	telegraph_marker_offset = Vector2(0.0, -68.0)

	add_to_group(&"enemies")
	add_to_group(&"bosses")

	_spawn_origin = global_position

	if GameState.get_flag(boss_flag) and not GameState.challenge_mode_active:
		queue_free()
		return

	max_health = base_max_health + (10 if GameState.challenge_mode_active else 0)
	health = max_health
	contact_damage = 0
	if _contact_area != null:
		_contact_area.collision_layer = 0
		_contact_area.set_meta(&"damage", 0)
		if "damage" in _contact_area:
			_contact_area.set("damage", 0)
	if _contact_shape != null:
		_contact_shape.set_deferred(&"disabled", true)

	_load_boss_audio()
	_set_halberd_hitbox_active(false, _get_attack_damage())
	_set_core_light_mode(&"normal")

	if _sprite != null:
		_sprite.animation_finished.connect(_on_sprite_animation_finished)
	_play_anim(&"idle")
	set_facing_direction(-1)
	health_changed.emit(health, max_health)


func _exit_tree() -> void:
	if _death_slowmo_active:
		Engine.time_scale = 1.0
		_death_slowmo_active = false
	_clear_spawned_hazards()
	_clear_telegraph_visuals()


func _physics_process(delta: float) -> void:
	_update_hit_flash(delta)
	_refresh_target_player()

	if uses_gravity and not is_on_floor():
		velocity.y = minf(velocity.y + gravity * delta, max_fall_speed)

	if boss_state == BossState.DEAD:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		move_and_slide()
		return

	if not encounter_active or boss_state == BossState.INACTIVE:
		velocity.x = 0.0
		move_and_slide()
		return

	var speed_mult: float = get_speed_multiplier()
	var tick_delta: float = delta * speed_mult
	_timer -= tick_delta

	match boss_state:
		BossState.INTRO:
			velocity.x = 0.0
			if _timer <= 0.0:
				_enter_idle(0.45)
		BossState.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_face_player()
			if _timer <= 0.0:
				_pick_and_start_next_attack()
		BossState.CHARGE_TELEGRAPH:
			velocity.x = 0.0
			if _timer <= 0.0:
				_begin_charge()
		BossState.CHARGE:
			_process_charge(tick_delta, speed_mult)
		BossState.CLEAVE_TELEGRAPH:
			velocity.x = 0.0
			if _timer <= 0.0:
				_begin_cleave()
		BossState.CLEAVE_ACTIVE:
			velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
			if _substep == 0 and _timer <= 0.14:
				_substep = 1
				_set_halberd_hitbox_active(false, _get_attack_damage())
			if _timer <= 0.0:
				_enter_recover(0.42 if current_phase == 1 else 0.32)
		BossState.PARRY_STANCE:
			velocity.x = 0.0
			if _timer <= 0.0:
				_enter_stagger(stagger_duration if current_phase == 1 else stagger_duration * 0.85)
		BossState.COUNTER_SLASH:
			_process_counter_slash(tick_delta, speed_mult)
		BossState.PYRE_TELEGRAPH:
			velocity.x = 0.0
			if _timer <= 0.0:
				_begin_antler_pyre()
		BossState.PYRE_ACTIVE:
			velocity.x = 0.0
			if _timer <= 0.0:
				_enter_recover(0.55 if current_phase == 2 else 0.38)
		BossState.NOVA_TELEGRAPH:
			velocity.x = 0.0
			if _timer <= 0.0:
				_begin_ember_nova()
		BossState.NOVA_ACTIVE:
			velocity.x = 0.0
			if _timer <= 0.0:
				_enter_recover(0.42)
		BossState.FINISHER_COMBO:
			_process_finisher_combo(tick_delta, speed_mult)
		BossState.STAGGER:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			if _timer <= 0.0:
				_end_stagger()
		BossState.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			if _timer <= 0.0:
				_enter_idle(0.38 if current_phase == 1 else 0.24)
		BossState.PHASE_TRANSITION:
			velocity.x = 0.0
			if _timer <= 0.0:
				_invulnerable = false
				if current_phase >= 3 and not _phase3_opener_done:
					_pick_and_start_next_attack()
				else:
					_enter_idle(0.28)

	move_and_slide()
	if global_position.x < arena_left_x or global_position.x > arena_right_x:
		global_position.x = clampf(global_position.x, arena_left_x, arena_right_x)
		if boss_state == BossState.CHARGE or boss_state == BossState.COUNTER_SLASH:
			velocity.x = 0.0


## Starts the boss encounter (called by BossArena when the player crosses TriggerZone).
func start_encounter() -> void:
	if encounter_active or boss_state == BossState.DEAD:
		return
	super.start_encounter()
	_invulnerable = false
	_last_attack = -1
	_consecutive_repeats = 0
	_face_player()

	boss_state = BossState.INTRO
	_timer = 0.72

	EventBus.boss_started.emit(boss_id, boss_display_name, max_health)
	EventBus.boss_health_changed.emit(boss_id, health, max_health)
	var ticks: Array[float] = [phase2_hp_ratio, phase3_hp_ratio]
	EventBus.boss_phase_ticks_changed.emit(boss_id, ticks)
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_phase3_opener_done = false
	_phase3_attack_counter = 0
	_charges_remaining = 1
	if MusicManager != null and _bgm_phase_1_2 != null:
		MusicManager.play_boss_music(_bgm_phase_1_2, null, 0.45)

	_play_anim(&"telegraph")
	play_one_shot_sfx(roar_sfx, -1.0, 0.03)
	_trigger_burst(Color(1.0, 0.58, 0.16, 1.0))
	Juice.screen_shake(3.2, 0.36)


## Resets the boss back to pre-encounter state if the player dies in the arena.
func reset_boss() -> void:
	super.reset_boss()
	_clear_spawned_hazards()
	_clear_telegraph_visuals()
	global_position = _spawn_origin
	velocity = Vector2.ZERO
	boss_state = BossState.INACTIVE
	_timer = 0.0
	_substep = 0
	_invulnerable = false
	_last_attack = -1
	_consecutive_repeats = 0
	_set_halberd_hitbox_active(false, _get_attack_damage())
	_set_core_light_mode(&"normal")
	if _hurtbox_shape != null:
		_hurtbox_shape.set_deferred(&"disabled", false)
	if _contact_shape != null:
		_contact_shape.set_deferred(&"disabled", true)
	if _aura_particles != null:
		_aura_particles.amount = 20
		_aura_particles.speed_scale = 1.0
		_aura_particles.scale_amount_max = 3.0
		_aura_particles.color = Color(1.0, 0.56, 0.16, 0.85)
		_aura_particles.emitting = true
	modulate = Color.WHITE
	if _sprite != null:
		_sprite.modulate = Color.WHITE
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_apply_arena_mood(false)
	set_facing_direction(-1)
	_play_anim(&"idle")


## Applies melee or special-skill damage, handling ShieldParry counter & Stagger molten-core crits.
func take_damage(amount: int, _knockback: Vector2 = Vector2.ZERO, _source_position: Vector2 = Vector2.ZERO) -> void:
	if not encounter_active or boss_state == BossState.DEAD or _invulnerable or amount <= 0:
		return

	if boss_state == BossState.PARRY_STANCE:
		_trigger_counter_slash()
		return

	var is_crit: bool = (boss_state == BossState.STAGGER)
	var applied_damage: int = amount
	if is_crit:
		applied_damage = maxi(int(roundf(float(amount) * crit_damage_multiplier)), amount + 1)

	health = maxi(health - applied_damage, 0)
	health_changed.emit(health, max_health)
	EventBus.boss_health_changed.emit(boss_id, health, max_health)

	if is_crit:
		_trigger_hit_flash(Color(1.0, 0.92, 0.35, 1.0), 0.16)
		_spawn_vfx(&"hit_spark", global_position + Vector2(0.0, -32.0), facing_direction < 0, Color(1.0, 0.88, 0.22, 1.0), Vector2(1.45, 1.45))
		_trigger_burst(Color(1.0, 0.86, 0.22, 1.0))
		play_one_shot_sfx(_sfx_core_crit, -1.0, 0.04)
		Juice.hit_stop(0.05)
		Juice.screen_shake(4.0, 0.16)
		Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -58.0), "-%d CRIT!" % applied_damage, Color(1.0, 0.9, 0.28, 1.0))
	else:
		_trigger_hit_flash()
		_spawn_vfx(&"hit_spark", global_position + Vector2(0.0, -30.0), facing_direction < 0, Color(1.0, 0.62, 0.22, 1.0))
		Juice.screen_shake(2.4, 0.10)
		Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -52.0), "-%d" % applied_damage, Color(0.98, 0.94, 0.86, 1.0))

	if health > 0:
		play_one_shot_sfx(hurt_sfx, -2.5, 0.06)

	if health <= 0:
		_enter_dead_state()
		return

	if boss_state == BossState.IDLE or boss_state == BossState.RECOVER:
		_play_anim(&"hurt")

	var hp_ratio: float = float(health) / float(maxi(max_health, 1))
	if current_phase < 3 and hp_ratio <= phase3_hp_ratio:
		_enter_phase_transition(3)
	elif current_phase < 2 and hp_ratio <= phase2_hp_ratio:
		_enter_phase_transition(2)


## Bosses are immune to full Root CC (Rootsnare triggers a 0.4s micro-stagger instead).
func apply_root_or_stagger(_effect_id: StringName, _root_duration: float, stagger_duration_override: float = 0.4) -> bool:
	if not encounter_active or boss_state == BossState.DEAD:
		return false

	var micro: float = maxf(stagger_duration_override, 0.4)
	if boss_state == BossState.IDLE or boss_state == BossState.RECOVER:
		_timer += micro
	elif boss_state == BossState.CHARGE_TELEGRAPH or boss_state == BossState.CLEAVE_TELEGRAPH or boss_state == BossState.PYRE_TELEGRAPH:
		_timer += micro * 0.5

	_trigger_hit_flash(Color(0.65, 0.96, 0.58, 1.0), 0.16)
	_trigger_burst(Color(0.65, 0.96, 0.58, 1.0))
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -64.0), "MICRO-STAGGER", Color(0.74, 0.98, 0.64, 1.0))
	return false


# ---------------------------------------------------------------------------
# Attack Selection & State Transitions
# ---------------------------------------------------------------------------

func _pick_and_start_next_attack() -> void:
	if current_phase >= 3:
		if not _phase3_opener_done:
			_phase3_opener_done = true
			_phase3_attack_counter = 0
			_start_finisher_combo()
			return
		_phase3_attack_counter += 1
		if _phase3_attack_counter >= 3:
			_phase3_attack_counter = 0
			_start_finisher_combo()
			return

	var candidates: Array[int] = [
		AttackType.HALBERD_CHARGE,
		AttackType.EMBER_CLEAVE,
		AttackType.SHIELD_PARRY,
	]
	if current_phase >= 2:
		candidates.append(AttackType.ANTLER_PYRE)
		candidates.append(AttackType.DOUBLE_CHARGE)
	if current_phase >= 3:
		candidates.append(AttackType.EMBER_NOVA)

	# Favor EmberCleave when the player is within melee range, while preventing 3 repeats in a row.
	var dist: float = get_distance_to_player()
	var chosen: int = AttackType.HALBERD_CHARGE
	if dist <= 84.0 and randf() < 0.48 and not (_last_attack == AttackType.EMBER_CLEAVE and _consecutive_repeats >= 2):
		chosen = AttackType.EMBER_CLEAVE
	else:
		var pool: Array[int] = []
		for atk: int in candidates:
			if _consecutive_repeats >= 2 and atk == _last_attack:
				continue
			pool.append(atk)
		if pool.is_empty():
			pool = candidates
		chosen = pool[randi() % pool.size()]

	if chosen == _last_attack:
		_consecutive_repeats += 1
	else:
		_last_attack = chosen
		_consecutive_repeats = 1

	match chosen:
		AttackType.HALBERD_CHARGE:
			_charges_remaining = 1
			_start_charge_telegraph()
		AttackType.DOUBLE_CHARGE:
			_charges_remaining = 2
			_start_charge_telegraph()
		AttackType.EMBER_CLEAVE:
			_start_cleave_telegraph()
		AttackType.SHIELD_PARRY:
			_start_parry_stance()
		AttackType.ANTLER_PYRE:
			_start_pyre_telegraph()
		AttackType.EMBER_NOVA:
			_start_nova_telegraph()


func _enter_idle(duration: float) -> void:
	boss_state = BossState.IDLE
	_timer = duration
	_clear_telegraph_visuals()
	_set_halberd_hitbox_active(false, _get_attack_damage())
	_play_anim(&"idle", 1.35 if current_phase >= 3 else (1.15 if current_phase == 2 else 1.0))


func _enter_recover(duration: float) -> void:
	boss_state = BossState.RECOVER
	_timer = duration
	_clear_telegraph_visuals()
	_set_halberd_hitbox_active(false, _get_attack_damage())
	_play_anim(&"idle", 1.35 if current_phase >= 3 else (1.15 if current_phase == 2 else 1.0))


func _enter_phase_transition(new_phase: int) -> void:
	current_phase = new_phase
	boss_state = BossState.PHASE_TRANSITION
	_timer = 1.45 if new_phase >= 3 else 0.95
	_invulnerable = true
	_clear_telegraph_visuals()
	_clear_spawned_hazards()
	_set_halberd_hitbox_active(false, _get_attack_damage())
	_set_core_light_mode(&"inferno" if new_phase >= 3 else &"enraged")
	if _aura_particles != null:
		_aura_particles.amount = 52 if new_phase >= 3 else 28
		_aura_particles.speed_scale = 1.85 if new_phase >= 3 else 1.25
		_aura_particles.scale_amount_max = 4.2 if new_phase >= 3 else 3.4
		_aura_particles.color = Color(1.0, 0.28, 0.08, 0.98) if new_phase >= 3 else Color(1.0, 0.56, 0.18, 0.92)
	if _sprite != null and new_phase >= 3:
		_sprite.modulate = Color(1.16, 0.86, 0.78, 1.0)
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_play_anim(&"telegraph")
	play_telegraph(0.85, Color(1.0, 0.28, 0.10, 1.0) if new_phase >= 3 else Color(1.0, 0.55, 0.16, 1.0))
	play_one_shot_sfx(roar_sfx, 0.0, 0.04)
	if MusicManager != null:
		if _sfx_phase_sting != null:
			MusicManager.play_stinger(_sfx_phase_sting, 0.0)
		MusicManager.set_boss_intensity(new_phase)
		if new_phase >= 3 and _bgm_phase_3 != null:
			MusicManager.crossfade_music(_bgm_phase_3, 1.2)
	_trigger_burst(Color(1.0, 0.30, 0.10, 1.0) if new_phase >= 3 else Color(1.0, 0.48, 0.14, 1.0))
	_spawn_vfx(&"spore_burst", global_position + Vector2(0.0, -32.0), false, Color(1.0, 0.40, 0.10, 1.0), Vector2(2.0, 2.0) if new_phase >= 3 else Vector2(1.5, 1.5))
	Juice.screen_shake(6.2 if new_phase >= 3 else 4.8, 0.52)
	if new_phase >= 3:
		Juice.flash_screen(Color(1.0, 0.32, 0.10, 1.0), 0.42, 0.40)
		_apply_arena_mood(true)
	var banner_txt: String = "PHASE III: CINDER INFERNO" if new_phase >= 3 else "PHASE II: ANTLER PYRE"
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -72.0), banner_txt, Color(1.0, 0.42, 0.14, 1.0) if new_phase >= 3 else Color(1.0, 0.70, 0.24, 1.0))


# ---------------------------------------------------------------------------
# a) HalberdCharge
# ---------------------------------------------------------------------------

func _start_charge_telegraph() -> void:
	boss_state = BossState.CHARGE_TELEGRAPH
	_timer = 0.52 if current_phase == 1 else 0.42
	_face_player()
	_play_anim(&"telegraph")
	play_telegraph(0.44, Color(1.0, 0.78, 0.28, 1.0))
	_spawn_charge_lane_telegraph(facing_direction, _timer)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -58.0), "DOUBLE CHARGE!" if _charges_remaining > 1 else "CHARGE!", Color(1.0, 0.78, 0.28, 1.0))
	_trigger_burst(Color(1.0, 0.72, 0.22, 1.0))


func _begin_charge() -> void:
	_clear_telegraph_visuals()
	boss_state = BossState.CHARGE
	_timer = 0.62
	_trail_timer = 0.0
	var phase_mult: float = 1.18 if current_phase >= 2 else 1.0
	var challenge_mult: float = 1.15 if GameState.challenge_mode_active else 1.0
	velocity.x = float(facing_direction) * charge_speed * phase_mult * challenge_mult
	_set_halberd_hitbox_active(true, _get_attack_damage())
	_play_anim(&"charge")
	play_one_shot_sfx(_sfx_dash_charge, -1.5, 0.05)
	_spawn_vfx(&"dust_puff", global_position + Vector2(-float(facing_direction) * 14.0, -6.0), facing_direction < 0, Color(1.0, 0.62, 0.28, 1.0))
	_trigger_burst(Color(1.0, 0.52, 0.14, 1.0))


func _process_charge(delta: float, speed_mult: float) -> void:
	var phase_mult: float = 1.18 if current_phase >= 2 else 1.0
	var challenge_mult: float = 1.15 if GameState.challenge_mode_active else 1.0
	velocity.x = float(facing_direction) * charge_speed * phase_mult * challenge_mult * speed_mult

	_trail_timer -= delta
	if _trail_timer <= 0.0:
		_trail_timer = 0.08
		_spawn_vfx(&"dash_trail", global_position + Vector2(-float(facing_direction) * 16.0, -28.0), facing_direction < 0, Color(1.0, 0.48, 0.16, 0.85))

	var hit_left_bound: bool = facing_direction < 0 and global_position.x <= arena_left_x + 2.0
	var hit_right_bound: bool = facing_direction > 0 and global_position.x >= arena_right_x - 2.0
	if is_on_wall() or hit_left_bound or hit_right_bound or _timer <= 0.0:
		velocity.x = 0.0
		_set_halberd_hitbox_active(false, _get_attack_damage())
		if is_on_wall() or hit_left_bound or hit_right_bound:
			Juice.screen_shake(2.6, 0.12)
			_spawn_vfx(&"dust_puff", global_position + Vector2(float(facing_direction) * 14.0, -10.0), facing_direction < 0, Color(1.0, 0.68, 0.3, 1.0))
		_charges_remaining -= 1
		if _charges_remaining > 0:
			_start_charge_telegraph()
		else:
			_enter_recover(0.48 if current_phase == 1 else (0.34 if current_phase == 2 else 0.24))


# ---------------------------------------------------------------------------
# b) EmberCleave (Close-range arc + floor ember wave)
# ---------------------------------------------------------------------------

func _start_cleave_telegraph() -> void:
	boss_state = BossState.CLEAVE_TELEGRAPH
	_timer = 0.48 if current_phase == 1 else 0.38
	_face_player()
	_play_anim(&"telegraph")
	play_telegraph(0.40, Color(1.0, 0.56, 0.16, 1.0))
	_spawn_rect_telegraph(Vector2(global_position.x + float(facing_direction) * 28.0, arena_floor_y - 24.0), Vector2(54.0, 44.0), Color(1.0, 0.52, 0.14, 0.34), _timer)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -58.0), "EMBER CLEAVE!", Color(1.0, 0.60, 0.20, 1.0))
	_trigger_burst(Color(1.0, 0.58, 0.18, 1.0))


func _begin_cleave() -> void:
	_clear_telegraph_visuals()
	boss_state = BossState.CLEAVE_ACTIVE
	_substep = 0
	_timer = 0.34
	_set_halberd_hitbox_active(true, _get_attack_damage())
	_play_anim(&"counter_slash")
	play_one_shot_sfx(_sfx_halberd_swing, -1.0, 0.05)
	play_one_shot_sfx(_sfx_ember_wave, -2.5, 0.04)
	_spawn_vfx(&"sword_slash", global_position + Vector2(float(facing_direction) * 28.0, -28.0), facing_direction < 0, Color(1.0, 0.56, 0.16, 1.0), Vector2(1.5, 1.4))
	_trigger_burst(Color(1.0, 0.52, 0.14, 1.0))
	Juice.screen_shake(3.0, 0.14)
	_spawn_floor_ember_wave(facing_direction)


func _spawn_floor_ember_wave(dir: int) -> void:
	var host: Node = get_parent()
	if host == null:
		return

	var wave := Area2D.new()
	wave.name = "FloorEmberWave"
	wave.collision_layer = 16
	wave.collision_mask = 0
	wave.set_meta(&"damage", _get_attack_damage())
	wave.global_position = Vector2(clampf(global_position.x + float(dir) * 24.0, arena_left_x, arena_right_x), arena_floor_y)

	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(18.0, 22.0)
	col.shape = rect
	col.position = Vector2(0.0, -11.0)
	wave.add_child(col)

	var outer := ColorRect.new()
	outer.size = Vector2(18.0, 20.0)
	outer.position = Vector2(-9.0, -20.0)
	outer.color = Color(1.0, 0.42, 0.10, 0.92)
	wave.add_child(outer)

	var core := ColorRect.new()
	core.size = Vector2(10.0, 12.0)
	core.position = Vector2(-5.0, -14.0)
	core.color = Color(1.0, 0.88, 0.34, 0.98)
	wave.add_child(core)

	host.add_child(wave)
	_spawned_hazards.append(wave)

	var speed_val: float = ember_wave_speed * (1.15 if current_phase >= 2 else 1.0)
	var target_x: float = arena_right_x - 10.0 if dir > 0 else arena_left_x + 10.0
	var travel_dist: float = maxf(absf(target_x - wave.global_position.x), 24.0)
	var travel_time: float = travel_dist / speed_val

	var tw := wave.create_tween()
	tw.tween_property(wave, "global_position:x", target_x, travel_time)
	tw.tween_property(wave, "modulate:a", 0.0, 0.12)
	tw.tween_callback(wave.queue_free)


# ---------------------------------------------------------------------------
# c) ShieldParry -> CounterSlash (if hit) OR Stagger (wait out / hit after)
# ---------------------------------------------------------------------------

func _start_parry_stance() -> void:
	boss_state = BossState.PARRY_STANCE
	_timer = parry_stance_duration
	_face_player()
	_set_halberd_hitbox_active(false, _get_attack_damage())
	_play_anim(&"parry_stance")
	play_telegraph(0.35, Color(1.0, 0.88, 0.34, 1.0))
	play_one_shot_sfx(_sfx_shield_block, -2.5, 0.04)
	_spawn_rect_telegraph(Vector2(global_position.x + float(facing_direction) * 18.0, arena_floor_y - 28.0), Vector2(12.0, 50.0), Color(1.0, 0.86, 0.30, 0.52), _timer)
	_spawn_vfx(&"hit_spark", global_position + Vector2(float(facing_direction) * 16.0, -28.0), facing_direction < 0, Color(1.0, 0.85, 0.35, 1.0))
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -58.0), "SHIELD GUARD (DON'T HIT!)", Color(1.0, 0.86, 0.34, 1.0))


func _trigger_counter_slash() -> void:
	_clear_telegraph_visuals()
	boss_state = BossState.COUNTER_SLASH
	_substep = 0
	_timer = 0.42
	_set_halberd_hitbox_active(false, _get_attack_damage())
	_play_anim(&"telegraph", 1.5)
	play_one_shot_sfx(_sfx_shield_block, 0.0, 0.04)
	_spawn_vfx(&"hit_spark", global_position + Vector2(float(facing_direction) * 18.0, -28.0), facing_direction < 0, Color(1.0, 0.9, 0.35, 1.0), Vector2(1.4, 1.4))
	_trigger_burst(Color(1.0, 0.78, 0.25, 1.0))
	Juice.hit_stop(0.035)
	Juice.screen_shake(3.4, 0.14)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -58.0), "PARRIED!", Color(1.0, 0.88, 0.32, 1.0))


func _process_counter_slash(delta: float, speed_mult: float) -> void:
	if _substep == 0 and _timer <= 0.32:
		_substep = 1
		_set_halberd_hitbox_active(true, _get_attack_damage())
		_play_anim(&"counter_slash")
		play_one_shot_sfx(_sfx_halberd_swing, 0.0, 0.04)
		_spawn_vfx(&"sword_slash", global_position + Vector2(float(facing_direction) * 26.0, -28.0), facing_direction < 0, Color(1.0, 0.5, 0.14, 1.0), Vector2(1.45, 1.45))

	if _substep == 1:
		velocity.x = float(facing_direction) * counter_lunge_speed * speed_mult
		_trail_timer -= delta
		if _trail_timer <= 0.0:
			_trail_timer = 0.07
			_spawn_vfx(&"dash_trail", global_position + Vector2(-float(facing_direction) * 12.0, -26.0), facing_direction < 0, Color(1.0, 0.55, 0.18, 0.85))
	else:
		velocity.x = 0.0

	var hit_bound: bool = (facing_direction < 0 and global_position.x <= arena_left_x + 2.0) or (facing_direction > 0 and global_position.x >= arena_right_x - 2.0)
	if is_on_wall() or hit_bound or _timer <= 0.0:
		velocity.x = 0.0
		_set_halberd_hitbox_active(false, _get_attack_damage())
		_enter_recover(0.45 if current_phase == 1 else 0.32)


func _enter_stagger(duration: float) -> void:
	_clear_telegraph_visuals()
	boss_state = BossState.STAGGER
	_timer = duration
	velocity.x = 0.0
	_set_halberd_hitbox_active(false, _get_attack_damage())
	_set_core_light_mode(&"stagger")
	_play_anim(&"stagger")
	play_one_shot_sfx(_sfx_shield_break, -1.5, 0.04)
	_trigger_burst(Color(1.0, 0.86, 0.28, 1.0))
	EventBus.boss_stagger_changed.emit(boss_id, true, duration)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -64.0), "STAGGER - CORE EXPOSED! (CRIT)", Color(1.0, 0.90, 0.28, 1.0))


func _end_stagger() -> void:
	_set_core_light_mode(&"inferno" if current_phase >= 3 else (&"enraged" if current_phase >= 2 else &"normal"))
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_enter_idle(0.28 if current_phase >= 3 else (0.32 if current_phase == 2 else 0.38))


# ---------------------------------------------------------------------------
# d) AntlerPyre (Phase 2: halberd slam + 3 telegraphed ember pillars)
# ---------------------------------------------------------------------------

func _start_pyre_telegraph() -> void:
	boss_state = BossState.PYRE_TELEGRAPH
	_timer = 0.56
	_face_player()
	_play_anim(&"telegraph")
	play_telegraph(0.50, Color(1.0, 0.42, 0.12, 1.0))
	play_one_shot_sfx(roar_sfx, -4.0, 0.06)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -62.0), "ANTLER PYRE!", Color(1.0, 0.50, 0.16, 1.0))
	_trigger_burst(Color(1.0, 0.45, 0.12, 1.0))


func _begin_antler_pyre() -> void:
	boss_state = BossState.PYRE_ACTIVE
	_timer = 0.92
	_play_anim(&"counter_slash")
	play_one_shot_sfx(_sfx_pyre_slam, -1.0, 0.04)
	Juice.screen_shake(4.8, 0.24)
	_spawn_vfx(&"dust_puff", global_position + Vector2(float(facing_direction) * 18.0, -4.0), facing_direction < 0, Color(1.0, 0.55, 0.16, 1.0), Vector2(1.4, 1.2))
	_trigger_burst(Color(1.0, 0.48, 0.12, 1.0))

	var center_x: float = clampf(
		target_player.global_position.x if target_player != null and is_instance_valid(target_player) else (arena_left_x + arena_right_x) * 0.5,
		arena_left_x + 36.0,
		arena_right_x - 36.0
	)
	var pillar_xs: Array[float] = [
		clampf(center_x - 96.0, arena_left_x + 24.0, arena_right_x - 24.0),
		center_x,
		clampf(center_x + 96.0, arena_left_x + 24.0, arena_right_x - 24.0),
	]
	for px: float in pillar_xs:
		_spawn_ember_pillar(px, 0.65, 0.45)


func _spawn_ember_pillar(world_x: float, telegraph_dur: float, active_dur: float) -> void:
	var host: Node = get_parent()
	if host == null:
		return

	var holder := Node2D.new()
	holder.name = "EmberPillar"
	holder.global_position = Vector2(world_x, arena_floor_y)
	host.add_child(holder)
	_spawned_hazards.append(holder)

	var telegraph_col := ColorRect.new()
	telegraph_col.size = Vector2(20.0, 160.0)
	telegraph_col.position = Vector2(-10.0, -160.0)
	telegraph_col.color = Color(1.0, 0.58, 0.16, 0.24)
	holder.add_child(telegraph_col)

	var ground_rune := ColorRect.new()
	ground_rune.size = Vector2(26.0, 4.0)
	ground_rune.position = Vector2(-13.0, -4.0)
	ground_rune.color = Color(1.0, 0.88, 0.34, 0.95)
	holder.add_child(ground_rune)

	var tw := holder.create_tween()
	tw.tween_property(telegraph_col, "color:a", 0.52, telegraph_dur)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(holder) or boss_state == BossState.DEAD:
			return
		telegraph_col.queue_free()
		ground_rune.queue_free()

		var pillar := Area2D.new()
		pillar.collision_layer = 16
		pillar.collision_mask = 0
		pillar.set_meta(&"damage", _get_attack_damage())

		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(22.0, 168.0)
		col.shape = rect
		col.position = Vector2(0.0, -84.0)
		pillar.add_child(col)

		var outer_flame := ColorRect.new()
		outer_flame.size = Vector2(24.0, 168.0)
		outer_flame.position = Vector2(-12.0, -168.0)
		outer_flame.color = Color(1.0, 0.36, 0.08, 0.88)
		pillar.add_child(outer_flame)

		var inner_flame := ColorRect.new()
		inner_flame.size = Vector2(10.0, 168.0)
		inner_flame.position = Vector2(-5.0, -168.0)
		inner_flame.color = Color(1.0, 0.86, 0.32, 0.96)
		pillar.add_child(inner_flame)

		holder.add_child(pillar)
		_spawn_vfx(&"spore_burst", holder.global_position + Vector2(0.0, -14.0), false, Color(1.0, 0.56, 0.14, 1.0), Vector2(1.3, 1.3))
		play_one_shot_sfx(_sfx_ember_wave, -2.0, 0.06)
		Juice.screen_shake(3.0, 0.12)

		var fade_tw := holder.create_tween()
		fade_tw.tween_interval(active_dur)
		fade_tw.tween_property(pillar, "modulate:a", 0.0, 0.14)
		fade_tw.tween_callback(holder.queue_free)
	)


# ---------------------------------------------------------------------------
# Death Sequence & Helpers
# ---------------------------------------------------------------------------

func _enter_dead_state() -> void:
	boss_state = BossState.DEAD
	current_state = State.DEAD
	encounter_active = false
	_invulnerable = true
	velocity = Vector2.ZERO

	_set_halberd_hitbox_active(false, 0)
	_clear_spawned_hazards()
	if _hurtbox_shape != null:
		_hurtbox_shape.set_deferred(&"disabled", true)
	if _contact_shape != null:
		_contact_shape.set_deferred(&"disabled", true)
	if _contact_area != null:
		_contact_area.set_deferred(&"monitoring", false)
		_contact_area.set_deferred(&"monitorable", false)
	if _aura_particles != null:
		_aura_particles.emitting = false
	_set_core_light_mode(&"dim")
	_apply_arena_mood(false)
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)

	_play_anim(&"death")
	if MusicManager != null:
		MusicManager.stop_music(0.4)
	play_one_shot_sfx(death_sfx, 0.0, 0.03)
	_trigger_burst(Color(1.0, 0.62, 0.18, 1.0))
	_spawn_vfx(&"spore_burst", global_position + Vector2(0.0, -32.0), false, Color(1.0, 0.56, 0.14, 1.0), Vector2(1.8, 1.8))
	Juice.screen_shake(6.8, 0.65)
	Juice.flash_screen(Color(1.0, 0.72, 0.28, 1.0), 0.35, 0.35)

	_death_slowmo_active = true
	Engine.time_scale = 0.28
	await get_tree().create_timer(0.65, true, false, true).timeout
	Engine.time_scale = 1.0
	_death_slowmo_active = false

	if not is_inside_tree():
		return

	GameState.collect_ember_shard(ember_shard_pickup_id)
	GameState.unlock_ability(GameState.ABILITY_WALL_CLING)
	GameState.set_flag(boss_flag, true)
	GameState.challenge_mode_unlocked = true
	GameState.add_moss_orbs(reward_moss_orbs)
	if SaveManager != null:
		SaveManager.save_game(SaveManager.active_slot)
	if MusicManager != null and _sfx_victory_stinger != null:
		MusicManager.play_stinger(_sfx_victory_stinger, -1.5)

	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -56.0), "+EMBER SHARD  |  CHALLENGE UNLOCKED!", Color(1.0, 0.88, 0.32, 1.0))
	EventBus.boss_defeated.emit(boss_id)
	enemy_died.emit(self)

	var tween := create_tween()
	tween.tween_interval(0.35)
	tween.tween_property(self, "modulate:a", 0.0, 0.55)
	tween.tween_callback(queue_free)


func _on_sprite_animation_finished() -> void:
	if _sprite == null or boss_state == BossState.DEAD:
		return
	if _sprite.animation == &"hurt":
		if boss_state == BossState.IDLE or boss_state == BossState.RECOVER:
			_play_anim(&"idle", 1.15 if current_phase >= 2 else 1.0)


func _face_player() -> void:
	if target_player == null or not is_instance_valid(target_player):
		return
	set_facing_direction(-1 if target_player.global_position.x < global_position.x else 1)


func _get_attack_damage() -> int:
	return 2 if GameState.challenge_mode_active else 1


func _set_halberd_hitbox_active(active: bool, dmg: int) -> void:
	if _halberd_hitbox != null:
		_halberd_hitbox.set_meta(&"damage", dmg)
		if "damage" in _halberd_hitbox:
			_halberd_hitbox.set("damage", dmg)
	if _halberd_shape != null:
		_halberd_shape.set_deferred(&"disabled", not active)


func _set_core_light_mode(mode: StringName) -> void:
	if _core_light == null:
		return
	match mode:
		&"stagger":
			_core_light.color = Color(1.0, 0.88, 0.28, 1.0)
			_core_light.base_energy = 1.45
		&"enraged":
			_core_light.color = Color(1.0, 0.42, 0.14, 1.0)
			_core_light.base_energy = 1.15
		&"inferno":
			_core_light.color = Color(1.0, 0.28, 0.10, 1.0)
			_core_light.base_energy = 1.38
		&"dim":
			_core_light.color = Color(1.0, 0.48, 0.18, 1.0)
			_core_light.base_energy = 0.2
		_:
			_core_light.color = Color(1.0, 0.55, 0.2, 1.0)
			_core_light.base_energy = 0.92


func _clear_spawned_hazards() -> void:
	for hz: Node in _spawned_hazards:
		if is_instance_valid(hz):
			hz.queue_free()
	_spawned_hazards.clear()


func _play_anim(anim_name: StringName, speed: float = 1.0) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if _sprite.sprite_frames.has_animation(anim_name):
		_sprite.speed_scale = speed
		_sprite.play(anim_name)


func _trigger_burst(col: Color) -> void:
	if _burst_particles == null:
		return
	_burst_particles.color = col
	_burst_particles.restart()
	_burst_particles.emitting = true


func _spawn_vfx(anim_name: StringName, pos: Vector2, flip_h: bool = false, tint: Color = Color.WHITE, effect_scale: Vector2 = Vector2.ONE) -> void:
	if VFX_BURST_SCENE == null:
		return
	var parent_node: Node = get_parent() if get_parent() != null else get_tree().current_scene
	if parent_node == null:
		return
	var vfx: VfxBurst = VFX_BURST_SCENE.instantiate() as VfxBurst
	if vfx == null:
		return
	vfx.global_position = pos.round()
	vfx.modulate = tint
	parent_node.add_child(vfx)
	vfx.setup(anim_name, flip_h, effect_scale)


func _load_boss_audio() -> void:
	if roar_sfx == null and ResourceLoader.exists(DEFAULT_ROAR_SFX):
		roar_sfx = load(DEFAULT_ROAR_SFX) as AudioStream
	_sfx_phase_sting = load(SFX_PHASE_STING) as AudioStream if ResourceLoader.exists(SFX_PHASE_STING) else null
	_bgm_phase_1_2 = load(BGM_PHASE_1_2_PATH) as AudioStream if ResourceLoader.exists(BGM_PHASE_1_2_PATH) else null
	_bgm_phase_3 = load(BGM_PHASE_3_PATH) as AudioStream if ResourceLoader.exists(BGM_PHASE_3_PATH) else null
	_sfx_shield_block = load(SFX_SHIELD_BLOCK) as AudioStream if ResourceLoader.exists(SFX_SHIELD_BLOCK) else null
	_sfx_shield_break = load(SFX_SHIELD_BREAK) as AudioStream if ResourceLoader.exists(SFX_SHIELD_BREAK) else null
	_sfx_halberd_swing = load(SFX_HALBERD_SWING) as AudioStream if ResourceLoader.exists(SFX_HALBERD_SWING) else null
	_sfx_ember_wave = load(SFX_EMBER_WAVE) as AudioStream if ResourceLoader.exists(SFX_EMBER_WAVE) else null
	_sfx_pyre_slam = load(SFX_PYRE_SLAM) as AudioStream if ResourceLoader.exists(SFX_PYRE_SLAM) else null
	_sfx_core_crit = load(SFX_CORE_CRIT) as AudioStream if ResourceLoader.exists(SFX_CORE_CRIT) else null
	_sfx_dash_charge = load(SFX_DASH_CHARGE) as AudioStream if ResourceLoader.exists(SFX_DASH_CHARGE) else null
	_sfx_victory_stinger = load(SFX_VICTORY_STINGER) as AudioStream if ResourceLoader.exists(SFX_VICTORY_STINGER) else null


func get_speed_multiplier() -> float:
	var base_mult: float = super.get_speed_multiplier()
	if current_phase >= 3:
		return base_mult * 1.45
	if current_phase == 2:
		return base_mult * 1.22
	return base_mult


# ---------------------------------------------------------------------------
# Phase 3: EmberNova (4-way core burst) & FinisherCombo (Charge->Cleave->Charge->Stagger)
# ---------------------------------------------------------------------------

func _start_nova_telegraph() -> void:
	boss_state = BossState.NOVA_TELEGRAPH
	_timer = 0.54
	_face_player()
	_play_anim(&"telegraph")
	play_telegraph(0.48, Color(1.0, 0.36, 0.14, 1.0))
	_trigger_burst(Color(1.0, 0.42, 0.14, 1.0))
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -64.0), "EMBER NOVA!", Color(1.0, 0.44, 0.14, 1.0))
	_spawn_nova_aim_telegraph(_timer)


func _begin_ember_nova() -> void:
	_clear_telegraph_visuals()
	boss_state = BossState.NOVA_ACTIVE
	_timer = 0.48
	_play_anim(&"counter_slash")
	play_one_shot_sfx(_sfx_ember_wave, 0.0, 0.04)
	play_one_shot_sfx(_sfx_pyre_slam, -3.0, 0.05)
	_trigger_burst(Color(1.0, 0.36, 0.12, 1.0))
	Juice.screen_shake(5.0, 0.24)
	var host: Node = get_parent()
	if host == null:
		return
	var dirs: Array[Vector2] = [
		Vector2(-1.0, 0.0),
		Vector2(-0.707, -0.707),
		Vector2(0.707, -0.707),
		Vector2(1.0, 0.0),
	]
	for d: Vector2 in dirs:
		var beam := Area2D.new()
		beam.collision_layer = 16
		beam.collision_mask = 0
		beam.set_meta(&"damage", _get_attack_damage())
		beam.global_position = global_position + Vector2(0.0, -30.0)
		beam.rotation = d.angle()

		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(180.0, 16.0)
		col.shape = rect
		col.position = Vector2(90.0, 0.0)
		beam.add_child(col)

		var outer := ColorRect.new()
		outer.size = Vector2(180.0, 16.0)
		outer.position = Vector2(0.0, -8.0)
		outer.color = Color(1.0, 0.38, 0.10, 0.90)
		beam.add_child(outer)

		var core := ColorRect.new()
		core.size = Vector2(180.0, 6.0)
		core.position = Vector2(0.0, -3.0)
		core.color = Color(1.0, 0.90, 0.36, 0.98)
		beam.add_child(core)

		host.add_child(beam)
		_spawned_hazards.append(beam)
		var tw := beam.create_tween()
		tw.tween_property(outer, "size:x", 180.0, 0.08).from(18.0)
		tw.parallel().tween_property(core, "size:x", 180.0, 0.08).from(18.0)
		tw.tween_interval(0.30)
		tw.tween_property(beam, "modulate:a", 0.0, 0.12)
		tw.tween_callback(beam.queue_free)


func _start_finisher_combo() -> void:
	boss_state = BossState.FINISHER_COMBO
	_finisher_step = 0
	_substep = 0
	_timer = 0.46
	_face_player()
	_play_anim(&"telegraph", 1.4)
	play_telegraph(0.42, Color(1.0, 0.34, 0.12, 1.0))
	_spawn_charge_lane_telegraph(facing_direction, _timer)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -68.0), "INFERNO FINISHER!", Color(1.0, 0.42, 0.14, 1.0))


func _process_finisher_combo(delta: float, speed_mult: float) -> void:
	match _finisher_step:
		0: # Step 0: Charge 1 windup -> dash
			if _substep == 0 and _timer <= 0.0:
				_clear_telegraph_visuals()
				_substep = 1
				_timer = 0.44
				_set_halberd_hitbox_active(true, _get_attack_damage())
				_play_anim(&"charge", 1.3)
				play_one_shot_sfx(_sfx_dash_charge, -1.0, 0.04)
			elif _substep == 1:
				velocity.x = float(facing_direction) * charge_speed * 1.25 * speed_mult
				_trail_timer -= delta
				if _trail_timer <= 0.0:
					_trail_timer = 0.07
					_spawn_vfx(&"dash_trail", global_position + Vector2(-float(facing_direction) * 14.0, -28.0), facing_direction < 0, Color(1.0, 0.4, 0.14, 0.85))
				if is_on_wall() or global_position.x <= arena_left_x + 4.0 or global_position.x >= arena_right_x - 4.0 or _timer <= 0.0:
					velocity.x = 0.0
					_set_halberd_hitbox_active(false, _get_attack_damage())
					_finisher_step = 1
					_substep = 0
					_timer = 0.30
					_face_player()
					_play_anim(&"telegraph", 1.4)
					_spawn_rect_telegraph(Vector2(global_position.x + float(facing_direction) * 28.0, arena_floor_y - 24.0), Vector2(54.0, 44.0), Color(1.0, 0.45, 0.12, 0.38), _timer)
		1: # Step 1: Quick EmberCleave
			if _substep == 0 and _timer <= 0.0:
				_clear_telegraph_visuals()
				_substep = 1
				_timer = 0.30
				_set_halberd_hitbox_active(true, _get_attack_damage())
				_play_anim(&"counter_slash", 1.25)
				play_one_shot_sfx(_sfx_halberd_swing, 0.0, 0.04)
				_spawn_vfx(&"sword_slash", global_position + Vector2(float(facing_direction) * 26.0, -28.0), facing_direction < 0, Color(1.0, 0.45, 0.14, 1.0), Vector2(1.5, 1.5))
				_spawn_floor_ember_wave(facing_direction)
			elif _substep == 1 and _timer <= 0.0:
				_set_halberd_hitbox_active(false, _get_attack_damage())
				_finisher_step = 2
				_substep = 0
				_timer = 0.30
				_face_player()
				_play_anim(&"telegraph", 1.4)
				_spawn_charge_lane_telegraph(facing_direction, _timer)
		2: # Step 2: Final Charge -> Long 3.0s Stagger exposing molten core!
			if _substep == 0 and _timer <= 0.0:
				_clear_telegraph_visuals()
				_substep = 1
				_timer = 0.46
				_set_halberd_hitbox_active(true, _get_attack_damage())
				_play_anim(&"charge", 1.35)
				play_one_shot_sfx(_sfx_dash_charge, -1.0, 0.04)
			elif _substep == 1:
				velocity.x = float(facing_direction) * charge_speed * 1.3 * speed_mult
				_trail_timer -= delta
				if _trail_timer <= 0.0:
					_trail_timer = 0.07
					_spawn_vfx(&"dash_trail", global_position + Vector2(-float(facing_direction) * 14.0, -28.0), facing_direction < 0, Color(1.0, 0.36, 0.12, 0.90))
				if is_on_wall() or global_position.x <= arena_left_x + 4.0 or global_position.x >= arena_right_x - 4.0 or _timer <= 0.0:
					velocity.x = 0.0
					_set_halberd_hitbox_active(false, _get_attack_damage())
					_enter_stagger(3.0)


# ---------------------------------------------------------------------------
# Telegraph Visual Helpers
# ---------------------------------------------------------------------------

func _clear_telegraph_visuals() -> void:
	for n: Node in _telegraph_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_telegraph_nodes.clear()


func _spawn_rect_telegraph(center_pos: Vector2, rect_size: Vector2, col: Color, dur: float) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var r := ColorRect.new()
	r.size = rect_size
	r.position = center_pos - rect_size * 0.5
	r.color = col
	r.z_index = 4
	host.add_child(r)
	_telegraph_nodes.append(r)
	var tw := r.create_tween()
	tw.tween_property(r, "color:a", minf(col.a + 0.30, 0.90), dur)
	tw.tween_callback(r.queue_free)


func _spawn_charge_lane_telegraph(dir: int, dur: float) -> void:
	var lane_len: float = 240.0
	var start_x: float = global_position.x + float(dir) * 16.0
	var center_x: float = clampf(start_x + float(dir) * (lane_len * 0.5), arena_left_x + 20.0, arena_right_x - 20.0)
	_spawn_rect_telegraph(Vector2(center_x, arena_floor_y - 3.0), Vector2(lane_len, 5.0), Color(1.0, 0.62, 0.18, 0.45), dur)


func _spawn_nova_aim_telegraph(dur: float) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var dirs: Array[Vector2] = [
		Vector2(-1.0, 0.0),
		Vector2(-0.707, -0.707),
		Vector2(0.707, -0.707),
		Vector2(1.0, 0.0),
	]
	for d: Vector2 in dirs:
		var holder := Node2D.new()
		holder.global_position = global_position + Vector2(0.0, -30.0)
		holder.rotation = d.angle()
		holder.z_index = 4
		var line := ColorRect.new()
		line.size = Vector2(180.0, 4.0)
		line.position = Vector2(0.0, -2.0)
		line.color = Color(1.0, 0.78, 0.24, 0.58)
		holder.add_child(line)
		host.add_child(holder)
		_telegraph_nodes.append(holder)
		var tw := holder.create_tween()
		tw.tween_property(line, "color:a", 0.95, dur)
		tw.tween_callback(holder.queue_free)


func _apply_arena_mood(use_inferno: bool) -> void:
	if not is_inside_tree():
		return
	var current_room: Room = get_tree().current_scene as Room
	if current_room == null:
		return
	if not use_inferno:
		RoomMood.apply_to_room(current_room)
		return
	if current_room.atmosphere_rig != null:
		var preset: RoomMood = RoomMood.get_preset(RoomMood.PRESET_DIM_AMBER_RED)
		current_room.atmosphere_rig.apply_mood_preset(
			preset,
			preset.ambient_color,
			false,
			current_room.enable_post_process,
			current_room.enable_vignette,
			current_room.camera_limits
		)
	var post_fx_node: Node = current_room.get_node_or_null("/root/PostFX")
	if post_fx_node is PostFXController:
		var inferno_preset: RoomMood = RoomMood.get_preset(RoomMood.PRESET_DIM_AMBER_RED)
		(post_fx_node as PostFXController).apply_settings(inferno_preset.post_fx_settings)
