class_name GantryWarden
extends BaseBoss
## Boss #2: "The Gantry Warden" — a giant rusted crane-golem.
##
## Features modular articulated parts (Torso, Head, ClawArm, HookArm + chain, Core),
## weighted FSM attack selection (max 2 repeats), stagger weak-point Core (20% body
## vs. 100% core damage), phase transitions (65% / 30%), and arena hazard escalation.

enum BossState {
	INACTIVE,
	INTRO,
	IDLE,
	CLAW_SLAM,
	HOOK_SWING,
	MAGNET_PULL,
	STEAM_VENT,
	STAGGER,
	PHASE_TRANSITION,
	DEAD,
}

enum AttackType {
	CLAW_SLAM,
	HOOK_SWING,
	MAGNET_PULL,
	STEAM_VENT,
}

signal phase_changed(new_phase: int)
signal arena_hazard_pulse(phase: int, world_x: float)

const VFX_BURST_SCENE: PackedScene = preload("res://scenes/props/VfxBurst.tscn")
const EMBER_SHARD_SCENE: PackedScene = preload("res://scenes/props/EmberShardPickup.tscn")
const DEFAULT_DATA_PATH: String = "res://resources/GantryWardenData.tres"
const DEFAULT_ROAR_SFX: String = "res://assets/audio/sfx/sfx_boss_roar.wav"

@export var data: GantryWardenData = null
@export var ember_shard_pickup_id: StringName = &"boss_gantry_ember_shard"
@export var shard_drop_offset: Vector2 = Vector2(-48.0, -24.0)
@export var arena_left_x: float = 48.0
@export var arena_right_x: float = 544.0
@export var arena_floor_y: float = 224.0
@export var roar_sfx: AudioStream = null

var boss_state: BossState = BossState.INACTIVE
var _state_timer: float = 0.0
var _phase_damage_accumulated: int = 0
var _fractional_damage_buffer: float = 0.0
var _invulnerable: bool = false
var _last_attack: int = -1
var _consecutive_attack_count: int = 0
var _attack_subphase: int = 0
var _arena_hazard_timer: float = 3.0
var _claw_stuck_in_ground: bool = false
var _spawn_origin: Vector2 = Vector2.ZERO
var _death_slowmo_active: bool = false

@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _visual: Node2D = $Visual
@onready var _torso: Node2D = $Visual/Torso
@onready var _head: Node2D = $Visual/Head
@onready var _head_lamp: ColorRect = $Visual/Head/HeadLamp
@onready var _head_light: PointLight2D = $Visual/Head/HeadLight
@onready var _claw_arm: Node2D = $Visual/ClawArm
@onready var _claw_hitbox: Area2D = $Visual/ClawArm/ClawHitbox
@onready var _claw_hitbox_shape: CollisionShape2D = $Visual/ClawArm/ClawHitbox/CollisionShape2D
@onready var _hook_arm: Node2D = $Visual/HookArm
@onready var _hook_chain: Line2D = $Visual/HookArm/HookChain
@onready var _hook_head: Node2D = $Visual/HookArm/HookHead
@onready var _hook_hitbox: Area2D = $Visual/HookArm/HookHead/HookHitbox
@onready var _hook_hitbox_shape: CollisionShape2D = $Visual/HookArm/HookHead/HookHitbox/CollisionShape2D
@onready var _core: Node2D = $Visual/Core
@onready var _core_rect: ColorRect = $Visual/Core/CoreRect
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

	if GameState.get_flag(boss_flag):
		queue_free()
		return

	_setup_animations()
	_set_core_exposed(false)
	_set_attack_hitboxes(false, false)
	_set_head_lamp_active(false)
	_update_hook_chain()


func _exit_tree() -> void:
	if _death_slowmo_active:
		Engine.time_scale = 1.0
		_death_slowmo_active = false


