class_name GantryWarden
extends "res://scripts/bosses/base_boss.gd"
## Boss #2: "The Gantry Warden" — giant rusted crane-golem with 3 phases & 9 attacks.
##
## Phase 1: HookSweep (floor), ClawSlam (+ shockwaves -> Stagger), SteamVent (3x).
## Phase 2: Adds HookSweep (head height), MagnetPull (blue lamp), ScrapDrop (5 crates, SporeBloom slowable).
## Phase 3: Adds RootBurst (4-dir), SparkRail (3 bolts), FinisherCombo (fast Hook->Slam->Hook -> 5s Stagger).

enum BossState {
	INACTIVE,
	INTRO,
	IDLE,
	HOOK_SWEEP,
	CLAW_SLAM,
	STEAM_VENT,
	MAGNET_PULL,
	SCRAP_DROP,
	ROOT_BURST,
	SPARK_RAIL,
	FINISHER_COMBO,
	STAGGER,
	PHASE_TRANSITION,
	DEAD,
}

enum AttackType {
	HOOK_SWEEP,
	CLAW_SLAM,
	STEAM_VENT,
	MAGNET_PULL,
	SCRAP_DROP,
	ROOT_BURST,
	SPARK_RAIL,
	FINISHER_COMBO,
}

signal phase_changed(new_phase: int)
signal arena_hazard_pulse(phase: int, world_x: float)
signal intro_lamp_ignited()

const VFX_BURST_SCENE: PackedScene = preload("res://scenes/props/VfxBurst.tscn")
const EMBER_SHARD_SCENE: PackedScene = preload("res://scenes/props/EmberShardPickup.tscn")
const DEFAULT_DATA_PATH: String = "res://resources/GantryWardenData.tres"
const DEFAULT_ROAR_SFX: String = "res://assets/audio/sfx/sfx_boss_roar.wav"
const SFX_CLAW_IMPACT: String = "res://assets/audio/sfx/sfx_skill_skyfall_impact.mp3"
const SFX_HOOK_SWEEP: String = "res://assets/audio/sfx/sfx_attack_combo_2.mp3"
const SFX_BODY_CLANK: String = "res://assets/audio/sfx/sfx_shield_block.wav"
const SFX_CORE_CRIT: String = "res://assets/audio/sfx/sfx_attack_hit.mp3"
const SFX_ROOT_BURST: String = "res://assets/audio/sfx/sfx_skill_rootsnare_erupt.mp3"
const SFX_SPARK_BOLT: String = "res://assets/audio/sfx/sfx_skill_ember_crescent.mp3"
const SFX_VICTORY_STINGER: String = "res://assets/audio/sfx/sfx_skill_unlock.wav"

@export var data: GantryWardenData = null
@export var ember_shard_pickup_id: StringName = &"boss_gantry_ember_shard"
@export var shard_drop_offset: Vector2 = Vector2(-48.0, -24.0)
@export var arena_left_x: float = 96.0
@export var arena_right_x: float = 556.0
@export var arena_floor_y: float = 224.0
@export var arena_ceiling_y: float = 16.0
@export var roar_sfx: AudioStream = null

var boss_state: BossState = BossState.INACTIVE
var _state_timer: float = 0.0
var _phase_damage_accumulated: int = 0
var _fractional_damage_buffer: float = 0.0
var _invulnerable: bool = false
var _last_attack: int = -1
var _consecutive_attack_count: int = 0
var _attack_subphase: int = 0
var _phase3_attack_counter: int = 0
var _phase3_opener_done: bool = false
var _finisher_step: int = 0
var _spawn_origin: Vector2 = Vector2.ZERO
var _death_slowmo_active: bool = false

# Active attack runtime tracking
var _hook_target_y: float = -12.0
var _hook_is_head_height: bool = false
var _claw_target_x: float = 300.0
var _claw_shadow_rect: ColorRect = null
var _magnet_hit_player: bool = false
var _attack_cooldown_remaining: float = 0.0
var time_since_last_attack: float = 0.0
var _active_debug_hazards: Array[Dictionary] = []

var _sfx_claw_impact: AudioStream = null
var _sfx_hook_sweep: AudioStream = null
var _sfx_body_clank: AudioStream = null
var _sfx_core_crit: AudioStream = null
var _sfx_root_burst: AudioStream = null
var _sfx_spark_bolt: AudioStream = null
var _sfx_victory_stinger: AudioStream = null

@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _visual: Node2D = $Visual
@onready var _torso: Node2D = $Visual/Torso
@onready var _head: Node2D = $Visual/Head
@onready var _head_lamp: CanvasItem = $Visual/Head/HeadLamp
@onready var _head_light: PointLight2D = $Visual/Head/HeadLight
@onready var _claw_arm: Node2D = $Visual/ClawArm
@onready var _claw_hitbox: Area2D = $Visual/ClawArm/ClawHitbox
@onready var _claw_hitbox_shape: CollisionShape2D = $Visual/ClawArm/ClawHitbox/CollisionShape2D
@onready var _hook_arm: Node2D = $Visual/HookArm
@onready var _hook_chain: Line2D = $Visual/HookArm/HookChain
@onready var _hook_head: Node2D = $Visual/HookArm/HookHead
@onready var _hook_rect: CanvasItem = $Visual/HookArm/HookHead/HookSprite
@onready var _hook_hitbox: Area2D = $Visual/HookArm/HookHead/HookHitbox
@onready var _hook_hitbox_shape: CollisionShape2D = $Visual/HookArm/HookHead/HookHitbox/CollisionShape2D
@onready var _core: Node2D = $Visual/Core
@onready var _core_rect: CanvasItem = $Visual/Core/CoreSprite
@onready var _core_light: PointLight2D = $Visual/Core/CoreLight
@onready var _core_hurtbox_shape: CollisionShape2D = $Visual/Core/CoreHurtbox/CollisionShape2D
@onready var _steam_particles: CPUParticles2D = $SteamParticles
@onready var _spark_particles: CPUParticles2D = $SparkParticles


