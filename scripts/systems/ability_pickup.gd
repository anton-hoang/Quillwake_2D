class_name AbilityPickup
extends Area2D
## Floating feather-crystal relic that unlocks a traversal ability in GameState.
##
## Plays the 6-frame floating `idle` animation (with optional extra bob),
## pulsing PointLight2D, pixel sparkles, and on collect plays the 6-frame
## `collect` burst animation, brief hit-stop, screen flash, and banner popup.

@export var ability_name: StringName = &"double_jump"
@export var display_name: String = "Double Jump"
@export var crystal_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var glow_color: Color = Color(0.55, 0.98, 0.78, 1.0)
## Optional extra vertical bob in pixels (0.0 uses the 2px float baked into `idle` frames).
@export_range(0.0, 6.0, 0.5) var bob_amplitude_px: float = 0.0
@export_range(0.5, 8.0, 0.1) var bob_speed: float = 2.6
@export_range(0.0, 0.2, 0.01) var collect_hit_stop: float = 0.06
@export var flash_color: Color = Color(0.92, 1.0, 0.88, 0.48)
@export_range(0.05, 0.6, 0.01) var flash_duration: float = 0.24

var _time: float = 0.0
var _collected: bool = false
var _base_sprite_pos: Vector2 = Vector2.ZERO

@onready var _crystal_sprite: AnimatedSprite2D = get_node_or_null("CrystalSprite") as AnimatedSprite2D
@onready var _pulse_light: LampFlicker = get_node_or_null("PulseLight") as LampFlicker
@onready var _sparkles: GPUParticles2D = get_node_or_null("Sparkles") as GPUParticles2D
@onready var _shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player
	body_entered.connect(_on_body_entered)
	EventBus.ability_unlocked.connect(_on_ability_unlocked)

	if _crystal_sprite != null:
		_base_sprite_pos = _crystal_sprite.position
		_crystal_sprite.modulate = crystal_tint
		_crystal_sprite.play(&"idle")
	if _pulse_light != null:
		_pulse_light.color = glow_color

	_refresh_state()


func _process(delta: float) -> void:
	if _collected or _crystal_sprite == null or bob_amplitude_px <= 0.0:
		return
	_time += delta * bob_speed
	var bob_y: float = roundf(sin(_time) * bob_amplitude_px)
	_crystal_sprite.position = Vector2(_base_sprite_pos.x, _base_sprite_pos.y + bob_y)


func _on_body_entered(body: Node2D) -> void:
	if _collected or not body.is_in_group(RoomManager.PLAYER_GROUP):
		return
	if GameState.has_ability(ability_name):
		_refresh_state()
		return

	_collected = true
	if _shape != null:
		_shape.set_deferred(&"disabled", true)
	set_deferred(&"monitoring", false)

	_play_collect_burst()
	GameState.unlock_ability(ability_name)
	_play_collect_feedback()


func _on_ability_unlocked(unlocked: StringName) -> void:
	if unlocked == ability_name and not _collected:
		_refresh_state()


func _refresh_state() -> void:
	if GameState.has_ability(ability_name):
		_collected = true
		if _shape != null:
			_shape.set_deferred(&"disabled", true)
		set_deferred(&"monitoring", false)
		_hide_all_visuals()


func _hide_all_visuals() -> void:
	if _crystal_sprite != null:
		_crystal_sprite.stop()
		_crystal_sprite.visible = false
	if _pulse_light != null:
		_pulse_light.enabled = false
		_pulse_light.visible = false
	if _sparkles != null:
		_sparkles.emitting = false


func _play_collect_burst() -> void:
	if _pulse_light != null:
		_pulse_light.enabled = false
		_pulse_light.visible = false
	if _sparkles != null:
		_sparkles.emitting = false
	if _crystal_sprite != null:
		_crystal_sprite.position = _base_sprite_pos
		_crystal_sprite.frame = 0
		_crystal_sprite.play(&"collect")
		_crystal_sprite.animation_finished.connect(_on_collect_burst_finished, CONNECT_ONE_SHOT)


func _on_collect_burst_finished() -> void:
	if _crystal_sprite != null:
		_crystal_sprite.visible = false


func _play_collect_feedback() -> void:
	# 1. Brief screen flash on an independent CanvasLayer (below PostFX layer 100).
	var flash_layer: CanvasLayer = CanvasLayer.new()
	flash_layer.layer = 95
	flash_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var flash_rect: ColorRect = ColorRect.new()
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = flash_color
	flash_layer.add_child(flash_rect)
	get_tree().root.add_child(flash_layer)

	var flash_tween: Tween = flash_layer.create_tween()
	flash_tween.set_ignore_time_scale(true)
	flash_tween.tween_property(flash_rect, "color:a", 0.0, maxf(flash_duration, 0.05)) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)
	flash_tween.tween_callback(flash_layer.queue_free)

	# 2. Brief hit-stop freeze for impactful relic pickup feel.
	if collect_hit_stop > 0.0:
		Engine.time_scale = 0.0
		await get_tree().create_timer(collect_hit_stop, true, false, true).timeout
		Engine.time_scale = 1.0
