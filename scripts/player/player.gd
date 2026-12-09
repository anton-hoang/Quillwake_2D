class_name Player
extends CharacterBody2D
## 2D Metroidvania player controller for Mosswake.
##
## Uses an explicit enum state machine covering movement, jumping, dashing,
## ladder climbing, melee combat, hurt/invulnerability feedback, and death.
## All tuning parameters live in `PlayerStats` (`res://resources/PlayerStats.tres`).

## All player locomotion and combat states.
enum State {
	IDLE,
	RUN,
	JUMP,
	FALL,
	DOUBLE_JUMP,
	DASH,
	WALL_SLIDE,
	CLIMB_LADDER,
	ATTACK,
	CAST_SKILL,
	HURT,
	DEAD,
}

## Emitted whenever the player's health masks change.
signal health_changed(current_health: int, max_health: int)
## Emitted whenever the player's special-skill energy changes.
signal energy_changed(current_energy: float, max_energy: float)
## Emitted after every state machine transition.
signal state_changed(previous_state: State, new_state: State)
## Emitted once when health reaches 0 and the player enters DEAD.
signal player_died()

const LADDER_GROUP: StringName = &"ladders"

## Inspector-editable Resource holding all feel and combat tuning values.
@export var stats: PlayerStats

@export_group("Outline & Hit Flash")
## Pixel outline color applied to the player's `SpriteOutline.tres` ShaderMaterial.
@export var outline_color: Color = Color(0.11, 0.07, 0.05, 1.0)
## Outline thickness in texture pixels.
@export_range(0.0, 3.0, 1.0) var outline_width: float = 1.0
## Enables or disables the pixel outline on the player sprite.
@export var outline_enabled: bool = true
## Hit-flash tint color applied when taking damage.
@export var hit_flash_color: Color = Color(1.0, 0.98, 0.92, 1.0)
## Duration in seconds to tween shader parameter `flash` from 1.0 to 0.0.
@export_range(0.02, 0.5, 0.01) var hit_flash_duration: float = 0.12

@export_group("Rim Light")
## Enables the subtle warm short-range rim PointLight2D separating player from background.
@export var rim_light_enabled: bool = true
## Warm tint for the player's separation rim light.
@export var rim_light_color: Color = Color(1.0, 0.88, 0.64, 1.0)
## Low energy level for the player's rim light.
@export_range(0.0, 1.0, 0.01) var rim_light_energy: float = 0.36
## Short texture_scale radius for the player's rim light.
@export_range(0.1, 1.5, 0.05) var rim_light_scale: float = 0.45

@export_group("Melee Combo Audio")
## Optional inspector override for the 3-hit melee combo sounds (auto-loads sfx_attack_combo_1..3 if empty).
@export var attack_combo_sfx: Array[AudioStream] = []
## Time window (seconds) after finishing a swing during which the next attack continues the 3-hit combo.
@export_range(0.2, 1.5, 0.05) var attack_combo_window: float = 0.45
## Playback volume in dB for normal melee swing SFX.
@export_range(-24.0, 6.0, 0.5) var attack_sfx_volume_db: float = -2.0
## Subtle +/- pitch randomization applied to each swing so repeated attacks sound natural.
@export_range(0.0, 0.15, 0.01) var attack_sfx_pitch_jitter: float = 0.04
## Sound played when a melee swing connects with an enemy (auto-loads sfx_attack_hit.mp3 if empty).
@export var attack_hit_sfx: AudioStream = null
## Playback volume in dB for the melee hit-impact sound.
@export_range(-24.0, 6.0, 0.5) var attack_hit_sfx_volume_db: float = 0.0
## Sound played when the player jumps or double-jumps (auto-loads sfx_jump.mp3 if empty).
@export var jump_sfx: AudioStream = null
## Playback volume in dB for jump SFX.
@export_range(-24.0, 6.0, 0.5) var jump_sfx_volume_db: float = -3.0
## Pitch multiplier applied on double jump so it feels lighter than the ground jump.
@export_range(0.8, 1.5, 0.02) var double_jump_pitch_scale: float = 1.16
## Sound played when landing on the ground (auto-loads sfx_land.mp3 if empty).
@export var land_sfx: AudioStream = null
## Sound played on a heavier landing / stone impact (auto-loads sfx_land_stone.mp3 if empty).
@export var hard_land_sfx: AudioStream = null
## Sound played when landing on wooden plank platforms or root pillars (auto-loads sfx_land_wood.mp3 if empty).
@export var wood_land_sfx: AudioStream = null
## Minimum downward speed (px/s) before landing to play `hard_land_sfx` instead of `land_sfx`.
@export_range(100.0, 400.0, 10.0) var hard_land_speed_threshold: float = 240.0
## Playback volume in dB for landing SFX.
@export_range(-24.0, 6.0, 0.5) var land_sfx_volume_db: float = -3.0
## Sound played when the player dashes (auto-loads sfx_dash.mp3 if empty).
@export var dash_sfx: AudioStream = null
## Playback volume in dB for dash SFX.
@export_range(-24.0, 6.0, 0.5) var dash_sfx_volume_db: float = -2.0
## Looping footstep sound played while running on the ground (auto-loads sfx_footsteps_moss.mp3 if empty).
@export var footstep_sfx: AudioStream = null
## Playback volume in dB for running footsteps.
@export_range(-30.0, 6.0, 0.5) var footstep_sfx_volume_db: float = -6.0
## Looping climb sound played while moving up/down a ladder (auto-loads sfx_ladder_climb.mp3 if empty).
@export var ladder_climb_sfx: AudioStream = null
## Playback volume in dB for ladder climbing SFX.
@export_range(-30.0, 6.0, 0.5) var ladder_climb_sfx_volume_db: float = -4.0

@export_group("Focus Heal")
## Energy consumed to restore HP masks when channeling Focus Heal (`Q` / `H` / `LB`).
@export_range(10.0, 100.0, 1.0) var focus_heal_energy_cost: float = 33.0
## Hold duration in seconds required to complete a Focus Heal channel.
@export_range(0.25, 2.0, 0.05) var focus_heal_duration: float = 0.75
## Number of health masks restored per completed Focus Heal channel.
@export_range(1, 5, 1) var focus_heal_amount: int = 1

## Current active state in the finite state machine.
var current_state: State = State.IDLE
## Current horizontal facing direction (-1 = left, 1 = right).
var facing_direction: int = 1
## Current health masks (0..stats.max_health).
var health: int = 5
var health_exact: float = 5.0
## Current energy for special skills (0..stats.max_energy).
var energy: float = 50.0

var _input_enabled: bool = true

# Jump feel timers and flags.
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _can_double_jump: bool = false

# Dash timers and flags.
var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_buffer_timer: float = 0.0
var _air_dash_available: bool = true

# Wall cling / wall jump tracking.
var _wall_normal_x: int = 0
var _wall_coyote_timer: float = 0.0
var _wall_jump_lock_timer: float = 0.0
var _wall_slide_dust_timer: float = 0.0

# Ladder tracking.
var _overlapping_ladders: Array[Area2D] = []
var _active_ladder: Area2D = null
var _ladder_regrab_timer: float = 0.0

# Melee attack tracking.
var _attack_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _attack_frame_counter: int = 0
var _attack_hitbox_active: bool = false
var _hit_targets_this_swing: Array[Node] = []
var _attack_combo_step: int = 0
var _attack_combo_timer: float = 0.0
var _is_down_attack: bool = false
var _pogo_triggered_this_swing: bool = false
var _attack_pivot_base_pos: Vector2 = Vector2(0.0, -8.0)
var _melee_base_mask: int = 4

const DEFAULT_ATTACK_COMBO_SFX_PATHS: Array[String] = [
	"res://assets/audio/sfx/sfx_attack_combo_3.mp3",
]
const DEFAULT_ATTACK_HIT_SFX_PATH: String = "res://assets/audio/sfx/sfx_attack_hit.mp3"
const DEFAULT_JUMP_SFX_PATH: String = "res://assets/audio/sfx/sfx_jump.mp3"
const DEFAULT_LAND_SFX_PATH: String = "res://assets/audio/sfx/sfx_land.mp3"
const DEFAULT_HARD_LAND_SFX_PATH: String = "res://assets/audio/sfx/sfx_land_stone.mp3"
const DEFAULT_WOOD_LAND_SFX_PATH: String = "res://assets/audio/sfx/sfx_land_wood.mp3"
const DEFAULT_DASH_SFX_PATH: String = "res://assets/audio/sfx/sfx_dash.mp3"
const DEFAULT_FOOTSTEP_SFX_PATH: String = "res://assets/audio/sfx/sfx_footsteps_moss.mp3"
const DEFAULT_LADDER_CLIMB_SFX_PATH: String = "res://assets/audio/sfx/sfx_ladder_climb.mp3"
const DEFAULT_PLAYER_HURT_SFX_PATH: String = "res://assets/audio/sfx/sfx_player_hurt.wav"
const DEFAULT_PLAYER_DEATH_SFX_PATH: String = "res://assets/audio/sfx/sfx_player_death.wav"

var _hit_sfx_player: AudioStreamPlayer2D = null
var _movement_sfx_player: AudioStreamPlayer2D = null
var _footstep_sfx_player: AudioStreamPlayer2D = null
var _ladder_sfx_player: AudioStreamPlayer2D = null
var _hurt_sfx_stream: AudioStream = null
var _death_sfx_stream: AudioStream = null
var _pre_land_fall_speed: float = 0.0