func _on_boss_ready() -> void:
	boss_id = &"gantry_warden"
	boss_display_name = "THE GANTRY WARDEN"
	boss_flag = &"boss_gantry_defeated"
	_spawn_origin = global_position

	if data == null and ResourceLoader.exists(DEFAULT_DATA_PATH):
		data = load(DEFAULT_DATA_PATH) as GantryWardenData
	if data == null:
		data = GantryWardenData.new()

	max_health = data.max_health
	health = max_health
	if roar_sfx == null and ResourceLoader.exists(DEFAULT_ROAR_SFX):
		roar_sfx = load(DEFAULT_ROAR_SFX) as AudioStream
	_sfx_claw_impact = load(SFX_CLAW_IMPACT) as AudioStream if ResourceLoader.exists(SFX_CLAW_IMPACT) else null
	_sfx_hook_sweep = load(SFX_HOOK_SWEEP) as AudioStream if ResourceLoader.exists(SFX_HOOK_SWEEP) else null
	_sfx_body_clank = load(SFX_BODY_CLANK) as AudioStream if ResourceLoader.exists(SFX_BODY_CLANK) else null
	_sfx_core_crit = load(SFX_CORE_CRIT) as AudioStream if ResourceLoader.exists(SFX_CORE_CRIT) else null
	_sfx_root_burst = load(SFX_ROOT_BURST) as AudioStream if ResourceLoader.exists(SFX_ROOT_BURST) else null
	_sfx_spark_bolt = load(SFX_SPARK_BOLT) as AudioStream if ResourceLoader.exists(SFX_SPARK_BOLT) else null
	_sfx_victory_stinger = load(SFX_VICTORY_STINGER) as AudioStream if ResourceLoader.exists(SFX_VICTORY_STINGER) else null

	if GameState.get_flag(boss_flag):
		queue_free()
		return

	_setup_animations()
	_set_core_exposed(false)
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_set_attack_hitboxes(false, false)
	_set_head_lamp_mode(&"off")
	_update_hook_chain()


func _exit_tree() -> void:
	if _death_slowmo_active:
		Engine.time_scale = 1.0
		_death_slowmo_active = false
	_clear_claw_shadow()


func _physics_process(delta: float) -> void:
	_update_hit_flash(delta)
	_refresh_target_player()
	_update_hook_chain()
	_prune_debug_hazards()

	if boss_state == BossState.INACTIVE or boss_state == BossState.DEAD:
		return

	if not _is_attack_state(boss_state):
		time_since_last_attack += delta
	else:
		time_since_last_attack = 0.0

	var speed_mult: float = data.get_phase_speed_multiplier(current_phase)
	var tick_delta: float = delta * (speed_mult if _is_attack_state(boss_state) else 1.0)
	_state_timer -= tick_delta

	if boss_state == BossState.IDLE:
		_attack_cooldown_remaining = maxf(_state_timer, 0.0)
	else:
		_attack_cooldown_remaining = 0.0

	match boss_state:
		BossState.INTRO:
			if _state_timer <= 0.0:
				_begin_combat_after_intro()
		BossState.IDLE:
			if _state_timer <= 0.0:
				_select_and_start_next_attack()
		BossState.HOOK_SWEEP:
			_process_hook_sweep(tick_delta)
		BossState.CLAW_SLAM:
			_process_claw_slam(tick_delta)
		BossState.STEAM_VENT:
			_process_steam_vent(tick_delta)
		BossState.MAGNET_PULL:
			_process_magnet_pull(delta)
		BossState.SCRAP_DROP:
			_process_scrap_drop(tick_delta)
		BossState.ROOT_BURST:
			_process_root_burst(tick_delta)
		BossState.SPARK_RAIL:
			_process_spark_rail(tick_delta)
		BossState.FINISHER_COMBO:
			_process_finisher_combo(tick_delta)
		BossState.STAGGER:
			if _state_timer <= 0.0:
				_end_stagger()
		BossState.PHASE_TRANSITION:
			if _state_timer <= 0.0:
				_end_phase_transition()


func start_encounter() -> void:
	if encounter_active or boss_state == BossState.DEAD:
		return
	super.start_encounter()
	boss_state = BossState.INTRO
	_state_timer = data.intro_duration
	_invulnerable = true
	_phase_damage_accumulated = 0
	_fractional_damage_buffer = 0.0
	_phase3_opener_done = false
	_phase3_attack_counter = 0
	_set_head_lamp_mode(&"amber")
	intro_lamp_ignited.emit()
	_play_anim(&"intro")
	play_one_shot_sfx(roar_sfx, -2.0, 0.04)
	Juice.screen_shake(2.5, 0.35)


func reset_boss() -> void:
	super.reset_boss()
	global_position = _spawn_origin
	boss_state = BossState.INACTIVE
	_state_timer = 0.0
	_invulnerable = false
	_phase_damage_accumulated = 0
	_fractional_damage_buffer = 0.0
	_last_attack = -1
	_consecutive_attack_count = 0
	_phase3_opener_done = false
	_phase3_attack_counter = 0
	_clear_claw_shadow()
	_active_debug_hazards.clear()
	_set_core_exposed(false)
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_set_attack_hitboxes(false, false)
	_set_head_lamp_mode(&"off")
	_reset_arm_positions()
	_play_anim(&"idle")


func debug_jump_to_phase(target_phase: int) -> void:
	var clamped_phase: int = clampi(target_phase, 1, 3)
	if not encounter_active:
		start_encounter()
		_begin_combat_after_intro()
	_clear_claw_shadow()
	_set_attack_hitboxes(false, false)
	_set_core_exposed(false)
	_set_head_lamp_mode(&"amber")
	_reset_arm_positions()

	if clamped_phase == 1:
		health = max_health
	elif clamped_phase == 2:
		health = int(floorf(float(max_health) * data.phase2_hp_ratio))
	else:
		health = int(floorf(float(max_health) * data.phase3_hp_ratio))

	EventBus.boss_health_changed.emit(boss_id, health, max_health)
	current_phase = clamped_phase
	_phase3_opener_done = false
	_phase3_attack_counter = 0
	_enter_phase_transition(clamped_phase)


func _begin_combat_after_intro() -> void:
	_invulnerable = false
	boss_state = BossState.IDLE
	_state_timer = data.get_phase_idle_gap(current_phase)
	_play_anim(&"idle")
	EventBus.boss_started.emit(boss_id, boss_display_name, max_health)
	EventBus.boss_health_changed.emit(boss_id, health, max_health)
	var phase_ticks: Array[float] = [data.phase2_hp_ratio, data.phase3_hp_ratio]
	EventBus.boss_phase_ticks_changed.emit(boss_id, phase_ticks)


func take_damage(amount: int, knockback: Vector2 = Vector2.ZERO, source_position: Vector2 = Vector2.ZERO) -> void:
	take_part_damage(&"body", false, amount, knockback, source_position, global_position + Vector2(0.0, -40.0))