func _physics_process(delta: float) -> void:
	_update_hit_flash(delta)
	_refresh_target_player()
	_update_hook_chain()

	if boss_state == BossState.INACTIVE or boss_state == BossState.DEAD:
		return

	# Phase 2/3 passive arena hazard timer
	if current_phase >= 2 and boss_state != BossState.INTRO and boss_state != BossState.PHASE_TRANSITION:
		_arena_hazard_timer -= delta
		if _arena_hazard_timer <= 0.0:
			_arena_hazard_timer = data.arena_hazard_interval_p3 if current_phase >= 3 else data.arena_hazard_interval_p2
			var hazard_x: float = target_player.global_position.x if target_player != null else randf_range(arena_left_x + 40.0, arena_right_x - 40.0)
			arena_hazard_pulse.emit(current_phase, clampf(hazard_x, arena_left_x + 24.0, arena_right_x - 24.0))

	var speed_mult: float = data.get_phase_speed_multiplier(current_phase)
	_state_timer -= delta * (speed_mult if _is_attack_state(boss_state) else 1.0)

	match boss_state:
		BossState.INTRO:
			if _state_timer <= 0.0:
				_begin_combat_after_intro()
		BossState.IDLE:
			if _state_timer <= 0.0:
				_select_and_start_next_attack()
		BossState.CLAW_SLAM:
			_process_claw_slam(delta)
		BossState.HOOK_SWING:
			_process_hook_swing(delta)
		BossState.MAGNET_PULL:
			_process_magnet_pull(delta)
		BossState.STEAM_VENT:
			_process_steam_vent(delta)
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
	_set_head_lamp_active(true)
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
	_claw_stuck_in_ground = false
	_set_core_exposed(false)
	_set_attack_hitboxes(false, false)
	_set_head_lamp_active(false)
	_play_anim(&"idle")


func _begin_combat_after_intro() -> void:
	_invulnerable = false
	boss_state = BossState.IDLE
	_state_timer = data.get_phase_idle_gap(current_phase)
	_play_anim(&"idle")
	EventBus.boss_started.emit(boss_id, boss_display_name, max_health)
	EventBus.boss_health_changed.emit(boss_id, health, max_health)
	EventBus.boss_phase_ticks_changed.emit(boss_id, [data.phase2_hp_ratio, data.phase3_hp_ratio])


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
	var scaled: float = float(amount) * mult
	_fractional_damage_buffer += scaled
	var applied_damage: int = int(floorf(_fractional_damage_buffer + 0.0001))
	if applied_damage > 0:
		_fractional_damage_buffer = maxf(_fractional_damage_buffer - float(applied_damage), 0.0)

	var spark_pos: Vector2 = hit_pos if hit_pos != Vector2.ZERO else global_position + Vector2(0.0, -36.0)
	if valid_core_hit:
		_spawn_vfx(&"hit_spark", spark_pos, false, Color(1.0, 0.88, 0.28, 1.0), Vector2(1.45, 1.45))
		_trigger_particles(_spark_particles, Color(1.0, 0.86, 0.25, 1.0))
		Juice.hit_stop(data.core_hit_stop_duration)
		Juice.screen_shake(3.8, 0.14)
		Juice.spawn_floating_text(get_parent(), spark_pos + Vector2(0.0, -16.0), "-%d CRIT!" % applied_damage, Color(1.0, 0.9, 0.3, 1.0))
	else:
		_spawn_vfx(&"hit_spark", spark_pos, false, Color(0.75, 0.82, 0.9, 1.0), Vector2(0.85, 0.85))
		_trigger_particles(_spark_particles, Color(0.8, 0.85, 0.92, 1.0))
		if applied_damage > 0:
			Juice.spawn_floating_text(get_parent(), spark_pos + Vector2(0.0, -14.0), "-%d" % applied_damage, Color(0.78, 0.82, 0.86, 1.0))
		else:
			Juice.spawn_floating_text(get_parent(), spark_pos + Vector2(0.0, -14.0), "CLANG", Color(0.7, 0.75, 0.8, 1.0))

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

	# Stagger triggers if cumulative phase damage hits threshold (and not already staggered).
	if boss_state != BossState.STAGGER and _phase_damage_accumulated >= data.get_phase_stagger_threshold(current_phase):
		_enter_stagger()


## Respects boss_immune: Rootsnare never roots the boss, applying only a 0.4s micro-stagger.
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


