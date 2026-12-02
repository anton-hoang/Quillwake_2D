class_name PixelSnapCamera
extends Camera2D
## Pixel-snapped smooth-follow Camera2D that rounds its position to exact integer
## virtual pixels every physics step to eliminate Parallax2D shimmering.

## Vertical/horizontal framing offset relative to the followed parent (in whole pixels).
@export var follow_offset: Vector2 = Vector2(0.0, -18.0)
## Exponential smoothing speed (higher = tighter follow).
@export_range(1.0, 30.0, 0.5) var follow_smoothing_speed: float = 8.0
## Soft horizontal/vertical deadzone half-size around the camera center.
@export var deadzone_half_size: Vector2 = Vector2(18.0, 10.0)
## Keeps the camera strictly snapped to whole pixels.
@export var snap_to_pixel: bool = true

var _target_node: Node2D = null
var _smooth_pos: Vector2 = Vector2.ZERO
var _viewport_size: Vector2 = Vector2(480.0, 270.0)
var _shake_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	_target_node = get_parent() as Node2D
	_viewport_size = Vector2(
		float(ProjectSettings.get_setting("display/window/size/viewport_width", 480)),
		float(ProjectSettings.get_setting("display/window/size/viewport_height", 270))
	)
	# Disable Godot's subpixel smoother so parallax never receives fractional positions.
	position_smoothing_enabled = false
	drag_horizontal_enabled = false
	drag_vertical_enabled = false
	offset = Vector2.ZERO
	top_level = true
	snap_to_target()


func _physics_process(delta: float) -> void:
	if _target_node == null or not is_instance_valid(_target_node):
		return

	var desired: Vector2 = _target_node.global_position + follow_offset
	var delta_vec: Vector2 = desired - _smooth_pos

	var target_pos: Vector2 = _smooth_pos
	if absf(delta_vec.x) > deadzone_half_size.x:
		target_pos.x = desired.x - signf(delta_vec.x) * deadzone_half_size.x
	if absf(delta_vec.y) > deadzone_half_size.y:
		target_pos.y = desired.y - signf(delta_vec.y) * deadzone_half_size.y

	var weight: float = 1.0 - exp(-follow_smoothing_speed * delta)
	_smooth_pos = _smooth_pos.lerp(target_pos, clampf(weight, 0.0, 1.0))
	_smooth_pos = _clamp_to_limits(_smooth_pos)
	_apply_snapped_position()


## Immediately snaps the camera to its target within current room limits.
func snap_to_target() -> void:
	if _target_node == null:
		_target_node = get_parent() as Node2D
	if _target_node != null and is_instance_valid(_target_node):
		_smooth_pos = _clamp_to_limits(_target_node.global_position + follow_offset)
		_apply_snapped_position()


## Applies an integer-pixel shake offset from `Juice.screen_shake()`.
func set_shake_offset(new_offset: Vector2) -> void:
	_shake_offset = new_offset.round() if snap_to_pixel else new_offset
	_apply_snapped_position()


func _apply_snapped_position() -> void:
	var base_pos: Vector2 = _smooth_pos.round() if snap_to_pixel else _smooth_pos
	global_position = base_pos + _shake_offset
	force_update_scroll()


func _clamp_to_limits(pos: Vector2) -> Vector2:
	var half_w: float = _viewport_size.x * 0.5
	var half_h: float = _viewport_size.y * 0.5
	var min_x: float = float(limit_left) + half_w
	var max_x: float = float(limit_right) - half_w
	var min_y: float = float(limit_top) + half_h
	var max_y: float = float(limit_bottom) - half_h

	var clamped: Vector2 = pos
	if min_x <= max_x:
		clamped.x = clampf(clamped.x, min_x, max_x)
	else:
		clamped.x = (float(limit_left) + float(limit_right)) * 0.5

	if min_y <= max_y:
		clamped.y = clampf(clamped.y, min_y, max_y)
	else:
		clamped.y = (float(limit_top) + float(limit_bottom)) * 0.5

	return clamped