func take_part_damage(
	_part_name: StringName,
	is_core_hit: bool,
	amount: int,
	_knockback: Vector2 = Vector2.ZERO,
	_source_position: Vector2 = Vector2.ZERO,
	hit_pos: Vector2 = Vector2.ZERO
) -> void:
	if not encounter_active or boss_state == BossState.DEAD or boss_state == BossState.INTRO or _invulnerable or amount <= 0:
		return

	var valid_core_hit: bool = is_core_hit and boss_state == BossState.STAGGER
	var mult: float = data.core_damage_multiplier if valid_core_hit else data.body_damage_multiplier
	_fractional_damage_buffer += float(amount) * mult
	var applied_damage: int = int(floorf(_fractional_damage_buffer + 0.0001))
	if applied_damage > 0:
		_fractional_damage_buffer = maxf(_fractional_damage_buffer - float(applied_damage), 0.0)

	var spark_pos: Vector2 = hit_pos if hit_pos != Vector2.ZERO else global_position + Vector2(0.0, -36.0)
	if valid_core_hit:
		_spawn_vfx(&"hit_spark", spark_pos, false, Color(1.0, 0.88, 0.28, 1.0), Vector2(1.45, 1.45))
		_trigger_particles(_spark_particles, Color(1.0, 0.86, 0.25, 1.0))
		play_one_shot_sfx(_sfx_core_crit, -1.0, 0.04)
		Juice.hit_stop(data.core_hit_stop_duration)
		Juice.screen_shake(4.2, 0.16)
		Juice.spawn_floating_text(get_parent(), spark_pos + Vector2(0.0, -16.0), "-%d CRIT!" % applied_damage, Color(1.0, 0.9, 0.3, 1.0))
	else:
		_spawn_vfx(&"hit_spark", spark_pos, false, Color(0.75, 0.82, 0.9, 1.0), Vector2(0.85, 0.85))
		_trigger_particles(_spark_particles, Color(0.8, 0.85, 0.92, 1.0))
		play_one_shot_sfx(_sfx_body_clank, -4.0, 0.06)
		var label_txt: String = "-%d" % applied_damage if applied_damage > 0 else "CLANG"
		Juice.spawn_floating_text(get_parent(), spark_pos + Vector2(0.0, -14.0), label_txt, Color(0.78, 0.82, 0.86, 1.0))

	if applied_damage <= 0:
		_trigger_hit_flash()
		play_one_shot_sfx(hurt_sfx, -6.0, 0.08)
		return

	health = maxi(health - applied_damage, 0)
	_phase_damage_accumulated += applied_damage
	health_changed.emit(health, max_health)
	EventBus.boss_health_changed.emit(boss_id, health, max_health)
	_trigger_hit_flash()
	play_one_shot_sfx(hurt_sfx, -2.0, 0.05)

	if health <= 0:
		_enter_dead_state()
		return

	var hp_ratio: float = float(health) / float(maxi(max_health, 1))
	if current_phase < 3 and hp_ratio <= data.phase3_hp_ratio:
		_enter_phase_transition(3)
		return
	elif current_phase < 2 and hp_ratio <= data.phase2_hp_ratio:
		_enter_phase_transition(2)
		return

	if boss_state != BossState.STAGGER and _phase_damage_accumulated >= data.get_phase_stagger_threshold(current_phase):
		_enter_stagger(data.stagger_duration)


func apply_root_or_stagger(_effect_id: StringName, _root_duration: float, stagger_duration: float = 0.4) -> bool:
	if not encounter_active or boss_state == BossState.DEAD or boss_state == BossState.INTRO:
		return false
	var micro: float = data.rootsnare_micro_stagger if data != null else stagger_duration
	if boss_state == BossState.IDLE:
		_state_timer += micro
	_trigger_hit_flash()
	_trigger_particles(_spark_particles, Color(0.65, 0.96, 0.58, 1.0))
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -68.0), "MICRO-STAGGER", Color(0.74, 0.98, 0.64, 1.0))
	return false


# ---------------------------------------------------------------------------
# Attack Selection (Weighted Random, max 2 consecutive repeats)
# ---------------------------------------------------------------------------

func _select_and_start_next_attack() -> void:
	# Phase 3 FinisherCombo rule: triggered once at P3 start, then every 3rd attack.
	if current_phase >= 3:
		if not _phase3_opener_done:
			_phase3_opener_done = true
			_phase3_attack_counter = 0
			_start_finisher_combo()
			return
		_phase3_attack_counter += 1
		if _phase3_attack_counter >= data.finisher_every_n_attacks:
			_phase3_attack_counter = 0
			_start_finisher_combo()
			return

	var candidates: Array[Dictionary] = [
		{"type": AttackType.HOOK_SWEEP, "weight": data.weight_hook_sweep},
		{"type": AttackType.CLAW_SLAM, "weight": data.weight_claw_slam},
		{"type": AttackType.STEAM_VENT, "weight": data.weight_steam_vent},
	]
	if current_phase >= 2:
		candidates.append({"type": AttackType.MAGNET_PULL, "weight": data.weight_magnet_pull})
		candidates.append({"type": AttackType.SCRAP_DROP, "weight": data.weight_scrap_drop})
	if current_phase >= 3:
		candidates.append({"type": AttackType.ROOT_BURST, "weight": data.weight_root_burst})
		candidates.append({"type": AttackType.SPARK_RAIL, "weight": data.weight_spark_rail})

	if _consecutive_attack_count >= 2:
		var filtered: Array[Dictionary] = []
		for entry: Dictionary in candidates:
			if int(entry["type"]) != _last_attack:
				filtered.append(entry)
		if not filtered.is_empty():
			candidates = filtered

	var total_weight: float = 0.0
	for entry: Dictionary in candidates:
		total_weight += maxf(float(entry["weight"]), 0.01)

	var roll: float = randf() * total_weight
	var chosen: int = int(candidates[0]["type"])
	for entry: Dictionary in candidates:
		roll -= maxf(float(entry["weight"]), 0.01)
		if roll <= 0.0:
			chosen = int(entry["type"])
			break

	if chosen == _last_attack:
		_consecutive_attack_count += 1
	else:
		_last_attack = chosen
		_consecutive_attack_count = 1

	match chosen:
		AttackType.HOOK_SWEEP:
			_start_hook_sweep(false)
		AttackType.CLAW_SLAM:
			_start_claw_slam(false)
		AttackType.STEAM_VENT:
			_start_steam_vent()
		AttackType.MAGNET_PULL:
			_start_magnet_pull()
		AttackType.SCRAP_DROP:
			_start_scrap_drop()
		AttackType.ROOT_BURST:
			_start_root_burst()
		AttackType.SPARK_RAIL:
			_start_spark_rail()


# ---------------------------------------------------------------------------
# 1. HookSweep (Floor height in P1; Head height variant added in P2+)
# ---------------------------------------------------------------------------

func _start_hook_sweep(is_combo: bool) -> void:
	boss_state = BossState.HOOK_SWEEP if not is_combo else BossState.FINISHER_COMBO
	_attack_subphase = 0
	_hook_is_head_height = (current_phase >= 2 and randf() < 0.45)
	_hook_target_y = data.hook_head_offset_y if _hook_is_head_height else data.hook_floor_offset_y
	var tele: float = data.get_hook_telegraph(current_phase) * (0.65 if is_combo else 1.0)
	_state_timer = tele
	_set_attack_hitboxes(false, false)
	_play_telegraph_cue(Color(1.0, 0.85, 0.35, 1.0))
	if _hook_chain != null:
		_hook_chain.default_color = Color(1.0, 0.92, 0.55, 1.0)
	if _hook_rect != null:
		_hook_rect.modulate = Color(1.0, 0.9, 0.45, 1.0)
	# Wind back hook
	var tw := create_tween()
	tw.tween_property(_hook_head, "position", Vector2(24.0, _hook_target_y - _hook_arm.position.y), tele * 0.8)