func _select_and_start_next_attack() -> void:
	var candidates: Array[Dictionary] = [
		{"type": AttackType.CLAW_SLAM, "weight": data.weight_claw_slam},
		{"type": AttackType.HOOK_SWING, "weight": data.weight_hook_swing},
		{"type": AttackType.MAGNET_PULL, "weight": data.weight_magnet_pull},
	]
	if current_phase >= 2:
		candidates.append({"type": AttackType.STEAM_VENT, "weight": data.weight_steam_vent})

	# Enforce rule: same attack cannot repeat more than twice consecutively.
	if _consecutive_attack_count >= 2:
		candidates = candidates.filter(func(entry: Dictionary) -> bool:
			return int(entry["type"]) != _last_attack
		)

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
		AttackType.CLAW_SLAM:
			_start_claw_slam()
		AttackType.HOOK_SWING:
			_start_hook_swing()
		AttackType.MAGNET_PULL:
			_start_magnet_pull()
		AttackType.STEAM_VENT:
			_start_steam_vent()


func _start_claw_slam() -> void:
	boss_state = BossState.CLAW_SLAM
	_attack_subphase = 0
	_claw_stuck_in_ground = false
	_state_timer = data.claw_slam_windup
	_play_anim(&"claw_slam_windup")
	_show_telegraph_marker(Color(1.0, 0.72, 0.25, 1.0))


func _process_claw_slam(_delta: float) -> void:
	if _attack_subphase == 0 and _state_timer <= 0.0:
		_attack_subphase = 1
		_claw_stuck_in_ground = true
		_state_timer = data.claw_slam_stuck_duration
		_set_hitbox_damage(_claw_hitbox, data.claw_slam_damage)
		_set_attack_hitboxes(true, false)
		_play_anim(&"claw_slam_impact")
		Juice.screen_shake(4.5, 0.22)
		_spawn_vfx(&"dust_puff", global_position + Vector2(-58.0, -4.0), false, Color(0.9, 0.65, 0.4, 1.0), Vector2(1.4, 1.4))
		_trigger_particles(_spark_particles, Color(1.0, 0.65, 0.2, 1.0))
	elif _attack_subphase == 1 and _state_timer <= 0.0:
		_set_attack_hitboxes(false, false)
		# Trigger Stagger because ClawSlam got stuck in the ground!
		_claw_stuck_in_ground = false
		_enter_stagger()


func _start_hook_swing() -> void:
	boss_state = BossState.HOOK_SWING
	_attack_subphase = 0
	_state_timer = data.hook_swing_duration
	_set_hitbox_damage(_hook_hitbox, data.hook_swing_damage)
	_set_attack_hitboxes(false, true)
	_play_anim(&"hook_swing")
	_show_telegraph_marker(Color(1.0, 0.55, 0.28, 1.0))


func _process_hook_swing(_delta: float) -> void:
	if _state_timer <= 0.0:
		_set_attack_hitboxes(false, false)
		_enter_idle()


func _start_magnet_pull() -> void:
	boss_state = BossState.MAGNET_PULL
	_attack_subphase = 0
	_state_timer = data.magnet_pull_duration
	_set_hitbox_damage(_hook_hitbox, data.magnet_pull_damage)
	_set_attack_hitboxes(false, true)
	_play_anim(&"magnet_pull")
	_show_telegraph_marker(Color(0.55, 0.85, 1.0, 1.0))
	_trigger_particles(_spark_particles, Color(0.55, 0.85, 1.0, 1.0))


func _process_magnet_pull(delta: float) -> void:
	if target_player != null and is_instance_valid(target_player):
		var dir_x: float = signf(global_position.x - target_player.global_position.x)
		target_player.velocity.x += dir_x * data.magnet_pull_force * delta
	if _state_timer <= 0.0:
		_set_attack_hitboxes(false, false)
		# Trigger Stagger when MagnetPull completes!
		_enter_stagger()


func _start_steam_vent() -> void:
	boss_state = BossState.STEAM_VENT
	_state_timer = data.steam_vent_duration
	_play_anim(&"steam_vent")
	_trigger_particles(_steam_particles, Color(0.88, 0.9, 0.94, 0.9))
	if target_player != null:
		arena_hazard_pulse.emit(current_phase, clampf(target_player.global_position.x, arena_left_x + 24.0, arena_right_x - 24.0))