# Hurt / i-frames / hit-stop tracking.
var _hurt_timer: float = 0.0
var _invincibility_timer: float = 0.0
var _blink_timer: float = 0.0
var _hit_stop_active: bool = false
var _was_on_floor: bool = false
var _outline_material: ShaderMaterial = null
var _flash_tween: Tween = null
var _skill_lock_movement: bool = false
var _skill_invulnerable: bool = false
var _skill_velocity_override_active: bool = false
var _skill_velocity_override: Vector2 = Vector2.ZERO
var _sprite_base_pos: Vector2 = Vector2(0.0, -14.0)
## True while an active skill grants immunity to fall damage (e.g., Skyfall Talon plunge).
var fall_damage_immune: bool = false

# Focus Heal channeling state.
var _focus_healing: bool = false
var _focus_heal_timer: float = 0.0
var _focus_pulse_time: float = 0.0
var _focus_bar_bg: ColorRect = null
var _focus_bar_fill: ColorRect = null
var _focus_particles: CPUParticles2D = null

# Movement polish VFX timers.
var _dash_ghost_timer: float = 0.0
var _run_dust_timer: float = 0.0

const VFX_BURST_SCENE: PackedScene = preload("res://scenes/props/VfxBurst.tscn")

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _attack_pivot: Node2D = $AttackPivot
@onready var _melee_hitbox: Area2D = $AttackPivot/MeleeHitbox
@onready var _melee_shape: CollisionShape2D = $AttackPivot/MeleeHitbox/HitboxShape
@onready var _slash_visual: AnimatedSprite2D = $AttackPivot/MeleeHitbox/SlashVisual
@onready var _hurtbox: Area2D = $Hurtbox
@onready var _ladder_detector: Area2D = $LadderDetector
@onready var _camera: Camera2D = $Camera2D
@onready var _rim_light: PointLight2D = get_node_or_null("RimLight") as PointLight2D
@onready var _skill_caster: SkillCaster = get_node_or_null("SkillCaster") as SkillCaster
@onready var _attack_sfx_player: AudioStreamPlayer2D = get_node_or_null("AttackSfxPlayer") as AudioStreamPlayer2D


func _ready() -> void:
	if stats == null:
		stats = PlayerStats.new()

	if not is_in_group(RoomManager.PLAYER_GROUP):
		add_to_group(RoomManager.PLAYER_GROUP)

	# Initialize vitals from stats and GameState (preserve Max HP upgrades like 4 Ember Shards).
	var effective_max_hp: int = maxi(GameState.max_hp, stats.max_health)
	GameState.max_hp = effective_max_hp
	health_exact = clampf(GameState.current_hp_exact, 0.0, float(effective_max_hp))
	health = int(ceilf(health_exact - 0.0001)) if health_exact > 0.0 else 0
	if health <= 0:
		health = effective_max_hp
		health_exact = float(effective_max_hp)
	GameState.current_hp = health
	GameState.current_hp_exact = health_exact
	GameState.max_energy = stats.max_energy
	GameState.energy = clampf(GameState.energy, 0.0, stats.max_energy)
	energy = GameState.energy

	# Wire child Area2D detectors and global vital updates.
	_melee_hitbox.body_entered.connect(_on_melee_target_entered)
	_melee_hitbox.area_entered.connect(_on_melee_target_entered)
	_hurtbox.area_entered.connect(_on_hurtbox_area_entered)
	_ladder_detector.area_entered.connect(_on_ladder_area_entered)
	_ladder_detector.area_exited.connect(_on_ladder_area_exited)
	EventBus.player_health_changed.connect(_on_game_state_health_changed)
	EventBus.player_energy_changed.connect(_on_game_state_energy_changed)
	EventBus.equipped_charms_changed.connect(_on_equipped_charms_changed)
	_apply_charm_bonuses()

	_set_melee_hitbox_active(false)
	if _attack_pivot != null:
		_attack_pivot_base_pos = _attack_pivot.position
	if _melee_hitbox != null:
		_melee_base_mask = _melee_hitbox.collision_mask
	if _sprite != null:
		_sprite_base_pos = _sprite.position
	_setup_attack_combo_audio()
	_setup_outline_material()
	_apply_rim_light_settings()
	_apply_facing_visuals()
	_play_state_animation(current_state)

	# Broadcast initial vital states for local listeners and EventBus HUD subscribers.
	health_changed.emit(health, effective_max_hp)
	energy_changed.emit(energy, stats.max_energy)
	EventBus.player_health_changed.emit(health, effective_max_hp)
	EventBus.player_energy_changed.emit(energy, stats.max_energy)
	state_changed.emit(current_state, current_state)


func _exit_tree() -> void:
	# Guarantee Engine.time_scale is never left frozen if the scene unloads mid hit-stop.
	if _hit_stop_active:
		Engine.time_scale = 1.0
		_hit_stop_active = false


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	_update_invincibility_blink(delta)

	if not _input_enabled and current_state != State.DEAD:
		velocity = Vector2.ZERO
		return

	# Check lingering hazard overlaps once i-frames wear off.
	if current_state != State.DEAD:
		var cur_room: Room = get_tree().current_scene as Room
		if cur_room != null and global_position.y > float(cur_room.camera_limits.end.y) + 32.0:
			die_from_pit()
			return
	if current_state != State.DEAD and _invincibility_timer <= 0.0 and not _skill_invulnerable and current_state != State.DASH:
		_check_overlapping_hazards()

	# Record buffered jump and dash inputs globally so early presses feel snappy.
	if current_state != State.DEAD:
		if Input.is_action_just_pressed(&"jump"):
			_jump_buffer_timer = stats.jump_buffer_time
		if Input.is_action_just_pressed(&"dash"):
			_dash_buffer_timer = stats.dash_buffer_time

	match current_state:
		State.IDLE:
			_state_idle(delta)
		State.RUN:
			_state_run(delta)
		State.JUMP:
			_state_jump(delta)
		State.FALL:
			_state_fall(delta)
		State.DOUBLE_JUMP:
			_state_double_jump(delta)
		State.DASH:
			_state_dash(delta)
		State.WALL_SLIDE:
			_state_wall_slide(delta)
		State.CLIMB_LADDER:
			_state_climb_ladder(delta)
		State.ATTACK:
			_state_attack(delta)
		State.CAST_SKILL:
			_state_cast_skill(delta)
		State.HURT:
			_state_hurt(delta)
		State.DEAD:
			_state_dead(delta)

	var fall_speed_before_slide: float = velocity.y
	move_and_slide()

	# Refresh grounded movement resources immediately after landing.
	var on_floor_now: bool = is_on_floor()
	if on_floor_now and not _was_on_floor and current_state != State.CLIMB_LADDER and current_state != State.DEAD:
		var is_hard_land: bool = fall_speed_before_slide >= hard_land_speed_threshold
		_spawn_vfx(&"dust_puff", global_position + Vector2(0.0, -14.0))
		_play_land_sfx(is_hard_land)
		if is_hard_land:
			_spawn_hard_land_vfx()
	_was_on_floor = on_floor_now
	if on_floor_now and current_state != State.CLIMB_LADDER and current_state != State.DEAD:
		_coyote_timer = stats.coyote_time
		_can_double_jump = true
		_air_dash_available = true

	_update_run_dust_vfx(delta, on_floor_now)
	_update_footstep_sfx(on_floor_now)
	_update_ladder_sfx()


# ---------------------------------------------------------------------------
# State Machine Transitions
# ---------------------------------------------------------------------------

## Transitions to `new_state`, running exit/enter hooks and updating animations.
func _change_state(new_state: State) -> void:
	if new_state == current_state:
		return

	var previous: State = current_state
	_exit_state(previous)
	current_state = new_state
	_enter_state(new_state, previous)
	_play_state_animation(new_state)
	state_changed.emit(previous, new_state)


