class_name SkillShrine
extends Area2D
## Ancient moss-carved shrine that unlocks a Special Skill in GameState when interacted with (`[E]`).
##
## Displays the skill's pixel icon hovering above the glowing rune stone, pulses with a
## colored PointLight2D, and transitions to a dim claimed state once unlocked (persisted via SaveManager).

## SkillData resource unlocked by this shrine (provides id, display_name, icon, unlock_flag).
@export var skill_data: SkillData = null
## Fallback skill ID if `skill_data` is not assigned.
@export var skill_id: StringName = &"ember_crescent"
## Glow accent color for the shrine light and burst flash.
@export var shrine_color: Color = Color(1.0, 0.72, 0.30, 1.0)
## Prompt text displayed when the player stands near an unclaimed shrine.
@export var prompt_text: String = "[E] Commune"
## Floating bob amplitude (whole pixels) for the hovering skill icon.
@export_range(0.0, 4.0, 1.0) var icon_bob_px: float = 2.0
@export_range(0.5, 6.0, 0.1) var icon_bob_speed: float = 2.6

var _player_inside: bool = false
var _claimed: bool = false
var _time: float = 0.0
var _icon_base_y: float = -34.0
var _prompt_tween: Tween = null

@onready var _tablet_sprite: Sprite2D = $TabletSprite
@onready var _skill_icon: Sprite2D = $SkillIcon
@onready var _pulse_light: LampFlicker = $PulseLight
@onready var _sparkles: GPUParticles2D = $Sparkles
@onready var _prompt_label: Label = $PromptLabel


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	EventBus.skill_unlocked.connect(_on_skill_unlocked)

	if _skill_icon != null:
		_icon_base_y = _skill_icon.position.y
		if skill_data != null and skill_data.icon != null:
			_skill_icon.texture = skill_data.icon
	if _pulse_light != null:
		_pulse_light.color = shrine_color
	if _prompt_label != null:
		_prompt_label.text = prompt_text
		_prompt_label.modulate.a = 0.0
		_prompt_label.visible = false

	_refresh_claimed_state()


func _process(delta: float) -> void:
	if _claimed or _skill_icon == null:
		return
	_time += delta * icon_bob_speed
	_skill_icon.position.y = _icon_base_y + roundf(sin(_time) * icon_bob_px)


func _unhandled_input(event: InputEvent) -> void:
	if not _player_inside or _claimed:
		return
	if event.is_action_pressed(&"interact", false):
		get_viewport().set_input_as_handled()
		_claim_shrine()


func _get_resolved_id() -> StringName:
	if skill_data != null and not String(skill_data.id).is_empty():
		return skill_data.id
	return skill_id


func _get_resolved_flag() -> String:
	return skill_data.unlock_flag if skill_data != null else ""


func _claim_shrine() -> void:
	var sid: StringName = _get_resolved_id()
	if String(sid).is_empty():
		return

	_claimed = true
	_fade_prompt(false)

	var flag_str: String = _get_resolved_flag()
	if not flag_str.is_empty():
		GameState.set_flag(StringName(flag_str), true)
	GameState.unlock_skill(sid, true)
	GameState.refill_energy()

	Juice.hit_stop(0.05)
	Juice.screen_shake(2.5, 0.16)
	Juice.flash_screen(shrine_color, 0.30, 0.28)
	_apply_claimed_visuals()


func _refresh_claimed_state() -> void:
	var sid: StringName = _get_resolved_id()
	_claimed = GameState.has_skill(sid, _get_resolved_flag())
	if _claimed:
		_apply_claimed_visuals()
	else:
		if _tablet_sprite != null:
			_tablet_sprite.frame = 1 # glowing rune tablet state
		if _skill_icon != null:
			_skill_icon.visible = true
		if _pulse_light != null:
			_pulse_light.enabled = true
			_pulse_light.visible = true
		if _sparkles != null:
			_sparkles.emitting = true


func _apply_claimed_visuals() -> void:
	if _tablet_sprite != null:
		_tablet_sprite.frame = 0 # dim stone state
	if _skill_icon != null:
		_skill_icon.visible = false
	if _pulse_light != null:
		_pulse_light.enabled = false
		_pulse_light.visible = false
	if _sparkles != null:
		_sparkles.emitting = false


func _on_skill_unlocked(unlocked_id: StringName) -> void:
	if unlocked_id == _get_resolved_id() and not _claimed:
		_refresh_claimed_state()


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		_player_inside = true
		if not _claimed:
			_fade_prompt(true)


func _on_body_exited(body: Node2D) -> void:
	if body is Player:
		_player_inside = false
		_fade_prompt(false)


func _fade_prompt(show_prompt: bool) -> void:
	if _prompt_label == null:
		return
	if _prompt_tween != null and _prompt_tween.is_valid():
		_prompt_tween.kill()
	if show_prompt:
		_prompt_label.visible = true
		_prompt_tween = create_tween()
		_prompt_tween.tween_property(_prompt_label, "modulate:a", 1.0, 0.16)
	else:
		_prompt_tween = create_tween()
		_prompt_tween.tween_property(_prompt_label, "modulate:a", 0.0, 0.14)
		_prompt_tween.tween_callback(_hide_prompt)


func _hide_prompt() -> void:
	if _prompt_label != null and not _player_inside:
		_prompt_label.visible = false