func _process_hook_sweep(_delta: float) -> void:
	_step_hook_sweep(false)


func _step_hook_sweep(is_combo: bool) -> bool:
	if _attack_subphase == 0 and _state_timer <= 0.0:
		_attack_subphase = 1
		var sweep_dur: float = data.get_hook_duration(current_phase) * (0.65 if is_combo else 1.0)
		_state_timer = sweep_dur
		_set_hitbox_damage(_hook_hitbox, data.hook_sweep_damage)
		_set_attack_hitboxes(false, true)
		var local_y: float = _hook_target_y - _hook_arm.position.y
		var reach: float = -clampf(global_position.x - arena_left_x, 120.0, data.hook_sweep_reach)
		var tw := create_tween()
		tw.tween_property(_hook_head, "position", Vector2(reach, local_y), sweep_dur * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_hook_head, "position", Vector2(0.0, 26.0), sweep_dur * 0.35)
		play_one_shot_sfx(_sfx_hook_sweep, -2.0, 0.04)
		Juice.screen_shake(2.5, 0.14)
	elif _attack_subphase == 1 and _state_timer <= 0.0:
		_set_attack_hitboxes(false, false)
		if _hook_chain != null:
			_hook_chain.default_color = Color(0.58, 0.44, 0.3, 1.0)
		if _hook_rect != null:
			_hook_rect.modulate = Color.WHITE
		if not is_combo:
			_enter_idle()
		return true
	return false


# ---------------------------------------------------------------------------
# 2. ClawSlam (+ 2 Floor Shockwaves 96x20, 140px each side -> 3s Stagger)
# ---------------------------------------------------------------------------

func _start_claw_slam(is_combo: bool) -> void:
	boss_state = BossState.CLAW_SLAM if not is_combo else BossState.FINISHER_COMBO
	_attack_subphase = 0
	var tele: float = data.get_claw_telegraph(current_phase) * (0.65 if is_combo else 1.0)
	_state_timer = tele
	_claw_target_x = clampf(target_player.global_position.x if target_player != null else global_position.x - 96.0, arena_left_x + 28.0, global_position.x - 42.0)
	_spawn_claw_shadow(_claw_target_x)
	_play_telegraph_cue(Color(1.0, 0.65, 0.2, 1.0))
	var tw := create_tween()
	tw.tween_property(_claw_arm, "position", Vector2(_claw_target_x - global_position.x + 14.0, -96.0), tele * 0.75)


func _process_claw_slam(_delta: float) -> void:
	_step_claw_slam(false)


func _step_claw_slam(is_combo: bool) -> bool:
	if _attack_subphase == 0 and _state_timer <= 0.0:
		_attack_subphase = 1
		_state_timer = 0.22
		_clear_claw_shadow()
		_set_hitbox_damage(_claw_hitbox, data.claw_slam_damage)
		_set_attack_hitboxes(true, false)
		var tw := create_tween()
		tw.tween_property(_claw_arm, "position", Vector2(_claw_target_x - global_position.x + 14.0, -14.0), 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		play_one_shot_sfx(_sfx_claw_impact, -1.0, 0.04)
		Juice.screen_shake(5.0, 0.22)
		_spawn_vfx(&"dust_puff", Vector2(_claw_target_x, arena_floor_y - 4.0), false, Color(0.95, 0.72, 0.42, 1.0), Vector2(1.4, 1.4))
		_trigger_particles(_spark_particles, Color(1.0, 0.68, 0.24, 1.0))
		_spawn_floor_shockwaves(_claw_target_x)
	elif _attack_subphase == 1 and _state_timer <= 0.0:
		_set_attack_hitboxes(false, false)
		if not is_combo:
			# Claw stuck in ground -> 3.0s Stagger & Core exposed!
			_enter_stagger(data.stagger_duration)
		return true
	return false


func _spawn_claw_shadow(target_x: float) -> void:
	_clear_claw_shadow()
	var host: Node = get_parent()
	if host == null:
		return
	_claw_shadow_rect = ColorRect.new()
	_claw_shadow_rect.color = Color(0.08, 0.04, 0.03, 0.65)
	_claw_shadow_rect.size = Vector2(44.0, 8.0)
	_claw_shadow_rect.global_position = Vector2(target_x - 22.0, arena_floor_y - 6.0)
	host.add_child(_claw_shadow_rect)


func _clear_claw_shadow() -> void:
	if _claw_shadow_rect != null and is_instance_valid(_claw_shadow_rect):
		_claw_shadow_rect.queue_free()
	_claw_shadow_rect = null


func _spawn_floor_shockwaves(origin_x: float) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	for dir_x: float in [-1.0, 1.0]:
		var sw := Area2D.new()
		sw.collision_layer = 16
		sw.collision_mask = 0
		sw.set_meta(&"damage", data.shockwave_damage)
		sw.global_position = Vector2(origin_x, arena_floor_y - data.shockwave_size.y * 0.5)

		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = data.shockwave_size
		col.shape = rect
		sw.add_child(col)

		var vis := ColorRect.new()
		vis.color = Color(1.0, 0.72, 0.25, 0.9)
		vis.size = data.shockwave_size
		vis.position = -data.shockwave_size * 0.5
		sw.add_child(vis)

		host.add_child(sw)
		_register_debug_hazard(sw, data.shockwave_size, true, data.shockwave_duration)
		var end_x: float = clampf(origin_x + dir_x * data.shockwave_travel_distance, arena_left_x, arena_right_x)
		var tw := sw.create_tween()
		tw.set_parallel(true)
		tw.tween_property(sw, "global_position:x", end_x, data.shockwave_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(vis, "modulate:a", 0.0, data.shockwave_duration)
		tw.chain().tween_callback(sw.queue_free)


# ---------------------------------------------------------------------------
# 3. SteamVent (3 sequential floor vents, 0.6s warning -> steam column)
# ---------------------------------------------------------------------------

func _start_steam_vent() -> void:
	boss_state = BossState.STEAM_VENT
	var warning: float = data.get_steam_warning(current_phase)
	var active: float = data.get_steam_active(current_phase)
	var step_delay: float = data.get_steam_step_delay(current_phase)
	_state_timer = warning + step_delay * 2.0 + active + 0.15
	_play_telegraph_cue(Color(0.9, 0.92, 0.96, 1.0))

	var px: float = target_player.global_position.x if target_player != null else 260.0
	var vent_positions: Array[float] = [
		clampf(px - 68.0, arena_left_x + 20.0, arena_right_x - 60.0),
		clampf(px, arena_left_x + 20.0, arena_right_x - 60.0),
		clampf(px + 68.0, arena_left_x + 20.0, arena_right_x - 60.0),
	]
	for i: int in range(vent_positions.size()):
		_spawn_delayed_steam_vent(vent_positions[i], i * step_delay, warning, active)


func _spawn_delayed_steam_vent(world_x: float, delay: float, warning: float, active: float) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var root := Node2D.new()
	root.global_position = Vector2(world_x, arena_floor_y)
	host.add_child(root)

	var warn_rect := ColorRect.new()
	warn_rect.size = Vector2(26.0, 6.0)
	warn_rect.position = Vector2(-13.0, -6.0)
	warn_rect.color = Color(0.95, 0.85, 0.65, 0.85)
	warn_rect.visible = false
	root.add_child(warn_rect)

	var col_rect := ColorRect.new()
	col_rect.size = Vector2(24.0, 118.0)
	col_rect.position = Vector2(-12.0, -118.0)
	col_rect.color = Color(0.92, 0.94, 0.98, 0.85)
	col_rect.visible = false
	root.add_child(col_rect)

	var area := Area2D.new()
	area.collision_layer = 16
	area.collision_mask = 0
	area.set_meta(&"damage", data.steam_vent_damage)
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(22.0, 114.0)
	shape.shape = box
	shape.position = Vector2(0.0, -57.0)
	shape.disabled = true
	area.add_child(shape)
	root.add_child(area)

	var tw := root.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(root):
			return
		warn_rect.visible = true
		Juice.screen_shake(1.8, 0.18)
		_spawn_vfx(&"dust_puff", Vector2(world_x, arena_floor_y - 4.0), false, Color(0.9, 0.92, 0.95, 0.8), Vector2(0.8, 0.8))
	)
	tw.tween_interval(warning)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(root):
			return
		warn_rect.visible = false
		col_rect.visible = true
		shape.set_deferred(&"disabled", false)
		_register_debug_hazard(area, Vector2(22.0, 114.0), true, active, Vector2(0.0, -57.0))
	)
	tw.tween_interval(active)
	tw.tween_callback(root.queue_free)