func _enter_state(state: State, previous_state: State) -> void:
	match state:
		State.JUMP:
			if _wall_jump_lock_timer <= 0.0:
				velocity.y = stats.ladder_jump_velocity if previous_state == State.CLIMB_LADDER else stats.jump_velocity
				_play_jump_sfx(false)
				if previous_state != State.CLIMB_LADDER:
					_spawn_vfx(&"dust_puff", global_position + Vector2(0.0, -14.0))
			_coyote_timer = 0.0
			_jump_buffer_timer = 0.0
		State.WALL_SLIDE:
			_can_double_jump = true
			_air_dash_available = true
			_wall_coyote_timer = stats.wall_coyote_time
			_wall_slide_dust_timer = 0.0
			if _wall_normal_x != 0:
				set_facing_direction(-_wall_normal_x)
			if velocity.y > stats.wall_slide_speed:
				velocity.y = stats.wall_slide_speed
		State.DOUBLE_JUMP:
			velocity.y = stats.double_jump_velocity
			_can_double_jump = false
			_jump_buffer_timer = 0.0
			_play_jump_sfx(true)
			_spawn_vfx(&"dust_puff", global_position + Vector2(0.0, -10.0))
			Juice.spawn_ring_burst(get_parent(), global_position + Vector2(0.0, -2.0), Color(0.82, 0.96, 0.90, 0.88), 4.0, 18.0, 0.38, 0.24)
		State.DASH:
			_dash_timer = stats.dash_duration
			_dash_cooldown_timer = stats.dash_cooldown
			_dash_buffer_timer = 0.0
			_dash_ghost_timer = 0.0
			if not is_on_floor() and _coyote_timer <= 0.0:
				_air_dash_available = false
			_coyote_timer = 0.0
			velocity = Vector2(float(facing_direction) * stats.dash_speed, 0.0)
			_play_dash_sfx()
			_spawn_dash_afterimage()
			_spawn_vfx(
				&"dash_trail",
				global_position + Vector2(-float(facing_direction) * 8.0, -9.0),
				facing_direction < 0
			)
		State.CLIMB_LADDER:
			velocity = Vector2.ZERO
			_can_double_jump = true
			_air_dash_available = true
			_coyote_timer = 0.0
			_active_ladder = _get_nearest_ladder()
		State.ATTACK:
			_attack_timer = stats.attack_duration
			_attack_frame_counter = 0
			_hit_targets_this_swing.clear()
			_pogo_triggered_this_swing = false
			_is_down_attack = (not is_on_floor() and Input.is_action_pressed(&"move_down"))
			_configure_attack_pivot_orientation(_is_down_attack)
			_set_melee_hitbox_active(false)
			_advance_and_play_attack_combo_sfx()
		State.CAST_SKILL:
			_set_melee_hitbox_active(false)
			if _skill_lock_movement:
				velocity = Vector2.ZERO
		State.HURT:
			_hurt_timer = stats.hurt_duration
			_set_melee_hitbox_active(false)
		State.DEAD:
			_cancel_focus_heal()
			_set_melee_hitbox_active(false)
			_invincibility_timer = 0.0
			_sprite.visible = true
			GameState.register_player_death()
			_spawn_death_mask_shatter()
			Juice.hit_stop(0.08)
			Juice.screen_shake(4.5, 0.24)
			Juice.flash_screen(Color(0.85, 0.16, 0.16, 1.0), 0.34, 0.35)
			if _sprite != null:
				var death_fade: Tween = create_tween()
				death_fade.tween_property(_sprite, "modulate:a", 0.0, 0.45) \
					.set_trans(Tween.TRANS_SINE) \
					.set_ease(Tween.EASE_IN)
			player_died.emit()
			_begin_death_respawn()


func _exit_state(state: State) -> void:
	match state:
		State.ATTACK:
			_set_melee_hitbox_active(false)
			_is_down_attack = false
			_pogo_triggered_this_swing = false
			_configure_attack_pivot_orientation(false)
			_attack_cooldown_timer = stats.attack_cooldown
			_attack_combo_timer = 0.0 if _attack_combo_step >= 2 else attack_combo_window
		State.CAST_SKILL:
			_skill_lock_movement = false
			_skill_invulnerable = false
			_skill_velocity_override_active = false
			_skill_velocity_override = Vector2.ZERO
			fall_damage_immune = false
			_set_skill_crouch_pose(false)
		State.CLIMB_LADDER:
			_active_ladder = null
			_ladder_regrab_timer = stats.ladder_regrab_delay
		State.DASH:
			# Preserve slight momentum without overshooting max run speed.
			velocity.x = clampf(velocity.x, -stats.max_speed, stats.max_speed)


# ---------------------------------------------------------------------------
# Per-State Physics Updates
# ---------------------------------------------------------------------------

func _state_idle(delta: float) -> void:
	if _update_focus_heal(delta):
		return

	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	_apply_horizontal_movement(move_x, delta, true)

	if _try_start_ladder_climb():
		return
	if _try_start_dash(move_x):
		return
	if _try_start_attack():
		return
	if _try_ground_or_coyote_jump():
		return
	if not is_on_floor():
		_change_state(State.FALL)
		return
	if not is_zero_approx(move_x):
		_change_state(State.RUN)


func _state_run(delta: float) -> void:
	if _update_focus_heal(delta):
		return

	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	_apply_horizontal_movement(move_x, delta, true)

	if _try_start_ladder_climb():
		return
	if _try_start_dash(move_x):
		return
	if _try_start_attack():
		return
	if _try_ground_or_coyote_jump():
		return
	if not is_on_floor():
		_change_state(State.FALL)
		return
	if is_zero_approx(move_x) and is_zero_approx(velocity.x):
		_change_state(State.IDLE)


func _state_jump(delta: float) -> void:
	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	_apply_horizontal_movement(move_x, delta, false)
	_apply_variable_jump_cut()
	_apply_gravity(delta)

	if _try_start_ladder_climb():
		return
	if _try_start_dash(move_x):
		return
	if _try_start_attack():
		return
	if _try_start_wall_slide(move_x):
		return
	if _try_wall_coyote_jump():
		return
	if _try_double_jump():
		return
	if velocity.y >= 0.0:
		_change_state(State.FALL)


func _state_double_jump(delta: float) -> void:
	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	_apply_horizontal_movement(move_x, delta, false)
	_apply_variable_jump_cut()
	_apply_gravity(delta)

	if _try_start_ladder_climb():
		return
	if _try_start_dash(move_x):
		return
	if _try_start_attack():
		return
	if _try_start_wall_slide(move_x):
		return
	if velocity.y >= 0.0:
		_change_state(State.FALL)


func _state_fall(delta: float) -> void:
	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	_apply_horizontal_movement(move_x, delta, false)
	_apply_gravity(delta)

	if _try_start_ladder_climb():
		return
	if _try_start_dash(move_x):
		return
	if _try_start_attack():
		return
	if _try_start_wall_slide(move_x):
		return
	if _try_ground_or_coyote_jump():
		return
	if _try_wall_coyote_jump():
		return
	if _try_double_jump():
		return
	if is_on_floor():
		if _jump_buffer_timer > 0.0:
			_change_state(State.JUMP)
		elif not is_zero_approx(move_x):
			_change_state(State.RUN)
		else:
			_change_state(State.IDLE)


func _state_dash(delta: float) -> void:
	# Dash ignores gravity and holds a crisp horizontal burst.
	velocity = Vector2(float(facing_direction) * stats.dash_speed, 0.0)
	_dash_ghost_timer += delta
	if _dash_ghost_timer >= 0.032:
		_dash_ghost_timer = 0.0
		_spawn_dash_afterimage()
		if GameState.is_charm_equipped(GameState.CHARM_EMBER_DASH):
			_trigger_ember_dash_burn()
	_dash_timer -= delta
	if _dash_timer <= 0.0:
		if is_on_floor():
			var move_x: float = Input.get_axis(&"move_left", &"move_right")
			_change_state(State.RUN if not is_zero_approx(move_x) else State.IDLE)
		else:
			_change_state(State.FALL)


func _state_wall_slide(delta: float) -> void:
	if not GameState.has_ability(GameState.ABILITY_WALL_CLING):
		_change_state(State.FALL)
		return

	var move_x: float = Input.get_axis(&"move_left", &"move_right")

	# Allow dashing away from the wall cleanly.
	if _try_start_dash(float(_wall_normal_x)):
		return

	# Crisp wall jump off the clinging surface.
	if _jump_buffer_timer > 0.0:
		_perform_wall_jump()
		return

	if _try_start_attack():
		return

	if is_on_floor():
		_change_state(State.RUN if not is_zero_approx(move_x) else State.IDLE)
		return

	# Release wall if no longer touching it or player actively steers away.
	var pushing_away: bool = (move_x * float(_wall_normal_x) > 0.25)
	if not is_on_wall() or pushing_away:
		_change_state(State.FALL)
		return

	_wall_coyote_timer = stats.wall_coyote_time
	# Keep gentle contact against the wall and cap downward slide speed.
	velocity.x = -float(_wall_normal_x) * 18.0
	var slide_cap: float = stats.wall_slide_speed * (1.75 if Input.is_action_pressed(&"move_down") else 1.0)
	velocity.y = minf(velocity.y + stats.gravity * 0.45 * delta, slide_cap)

	_wall_slide_dust_timer += delta
	if _wall_slide_dust_timer >= 0.14:
		_wall_slide_dust_timer = 0.0
		var host: Node = get_parent()
		if host != null:
			var fleck: ColorRect = ColorRect.new()
			fleck.size = Vector2(2.0, 2.0)
			fleck.color = Color(0.74, 0.78, 0.66, 0.78)
			fleck.global_position = (global_position + Vector2(-float(_wall_normal_x) * 5.0, -10.0)).round()
			fleck.z_index = 6
			host.add_child(fleck)
			var t: Tween = fleck.create_tween()
			t.set_parallel(true)
			t.tween_property(fleck, "position:y", fleck.position.y - 5.0, 0.22)
			t.tween_property(fleck, "modulate:a", 0.0, 0.22)
			t.set_parallel(false)
			t.tween_callback(fleck.queue_free)


