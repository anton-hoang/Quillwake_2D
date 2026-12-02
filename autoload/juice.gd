extends Node
## Global gameplay feedback ("juice") helper autoload (`Juice`).
##
## Provides pixel-safe `hit_stop(duration)`, `screen_shake(strength, duration)`,
## and `flash_screen(color, alpha, time)` callable from skills, player, and enemies.

## Maximum allowed hit-stop duration in seconds (safety guard).
@export_range(0.01, 0.5, 0.01) var max_hit_stop_duration: float = 0.25
## Maximum allowed screen shake amplitude in virtual pixels.
@export_range(1.0, 24.0, 0.5) var max_shake_strength: float = 12.0
## Shake oscillation frequency in Hz.
@export_range(10.0, 60.0, 1.0) var shake_frequency: float = 34.0
## CanvasLayer layer used by `flash_screen` (just below PostFX layer 100).
@export var flash_canvas_layer: int = 96

var _hit_stop_remaining: float = 0.0
var _hit_stop_active: bool = false

var _shake_strength: float = 0.0
var _shake_duration: float = 0.0
var _shake_remaining: float = 0.0
var _shake_time: float = 0.0
var _last_camera: Camera2D = null

var _flash_layer: CanvasLayer = null
var _flash_rect: ColorRect = null
var _flash_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_flash_overlay()


func _exit_tree() -> void:
	if _hit_stop_active:
		Engine.time_scale = 1.0
		_hit_stop_active = false


func _process(delta: float) -> void:
	# Use real unscaled frame time so hit-stop & shake run cleanly even at time_scale = 0.
	var real_delta: float = delta / maxf(Engine.time_scale, 0.0001) if Engine.time_scale > 0.0 else (1.0 / 60.0)
	_update_hit_stop(real_delta)
	_update_screen_shake(real_delta)


## Briefly freezes gameplay (`Engine.time_scale = 0.0`) for `duration` real seconds.
func hit_stop(duration: float) -> void:
	var clamped: float = clampf(duration, 0.0, max_hit_stop_duration)
	if clamped <= 0.0:
		return
	_hit_stop_remaining = maxf(_hit_stop_remaining, clamped)
	if not _hit_stop_active:
		_hit_stop_active = true
		Engine.time_scale = 0.0


## Shakes the active Camera2D with decaying pixel-rounded offsets.
func screen_shake(strength: float, duration: float) -> void:
	var clamped_strength: float = clampf(strength, 0.0, max_shake_strength)
	if clamped_strength <= 0.0 or duration <= 0.0:
		return
	if clamped_strength >= _shake_strength or _shake_remaining <= 0.0:
		_shake_strength = clamped_strength
		_shake_duration = duration
		_shake_remaining = duration
		_shake_time = 0.0


## Flashes a full-screen translucent color overlay that fades cleanly to 0 alpha.
func flash_screen(color: Color, alpha: float = 0.45, time: float = 0.22) -> void:
	if _flash_rect == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	var clamped_alpha: float = clampf(alpha, 0.0, 1.0)
	_flash_rect.color = Color(color.r, color.g, color.b, clamped_alpha)
	_flash_rect.visible = clamped_alpha > 0.001

	if time <= 0.0:
		_flash_rect.color.a = 0.0
		_flash_rect.visible = false
		return

	_flash_tween = create_tween()
	_flash_tween.set_ignore_time_scale(true)
	_flash_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, time) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(_hide_flash_rect)


func _update_hit_stop(real_delta: float) -> void:
	if not _hit_stop_active:
		return
	_hit_stop_remaining -= real_delta
	if _hit_stop_remaining <= 0.0:
		_hit_stop_remaining = 0.0
		_hit_stop_active = false
		Engine.time_scale = 1.0


func _update_screen_shake(real_delta: float) -> void:
	var cam: Camera2D = get_viewport().get_camera_2d()
	if _last_camera != null and _last_camera != cam and is_instance_valid(_last_camera):
		_apply_camera_shake(_last_camera, Vector2.ZERO)
	_last_camera = cam

	if _shake_remaining <= 0.0:
		if cam != null:
			_apply_camera_shake(cam, Vector2.ZERO)
		return

	_shake_remaining = maxf(_shake_remaining - real_delta, 0.0)
	_shake_time += real_delta * shake_frequency
	var decay: float = _shake_remaining / maxf(_shake_duration, 0.001)
	var amp: float = _shake_strength * decay
	var raw_offset: Vector2 = Vector2(
		sin(_shake_time * 1.31 + 0.4) * amp,
		cos(_shake_time * 1.73 + 1.2) * amp
	)
	var snapped_offset: Vector2 = raw_offset.round()
	if cam != null:
		_apply_camera_shake(cam, snapped_offset)
	if _shake_remaining <= 0.0:
		_shake_strength = 0.0
		if cam != null:
			_apply_camera_shake(cam, Vector2.ZERO)


func _apply_camera_shake(cam: Camera2D, shake_vec: Vector2) -> void:
	if cam is PixelSnapCamera:
		(cam as PixelSnapCamera).set_shake_offset(shake_vec)
	else:
		cam.offset = shake_vec


func _build_flash_overlay() -> void:
	_flash_layer = CanvasLayer.new()
	_flash_layer.name = "JuiceFlashLayer"
	_flash_layer.layer = flash_canvas_layer
	_flash_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_flash_layer)

	_flash_rect = ColorRect.new()
	_flash_rect.name = "FlashRect"
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.visible = false
	_flash_layer.add_child(_flash_rect)


func _hide_flash_rect() -> void:
	if _flash_rect != null:
		_flash_rect.visible = false
