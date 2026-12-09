class_name SkillCaster
extends Node
## Reusable 4-slot Special Skill component attached as a child of `Player`.
##
## Maps slots 0..3 to input actions `special_1..special_4` (Keyboard: U, I, O, P)
## as well as Gamepad hold `LT/L2` + face buttons (`A`, `B`, `X`, `Y`).
## Validates unlock state, energy, cooldown, and player state, then executes:
## windup (`cast_time`) -> spawn effect scene -> recovery (`recovery_time`) -> IDLE/FALL.

const MAX_SLOTS: int = 4
const SLOT_ACTIONS: Array[StringName] = [
	&"special_1",
	&"special_2",
	&"special_3",
	&"special_4",
]
const GAMEPAD_FACE_BUTTONS: Array[JoyButton] = [
	JOY_BUTTON_A,
	JOY_BUTTON_B,
	JOY_BUTTON_X,
	JOY_BUTTON_Y,
]

## Emitted when a skill finishes windup and spawns its effect scene.
signal skill_cast(id: StringName)
## Emitted whenever a cast attempt is rejected (locked, energy, cooldown, state, etc.).
signal skill_failed(id: StringName, reason: StringName)
## Emitted whenever a slot's remaining cooldown changes (including reaching 0.0).
signal cooldown_changed(slot_index: int, id: StringName, remaining: float, duration: float)

## Up to 4 equipped `SkillData` resources mapped to slots 1..4.
@export var skill_slots: Array[SkillData] = []
## Default local offset from player feet where spawned skill scenes originate (X flips with facing).
@export var spawn_offset: Vector2 = Vector2(14.0, -10.0)
## Analog trigger threshold (0..1) required to treat LT/L2 as held for gamepad skill chords.
@export_range(0.1, 0.95, 0.05) var gamepad_modifier_deadzone: float = 0.45
## Volume in dB for optional per-skill `sfx` playback.
@export_range(-40.0, 12.0, 0.5) var sfx_volume_db: float = -4.0

var _player: Player = null
var _cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _cooldown_durations: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _is_casting: bool = false
var _active_slot: int = -1
var _active_skill: SkillData = null
var _cast_phase: int = 0 # 0 = idle, 1 = windup, 2 = recovery
var _phase_timer: float = 0.0
var _sfx_player: AudioStreamPlayer2D = null


func _ready() -> void:
	_player = get_parent() as Player
	if _player == null:
		push_warning("SkillCaster: Parent must be a Player node.")
	else:
		_player.state_changed.connect(_on_player_state_changed)

	_sfx_player = AudioStreamPlayer2D.new()
	_sfx_player.name = "SkillSfxPlayer"
	_sfx_player.bus = "SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else "Master"
	_sfx_player.volume_db = sfx_volume_db
	add_child(_sfx_player)

	_normalize_slots()
	call_deferred("_broadcast_slots")


func _unhandled_input(event: InputEvent) -> void:
	if _player == null or not _player.is_input_enabled():
		return

	# Gamepad chord: hold LT/L2 + face button A/B/X/Y -> slots 0..3.
	if event is InputEventJoypadButton:
		var joy_event: InputEventJoypadButton = event as InputEventJoypadButton
		if joy_event.pressed and not joy_event.echo:
			var trigger_val: float = Input.get_joy_axis(joy_event.device, JOY_AXIS_TRIGGER_LEFT)
			if trigger_val >= gamepad_modifier_deadzone:
				var slot_idx: int = GAMEPAD_FACE_BUTTONS.find(joy_event.button_index)
				if slot_idx != -1:
					get_viewport().set_input_as_handled()
					try_cast_slot(slot_idx)
					return

	# Keyboard / remapped InputMap actions: special_1..special_4.
	for i: int in range(MAX_SLOTS):
		if event.is_action_pressed(SLOT_ACTIONS[i], false):
			get_viewport().set_input_as_handled()
			try_cast_slot(i)
			return


func _physics_process(delta: float) -> void:
	_tick_cooldowns(delta)
	if _is_casting:
		_tick_cast_flow(delta)