func _state_climb_ladder(delta: float) -> void:
	if _overlapping_ladders.is_empty():
		_change_state(State.IDLE if is_on_floor() else State.FALL)
		return

	if _active_ladder == null or not is_instance_valid(_active_ladder):
		_active_ladder = _get_nearest_ladder()

	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	var move_y: float = Input.get_axis(&"move_up", &"move_down")

	# Allow dashing straight off a ladder if dash is unlocked.
	if _try_start_dash(move_x):
		return

	# Release ladder by jumping (hold down + jump to drop without upward boost).
	if Input.is_action_just_pressed(&"jump"):
		_jump_buffer_timer = 0.0
		velocity.x = move_x * stats.max_speed
		if not is_zero_approx(move_x):
			set_facing_direction(1 if move_x > 0.0 else -1)
		if move_y > 0.5:
			velocity.y = 0.0
			_change_state(State.FALL)
		else:
			velocity.y = stats.ladder_jump_velocity
			_change_state(State.JUMP)
		return

	# Gently center player X onto the ladder while climbing.
	if _active_ladder != null:
		var target_x: float = _active_ladder.global_position.x
		global_position.x = move_toward(global_position.x, target_x, stats.ladder_snap_speed * delta * 10.0)

	velocity = Vector2(0.0, move_y * stats.climb_speed)

	# Pause climbing animation frames when holding still on the ladder.
	if is_zero_approx(move_y):
		_sprite.pause()
	elif not _sprite.is_playing():
		_sprite.play(&"climb_ladder")

	# Automatically dismount at the bottom of the ladder when touching ground.
	if is_on_floor() and move_y > 0.0:
		_change_state(State.IDLE)


func _state_attack(delta: float) -> void:
	var move_x: float = Input.get_axis(&"move_left", &"move_right")
	# Keep facing locked during the swing while preserving fluid platforming inertia.
	_apply_horizontal_movement(move_x, delta, is_on_floor(), false)
	if not is_on_floor():
		_apply_variable_jump_cut()
		_apply_gravity(delta)

	_attack_frame_counter += 1
	# Activate the melee hitbox after the configured startup frames (default: 3 frames).
	if not _attack_hitbox_active and _attack_frame_counter > stats.attack_startup_frames:
		_set_melee_hitbox_active(true)

	_attack_timer -= delta
	if _attack_timer <= 0.0:
		if is_on_floor():
			_change_state(State.RUN if not is_zero_approx(move_x) else State.IDLE)
		else:
			_change_state(State.FALL)


func _state_hurt(delta: float) -> void:
	# Apply knockback drag and gravity while briefly stunned.
	velocity.x = move_toward(velocity.x, 0.0, stats.air_deceleration * delta)
	_apply_gravity(delta)

	_hurt_timer -= delta
	if _hurt_timer <= 0.0:
		if is_on_floor():
			var move_x: float = Input.get_axis(&"move_left", &"move_right")
			_change_state(State.RUN if not is_zero_approx(move_x) else State.IDLE)
		else:
			_change_state(State.FALL)


func _state_cast_skill(delta: float) -> void:
	if _skill_velocity_override_active:
		velocity = _skill_velocity_override
	elif _skill_lock_movement:
		velocity.x = move_toward(velocity.x, 0.0, stats.ground_deceleration * delta)
		velocity.y = 0.0
	else:
		var move_x: float = Input.get_axis(&"move_left", &"move_right")
		_apply_horizontal_movement(move_x, delta, is_on_floor(), false)
		if not is_on_floor():
			_apply_variable_jump_cut()
			_apply_gravity(delta)


func _state_dead(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, stats.ground_deceleration * delta)
	_apply_gravity(delta)


# ---------------------------------------------------------------------------
# Movement & Transition Helpers
# ---------------------------------------------------------------------------

func _apply_horizontal_movement(
	move_x: float,
	delta: float,
	grounded: bool,
	update_facing: bool = true
) -> void:
	if _wall_jump_lock_timer > 0.0 and not grounded:
		return
	var accel: float = stats.ground_acceleration if grounded else stats.air_acceleration
	var decel: float = stats.ground_deceleration if grounded else stats.air_deceleration

	if not is_zero_approx(move_x):
		if update_facing:
			set_facing_direction(1 if move_x > 0.0 else -1)
		velocity.x = move_toward(velocity.x, move_x * stats.max_speed, accel * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)


func _apply_gravity(delta: float) -> void:
	var mult: float = stats.fall_gravity_multiplier if velocity.y > 0.0 else 1.0
	velocity.y = minf(velocity.y + stats.gravity * mult * delta, stats.max_fall_speed)


func _apply_variable_jump_cut() -> void:
	if Input.is_action_just_released(&"jump") and velocity.y < 0.0:
		velocity.y *= stats.jump_cut_multiplier


func _try_ground_or_coyote_jump() -> bool:
	if _jump_buffer_timer > 0.0 and (is_on_floor() or _coyote_timer > 0.0):
		_change_state(State.JUMP)
		return true
	return false


func _try_double_jump() -> bool:
	if not Input.is_action_just_pressed(&"jump"):
		return false
	if not _can_double_jump:
		return false
	if not GameState.has_ability(&"double_jump"):
		return false

	_change_state(State.DOUBLE_JUMP)
	return true


func _try_start_dash(move_x: float) -> bool:
	if _dash_buffer_timer <= 0.0:
		return false
	if not GameState.has_ability(&"dash"):
		return false
	if _dash_cooldown_timer > 0.0:
		return false
	var has_ground_or_coyote: bool = is_on_floor() or _coyote_timer > 0.0
	if not has_ground_or_coyote and not _air_dash_available and current_state != State.CLIMB_LADDER:
		return false

	if not is_zero_approx(move_x):
		set_facing_direction(1 if move_x > 0.0 else -1)
	_change_state(State.DASH)
	return true


func _try_start_attack() -> bool:
	if _attack_cooldown_timer > 0.0:
		return false
	if not Input.is_action_just_pressed(&"attack"):
		return false

	_change_state(State.ATTACK)
	return true


func _try_start_ladder_climb() -> bool:
	if _ladder_regrab_timer > 0.0 or _overlapping_ladders.is_empty():
		return false

	var pressing_up: bool = Input.is_action_pressed(&"move_up")
	var pressing_down: bool = Input.is_action_pressed(&"move_down") and not is_on_floor()
	if pressing_up or pressing_down:
		_change_state(State.CLIMB_LADDER)
		return true
	return false


func _try_start_wall_slide(move_x: float) -> bool:
	if not GameState.has_ability(GameState.ABILITY_WALL_CLING):
		return false
	if is_on_floor() or not is_on_wall() or _wall_jump_lock_timer > 0.0:
		return false
	if velocity.y < -15.0:
		return false
	var wall_normal: Vector2 = get_wall_normal()
	if absf(wall_normal.x) < 0.5:
		return false
	# Require holding toward the wall to cling intentionally.
	if move_x * wall_normal.x >= -0.1:
		return false
	_wall_normal_x = 1 if wall_normal.x > 0.0 else -1
	_change_state(State.WALL_SLIDE)
	return true


func _try_wall_coyote_jump() -> bool:
	if _wall_coyote_timer <= 0.0 or _jump_buffer_timer <= 0.0 or _wall_normal_x == 0:
		return false
	if not GameState.has_ability(GameState.ABILITY_WALL_CLING):
		return false
	_perform_wall_jump()
	return true


func _perform_wall_jump() -> void:
	var kick_dir: int = _wall_normal_x if _wall_normal_x != 0 else -facing_direction
	velocity = Vector2(float(kick_dir) * stats.wall_jump_velocity_x, stats.wall_jump_velocity_y)
	set_facing_direction(kick_dir)
	_wall_jump_lock_timer = stats.wall_jump_lock_time
	_wall_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_can_double_jump = true
	_play_jump_sfx(true)
	_spawn_vfx(&"dust_puff", global_position + Vector2(-float(kick_dir) * 6.0, -10.0), kick_dir < 0)
	Juice.spawn_ring_burst(get_parent(), global_position + Vector2(-float(kick_dir) * 5.0, -8.0), Color(0.84, 0.94, 0.86, 0.85), 3.0, 14.0, 0.36, 0.20)
	_change_state(State.JUMP)


func _tick_timers(delta: float) -> void:
	if _coyote_timer > 0.0 and not is_on_floor():
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	if _jump_buffer_timer > 0.0:
		_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	if _dash_buffer_timer > 0.0:
		_dash_buffer_timer = maxf(_dash_buffer_timer - delta, 0.0)
	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer = maxf(_dash_cooldown_timer - delta, 0.0)
	if _wall_coyote_timer > 0.0 and current_state != State.WALL_SLIDE:
		_wall_coyote_timer = maxf(_wall_coyote_timer - delta, 0.0)
	if _wall_jump_lock_timer > 0.0:
		_wall_jump_lock_timer = maxf(_wall_jump_lock_timer - delta, 0.0)
	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(_attack_cooldown_timer - delta, 0.0)
	if _attack_combo_timer > 0.0 and current_state != State.ATTACK:
		_attack_combo_timer = maxf(_attack_combo_timer - delta, 0.0)
		if _attack_combo_timer <= 0.0:
			_attack_combo_step = 0
	if _ladder_regrab_timer > 0.0:
		_ladder_regrab_timer = maxf(_ladder_regrab_timer - delta, 0.0)


# ---------------------------------------------------------------------------
# Combat, Health, Energy & Hit Feedback
# ---------------------------------------------------------------------------

