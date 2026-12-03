class_name TheRootmother
extends BaseEnemy
## Boss encounter: "The Rootmother" — a towering fungal/root guardian.
##
## Uses AnimationPlayer method-call tracks to sequence all attacks across 3 phases:
## - Phase 1 (100%..60%): Floor root spikes erupting under the player (0.8s telegraph).
## - Phase 2 (<60%): Adds summoned glowing spore orbs + double spikes.
## - Phase 3 (<30%): Faster attack cadence + sweeping arena-wide root wave.

@export_group("Boss Identity & Drops")
@export var boss_id: StringName = &"rootmother"
@export var boss_display_name: String = "THE ROOTMOTHER"
@export var ember_shard_scene: PackedScene
@export var ember_shard_pickup_id: StringName = &"boss_rootmother_ember_shard"
@export var shard_drop_offset: Vector2 = Vector2(-56.0, -24.0)

@export_group("Phase Thresholds & Cadence")
@export_range(0.1, 0.9, 0.05) var phase2_hp_ratio: float = 0.60
@export_range(0.05, 0.6, 0.05) var phase3_hp_ratio: float = 0.30
@export var intro_duration: float = 1.0
@export var phase1_attack_cooldown: float = 1.9
@export var phase2_attack_cooldown: float = 1.5
@export var phase3_attack_cooldown: float = 1.0
@export var phase3_speed_multiplier: float = 1.45

@export_group("Attack: Root Spikes")
@export var root_spike_scene: PackedScene
## Required 0.8s floor telegraph before each root spike erupts.
@export var root_spike_telegraph: float = 0.8
@export var root_spike_active: float = 0.38
@export var root_spike_retract: float = 0.24
@export var phase2_spike_stagger: float = 0.32

@export_group("Attack: Spore Orbs (Phase 2+)")
@export var spore_orb_scene: PackedScene
@export_range(1, 6, 1) var spore_orb_count: int = 3
@export var spore_orb_windup: float = 0.55
@export var spore_orb_speed: float = 64.0

@export_group("Attack: Arena Roots Sweep (Phase 3)")
@export_range(4, 14, 1) var sweep_spike_count: int = 8
@export var sweep_spike_interval: float = 0.14
@export var sweep_telegraph: float = 0.65

@export_group("Arena Bounds")
@export var arena_floor_y: float = 224.0
@export var arena_left_x: float = 96.0
@export var arena_right_x: float = 440.0

@export_group("Boss Audio")
@export var roar_sfx: AudioStream = null

const DEFAULT_BOSS_ROAR_SFX: String = "res://assets/audio/sfx/sfx_boss_roar.wav"

var encounter_active: bool = false
var current_phase: int = 1

var _busy_in_sequence: bool = false
var _next_attack_timer: float = 0.0
var _attack_cycle_index: int = 0
var _sweep_left_to_right: bool = true
var _spawned_hazards: Array[Node] = []

@onready var _anim_player: AnimationPlayer = $AnimationPlayer
@onready var _sprite: AnimatedSprite2D = $Visual/Sprite
@onready var _core_light: LightFlicker = $CoreLight


func _on_enemy_ready() -> void:
	uses_gravity = false
	knockback_resistance = 1.0
	boss_immune = true
	if roar_sfx == null and ResourceLoader.exists(DEFAULT_BOSS_ROAR_SFX):
		roar_sfx = load(DEFAULT_BOSS_ROAR_SFX) as AudioStream
	if _sprite != null:
		_sprite.animation_finished.connect(_on_sprite_animation_finished)
	_play_sprite(&"idle")
	if _anim_player != null and _anim_player.has_animation(&"idle"):
		_anim_player.play(&"idle")


func _on_sprite_animation_finished() -> void:
	if _sprite != null and _sprite.animation == &"hurt" and not _busy_in_sequence and current_state != State.DEAD:
		_play_sprite(&"idle", 1.25 if current_phase >= 3 else 1.0)