## Attempts to cast the skill assigned to `slot_index` (0..3). Returns true if windup starts.
func try_cast_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= MAX_SLOTS:
		return false

	var skill: SkillData = get_skill(slot_index)
	if skill == null:
		_emit_failed(&"", &"empty_slot")
		return false

	if _is_casting:
		_emit_failed(skill.id, &"busy")
		return false

	if not GameState.has_skill(skill.id, skill.unlock_flag):
		_emit_failed(skill.id, &"locked")
		return false

	if _cooldowns[slot_index] > 0.0:
		_emit_failed(skill.id, &"on_cooldown")
		return false

	if GameState.energy < skill.energy_cost:
		_emit_failed(skill.id, &"not_enough_energy")
		return false

	if _player == null or not _player.can_cast_skill(skill):
		var reason: StringName = &"invalid_state"
		if _player != null:
			if _player.is_on_floor() and not skill.can_cast_on_ground:
				reason = &"cannot_cast_on_ground"
			elif not _player.is_on_floor() and not skill.can_cast_in_air:
				reason = &"cannot_cast_in_air"
			elif skill.min_height_above_ground > 0.0 and not _player.has_ground_clearance(skill.min_height_above_ground):
				reason = &"too_close_to_ground"
		_emit_failed(skill.id, reason)
		return false

	_begin_cast(slot_index, skill)
	return true


## Returns the `SkillData` assigned to `slot_index` (or null if unassigned).
func get_skill(slot_index: int) -> SkillData:
	if slot_index < 0 or slot_index >= skill_slots.size():
		return null
	return skill_slots[slot_index]


## Returns the remaining cooldown in seconds for `slot_index`.
func get_cooldown_remaining(slot_index: int) -> float:
	if slot_index < 0 or slot_index >= _cooldowns.size():
		return 0.0
	return _cooldowns[slot_index]


## Returns the full cooldown duration of the current cooldown cycle for `slot_index`.
func get_cooldown_duration(slot_index: int) -> float:
	if slot_index < 0 or slot_index >= _cooldown_durations.size():
		return 0.0
	return _cooldown_durations[slot_index]


## Returns true if this component is currently mid-windup or mid-recovery.
func is_casting() -> bool:
	return _is_casting


## Returns the list of non-empty skill IDs equipped in slots 0..3 (used by F10 debug panel).
func get_equipped_skill_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for skill: SkillData in skill_slots:
		if skill != null and not String(skill.id).is_empty():
			ids.append(skill.id)
	return ids


## Clears all active slot cooldowns immediately and notifies HUD listeners.
func reset_all_cooldowns() -> void:
	for i: int in range(MAX_SLOTS):
		if _cooldowns[i] > 0.0:
			var skill: SkillData = get_skill(i)
			var sid: StringName = skill.id if skill != null else &""
			var dur: float = _cooldown_durations[i]
			_cooldowns[i] = 0.0
			_emit_cooldown(i, sid, 0.0, dur)


## Broadcasts current slot configuration to HUD listeners.
func _broadcast_slots() -> void:
	EventBus.skill_slots_changed.emit(skill_slots.duplicate())


func _normalize_slots() -> void:
	while skill_slots.size() < MAX_SLOTS:
		skill_slots.append(null)
	if skill_slots.size() > MAX_SLOTS:
		skill_slots.resize(MAX_SLOTS)


func _begin_cast(slot_index: int, skill: SkillData) -> void:
	_is_casting = true
	_active_slot = slot_index
	_active_skill = skill
	_cast_phase = 1
	_phase_timer = maxf(skill.cast_time, 0.0)
	var crouch_during_windup: bool = (not skill.can_cast_in_air) and skill.lock_movement and skill.cast_time > 0.0
	_player.begin_skill_cast(skill.lock_movement, crouch_during_windup)
	if skill.id == &"spore_bloom":
		_player.set_skill_invulnerable(true)

	# Zero windup executes immediately on the same frame.
	if _phase_timer <= 0.0:
		_execute_active_skill()


func _tick_cast_flow(delta: float) -> void:
	if _cast_phase == 3:
		# Custom-flow skill (e.g., Skyfall Talon) controls its own completion via finish_custom_cast().
		return
	_phase_timer -= delta
	if _phase_timer > 0.0:
		return

	if _cast_phase == 1:
		_execute_active_skill()
	elif _cast_phase == 2:
		_finish_cast()