## Applies damage to the player with knockback, hit-stop, and 1s i-frames.
func take_damage(amount: int, source_position: Vector2 = Vector2.ZERO) -> void:
	if GameState.god_mode or amount <= 0 or current_state == State.DEAD or _invincibility_timer > 0.0 or _skill_invulnerable or current_state == State.DASH:
		return

	_cancel_focus_heal()
	var max_hp_val: int = _get_effective_max_hp()
	health_exact = maxf(health_exact - float(amount) * 0.5, 0.0)
	health = int(ceilf(health_exact - 0.0001)) if health_exact > 0.0 else 0
	GameState.current_hp_exact = health_exact
	GameState.current_hp = health
	health_changed.emit(health, max_hp_val)
	EventBus.player_health_changed.emit(health, max_hp_val)
	EventBus.player_damaged.emit(amount, health, max_hp_val, source_position)

	# Knock back away from the damage source.
	var knock_dir: float = 1.0 if global_position.x >= source_position.x else -1.0
	velocity = Vector2(knock_dir * stats.hurt_knockback_x, stats.hurt_knockback_y)

	_trigger_hit_flash()
	_trigger_hit_stop(stats.hit_stop_duration)

	if health <= 0:
		_play_player_status_sfx(_death_sfx_stream, 0.0)
		_change_state(State.DEAD)
	else:
		_play_player_status_sfx(_hurt_sfx_stream, -1.5)
		_invincibility_timer = stats.invincibility_duration
		_blink_timer = stats.blink_interval
		_change_state(State.HURT)


## Immediately kills and respawns the player when falling into a lethal pit or out of bounds.
func die_from_pit() -> void:
	if current_state == State.DEAD:
		return
	_cancel_focus_heal()
	if not GameState.god_mode:
		health_exact = 0.0
		health = 0
		GameState.current_hp_exact = 0.0
		GameState.current_hp = 0
		var max_hp_val: int = _get_effective_max_hp()
		health_changed.emit(0, max_hp_val)
		EventBus.player_health_changed.emit(0, max_hp_val)
		EventBus.player_damaged.emit(max_hp_val, 0, max_hp_val, global_position)
	velocity = Vector2.ZERO
	_play_player_status_sfx(_death_sfx_stream, 0.0)
	_change_state(State.DEAD)


## Restores health masks up to the effective max HP and emits `health_changed`.
func heal(amount: int) -> void:
	if amount <= 0 or current_state == State.DEAD:
		return
	var max_hp_val: int = _get_effective_max_hp()
	var next_exact: float = minf(health_exact + float(amount), float(max_hp_val))
	if next_exact != health_exact:
		health_exact = next_exact
		health = int(ceilf(health_exact - 0.0001))
		GameState.current_hp_exact = health_exact
		GameState.current_hp = health
		health_changed.emit(health, max_hp_val)
		EventBus.player_health_changed.emit(health, max_hp_val)


## Adds special-skill energy up to `GameState.max_energy` and emits `energy_changed`.
func add_energy(amount: float) -> void:
	if amount <= 0.0:
		return
	GameState.add_energy(amount)


## Attempts to spend `amount` energy (e.g., for a special skill).
## Returns true and emits `energy_changed` if enough energy was available.
func consume_energy(amount: float) -> bool:
	return GameState.consume_energy(amount)


## Returns true if the player is currently able to accept movement/skill inputs.
func is_input_enabled() -> bool:
	return _input_enabled and current_state != State.DEAD


## Returns true if the player's current state and grounding permit casting `skill`.
func can_cast_skill(skill: SkillData) -> bool:
	if skill == null or not _input_enabled or _focus_healing:
		return false
	match current_state:
		State.IDLE, State.RUN, State.JUMP, State.FALL, State.DOUBLE_JUMP:
			pass
		_:
			return false
	if is_on_floor():
		if not skill.can_cast_on_ground:
			return false
	else:
		if not skill.can_cast_in_air:
			return false
	if skill.min_height_above_ground > 0.0 and not has_ground_clearance(skill.min_height_above_ground):
		return false
	return true


## Raycasts straight down against world floors; returns true if no floor is within `min_height` px.
func has_ground_clearance(min_height: float) -> bool:
	if is_on_floor():
		return false
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	if space_state == null:
		return true
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		global_position,
		global_position + Vector2(0.0, min_height),
		1 # Layer 1: world floors
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space_state.intersect_ray(query).is_empty()


## Enables or disables temporary invulnerability & fall-damage immunity during a skill move.
func set_skill_invulnerable(enabled: bool) -> void:
	_skill_invulnerable = enabled
	if enabled:
		fall_damage_immune = true


## Overrides player velocity directly during custom skill movement (e.g., Skyfall Talon dive).
func set_skill_velocity_override(active: bool, override_vel: Vector2 = Vector2.ZERO) -> void:
	_skill_velocity_override_active = active
	_skill_velocity_override = override_vel
	if active:
		velocity = override_vel


## Launches the player upward in a pogo bounce (e.g., Skyfall Talon enemy dive hit), allowing air chains.
func apply_skill_pogo_bounce(bounce_velocity_y: float = -270.0) -> void:
	_skill_lock_movement = false
	_skill_invulnerable = false
	_skill_velocity_override_active = false
	_skill_velocity_override = Vector2.ZERO
	_set_skill_crouch_pose(false)
	_can_double_jump = true
	_air_dash_available = true
	_change_state(State.FALL)
	velocity.y = bounce_velocity_y


## Plays a brief grounded landing squash/pose during skill landing recovery.
func play_skill_landing_pose(duration: float = 0.2) -> void:
	_set_skill_crouch_pose(true)
	_spawn_vfx(&"dust_puff", global_position + Vector2(0.0, -14.0))
	if duration > 0.0:
		get_tree().create_timer(duration).timeout.connect(_clear_landing_pose_if_valid)


func _clear_landing_pose_if_valid() -> void:
	if is_inside_tree():
		_set_skill_crouch_pose(false)


## Enters CAST_SKILL state (called by `SkillCaster` at windup start).
func begin_skill_cast(lock_movement: bool, crouch_windup: bool = false) -> void:
	_skill_lock_movement = lock_movement
	_change_state(State.CAST_SKILL)
	_set_skill_crouch_pose(crouch_windup)


## Called by `SkillCaster` when windup finishes and the skill effect spawns.
func on_skill_windup_finished() -> void:
	_set_skill_crouch_pose(false)


## Exits CAST_SKILL cleanly back to IDLE/RUN/FALL (called by `SkillCaster` after recovery).
func end_skill_cast() -> void:
	_skill_lock_movement = false
	_set_skill_crouch_pose(false)
	if current_state != State.CAST_SKILL:
		return
	if is_on_floor():
		var move_x: float = Input.get_axis(&"move_left", &"move_right")
		_change_state(State.RUN if not is_zero_approx(move_x) else State.IDLE)
	else:
		_change_state(State.FALL)


func _set_skill_crouch_pose(crouching: bool) -> void:
	if _sprite == null:
		return
	if crouching:
		_sprite.position = _sprite_base_pos + Vector2(0.0, 2.0)
		if _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(&"crouch"):
			_sprite.play(&"crouch")
		elif _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(&"idle"):
			_sprite.play(&"idle")
			_sprite.pause()
	else:
		_sprite.position = _sprite_base_pos


## Returns the player's child SkillCaster component if present.
func get_skill_caster() -> SkillCaster:
	return _skill_caster


func _on_game_state_health_changed(current_hp_val: int, _max_hp_val: int) -> void:
	health = current_hp_val


func _on_game_state_energy_changed(current_energy: float, max_energy_val: float) -> void:
	energy = current_energy
	energy_changed.emit(current_energy, max_energy_val)


func _get_effective_max_hp() -> int:
	return maxi(GameState.max_hp, stats.max_health)


func _get_effective_attack_damage() -> int:
	var bonus: int = 1 if GameState.has_upgrade(GameState.UPGRADE_BLADE_FORGING) else 0
	return stats.attack_damage + bonus


func _get_effective_focus_heal_cost() -> float:
	if GameState.has_upgrade(GameState.UPGRADE_STILL_MIND):
		return 25.0
	return focus_heal_energy_cost


func _update_focus_heal(delta: float) -> bool:
	var heal_cost: float = _get_effective_focus_heal_cost()
	var holding: bool = Input.is_action_pressed(&"focus_heal")
	var can_heal: bool = is_on_floor() and health < _get_effective_max_hp() and GameState.energy >= heal_cost
	if not holding or not can_heal:
		if _focus_healing:
			_cancel_focus_heal()
		return false

	if not _focus_healing:
		_focus_healing = true
		_focus_heal_timer = 0.0
		_focus_pulse_time = 0.0
		_set_skill_crouch_pose(true)
		_ensure_focus_heal_vfx()
		if _focus_bar_bg != null:
			_focus_bar_bg.visible = true
		if _focus_particles != null:
			_focus_particles.emitting = true
		if current_state == State.RUN:
			_change_state(State.IDLE)

	velocity.x = move_toward(velocity.x, 0.0, stats.ground_deceleration * delta)
	_focus_heal_timer += delta
	_focus_pulse_time += delta

	if _focus_bar_fill != null:
		var prog: float = clampf(_focus_heal_timer / maxf(focus_heal_duration, 0.05), 0.0, 1.0)
		_focus_bar_fill.size.x = roundf(22.0 * prog)

	if _sprite != null:
		var pulse: float = 0.5 + 0.5 * sin(_focus_pulse_time * 18.0)
		_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0).lerp(Color(0.68, 1.0, 0.84, 1.0), pulse * 0.75)

	if _focus_heal_timer >= focus_heal_duration:
		if GameState.consume_energy(heal_cost):
			heal(focus_heal_amount)
			_spawn_vfx(&"spore_burst", global_position + Vector2(0.0, -12.0))
			Juice.spawn_ring_burst(get_parent(), global_position + Vector2(0.0, -10.0), Color(0.45, 1.0, 0.78, 0.95), 4.0, 22.0, 0.65, 0.30)
			Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -28.0), "+%d" % focus_heal_amount, Color(0.48, 1.0, 0.78, 1.0))
			Juice.flash_screen(Color(0.48, 0.98, 0.78, 1.0), 0.16, 0.18)
			Juice.screen_shake(1.2, 0.10)
		_cancel_focus_heal()
	return true