func _process_steam_vent(_delta: float) -> void:
	if _state_timer <= 0.0:
		_enter_idle()


# ---------------------------------------------------------------------------
# 4. MagnetPull (Phase 2+: Blue head lamp, 2.5s pull; survive -> Stagger!)
# ---------------------------------------------------------------------------

func _start_magnet_pull() -> void:
	boss_state = BossState.MAGNET_PULL
	_magnet_hit_player = false
	_state_timer = data.get_magnet_duration(current_phase)
	_set_head_lamp_mode(&"blue")
	_play_telegraph_cue(Color(0.32, 0.78, 1.0, 1.0))
	_trigger_particles(_spark_particles, Color(0.35, 0.82, 1.0, 1.0))


func _process_magnet_pull(delta: float) -> void:
	if target_player != null and is_instance_valid(target_player):
		var player := target_player as Player
		var resisting: bool = false
		if player != null:
			if player.current_state == Player.State.DASH:
				resisting = true
			elif GameState.has_ability(GameState.ABILITY_WALL_CLING) and player.is_on_wall():
				resisting = true
		if not resisting:
			var dir_x: float = signf(global_position.x - target_player.global_position.x)
			target_player.velocity.x += dir_x * data.magnet_pull_force * delta

		# Check pulled-in contact
		var dx: float = absf(target_player.global_position.x - global_position.x)
		var dy: float = absf(target_player.global_position.y - global_position.y)
		if dx <= 38.0 and dy <= 52.0:
			_magnet_hit_player = true
			if target_player.has_method("take_damage"):
				target_player.take_damage(data.magnet_pull_damage, global_position)
			target_player.velocity = data.magnet_knockback
			_set_head_lamp_mode(&"amber")
			_enter_idle()
			return

	if _state_timer <= 0.0:
		_set_head_lamp_mode(&"amber")
		if not _magnet_hit_player:
			_enter_stagger(data.stagger_duration)
		else:
			_enter_idle()


# ---------------------------------------------------------------------------
# 5. ScrapDrop (Phase 2+: 5 crates, 0.3s apart, 0.6s shadow, SporeBloom slows)
# ---------------------------------------------------------------------------

func _start_scrap_drop() -> void:
	boss_state = BossState.SCRAP_DROP
	var tele: float = data.get_scrap_telegraph(current_phase)
	_state_timer = tele + data.scrap_drop_count * data.scrap_drop_interval + 0.9
	_play_telegraph_cue(Color(0.95, 0.72, 0.34, 1.0))

	var span: float = (arena_right_x - 70.0) - (arena_left_x + 20.0)
	for i: int in range(data.scrap_drop_count):
		var drop_x: float = arena_left_x + 24.0 + span * (float(i) / float(maxi(data.scrap_drop_count - 1, 1)))
		if i % 2 == 1 and target_player != null:
			drop_x = lerpf(drop_x, clampf(target_player.global_position.x, arena_left_x + 24.0, arena_right_x - 64.0), 0.55)
		_spawn_scrap_crate(drop_x, i * data.scrap_drop_interval, tele)


func _spawn_scrap_crate(drop_x: float, delay: float, telegraph: float) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var shadow := ColorRect.new()
	shadow.size = Vector2(28.0, 6.0)
	shadow.color = Color(0.05, 0.03, 0.03, 0.7)
	shadow.global_position = Vector2(drop_x - 14.0, arena_floor_y - 6.0)
	shadow.visible = false
	host.add_child(shadow)

	var tw := host.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		if is_instance_valid(shadow):
			shadow.visible = true
	)
	tw.tween_interval(telegraph)
	tw.tween_callback(func() -> void:
		if is_instance_valid(shadow):
			shadow.queue_free()
		_launch_crate_body(drop_x)
	)


func _launch_crate_body(drop_x: float) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var crate := Area2D.new()
	crate.collision_layer = 16
	crate.collision_mask = 0
	crate.set_meta(&"damage", data.scrap_drop_damage)
	crate.global_position = Vector2(drop_x, arena_ceiling_y)

	var col := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(24.0, 24.0)
	col.shape = box
	crate.add_child(col)

	var rect := ColorRect.new()
	rect.size = Vector2(24.0, 24.0)
	rect.position = Vector2(-12.0, -12.0)
	rect.color = Color(0.48, 0.3, 0.18, 1.0)
	crate.add_child(rect)

	host.add_child(crate)
	_register_debug_hazard(crate, Vector2(24.0, 24.0), true, 1.4)

	# Move crate every frame via SceneTree physics_frame signal
	var fall_speed: float = data.scrap_fall_speed
	var slow_mult: float = data.scrap_spore_slow_mult
	var floor_y: float = arena_floor_y - 12.0
	var step_fn := func() -> void:
		if not is_instance_valid(crate):
			return
		var mult: float = 1.0
		if SporeBloom._active_bloom != null and is_instance_valid(SporeBloom._active_bloom):
			if crate.global_position.distance_to(SporeBloom._active_bloom.global_position) <= SporeBloom._active_bloom.cloud_radius:
				mult = slow_mult
				rect.color = Color(0.38, 0.68, 0.42, 1.0)
		crate.global_position.y += fall_speed * mult * get_physics_process_delta_time()
		if crate.global_position.y >= floor_y:
			_spawn_vfx(&"dust_puff", Vector2(crate.global_position.x, arena_floor_y - 4.0), false, Color(0.65, 0.48, 0.32, 1.0), Vector2(0.9, 0.9))
			crate.queue_free()
	get_tree().physics_frame.connect(step_fn)
	crate.tree_exiting.connect(func() -> void:
		if get_tree().physics_frame.is_connected(step_fn):
			get_tree().physics_frame.disconnect(step_fn)
	)