## Called by custom-flow skills (`SkillData.custom_cast_flow = true`) when their recovery finishes.
func finish_custom_cast() -> void:
	if _is_casting:
		_finish_cast()


func _execute_active_skill() -> void:
	if _active_skill == null or _player == null:
		_cancel_cast()
		return

	# Re-verify energy at execution moment in case something drained energy during windup.
	if not GameState.consume_energy(_active_skill.energy_cost):
		_emit_failed(_active_skill.id, &"not_enough_energy")
		_finish_cast()
		return

	GameState.notify_combat_activity()

	# Start cooldown for the slot.
	var cd: float = maxf(_active_skill.cooldown, 0.0)
	if cd > 0.0:
		_cooldowns[_active_slot] = cd
		_cooldown_durations[_active_slot] = cd
		_emit_cooldown(_active_slot, _active_skill.id, cd, cd)

	# Spawn skill effect scene into the current room (player's parent) so it persists cleanly.
	_player.on_skill_windup_finished()
	_spawn_skill_scene(_active_skill)

	# Play optional skill audio effect.
	if _active_skill.sfx != null and _sfx_player != null:
		if _active_skill.sfx is AudioStreamMP3:
			(_active_skill.sfx as AudioStreamMP3).loop = false
		_sfx_player.stream = _active_skill.sfx
		_sfx_player.volume_db = sfx_volume_db
		_sfx_player.play()

	skill_cast.emit(_active_skill.id)
	EventBus.skill_cast.emit(_active_skill.id, _active_slot)

	if _active_skill.custom_cast_flow:
		_cast_phase = 3
		_phase_timer = 0.0
		return

	# Transition to recovery phase.
	_cast_phase = 2
	_phase_timer = maxf(_active_skill.recovery_time, 0.0)
	if _phase_timer <= 0.0:
		_finish_cast()


func _spawn_skill_scene(skill: SkillData) -> void:
	if skill.scene == null or _player == null:
		return
	var host_parent: Node = _player.get_parent()
	if host_parent == null:
		return

	var instance: Node = skill.scene.instantiate()
	if instance == null:
		return

	var facing: int = _player.facing_direction
	var world_pos: Vector2 = _player.global_position + Vector2(spawn_offset.x * float(facing), spawn_offset.y)
	if instance is Node2D:
		(instance as Node2D).global_position = world_pos.round()

	host_parent.add_child(instance)
	if instance.has_method("bind_skill_caster"):
		instance.call("bind_skill_caster", self)
	if instance.has_method("setup_skill"):
		instance.call("setup_skill", _player, facing, skill)


func _finish_cast() -> void:
	_is_casting = false
	_active_slot = -1
	_active_skill = null
	_cast_phase = 0
	_phase_timer = 0.0
	if _player != null:
		_player.end_skill_cast()


func _cancel_cast() -> void:
	_is_casting = false
	_active_slot = -1
	_active_skill = null
	_cast_phase = 0
	_phase_timer = 0.0


func _on_player_state_changed(_previous_state: Player.State, new_state: Player.State) -> void:
	# If the player gets interrupted (e.g., HURT or DEAD), abort any active windup/recovery safely.
	if _is_casting and new_state != Player.State.CAST_SKILL:
		_cancel_cast()


func _tick_cooldowns(delta: float) -> void:
	for i: int in range(MAX_SLOTS):
		if _cooldowns[i] <= 0.0:
			continue
		_cooldowns[i] = maxf(_cooldowns[i] - delta, 0.0)
		var skill: SkillData = get_skill(i)
		var sid: StringName = skill.id if skill != null else &""
		_emit_cooldown(i, sid, _cooldowns[i], _cooldown_durations[i])


func _emit_cooldown(slot_index: int, skill_id: StringName, remaining: float, duration: float) -> void:
	cooldown_changed.emit(slot_index, skill_id, remaining, duration)
	EventBus.skill_cooldown_changed.emit(slot_index, skill_id, remaining, duration)


func _emit_failed(skill_id: StringName, reason: StringName) -> void:
	skill_failed.emit(skill_id, reason)
	EventBus.skill_failed.emit(skill_id, reason)
