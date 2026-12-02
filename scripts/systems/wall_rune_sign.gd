class_name WallRuneSign
extends Area2D
## Ancient moss-covered carved stone tablet that switches between dim and glowing
## states when approached and reveals a short hint only when the player interacts.

const REGION_DIM: Rect2 = Rect2(0.0, 0.0, 32.0, 48.0)
const REGION_GLOWING: Rect2 = Rect2(32.0, 0.0, 32.0, 48.0)

## Short prompt shown when the player stands near the stone tablet.
@export var interact_prompt: String = "[E] Inspect"
## Hint revealed when the player presses interact.
@export_multiline var hint_text: String = "RISE TWICE UPON THE AIR"
## Duration of the soft fade-in / fade-out on the floating label.
@export_range(0.05, 0.8, 0.01) var fade_duration: float = 0.22
## Seconds the hint stays displayed after interacting before returning to prompt.
@export_range(0.8, 8.0, 0.1) var hint_hold_duration: float = 3.2
## Baseline light energy while dormant (dim state).
@export_range(0.0, 1.0, 0.01) var dim_light_energy: float = 0.22
## Baseline light energy while active/approached (glowing state).
@export_range(0.0, 1.0, 0.01) var glow_light_energy: float = 0.62

var _player_in_range: bool = false
var _hint_timer: float = 0.0
var _fade_tween: Tween = null

@onready var _sprite: Sprite2D = $RuneSprite
@onready var _glow_light: LampFlicker = get_node_or_null("RuneGlow") as LampFlicker
@onready var _label: Label = $HintLabel


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	if _label != null:
		_label.text = interact_prompt
		_label.modulate.a = 0.0
		_label.visible = false
	_set_glowing_state(false)


func _process(delta: float) -> void:
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 0.0 and _label != null:
			if _player_in_range:
				_label.text = interact_prompt
			else:
				_fade_label(false)
				_set_glowing_state(false)

	if _player_in_range and Input.is_action_just_pressed(&"interact"):
		_set_glowing_state(true)
		if _label != null:
			_label.text = hint_text
			_fade_label(true)
			_hint_timer = hint_hold_duration


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group(RoomManager.PLAYER_GROUP):
		_player_in_range = true
		_set_glowing_state(true)
		if _label != null and _hint_timer <= 0.0:
			_label.text = interact_prompt
			_fade_label(true)


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group(RoomManager.PLAYER_GROUP):
		_player_in_range = false
		if _hint_timer <= 0.0:
			_fade_label(false)
			_set_glowing_state(false)


func _set_glowing_state(is_glowing: bool) -> void:
	if _sprite != null:
		_sprite.region_rect = REGION_GLOWING if is_glowing else REGION_DIM
	if _glow_light != null:
		_glow_light.base_energy = glow_light_energy if is_glowing else dim_light_energy


func _fade_label(show_label: bool) -> void:
	if _label == null:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if show_label:
		_label.visible = true
	_fade_tween = create_tween()
	_fade_tween.tween_property(
		_label,
		"modulate:a",
		1.0 if show_label else 0.0,
		maxf(fade_duration, 0.01)
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if show_label else Tween.EASE_IN)
	if not show_label:
		_fade_tween.tween_callback(_hide_label)


func _hide_label() -> void:
	if _label != null:
		_label.visible = false