func _cancel_focus_heal() -> void:
	if not _focus_healing:
		return
	_focus_healing = false
	_focus_heal_timer = 0.0
	_focus_pulse_time = 0.0
	if _focus_bar_bg != null:
		_focus_bar_bg.visible = false
	if _focus_particles != null:
		_focus_particles.emitting = false
	if _sprite != null:
		_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_set_skill_crouch_pose(false)


func _ensure_focus_heal_vfx() -> void:
	if _focus_bar_bg == null:
		_focus_bar_bg = ColorRect.new()
		_focus_bar_bg.name = "FocusHealBarBg"
		_focus_bar_bg.color = Color(0.05, 0.09, 0.08, 0.88)
		_focus_bar_bg.size = Vector2(24.0, 4.0)
		_focus_bar_bg.position = Vector2(-12.0, -34.0)
		_focus_bar_bg.z_index = 25
		_focus_bar_bg.visible = false
		add_child(_focus_bar_bg)

		_focus_bar_fill = ColorRect.new()
		_focus_bar_fill.name = "FocusHealBarFill"
		_focus_bar_fill.color = Color(0.46, 0.98, 0.76, 1.0)
		_focus_bar_fill.size = Vector2(0.0, 2.0)
		_focus_bar_fill.position = Vector2(1.0, 1.0)
		_focus_bar_bg.add_child(_focus_bar_fill)

	if _focus_particles == null:
		_focus_particles = CPUParticles2D.new()
		_focus_particles.name = "FocusHealParticles"
		_focus_particles.position = Vector2(0.0, -4.0)
		_focus_particles.z_index = 15
		_focus_particles.emitting = false
		_focus_particles.amount = 12
		_focus_particles.lifetime = 0.55
		_focus_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		_focus_particles.emission_rect_extents = Vector2(10.0, 2.0)
		_focus_particles.direction = Vector2(0.0, -1.0)
		_focus_particles.spread = 15.0
		_focus_particles.gravity = Vector2(0.0, -24.0)
		_focus_particles.initial_velocity_min = 24.0
		_focus_particles.initial_velocity_max = 46.0
		_focus_particles.scale_amount_min = 1.5
		_focus_particles.scale_amount_max = 2.5
		_focus_particles.color = Color(0.52, 1.0, 0.80, 0.9)
		add_child(_focus_particles)


func _spawn_dash_afterimage() -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var host: Node = get_parent()
	if host == null:
		return
	var tex: Texture2D = _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
	if tex == null:
		return
	var ghost: Sprite2D = Sprite2D.new()
	ghost.texture = tex
	ghost.flip_h = _sprite.flip_h
	ghost.global_position = _sprite.global_position.round()
	ghost.z_index = _sprite.z_index - 1
	ghost.modulate = Color(0.54, 0.96, 0.88, 0.62)
	host.add_child(ghost)
	var t: Tween = ghost.create_tween()
	t.tween_property(ghost, "modulate:a", 0.0, 0.20).set_trans(Tween.TRANS_SINE)
	t.tween_callback(ghost.queue_free)


func _spawn_hard_land_vfx() -> void:
	var host: Node = get_parent()
	if host == null:
		return
	Juice.screen_shake(1.6, 0.12)
	Juice.spawn_ring_burst(host, global_position + Vector2(0.0, -1.0), Color(0.76, 0.78, 0.68, 0.82), 5.0, 22.0, 0.30, 0.24)
	var burst: CPUParticles2D = CPUParticles2D.new()
	burst.global_position = global_position + Vector2(0.0, -2.0)
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = 8
	burst.lifetime = 0.32
	burst.direction = Vector2(0.0, -1.0)
	burst.spread = 80.0
	burst.initial_velocity_min = 28.0
	burst.initial_velocity_max = 64.0
	burst.gravity = Vector2(0.0, 180.0)
	burst.scale_amount_min = 1.5
	burst.scale_amount_max = 2.5
	burst.color = Color(0.62, 0.68, 0.50, 0.85)
	host.add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