func _physics_process(delta: float) -> void:
	_update_hit_flash(delta)
	_refresh_target_player()

	if not encounter_active or current_state == State.DEAD:
		return

	if not _busy_in_sequence:
		_next_attack_timer -= delta
		if _next_attack_timer <= 0.0:
			_choose_and_start_attack()


## Begins the boss encounter (invoked by BossArena when the player enters).
func start_encounter() -> void:
	if encounter_active or current_state == State.DEAD:
		return
	encounter_active = true
	current_phase = 1
	_busy_in_sequence = true
	_attack_cycle_index = 0
	EventBus.boss_started.emit(boss_id, boss_display_name, max_health)
	EventBus.boss_health_changed.emit(boss_id, health, max_health)
	play_one_shot_sfx(roar_sfx, 0.0, 0.03)
	Juice.screen_shake(3.0, 0.45)

	if _anim_player != null and _anim_player.has_animation(&"roar_intro"):
		_anim_player.speed_scale = 1.0 / maxf(intro_duration, 0.2)
		_play_sprite(&"spore_burst", _anim_player.speed_scale)
		_anim_player.play(&"roar_intro")
	else:
		_finish_attack_sequence()


## Overrides BaseEnemy damage to broadcast boss HP and trigger Phase 2 / Phase 3 transitions.
func take_damage(amount: int, knockback: Vector2 = Vector2.ZERO, source_position: Vector2 = Vector2.ZERO) -> void:
	if not encounter_active or amount <= 0 or current_state == State.DEAD:
		return

	health = maxi(health - amount, 0)
	health_changed.emit(health, max_health)
	EventBus.boss_health_changed.emit(boss_id, health, max_health)
	_trigger_hit_flash()
	var dmg_color: Color = Color(1.0, 0.86, 0.34, 1.0) if amount >= 2 else Color(0.98, 0.96, 0.92, 1.0)
	Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -44.0), str(amount), dmg_color)
	if health > 0:
		play_one_shot_sfx(hurt_sfx, -2.5, 0.06)

	if health <= 0:
		_start_defeat_sequence()
		return

	if not _busy_in_sequence:
		_play_sprite(&"hurt", 1.0)

	var ratio: float = float(health) / float(maxi(max_health, 1))
	if current_phase < 3 and ratio <= phase3_hp_ratio:
		_enter_phase(3)
	elif current_phase < 2 and ratio <= phase2_hp_ratio:
		_enter_phase(2)


## Bosses are immune to full Root CC, taking a brief stagger pause instead.
func apply_root_or_stagger(_effect_id: StringName, _root_duration: float, stagger_duration: float = 0.35) -> bool:
	if not encounter_active or current_state == State.DEAD:
		return false
	_next_attack_timer += stagger_duration
	_trigger_hit_flash()
	if not _busy_in_sequence:
		_play_sprite(&"hurt", 1.0)
	return false


func _enter_phase(new_phase: int) -> void:
	current_phase = new_phase
	play_one_shot_sfx(roar_sfx, -1.0, 0.05)
	Juice.screen_shake(2.6, 0.32)
	if _core_light != null:
		_core_light.color = Color(1.0, 0.42, 0.36, 1.0) if current_phase >= 3 else Color(0.32, 1.0, 0.58, 1.0)
		_core_light.base_energy = 0.92 if current_phase >= 3 else 0.86

	if not _busy_in_sequence and _anim_player != null and _anim_player.has_animation(&"phase_shift"):
		_busy_in_sequence = true
		_anim_player.speed_scale = 1.0
		_play_sprite(&"spore_burst", 1.1)
		_anim_player.play(&"phase_shift")


