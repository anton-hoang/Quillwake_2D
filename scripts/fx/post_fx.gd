class_name PostFXController
extends CanvasLayer
## Global fullscreen pixel-art grading pass (autoload `PostFX`, layer 100).
##
## Syncs `virtual_res` from ProjectSettings automatically, applies default or
## per-room `PostFXSettings` overrides, and toggles on/off via debug key F9.

## Fallback PostFX grading applied whenever a room has no custom override.
@export var default_settings: PostFXSettings

var _active_settings: PostFXSettings = null
var _post_fx_enabled: bool = true

@onready var _grade_rect: ColorRect = $GradeRect


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sync_virtual_resolution()
	apply_settings(default_settings)
	_apply_enabled_state()
	if EventBus != null:
		EventBus.return_to_main_menu_requested.connect(reset_to_default)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if (
			key_event.pressed
			and not key_event.echo
			and (key_event.keycode == KEY_F9 or key_event.physical_keycode == KEY_F9)
		):
			toggle_post_fx()
			get_viewport().set_input_as_handled()


## Applies a `PostFXSettings` resource to the shader (falls back to `default_settings` if null).
func apply_settings(settings: PostFXSettings) -> void:
	var resolved: PostFXSettings = settings if settings != null else default_settings
	_active_settings = resolved
	var mat: ShaderMaterial = _get_shader_material()
	if mat == null or resolved == null:
		return
	mat.set_shader_parameter(&"highlight_clamp", resolved.highlight_clamp)
	mat.set_shader_parameter(&"contrast", resolved.contrast)
	mat.set_shader_parameter(&"levels", resolved.levels)
	mat.set_shader_parameter(&"dither_strength", resolved.dither_strength)
	mat.set_shader_parameter(&"vignette", resolved.vignette)


## Restores the global `default_settings` resource.
func reset_to_default() -> void:
	apply_settings(default_settings)


## Toggles the fullscreen PostFX pass on or off for before/after comparison.
func toggle_post_fx() -> void:
	set_post_fx_enabled(not _post_fx_enabled)


## Explicitly enables or disables the fullscreen PostFX overlay.
func set_post_fx_enabled(enabled: bool) -> void:
	_post_fx_enabled = enabled
	_apply_enabled_state()
	print("PostFX: %s (F9 to toggle)" % ("ON" if _post_fx_enabled else "OFF"))


## Returns true when the fullscreen PostFX overlay is currently active.
func is_post_fx_enabled() -> bool:
	return _post_fx_enabled


## Returns the currently active `PostFXSettings` resource (default or room override).
func get_active_settings() -> PostFXSettings:
	return _active_settings


func _sync_virtual_resolution() -> void:
	var mat: ShaderMaterial = _get_shader_material()
	if mat == null:
		return
	var width: float = float(ProjectSettings.get_setting("display/window/size/viewport_width", 480))
	var height: float = float(ProjectSettings.get_setting("display/window/size/viewport_height", 270))
	mat.set_shader_parameter(&"virtual_res", Vector2(maxf(width, 1.0), maxf(height, 1.0)))


func _apply_enabled_state() -> void:
	if _grade_rect != null:
		_grade_rect.visible = _post_fx_enabled


func _get_shader_material() -> ShaderMaterial:
	if _grade_rect == null:
		return null
	return _grade_rect.material as ShaderMaterial