func _process_scrap_drop(_delta: float) -> void:
	if _state_timer <= 0.0:
		_enter_idle()


# ---------------------------------------------------------------------------
# 6. RootBurst (Phase 3: 0.5s crack/glow telegraph -> 4-dir root burst)
# ---------------------------------------------------------------------------

func _start_root_burst() -> void:
	boss_state = BossState.ROOT_BURST
	_attack_subphase = 0
	_state_timer = data.get_root_telegraph(current_phase)
	_play_telegraph_cue(Color(0.55, 0.98, 0.48, 1.0))
	if _core_rect != null:
		_core_rect.modulate = Color(0.65, 1.0, 0.55, 1.0)


func _process_root_burst(_delta: float) -> void:
	if _attack_subphase == 0 and _state_timer <= 0.0:
		_attack_subphase = 1
		_state_timer = data.root_burst_active_duration
		_set_core_exposed(false)
		_spawn_4way_roots()
		play_one_shot_sfx(_sfx_root_burst, -1.5, 0.04)
		Juice.screen_shake(4.2, 0.2)
	elif _attack_subphase == 1 and _state_timer <= 0.0:
		_enter_idle()


func _spawn_4way_roots() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var dirs: Array[Vector2] = [
		Vector2(-1.0, 0.0),
		Vector2(-0.707, -0.707),
		Vector2(0.0, -1.0),
		Vector2(0.707, -0.707),
	]
	for dir: Vector2 in dirs:
		var root := Area2D.new()
		root.collision_layer = 16
		root.collision_mask = 0
		root.set_meta(&"damage", data.root_burst_damage)
		root.global_position = global_position + Vector2(0.0, -34.0)
		root.rotation = dir.angle()

		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(96.0, 14.0)
		col.shape = rect
		col.position = Vector2(48.0, 0.0)
		root.add_child(col)

		var vis := ColorRect.new()
		vis.size = Vector2(96.0, 14.0)
		vis.position = Vector2(0.0, -7.0)
		vis.color = Color(0.45, 0.85, 0.38, 0.95)
		root.add_child(vis)

		host.add_child(root)
		_register_debug_hazard(root, Vector2(96.0, 14.0), true, data.root_burst_active_duration, Vector2(48.0, 0.0))
		var tw := root.create_tween()
		tw.tween_property(vis, "size:x", 96.0, 0.08).from(12.0)
		tw.tween_interval(data.root_burst_active_duration)
		tw.tween_callback(root.queue_free)


# ---------------------------------------------------------------------------
# 7. SparkRail (Phase 3: ceiling sparks + 3 lightning bolts, 0.5s white line)
# ---------------------------------------------------------------------------

func _start_spark_rail() -> void:
	boss_state = BossState.SPARK_RAIL
	var tele: float = data.get_spark_telegraph(current_phase)
	_state_timer = tele + data.spark_rail_count * data.spark_rail_interval + 0.35
	_play_telegraph_cue(Color(0.9, 0.96, 1.0, 1.0))

	for i: int in range(data.spark_rail_count):
		_spawn_delayed_lightning_bolt(i * data.spark_rail_interval, tele)


func _spawn_delayed_lightning_bolt(delay: float, telegraph: float) -> void:
	var host: Node = get_parent()
	if host == null:
		return
	var holder := Node2D.new()
	host.add_child(holder)

	var tw := holder.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(holder):
			return
		var target_x: float = clampf(target_player.global_position.x if target_player != null else 260.0, arena_left_x + 16.0, arena_right_x - 40.0)
		holder.global_position = Vector2(target_x, arena_ceiling_y)

		var line := ColorRect.new()
		line.size = Vector2(2.0, arena_floor_y - arena_ceiling_y)
		line.position = Vector2(-1.0, 0.0)
		line.color = Color(1.0, 1.0, 1.0, 0.92)
		holder.add_child(line)

		var bolt_tw := holder.create_tween()
		bolt_tw.tween_interval(telegraph)
		bolt_tw.tween_callback(func() -> void:
			if not is_instance_valid(holder):
				return
			line.queue_free()
			var bolt := Area2D.new()
			bolt.collision_layer = 16
			bolt.collision_mask = 0
			bolt.set_meta(&"damage", data.spark_rail_damage)
			var h: float = arena_floor_y - arena_ceiling_y
			var col := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = Vector2(18.0, h)
			col.shape = rect
			col.position = Vector2(0.0, h * 0.5)
			bolt.add_child(col)

			var vis := ColorRect.new()
			vis.size = Vector2(16.0, h)
			vis.position = Vector2(-8.0, 0.0)
			vis.color = Color(0.85, 0.96, 1.0, 0.95)
			bolt.add_child(vis)

			holder.add_child(bolt)
			_register_debug_hazard(bolt, Vector2(18.0, h), true, 0.18, Vector2(0.0, h * 0.5))
			play_one_shot_sfx(_sfx_spark_bolt, -2.0, 0.05)
			Juice.screen_shake(3.0, 0.12)
			var clr := holder.create_tween()
			clr.tween_interval(0.18)
			clr.tween_callback(holder.queue_free)
		)
	)


func _process_spark_rail(_delta: float) -> void:
	if _state_timer <= 0.0:
		_enter_idle()


# ---------------------------------------------------------------------------
# 8. FinisherCombo (Phase 3: HookSweep -> ClawSlam -> HookSweep -> 5s Stagger)
# ---------------------------------------------------------------------------

func _start_finisher_combo() -> void:
	boss_state = BossState.FINISHER_COMBO
	_finisher_step = 0
	_start_hook_sweep(true)


func _process_finisher_combo(delta: float) -> void:
	if _finisher_step == 0:
		if _step_hook_sweep(true):
			_finisher_step = 1
			_start_claw_slam(true)
	elif _finisher_step == 1:
		if _step_claw_slam(true):
			_finisher_step = 2
			_start_hook_sweep(true)
	elif _finisher_step == 2:
		if _step_hook_sweep(true):
			_enter_stagger(data.finisher_stagger_duration)


# ---------------------------------------------------------------------------
# Stagger, Phase Transition, Dead & Helpers
# ---------------------------------------------------------------------------