func _process_steam_vent(_delta: float) -> void:
	if _state_timer <= 0.0:
		_enter_idle()


func _enter_idle() -> void:
	boss_state = BossState.IDLE
	_state_timer = data.get_phase_idle_gap(current_phase)
	_play_anim(&"idle")


func _enter_stagger() -> void:
	boss_state = BossState.STAGGER
	_state_timer = data.stagger_duration
	_phase_damage_accumulated = 0
	_set_attack_hitboxes(false, false)
	_set_core_exposed(true)
	_play_anim(&"stagger")
	_trigger_particles(_steam_particles, Color(0.95, 0.85, 0.55, 0.9))
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -76.0), "CORE EXPOSED!", Color(1.0, 0.86, 0.25, 1.0))


func _end_stagger() -> void:
	_set_core_exposed(false)
	_enter_idle()


func _enter_phase_transition(new_phase: int) -> void:
	current_phase = new_phase
	boss_state = BossState.PHASE_TRANSITION
	_state_timer = data.phase_transition_duration
	_invulnerable = true
	_phase_damage_accumulated = 0
	_set_core_exposed(false)
	_set_attack_hitboxes(false, false)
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
	_set_core_exposed(false)
	_set_attack_hitboxes(false, false)
	_play_anim(&"dead")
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

	# Drop Ember Shard & apply progression rewards
	_spawn_ember_shard()
	GameState.unlock_ability(GameState.ABILITY_WALL_CLING)
	GameState.set_flag(boss_flag, true)
	GameState.challenge_mode_unlocked = true
	SaveManager.save_game(SaveManager.active_slot)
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
	# Fallback direct award if scene cannot be spawned
	GameState.collect_ember_shard(ember_shard_pickup_id)


func _set_core_exposed(exposed: bool) -> void:
	if _core_hurtbox_shape != null:
		_core_hurtbox_shape.set_deferred(&"disabled", not exposed)
	if _core_rect != null:
		_core_rect.color = Color(1.0, 0.85, 0.25, 1.0) if exposed else Color(0.45, 0.24, 0.12, 1.0)
	if _core_light != null:
		_core_light.energy = 1.35 if exposed else 0.35


func _set_head_lamp_active(active: bool) -> void:
	if _head_lamp != null:
		_head_lamp.color = Color(1.0, 0.82, 0.28, 1.0) if active else Color(0.2, 0.16, 0.14, 1.0)
	if _head_light != null:
		_head_light.energy = 1.1 if active else 0.0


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


func _update_hook_chain() -> void:
	if _hook_chain != null and _hook_head != null:
		_hook_chain.points = PackedVector2Array([Vector2.ZERO, _hook_head.position])


func _is_attack_state(s: BossState) -> bool:
	return s == BossState.CLAW_SLAM or s == BossState.HOOK_SWING or s == BossState.MAGNET_PULL or s == BossState.STEAM_VENT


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