func _update_run_dust_vfx(delta: float, on_floor_now: bool) -> void:
	if not _input_enabled or not on_floor_now or current_state != State.RUN or absf(velocity.x) < 42.0:
		_run_dust_timer = 0.0
		return
	_run_dust_timer += delta
	if _run_dust_timer < 0.18:
		return
	_run_dust_timer = 0.0
	var host: Node = get_parent()
	if host == null:
		return
	var fleck: ColorRect = ColorRect.new()
	fleck.size = Vector2(2.0, 2.0)
	fleck.color = Color(0.56, 0.70, 0.44, 0.75)
	fleck.global_position = (global_position + Vector2(-float(facing_direction) * 6.0, -2.0)).round()
	fleck.z_index = 5
	host.add_child(fleck)
	var t: Tween = fleck.create_tween()
	t.set_parallel(true)
	t.tween_property(fleck, "position:y", fleck.position.y - 6.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(fleck, "modulate:a", 0.0, 0.24)
	t.set_parallel(false)
	t.tween_callback(fleck.queue_free)


## Returns a readable lowercase name for any State enum value (useful for debug HUD).
func get_state_name(state: State = current_state) -> String:
	var keys: PackedStringArray = State.keys()
	var idx: int = int(state)
	if idx >= 0 and idx < keys.size():
		return keys[idx].to_lower()
	return "unknown"


## Called by RoomManager to pause/resume player input during room transitions.
func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not enabled:
		velocity = Vector2.ZERO


## Updates horizontal facing direction and mirrors the sprite and attack pivot.
func set_facing_direction(direction: int) -> void:
	var next_dir: int = -1 if direction < 0 else 1
	if next_dir == facing_direction:
		return
	facing_direction = next_dir
	_apply_facing_visuals()


## Returns the player's child Camera2D for room scripts configuring camera limits.
func get_camera() -> Camera2D:
	return _camera


func _apply_facing_visuals() -> void:
	if _sprite != null:
		_sprite.flip_h = facing_direction < 0
	if _attack_pivot != null:
		_attack_pivot.scale.x = float(facing_direction)


func _set_melee_hitbox_active(active: bool) -> void:
	_attack_hitbox_active = active
	# Use set_deferred so state transitions triggered inside Area2D callbacks never hit physics-flush errors.
	_melee_hitbox.set_deferred(&"monitoring", active)
	_melee_hitbox.set_deferred(&"monitorable", active)
	_melee_shape.set_deferred(&"disabled", not active)
	if active:
		_slash_visual.visible = true
		_slash_visual.flip_v = (_attack_combo_step == 1)
		_slash_visual.frame = 0
		_slash_visual.play(&"sword_slash")
	else:
		_slash_visual.stop()
		_slash_visual.visible = false


func _setup_attack_combo_audio() -> void:
	var sfx_bus: String = "SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else "Master"
	if _attack_sfx_player == null:
		_attack_sfx_player = AudioStreamPlayer2D.new()
		_attack_sfx_player.name = "AttackSfxPlayer"
		add_child(_attack_sfx_player)
	_attack_sfx_player.bus = sfx_bus
	_attack_sfx_player.volume_db = attack_sfx_volume_db

	if attack_combo_sfx.is_empty():
		for path: String in DEFAULT_ATTACK_COMBO_SFX_PATHS:
			if ResourceLoader.exists(path):
				var stream: AudioStream = load(path) as AudioStream
				if stream != null:
					if stream is AudioStreamMP3:
						(stream as AudioStreamMP3).loop = false
					attack_combo_sfx.append(stream)

	# Separate player for hit-impact so it never cuts off the swing whoosh.
	_hit_sfx_player = AudioStreamPlayer2D.new()
	_hit_sfx_player.name = "HitSfxPlayer"
	_hit_sfx_player.bus = sfx_bus
	add_child(_hit_sfx_player)
	if attack_hit_sfx == null and ResourceLoader.exists(DEFAULT_ATTACK_HIT_SFX_PATH):
		attack_hit_sfx = load(DEFAULT_ATTACK_HIT_SFX_PATH) as AudioStream
	if attack_hit_sfx is AudioStreamMP3:
		(attack_hit_sfx as AudioStreamMP3).loop = false

	# Separate player for movement SFX (jump, double jump, etc.).
	_movement_sfx_player = AudioStreamPlayer2D.new()
	_movement_sfx_player.name = "MovementSfxPlayer"
	_movement_sfx_player.bus = sfx_bus
	add_child(_movement_sfx_player)
	if jump_sfx == null and ResourceLoader.exists(DEFAULT_JUMP_SFX_PATH):
		jump_sfx = load(DEFAULT_JUMP_SFX_PATH) as AudioStream
	if jump_sfx is AudioStreamMP3:
		(jump_sfx as AudioStreamMP3).loop = false
	if land_sfx == null and ResourceLoader.exists(DEFAULT_LAND_SFX_PATH):
		land_sfx = load(DEFAULT_LAND_SFX_PATH) as AudioStream
	if land_sfx is AudioStreamMP3:
		(land_sfx as AudioStreamMP3).loop = false
	if hard_land_sfx == null and ResourceLoader.exists(DEFAULT_HARD_LAND_SFX_PATH):
		hard_land_sfx = load(DEFAULT_HARD_LAND_SFX_PATH) as AudioStream
	if hard_land_sfx is AudioStreamMP3:
		(hard_land_sfx as AudioStreamMP3).loop = false
	if wood_land_sfx == null and ResourceLoader.exists(DEFAULT_WOOD_LAND_SFX_PATH):
		wood_land_sfx = load(DEFAULT_WOOD_LAND_SFX_PATH) as AudioStream
	if wood_land_sfx is AudioStreamMP3:
		(wood_land_sfx as AudioStreamMP3).loop = false
	if dash_sfx == null and ResourceLoader.exists(DEFAULT_DASH_SFX_PATH):
		dash_sfx = load(DEFAULT_DASH_SFX_PATH) as AudioStream
	if dash_sfx is AudioStreamMP3:
		(dash_sfx as AudioStreamMP3).loop = false

	# Dedicated looping player for footsteps while running on the ground.
	_footstep_sfx_player = AudioStreamPlayer2D.new()
	_footstep_sfx_player.name = "FootstepSfxPlayer"
	_footstep_sfx_player.bus = sfx_bus
	add_child(_footstep_sfx_player)
	if footstep_sfx == null and ResourceLoader.exists(DEFAULT_FOOTSTEP_SFX_PATH):
		footstep_sfx = load(DEFAULT_FOOTSTEP_SFX_PATH) as AudioStream
	if footstep_sfx is AudioStreamMP3:
		(footstep_sfx as AudioStreamMP3).loop = true
	if footstep_sfx != null:
		_footstep_sfx_player.stream = footstep_sfx
		_footstep_sfx_player.volume_db = footstep_sfx_volume_db

	# Dedicated looping player for rusty metal ladder climbing.
	_ladder_sfx_player = AudioStreamPlayer2D.new()
	_ladder_sfx_player.name = "LadderSfxPlayer"
	_ladder_sfx_player.bus = sfx_bus
	add_child(_ladder_sfx_player)
	if ladder_climb_sfx == null and ResourceLoader.exists(DEFAULT_LADDER_CLIMB_SFX_PATH):
		ladder_climb_sfx = load(DEFAULT_LADDER_CLIMB_SFX_PATH) as AudioStream
	if ladder_climb_sfx is AudioStreamMP3:
		(ladder_climb_sfx as AudioStreamMP3).loop = true
	if ladder_climb_sfx != null:
		_ladder_sfx_player.stream = ladder_climb_sfx
		_ladder_sfx_player.volume_db = ladder_climb_sfx_volume_db

	if ResourceLoader.exists(DEFAULT_PLAYER_HURT_SFX_PATH):
		_hurt_sfx_stream = load(DEFAULT_PLAYER_HURT_SFX_PATH) as AudioStream
	if ResourceLoader.exists(DEFAULT_PLAYER_DEATH_SFX_PATH):
		_death_sfx_stream = load(DEFAULT_PLAYER_DEATH_SFX_PATH) as AudioStream


func _play_player_status_sfx(stream: AudioStream, volume_db: float = -1.5) -> void:
	if _hit_sfx_player == null or stream == null:
		return
	_hit_sfx_player.stream = stream
	_hit_sfx_player.volume_db = volume_db
	_hit_sfx_player.pitch_scale = 1.0 + randf_range(-0.04, 0.04)
	_hit_sfx_player.play()


func _update_ladder_sfx() -> void:
	if _ladder_sfx_player == null or ladder_climb_sfx == null:
		return
	var should_play: bool = _input_enabled and current_state == State.CLIMB_LADDER and absf(velocity.y) > 5.0
	if should_play:
		if not _ladder_sfx_player.playing:
			_ladder_sfx_player.volume_db = ladder_climb_sfx_volume_db
			_ladder_sfx_player.play()
	elif _ladder_sfx_player.playing:
		_ladder_sfx_player.stop()


func _update_footstep_sfx(on_floor_now: bool) -> void:
	if _footstep_sfx_player == null or footstep_sfx == null:
		return
	var should_play: bool = _input_enabled and on_floor_now and current_state == State.RUN and absf(velocity.x) > 20.0
	if should_play:
		if not _footstep_sfx_player.playing:
			_footstep_sfx_player.volume_db = footstep_sfx_volume_db
			_footstep_sfx_player.play()
	elif _footstep_sfx_player.playing:
		_footstep_sfx_player.stop()


func _play_dash_sfx() -> void:
	if _movement_sfx_player == null or dash_sfx == null:
		return
	_movement_sfx_player.stream = dash_sfx
	_movement_sfx_player.volume_db = dash_sfx_volume_db
	_movement_sfx_player.pitch_scale = 1.0 + randf_range(-attack_sfx_pitch_jitter, attack_sfx_pitch_jitter)
	_movement_sfx_player.play()


func _play_jump_sfx(is_double_jump: bool) -> void:
	if _movement_sfx_player == null or jump_sfx == null:
		return
	var base_pitch: float = double_jump_pitch_scale if is_double_jump else 1.0
	_movement_sfx_player.stream = jump_sfx
	_movement_sfx_player.volume_db = jump_sfx_volume_db
	_movement_sfx_player.pitch_scale = base_pitch + randf_range(-attack_sfx_pitch_jitter, attack_sfx_pitch_jitter)
	_movement_sfx_player.play()


func _play_land_sfx(is_hard_landing: bool = false) -> void:
	var on_wood: bool = _is_landing_on_wood_surface()
	var stream: AudioStream = null
	if on_wood and wood_land_sfx != null:
		stream = wood_land_sfx
	elif is_hard_landing and hard_land_sfx != null:
		stream = hard_land_sfx
	else:
		stream = land_sfx
	if _movement_sfx_player == null or stream == null:
		return
	_movement_sfx_player.stream = stream
	_movement_sfx_player.volume_db = land_sfx_volume_db + (2.0 if is_hard_landing else 0.0)
	_movement_sfx_player.pitch_scale = 1.0 + randf_range(-attack_sfx_pitch_jitter, attack_sfx_pitch_jitter)
	_movement_sfx_player.play()


func _is_landing_on_wood_surface() -> bool:
	for i: int in range(get_slide_collision_count()):
		var col: KinematicCollision2D = get_slide_collision(i)
		if col == null or col.get_normal().y >= -0.5:
			continue
		var collider: Object = col.get_collider()
		if collider is TileMapLayer:
			var layer: TileMapLayer = collider as TileMapLayer
			var sample_pos: Vector2 = layer.to_local(col.get_position() + Vector2(0.0, 2.0))
			var atlas_coords: Vector2i = layer.get_cell_atlas_coords(layer.local_to_map(sample_pos))
			# Tileset row 2 holds the wooden plank one-way platforms.
			if atlas_coords.y == 2:
				return true
		elif collider is Node:
			var node: Node = collider as Node
			if node.is_in_group(&"wood_surface") or node.is_in_group(&"burnable"):
				return true
			if node.get_parent() is Rootsnare:
				return true
			var lower_name: String = node.name.to_lower()
			if lower_name.contains("wood") or lower_name.contains("plank"):
				return true
	return false


func _play_attack_hit_sfx() -> void:
	if _hit_sfx_player == null or attack_hit_sfx == null:
		return
	_hit_sfx_player.stream = attack_hit_sfx
	_hit_sfx_player.volume_db = attack_hit_sfx_volume_db
	_hit_sfx_player.pitch_scale = 1.0 + randf_range(-attack_sfx_pitch_jitter, attack_sfx_pitch_jitter)
	_hit_sfx_player.play()


func _advance_and_play_attack_combo_sfx() -> void:
	var count: int = attack_combo_sfx.size()
	if _attack_combo_timer > 0.0 and count > 0:
		_attack_combo_step = (_attack_combo_step + 1) % count
	else:
		_attack_combo_step = 0

	if _attack_sfx_player == null or count == 0:
		return
	var stream: AudioStream = attack_combo_sfx[_attack_combo_step]
	if stream == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = false
	_attack_sfx_player.stream = stream
	_attack_sfx_player.volume_db = attack_sfx_volume_db
	_attack_sfx_player.pitch_scale = 1.0 + randf_range(-attack_sfx_pitch_jitter, attack_sfx_pitch_jitter)
	_attack_sfx_player.play()


func _spawn_vfx(anim_name: StringName, world_pos: Vector2, flip_horizontal: bool = false) -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var vfx: VfxBurst = VFX_BURST_SCENE.instantiate() as VfxBurst
	if vfx == null:
		return
	vfx.global_position = world_pos.round()
	vfx.setup(anim_name, flip_horizontal)
	parent_node.add_child(vfx)


func _update_invincibility_blink(delta: float) -> void:
	if _invincibility_timer <= 0.0:
		if not _sprite.visible:
			_sprite.visible = true
		return

	_invincibility_timer = maxf(_invincibility_timer - delta, 0.0)
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink_timer = stats.blink_interval
		_sprite.visible = not _sprite.visible

	if _invincibility_timer <= 0.0:
		_sprite.visible = true


func _trigger_hit_stop(duration: float) -> void:
	if duration <= 0.0:
		return
	Juice.hit_stop(duration)


func _setup_outline_material() -> void:
	if _sprite == null:
		return
	if _sprite.material is ShaderMaterial:
		_outline_material = (_sprite.material as ShaderMaterial).duplicate() as ShaderMaterial
		_sprite.material = _outline_material
		_outline_material.set_shader_parameter(&"outline_color", outline_color)
		_outline_material.set_shader_parameter(&"outline_width", outline_width)
		_outline_material.set_shader_parameter(&"outline_enabled", outline_enabled)
		_outline_material.set_shader_parameter(&"flash_color", hit_flash_color)
		_outline_material.set_shader_parameter(&"flash", 0.0)


func _apply_rim_light_settings() -> void:
	if _rim_light == null:
		return
	_rim_light.enabled = rim_light_enabled
	_rim_light.visible = rim_light_enabled
	_rim_light.color = rim_light_color
	_rim_light.energy = rim_light_energy
	_rim_light.texture_scale = rim_light_scale
	_rim_light.shadow_enabled = false


func _trigger_hit_flash() -> void:
	if _outline_material == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_outline_material.set_shader_parameter(&"flash_color", hit_flash_color)
	_outline_material.set_shader_parameter(&"flash", 1.0)
	_flash_tween = create_tween()
	_flash_tween.set_ignore_time_scale(true)
	_flash_tween.tween_property(_outline_material, "shader_parameter/flash", 0.0, maxf(hit_flash_duration, 0.01))


func _spawn_death_mask_shatter() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return

	var particles: GPUParticles2D = GPUParticles2D.new()
	particles.name = "DeathMaskShatter"
	particles.global_position = (global_position + Vector2(0.0, -14.0)).round()
	particles.z_index = 25
	particles.amount = 14
	particles.lifetime = 0.72
	particles.one_shot = true
	particles.explosiveness = 0.95

	var img: Image = Image.create(3, 3, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.95, 0.92, 0.84, 1.0))
	particles.texture = ImageTexture.create_from_image(img)

	var mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 4.0
	mat.direction = Vector3(0.0, -1.0, 0.0)
	mat.spread = 155.0
	mat.initial_velocity_min = 48.0
	mat.initial_velocity_max = 128.0
	mat.gravity = Vector3(0.0, 260.0, 0.0)
	mat.damping_min = 12.0
	mat.damping_max = 28.0
	mat.scale_min = 0.75
	mat.scale_max = 1.25

	var grad: Gradient = Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.98, 0.94, 0.86, 1.0),
		Color(0.88, 0.28, 0.24, 0.95),
		Color(0.28, 0.08, 0.10, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var color_ramp: GradientTexture1D = GradientTexture1D.new()
	color_ramp.gradient = grad
	mat.color_ramp = color_ramp
	particles.process_material = mat

	parent_node.add_child(particles)
	particles.emitting = true
	get_tree().create_timer(1.0).timeout.connect(particles.queue_free)


func _begin_death_respawn() -> void:
	await get_tree().create_timer(stats.death_respawn_delay, false, false, true).timeout
	if is_inside_tree():
		RoomManager.respawn_at_checkpoint(0.45)


func _play_state_animation(state: State) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var anim_name: StringName = StringName(get_state_name(state))
	if _sprite.sprite_frames.has_animation(anim_name):
		_sprite.play(anim_name)
	elif state == State.WALL_SLIDE:
		if _sprite.sprite_frames.has_animation(&"climb_ladder"):
			_sprite.play(&"climb_ladder")
			_sprite.pause()
		elif _sprite.sprite_frames.has_animation(&"fall"):
			_sprite.play(&"fall")
	elif state == State.CAST_SKILL and _sprite.sprite_frames.has_animation(&"attack"):
		_sprite.play(&"attack")


func _get_nearest_ladder() -> Area2D:
	var nearest: Area2D = null
	var nearest_dist: float = INF
	for ladder: Area2D in _overlapping_ladders:
		if not is_instance_valid(ladder):
			continue
		var dist: float = absf(ladder.global_position.x - global_position.x)
		if dist < nearest_dist:
			nearest_dist = dist
			nearest = ladder
	return nearest


func _check_overlapping_hazards() -> void:
	for area: Area2D in _hurtbox.get_overlapping_areas():
		_handle_damage_area(area)
		if _invincibility_timer > 0.0 or current_state == State.DEAD:
			return


func _handle_damage_area(area: Area2D) -> void:
	if area == null or current_state == State.DEAD:
		return
	if area is HazardZone and (area as HazardZone).lethal_pit:
		die_from_pit()
		return
	if _invincibility_timer > 0.0 or _skill_invulnerable or current_state == State.DASH:
		return
	var dmg: int = 1
	if "damage" in area:
		dmg = int(area.get("damage"))
	take_damage(dmg, area.global_position)


# ---------------------------------------------------------------------------
# Area2D Signal Callbacks
# ---------------------------------------------------------------------------

func _on_melee_target_entered(target: Node) -> void:
	if target == self or _hit_targets_this_swing.has(target):
		return

	# Resolve either the hit node directly or its parent (if an enemy hurtbox Area2D was hit).
	var receiver: Node = target
	if not receiver.has_method("take_damage") and target.get_parent() != null and target.get_parent().has_method("take_damage"):
		receiver = target.get_parent()
	if _hit_targets_this_swing.has(receiver):
		return

	if receiver.has_method("take_damage"):
		_hit_targets_this_swing.append(target)
		_hit_targets_this_swing.append(receiver)
		var knockback: Vector2 = Vector2(
			float(facing_direction) * stats.attack_knockback_x,
			stats.attack_knockback_y
		)
		receiver.call("take_damage", _get_effective_attack_damage(), knockback, global_position)
		GameState.register_enemy_hit(stats.attack_energy_gain)
		_play_attack_hit_sfx()
		var spark_pos: Vector2 = _melee_hitbox.global_position + (
			Vector2(0.0, 12.0) if _is_down_attack else Vector2(float(facing_direction) * 14.0, 0.0)
		)
		if receiver is Node2D:
			spark_pos = spark_pos.lerp((receiver as Node2D).global_position + Vector2(0.0, -8.0), 0.5)
		_spawn_vfx(&"hit_spark", spark_pos)
		if _is_down_attack and not _pogo_triggered_this_swing:
			_apply_melee_pogo_bounce(spark_pos)
	elif _is_down_attack and not _pogo_triggered_this_swing and target is Area2D:
		var hazard_area: Area2D = target as Area2D
		if (hazard_area.collision_layer & 32) != 0:
			_hit_targets_this_swing.append(target)
			_play_attack_hit_sfx()
			var pogo_pos: Vector2 = global_position + Vector2(0.0, 4.0)
			_spawn_vfx(&"hit_spark", pogo_pos)
			_apply_melee_pogo_bounce(pogo_pos)


func _configure_attack_pivot_orientation(downward: bool) -> void:
	if _attack_pivot != null:
		if downward:
			_attack_pivot.position = _attack_pivot_base_pos + Vector2(0.0, 5.0)
			_attack_pivot.rotation = PI * 0.5 * float(facing_direction)
		else:
			_attack_pivot.position = _attack_pivot_base_pos
			_attack_pivot.rotation = 0.0
	if _melee_hitbox != null:
		_melee_hitbox.collision_mask = (_melee_base_mask | 32) if downward else _melee_base_mask


func _apply_melee_pogo_bounce(fx_pos: Vector2) -> void:
	_pogo_triggered_this_swing = true
	velocity.y = stats.pogo_bounce_velocity
	_can_double_jump = true
	_air_dash_available = true
	Juice.hit_stop(0.035)
	Juice.spawn_ring_burst(get_parent(), fx_pos, Color(0.98, 0.94, 0.68, 0.92), 3.0, 14.0, 0.45, 0.18)


func _on_hurtbox_area_entered(area: Area2D) -> void:
	_handle_damage_area(area)


func _on_ladder_area_entered(area: Area2D) -> void:
	if area.is_in_group(LADDER_GROUP) and not _overlapping_ladders.has(area):
		_overlapping_ladders.append(area)


func _on_ladder_area_exited(area: Area2D) -> void:
	_overlapping_ladders.erase(area)
	if _active_ladder == area:
		_active_ladder = _get_nearest_ladder()


func _on_equipped_charms_changed(_equipped: Array) -> void:
	_apply_charm_bonuses()


func _apply_charm_bonuses() -> void:
	if _melee_hitbox != null:
		var reach_scale: float = 1.35 if GameState.is_charm_equipped(GameState.CHARM_LONG_BLADE) else 1.0
		_melee_hitbox.scale = Vector2(reach_scale, reach_scale)


func _trigger_ember_dash_burn() -> void:
	for enemy: Node in get_tree().get_nodes_in_group(&"enemies"):
		if enemy is Node2D and is_instance_valid(enemy):
			if (enemy as Node2D).global_position.distance_to(global_position) <= 56.0:
				if enemy.has_method("take_damage"):
					enemy.take_damage(1, Vector2.ZERO, global_position)