func _enter_idle() -> void:
	boss_state = BossState.IDLE
	_state_timer = data.get_phase_idle_gap(current_phase)
	_play_anim(&"idle")


func _enter_stagger(duration: float) -> void:
	boss_state = BossState.STAGGER
	_state_timer = duration
	_phase_damage_accumulated = 0
	_clear_claw_shadow()
	_set_attack_hitboxes(false, false)
	_set_core_exposed(true)
	EventBus.boss_stagger_changed.emit(boss_id, true, duration)
	_play_anim(&"stagger")
	_trigger_particles(_steam_particles, Color(0.95, 0.85, 0.55, 0.9))
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -76.0), "CORE EXPOSED (%.0fs)!" % duration, Color(1.0, 0.86, 0.25, 1.0))


func _end_stagger() -> void:
	_set_core_exposed(false)
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_reset_arm_positions()
	_enter_idle()


func _enter_phase_transition(new_phase: int) -> void:
	current_phase = new_phase
	boss_state = BossState.PHASE_TRANSITION
	_state_timer = data.phase_transition_duration
	_invulnerable = true
	_phase_damage_accumulated = 0
	_clear_claw_shadow()
	_set_core_exposed(false)
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_set_attack_hitboxes(false, false)
	_set_head_lamp_mode(&"amber")
	_reset_arm_positions()
	_play_anim(&"phase_transition")
	play_one_shot_sfx(roar_sfx, 0.0, 0.04)
	Juice.screen_shake(5.5, 0.45)
	_trigger_particles(_steam_particles, Color(1.0, 0.62, 0.25, 0.95))
	_trigger_particles(_spark_particles, Color(1.0, 0.78, 0.28, 1.0))
	phase_changed.emit(current_phase)


func _end_phase_transition() -> void:
	_invulnerable = false
	_enter_idle()


func _enter_dead_state() -> void:
	boss_state = BossState.DEAD
	current_state = State.DEAD
	_invulnerable = true
	_clear_claw_shadow()
	_set_core_exposed(false)
	EventBus.boss_stagger_changed.emit(boss_id, false, 0.0)
	_set_attack_hitboxes(false, false)
	_play_anim(&"dead")
	if MusicManager != null:
		MusicManager.play_stinger(death_sfx, -1.0)
	else:
		play_one_shot_sfx(death_sfx, 0.0, 0.02)
	Juice.screen_shake(7.0, 0.8)
	Juice.flash_screen(Color(1.0, 0.78, 0.38, 1.0), 0.35, 0.35)
	_trigger_particles(_spark_particles, Color(1.0, 0.75, 0.22, 1.0))
	_trigger_particles(_steam_particles, Color(0.9, 0.92, 0.96, 1.0))
	_spawn_vfx(&"spore_burst", global_position + Vector2(0.0, -36.0), false, Color(1.0, 0.65, 0.2, 1.0), Vector2(1.8, 1.8))

	_death_slowmo_active = true
	Engine.time_scale = data.death_slowmo_scale
	await get_tree().create_timer(data.death_slowmo_duration, true, false, true).timeout
	Engine.time_scale = 1.0
	_death_slowmo_active = false

	GameState.collect_ember_shard(ember_shard_pickup_id)
	GameState.unlock_ability(GameState.ABILITY_WALL_CLING)
	GameState.set_flag(boss_flag, true)
	GameState.challenge_mode_unlocked = true
	SaveManager.save_game(SaveManager.active_slot)
	if MusicManager != null and _sfx_victory_stinger != null:
		MusicManager.play_stinger(_sfx_victory_stinger, -1.5)
	EventBus.boss_defeated.emit(boss_id)

	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	tween.tween_callback(queue_free)


func _spawn_ember_shard() -> void:
	var parent_node: Node = get_parent()
	if parent_node != null and EMBER_SHARD_SCENE != null:
		var shard: Node2D = EMBER_SHARD_SCENE.instantiate() as Node2D
		if shard != null:
			shard.global_position = global_position + shard_drop_offset
			if "pickup_id" in shard:
				shard.set("pickup_id", ember_shard_pickup_id)
			parent_node.add_child(shard)
			return
	GameState.collect_ember_shard(ember_shard_pickup_id)


func _set_core_exposed(exposed: bool) -> void:
	if _core_hurtbox_shape != null:
		_core_hurtbox_shape.set_deferred(&"disabled", not exposed)
	if _core_rect != null:
		_core_rect.modulate = Color(1.3, 1.15, 0.65, 1.0) if exposed else Color(0.55, 0.38, 0.28, 0.65)
	if _core_light != null:
		_core_light.energy = 1.35 if exposed else 0.35


func _set_head_lamp_mode(mode: StringName) -> void:
	if _head_lamp == null or _head_light == null:
		return
	match mode:
		&"off":
			_head_lamp.modulate = Color(0.35, 0.3, 0.28, 0.9)
			_head_light.energy = 0.0
		&"blue":
			_head_lamp.modulate = Color(0.25, 0.82, 1.2, 1.0)
			_head_light.color = Color(0.3, 0.8, 1.0, 1.0)
			_head_light.energy = 1.35
		_:
			_head_lamp.modulate = Color(1.15, 0.95, 0.45, 1.0)
			_head_light.color = Color(1.0, 0.82, 0.3, 1.0)
			_head_light.energy = 1.1


func _set_attack_hitboxes(claw_active: bool, hook_active: bool) -> void:
	if _claw_hitbox_shape != null:
		_claw_hitbox_shape.set_deferred(&"disabled", not claw_active)
	if _hook_hitbox_shape != null:
		_hook_hitbox_shape.set_deferred(&"disabled", not hook_active)


func _set_hitbox_damage(area: Area2D, dmg: int) -> void:
	if area == null:
		return
	area.set_meta(&"damage", dmg)
	if "damage" in area:
		area.set("damage", dmg)


func _reset_arm_positions() -> void:
	if _claw_arm != null:
		_claw_arm.position = Vector2(-34.0, -52.0)
	if _hook_head != null:
		_hook_head.position = Vector2(0.0, 26.0)
	if _hook_chain != null:
		_hook_chain.default_color = Color(0.58, 0.44, 0.3, 1.0)
	if _hook_rect != null:
		_hook_rect.modulate = Color.WHITE


func _update_hook_chain() -> void:
	if _hook_chain != null and _hook_head != null:
		_hook_chain.points = PackedVector2Array([Vector2.ZERO, _hook_head.position])


func _play_telegraph_cue(marker_color: Color) -> void:
	play_telegraph(0.32, marker_color)


func _is_attack_state(s: BossState) -> bool:
	return (
		s == BossState.HOOK_SWEEP
		or s == BossState.CLAW_SLAM
		or s == BossState.STEAM_VENT
		or s == BossState.MAGNET_PULL
		or s == BossState.SCRAP_DROP
		or s == BossState.ROOT_BURST
		or s == BossState.SPARK_RAIL
		or s == BossState.FINISHER_COMBO
	)