func _choose_and_start_attack() -> void:
	_busy_in_sequence = true
	var speed_mult: float = (phase3_speed_multiplier if current_phase >= 3 else 1.0) * get_speed_multiplier()
	if _anim_player != null:
		_anim_player.speed_scale = speed_mult

	var chosen_anim: StringName = &"attack_root_spikes"
	var chosen_sprite: StringName = &"summon"
	match current_phase:
		1:
			chosen_anim = &"attack_root_spikes"
			chosen_sprite = &"summon"
		2:
			var p2_pattern: Array[StringName] = [&"attack_root_spikes", &"attack_spore_orbs"]
			chosen_anim = p2_pattern[_attack_cycle_index % p2_pattern.size()]
			chosen_sprite = &"summon" if chosen_anim == &"attack_root_spikes" else &"spore_burst"
		_:
			var p3_pattern: Array[StringName] = [
				&"attack_arena_sweep",
				&"attack_spore_orbs",
				&"attack_root_spikes",
			]
			chosen_anim = p3_pattern[_attack_cycle_index % p3_pattern.size()]
			if chosen_anim == &"attack_arena_sweep":
				chosen_sprite = &"root_slam"
			elif chosen_anim == &"attack_spore_orbs":
				chosen_sprite = &"spore_burst"
			else:
				chosen_sprite = &"summon"

	_attack_cycle_index += 1
	_play_sprite(chosen_sprite, speed_mult)
	if _anim_player != null and _anim_player.has_animation(chosen_anim):
		_anim_player.play(chosen_anim)
	else:
		_execute_root_spikes()
		_finish_attack_sequence()


# ---------------------------------------------------------------------------
# AnimationPlayer Method-Call Track Callbacks
# ---------------------------------------------------------------------------

## Phase 1+: Summons floor root spike(s) directly under the player (0.8s telegraph).
func _execute_root_spikes() -> void:
	if current_state == State.DEAD or root_spike_scene == null:
		return

	var target_x: float = _get_clamped_player_x()
	_spawn_root_spike(target_x, root_spike_telegraph)

	# In Phase 2+, add a staggered follow-up spike tracking the player's updated position.
	if current_phase >= 2:
		_spawn_delayed_tracking_spike(phase2_spike_stagger)


