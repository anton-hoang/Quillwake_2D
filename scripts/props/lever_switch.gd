class_name LeverSwitch
extends Area2D
## Wall/floor rusted lever toggled via `[E]` or a melee strike to open/close a linked IronGate.

@export var gate_flag: StringName = &"foundry_gate_opened"
@export var toggle_cooldown: float = 0.25
@export var pull_sfx: AudioStream = null

const DEFAULT_PULL_SFX: String = "res://assets/audio/sfx/sfx_shield_block.wav"

var _activated: bool = false
var _player_in_range: bool = false
var _cooldown_timer: float = 0.0
var _lever_tween: Tween = null

@onready var _handle_pivot: Node2D = $HandlePivot
@onready var _gem: ColorRect = $Base/GemLight
@onready var _prompt: Label = $PromptLabel


func _ready() -> void:
	collision_layer = 68 # Layer 3 (hittable) + Layer 7 (interactable)
	collision_mask = 10  # Layer 2 (player) + Layer 4 (player_hitbox)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	if pull_sfx == null and ResourceLoader.exists(DEFAULT_PULL_SFX):
		pull_sfx = load(DEFAULT_PULL_SFX) as AudioStream

	if _prompt != null:
		_prompt.visible = false

	_activated = not String(gate_flag).is_empty() and GameState.get_flag(gate_flag)
	_apply_visual_state(_activated, true)


func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)
	if not _player_in_range or _cooldown_timer > 0.0:
		return
	if Input.is_action_just_pressed(&"interact"):
		toggle_lever()


## Also allows toggling the lever with a melee swing or skill hit!
func take_damage(_amount: int, _knockback: Vector2 = Vector2.ZERO, _source_position: Vector2 = Vector2.ZERO) -> void:
	if _cooldown_timer <= 0.0:
		toggle_lever()


func toggle_lever() -> void:
	_cooldown_timer = toggle_cooldown
	_activated = not _activated
	_apply_visual_state(_activated, false)

	if pull_sfx != null:
		var p: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
		p.stream = pull_sfx
		p.volume_db = -1.0
		p.pitch_scale = 0.92 if _activated else 0.78
		p.global_position = global_position
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()

	Juice.screen_shake(2.0, 0.14)
	if not String(gate_flag).is_empty():
		GameState.set_flag(gate_flag, _activated)
		if SaveManager != null:
			SaveManager.save_game(SaveManager.active_slot)


func _apply_visual_state(is_on: bool, instant: bool) -> void:
	var target_deg: float = 32.0 if is_on else -32.0
	if _handle_pivot != null:
		if _lever_tween != null and _lever_tween.is_valid():
			_lever_tween.kill()
		if instant:
			_handle_pivot.rotation_degrees = target_deg
		else:
			_lever_tween = create_tween()
			_lever_tween.tween_property(_handle_pivot, "rotation_degrees", target_deg, 0.14) \
				.set_trans(Tween.TRANS_BACK) \
				.set_ease(Tween.EASE_OUT)
	if _gem != null:
		_gem.color = Color(0.45, 0.96, 0.58, 1.0) if is_on else Color(0.95, 0.42, 0.24, 1.0)
	if _prompt != null:
		_prompt.text = "[E] Close Gate" if is_on else "[E] Open Gate"


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		_player_in_range = true
		if _prompt != null:
			_prompt.text = "[E] Close Gate" if _activated else "[E] Open Gate"
			_prompt.visible = true


func _on_body_exited(body: Node2D) -> void:
	if body is Player:
		_player_in_range = false
		if _prompt != null:
			_prompt.visible = false