func _play_anim(anim_name: StringName) -> void:
	if _anim_player != null and _anim_player.has_animation(anim_name):
		_anim_player.play(anim_name)


func _trigger_particles(particles: CPUParticles2D, col: Color) -> void:
	if particles == null:
		return
	particles.color = col
	particles.restart()
	particles.emitting = true


func _spawn_vfx(anim_name: StringName, pos: Vector2, flip_h: bool = false, tint: Color = Color.WHITE, effect_scale: Vector2 = Vector2.ONE) -> void:
	var parent_node: Node = get_parent() if get_parent() != null else get_tree().current_scene
	if parent_node == null or VFX_BURST_SCENE == null:
		return
	var vfx: VfxBurst = VFX_BURST_SCENE.instantiate() as VfxBurst
	if vfx == null:
		return
	vfx.global_position = pos
	vfx.modulate = tint
	parent_node.add_child(vfx)
	vfx.setup(anim_name, flip_h, effect_scale)


func _register_debug_hazard(node: Node2D, size: Vector2, active: bool, duration: float, offset: Vector2 = Vector2.ZERO) -> void:
	_active_debug_hazards.append({
		"node": node,
		"size": size,
		"active": active,
		"offset": offset,
		"expires": Time.get_ticks_msec() / 1000.0 + duration,
	})


func _prune_debug_hazards() -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	var kept: Array[Dictionary] = []
	for entry: Dictionary in _active_debug_hazards:
		var n: Variant = entry.get("node")
		if n != null and is_instance_valid(n) and float(entry.get("expires", 0.0)) > now:
			kept.append(entry)
	_active_debug_hazards = kept


## Returns live state/cooldown info for the F11 debug overlay.
func get_debug_info() -> Dictionary:
	return {
		"state": BossState.keys()[boss_state],
		"phase": current_phase,
		"hp": health,
		"max_hp": max_health,
		"state_timer": _state_timer,
		"idle_cooldown": _attack_cooldown_remaining,
		"phase_dmg": _phase_damage_accumulated,
		"phase_dmg_cap": data.get_phase_stagger_threshold(current_phase) if data != null else 0,
		"p3_counter": _phase3_attack_counter,
		"time_since_attack": time_since_last_attack,
	}


## Returns world-space rectangles for the F11 hitbox/hurtbox debug overlay.
func get_debug_boxes() -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	var hurt_col := Color(0.25, 0.85, 1.0, 0.55)
	if _torso != null:
		boxes.append({"rect": Rect2(_torso.global_position - Vector2(28, 26), Vector2(56, 52)), "color": hurt_col, "label": "Torso"})
	if _head != null:
		boxes.append({"rect": Rect2(_head.global_position - Vector2(18, 12), Vector2(36, 24)), "color": hurt_col, "label": "Head"})
	if _core != null and _core_hurtbox_shape != null and not _core_hurtbox_shape.disabled:
		boxes.append({"rect": Rect2(_core.global_position - Vector2(12, 12), Vector2(24, 24)), "color": Color(1.0, 0.88, 0.2, 0.85), "label": "CORE"})
	if _claw_hitbox != null and _claw_hitbox_shape != null and not _claw_hitbox_shape.disabled:
		boxes.append({"rect": Rect2(_claw_hitbox.global_position - Vector2(17, 15), Vector2(34, 30)), "color": Color(1.0, 0.22, 0.2, 0.75), "label": "ClawHit"})
	if _hook_hitbox != null and _hook_hitbox_shape != null and not _hook_hitbox_shape.disabled:
		boxes.append({"rect": Rect2(_hook_hitbox.global_position - Vector2(13, 13), Vector2(26, 26)), "color": Color(1.0, 0.22, 0.2, 0.75), "label": "HookHit"})
	for hz: Dictionary in _active_debug_hazards:
		var n: Node2D = hz.get("node") as Node2D
		if n != null and is_instance_valid(n):
			var sz: Vector2 = hz.get("size", Vector2(24, 24))
			var off: Vector2 = hz.get("offset", Vector2.ZERO)
			boxes.append({"rect": Rect2(n.global_position + off - sz * 0.5, sz), "color": Color(1.0, 0.3, 0.2, 0.65), "label": "Hazard"})
	return boxes


func _setup_animations() -> void:
	if _anim_player == null:
		return
	var lib := AnimationLibrary.new()

	var idle := Animation.new()
	idle.length = 1.6
	idle.loop_mode = Animation.LOOP_LINEAR
	var t_torso := idle.add_track(Animation.TYPE_VALUE)
	idle.track_set_path(t_torso, NodePath("Visual/Torso:position:y"))
	idle.track_insert_key(t_torso, 0.0, -44.0)
	idle.track_insert_key(t_torso, 0.8, -47.0)
	idle.track_insert_key(t_torso, 1.6, -44.0)
	lib.add_animation(&"idle", idle)

	var intro := Animation.new()
	intro.length = 1.5
	var t_head := intro.add_track(Animation.TYPE_VALUE)
	intro.track_set_path(t_head, NodePath("Visual/Head:position:y"))
	intro.track_insert_key(t_head, 0.0, -68.0)
	intro.track_insert_key(t_head, 0.9, -76.0)
	intro.track_insert_key(t_head, 1.5, -74.0)
	lib.add_animation(&"intro", intro)

	var stag := Animation.new()
	stag.length = 0.5
	var t_st := stag.add_track(Animation.TYPE_VALUE)
	stag.track_set_path(t_st, NodePath("Visual/Torso:position:y"))
	stag.track_insert_key(t_st, 0.0, -44.0)
	stag.track_insert_key(t_st, 0.3, -28.0)
	var t_stc := stag.add_track(Animation.TYPE_VALUE)
	stag.track_set_path(t_stc, NodePath("Visual/Core:position:y"))
	stag.track_insert_key(t_stc, 0.0, -42.0)
	stag.track_insert_key(t_stc, 0.3, -26.0)
	lib.add_animation(&"stagger", stag)

	var pt := Animation.new()
	pt.length = 1.2
	var t_pt := pt.add_track(Animation.TYPE_VALUE)
	pt.track_set_path(t_pt, NodePath("Visual/Head:position:y"))
	pt.track_insert_key(t_pt, 0.0, -74.0)
	pt.track_insert_key(t_pt, 0.4, -84.0)
	pt.track_insert_key(t_pt, 1.2, -74.0)
	lib.add_animation(&"phase_transition", pt)

	var dead := Animation.new()
	dead.length = 0.8
	var t_d := dead.add_track(Animation.TYPE_VALUE)
	dead.track_set_path(t_d, NodePath("Visual:position:y"))
	dead.track_insert_key(t_d, 0.0, 0.0)
	dead.track_insert_key(t_d, 0.8, 16.0)
	lib.add_animation(&"dead", dead)

	_anim_player.add_animation_library(&"", lib)