func _spawn_delayed_tracking_spike(delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if not is_inside_tree() or current_state == State.DEAD:
		return
	var follow_x: float = _get_clamped_player_x()
	var telegraph: float = root_spike_telegraph * (0.85 if current_phase >= 3 else 1.0)
	_spawn_root_spike(follow_x, telegraph)


## Phase 2+: Summons glowing BossSporeOrbs in an arc above The Rootmother.
func _execute_spore_orbs() -> void:
	if current_state == State.DEAD or spore_orb_scene == null:
		return
	var parent_node: Node = get_parent()
	if parent_node == null:
		return

	var orb_total: int = spore_orb_count + (1 if current_phase >= 3 else 0)
	for i: int in range(orb_total):
		var t: float = 0.5 if orb_total == 1 else float(i) / float(orb_total - 1)
		var angle: float = lerpf(-PI * 0.85, -PI * 0.15, t)
		var spawn_offset: Vector2 = Vector2(cos(angle) * 44.0, sin(angle) * 34.0 - 44.0)
		var orb_node: Node = spore_orb_scene.instantiate()
		if orb_node is BossSporeOrb:
			var orb: BossSporeOrb = orb_node as BossSporeOrb
			orb.global_position = global_position + spawn_offset
			orb.windup_delay = spore_orb_windup * (0.75 if current_phase >= 3 else 1.0)
			orb.drift_speed = spore_orb_speed * (1.2 if current_phase >= 3 else 1.0)
		parent_node.add_child(orb_node)
		_spawned_hazards.append(orb_node)


## Phase 3: Sweeps a staggered wave of root spikes across the arena floor.
func _execute_arena_sweep() -> void:
	if current_state == State.DEAD or root_spike_scene == null:
		return
	var left_to_right: bool = _sweep_left_to_right
	_sweep_left_to_right = not _sweep_left_to_right
	_run_arena_sweep_wave(left_to_right)


func _run_arena_sweep_wave(left_to_right: bool) -> void:
	var count: int = maxi(sweep_spike_count, 2)
	for i: int in range(count):
		if not is_inside_tree() or current_state == State.DEAD:
			return
		var frac: float = float(i) / float(count - 1)
		var spike_x: float = lerpf(arena_left_x, arena_right_x, frac if left_to_right else (1.0 - frac))
		_spawn_root_spike(spike_x, sweep_telegraph)
		await get_tree().create_timer(sweep_spike_interval).timeout


## Called at the end of every AnimationPlayer attack/intro/phase-shift clip.
func _finish_attack_sequence() -> void:
	if current_state == State.DEAD:
		return
	_busy_in_sequence = false
	match current_phase:
		1:
			_next_attack_timer = phase1_attack_cooldown
		2:
			_next_attack_timer = phase2_attack_cooldown
		_:
			_next_attack_timer = phase3_attack_cooldown

	var idle_speed: float = 1.25 if current_phase >= 3 else 1.0
	_play_sprite(&"idle", idle_speed)
	if _anim_player != null and _anim_player.has_animation(&"idle"):
		_anim_player.speed_scale = idle_speed
		_anim_player.play(&"idle")


# ---------------------------------------------------------------------------
# Defeat & Helpers
# ---------------------------------------------------------------------------

func _play_sprite(anim_name: StringName, speed: float = 1.0) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if _sprite.sprite_frames.has_animation(anim_name):
		_sprite.speed_scale = speed
		_sprite.play(anim_name)


func _start_defeat_sequence() -> void:
	change_state(State.DEAD)
	encounter_active = false
	_busy_in_sequence = true

	if _contact_area != null:
		_contact_area.set_deferred(&"monitoring", false)
		_contact_area.set_deferred(&"monitorable", false)
	var hurtbox: Area2D = get_node_or_null("Hurtbox") as Area2D
	if hurtbox != null:
		hurtbox.set_deferred(&"monitoring", false)
		hurtbox.set_deferred(&"monitorable", false)

	# Clear lingering projectiles/spikes so the player is safe upon victory.
	for hazard: Node in _spawned_hazards:
		if is_instance_valid(hazard):
			hazard.queue_free()
	_spawned_hazards.clear()

	_play_sprite(&"death", 1.0)
	if _anim_player != null and _anim_player.has_animation(&"defeated"):
		_anim_player.speed_scale = 1.0
		_anim_player.play(&"defeated")
	else:
		_complete_defeat()


## Called at the end of the `defeated` AnimationPlayer track.
func _complete_defeat() -> void:
	_spawn_death_effect()
	_spawn_ember_shard()
	EventBus.boss_defeated.emit(boss_id)
	enemy_died.emit(self)
	queue_free()


func _spawn_ember_shard() -> void:
	if ember_shard_scene == null or GameState.has_collected_item(ember_shard_pickup_id):
		return
	var parent_node: Node = get_parent()
	if parent_node == null:
		return

	var shard_node: Node = ember_shard_scene.instantiate()
	if shard_node is EmberShardPickup:
		var shard: EmberShardPickup = shard_node as EmberShardPickup
		shard.pickup_id = ember_shard_pickup_id
		shard.global_position = Vector2(
			clampf(global_position.x + shard_drop_offset.x, arena_left_x + 24.0, arena_right_x - 24.0),
			arena_floor_y + shard_drop_offset.y
		)
	parent_node.call_deferred(&"add_child", shard_node)


func _spawn_root_spike(x_pos: float, telegraph: float) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null or root_spike_scene == null:
		return

	var spike_node: Node = root_spike_scene.instantiate()
	if spike_node is RootSpike:
		var spike: RootSpike = spike_node as RootSpike
		spike.configure(telegraph, root_spike_active, root_spike_retract)
		spike.global_position = Vector2(x_pos, arena_floor_y)
	parent_node.add_child(spike_node)
	_spawned_hazards.append(spike_node)


func _get_clamped_player_x() -> float:
	if target_player != null and is_instance_valid(target_player):
		return clampf(target_player.global_position.x, arena_left_x, arena_right_x)
	return (arena_left_x + arena_right_x) * 0.5