func _setup_animations() -> void:
	if _anim_player == null:
		return
	var lib := AnimationLibrary.new()

	# 1. Idle
	var idle := Animation.new()
	idle.length = 1.6
	idle.loop_mode = Animation.LOOP_LINEAR
	var t_torso := idle.add_track(Animation.TYPE_VALUE)
	idle.track_set_path(t_torso, NodePath("Visual/Torso:position:y"))
	idle.track_insert_key(t_torso, 0.0, -44.0)
	idle.track_insert_key(t_torso, 0.8, -47.0)
	idle.track_insert_key(t_torso, 1.6, -44.0)
	var t_claw := idle.add_track(Animation.TYPE_VALUE)
	idle.track_set_path(t_claw, NodePath("Visual/ClawArm:position"))
	idle.track_insert_key(t_claw, 0.0, Vector2(-34.0, -52.0))
	idle.track_insert_key(t_claw, 0.8, Vector2(-34.0, -56.0))
	idle.track_insert_key(t_claw, 1.6, Vector2(-34.0, -52.0))
	lib.add_animation(&"idle", idle)

	# 2. Intro
	var intro := Animation.new()
	intro.length = 1.5
	var t_head := intro.add_track(Animation.TYPE_VALUE)
	intro.track_set_path(t_head, NodePath("Visual/Head:position:y"))
	intro.track_insert_key(t_head, 0.0, -68.0)
	intro.track_insert_key(t_head, 0.9, -76.0)
	intro.track_insert_key(t_head, 1.5, -74.0)
	lib.add_animation(&"intro", intro)

	# 3. ClawSlam Windup & Impact
	var windup := Animation.new()
	windup.length = 0.65
	var t_cw := windup.add_track(Animation.TYPE_VALUE)
	windup.track_set_path(t_cw, NodePath("Visual/ClawArm:position"))
	windup.track_insert_key(t_cw, 0.0, Vector2(-34.0, -52.0))
	windup.track_insert_key(t_cw, 0.65, Vector2(-44.0, -82.0))
	lib.add_animation(&"claw_slam_windup", windup)

	var impact := Animation.new()
	impact.length = 0.2
	var t_ci := impact.add_track(Animation.TYPE_VALUE)
	impact.track_set_path(t_ci, NodePath("Visual/ClawArm:position"))
	impact.track_insert_key(t_ci, 0.0, Vector2(-44.0, -82.0))
	impact.track_insert_key(t_ci, 0.14, Vector2(-54.0, -14.0))
	lib.add_animation(&"claw_slam_impact", impact)

	# 4. HookSwing
	var swing := Animation.new()
	swing.length = 1.15
	var t_hs := swing.add_track(Animation.TYPE_VALUE)
	swing.track_set_path(t_hs, NodePath("Visual/HookArm/HookHead:position"))
	swing.track_insert_key(t_hs, 0.0, Vector2(0.0, 26.0))
	swing.track_insert_key(t_hs, 0.45, Vector2(-155.0, 38.0))
	swing.track_insert_key(t_hs, 0.85, Vector2(-120.0, -12.0))
	swing.track_insert_key(t_hs, 1.15, Vector2(0.0, 26.0))
	lib.add_animation(&"hook_swing", swing)

	# 5. MagnetPull
	var mag := Animation.new()
	mag.length = 1.35
	var t_mp := mag.add_track(Animation.TYPE_VALUE)
	mag.track_set_path(t_mp, NodePath("Visual/HookArm/HookHead:position"))
	mag.track_insert_key(t_mp, 0.0, Vector2(0.0, 26.0))
	mag.track_insert_key(t_mp, 0.35, Vector2(-130.0, 22.0))
	mag.track_insert_key(t_mp, 1.35, Vector2(0.0, 26.0))
	lib.add_animation(&"magnet_pull", mag)

	# 6. SteamVent
	var steam := Animation.new()
	steam.length = 1.25
	var t_sv := steam.add_track(Animation.TYPE_VALUE)
	steam.track_set_path(t_sv, NodePath("Visual/Torso:position:y"))
	steam.track_insert_key(t_sv, 0.0, -44.0)
	steam.track_insert_key(t_sv, 0.25, -49.0)
	steam.track_insert_key(t_sv, 1.25, -44.0)
	lib.add_animation(&"steam_vent", steam)

	# 7. Stagger (torso drops low, Core exposed)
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

	# 8. PhaseTransition
	var pt := Animation.new()
	pt.length = 1.2
	var t_pt := pt.add_track(Animation.TYPE_VALUE)
	pt.track_set_path(t_pt, NodePath("Visual/Head:position:y"))
	pt.track_insert_key(t_pt, 0.0, -74.0)
	pt.track_insert_key(t_pt, 0.4, -84.0)
	pt.track_insert_key(t_pt, 1.2, -74.0)
	lib.add_animation(&"phase_transition", pt)

	# 9. Dead
	var dead := Animation.new()
	dead.length = 0.8
	var t_d := dead.add_track(Animation.TYPE_VALUE)
	dead.track_set_path(t_d, NodePath("Visual:position:y"))
	dead.track_insert_key(t_d, 0.0, 0.0)
	dead.track_insert_key(t_d, 0.8, 16.0)
	lib.add_animation(&"dead", dead)

	_anim_player.add_animation_library(&"", lib)
