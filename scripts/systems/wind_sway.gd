class_name WindSway
extends Sprite2D
## Applies `wind_sway.gdshader` to this Sprite2D with per-instance randomized
## amplitude (1..3 px), speed, and phase so nearby foliage/cables never move in lockstep.

const WIND_SWAY_SHADER: Shader = preload("res://assets/shaders/wind_sway.gdshader")

## True for hanging vines/cables/roots (pinned at top); false for grass/ferns/mushrooms (pinned at bottom).
@export var anchor_top: bool = false
## Minimum horizontal sway amplitude in pixels.
@export_range(0.0, 6.0, 0.1) var amplitude_min: float = 1.0
## Maximum horizontal sway amplitude in pixels.
@export_range(0.0, 6.0, 0.1) var amplitude_max: float = 3.0
## Minimum oscillation speed.
@export_range(0.1, 8.0, 0.05) var speed_min: float = 1.1
## Maximum oscillation speed.
@export_range(0.1, 8.0, 0.05) var speed_max: float = 2.4
## Vertical bend wave frequency along the sprite height.
@export_range(0.5, 10.0, 0.1) var wave_frequency: float = 2.6
## Keeps unshaded look when needed (e.g., glowing mushrooms) by not overriding lighting when false.
@export var randomize_on_ready: bool = true

var _sway_material: ShaderMaterial = null


func _ready() -> void:
	_setup_material()


func _setup_material() -> void:
	if material is ShaderMaterial and (material as ShaderMaterial).shader == WIND_SWAY_SHADER:
		_sway_material = (material as ShaderMaterial).duplicate() as ShaderMaterial
	else:
		_sway_material = ShaderMaterial.new()
		_sway_material.shader = WIND_SWAY_SHADER
	material = _sway_material

	var amp: float = randf_range(amplitude_min, maxf(amplitude_min, amplitude_max)) if randomize_on_ready else amplitude_min
	var spd: float = randf_range(speed_min, maxf(speed_min, speed_max)) if randomize_on_ready else speed_min
	var ph: float = randf_range(0.0, TAU) if randomize_on_ready else 0.0

	_sway_material.set_shader_parameter(&"anchor_top", anchor_top)
	_sway_material.set_shader_parameter(&"amplitude", amp)
	_sway_material.set_shader_parameter(&"speed", spd)
	_sway_material.set_shader_parameter(&"phase", ph)
	_sway_material.set_shader_parameter(&"frequency", wave_frequency)
	_sway_material.set_shader_parameter(&"region_uv", _compute_region_uv())


func _compute_region_uv() -> Vector4:
	if not region_enabled or texture == null:
		return Vector4(0.0, 0.0, 1.0, 1.0)
	var tex_size: Vector2 = texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return Vector4(0.0, 0.0, 1.0, 1.0)
	return Vector4(
		region_rect.position.x / tex_size.x,
		region_rect.position.y / tex_size.y,
		region_rect.size.x / tex_size.x,
		region_rect.size.y / tex_size.y
	)
