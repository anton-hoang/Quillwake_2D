class_name LightShaft
extends Node2D
## Shader-driven volumetric canopy light shaft placed behind the player
## (`z_index = 1`) and in front of the background parallax/walls.

const LIGHT_SHAFT_SHADER: Shader = preload("res://assets/shaders/light_shaft.gdshader")

## Base sunbeam tint color.
@export var shaft_color: Color = Color(0.96, 0.94, 0.64, 1.0)
## Diagonal shaft angle in degrees.
@export_range(-60.0, 60.0, 0.5) var angle_deg: float = 18.0
## Overall beam density / opacity (0.0..1.0).
@export_range(0.0, 1.0, 0.01) var density: float = 0.22
## Legacy alpha alias kept for compatibility with existing room scene overrides.
@export_range(0.0, 1.0, 0.01) var base_alpha: float = -1.0
## Number of soft ray bands across the ColorRect width.
@export_range(1.0, 8.0, 0.5) var ray_count: float = 3.0
## Slow atmospheric drift speed of the sunbeam bands.
@export_range(0.0, 3.0, 0.05) var sway_speed: float = 0.45
## Randomizes starting shader phase per shaft instance.
@export var randomize_phase: bool = true

var _mat: ShaderMaterial = null
var _phase: float = 0.0

@onready var _shaft_rect: ColorRect = $ShaftRect


func _ready() -> void:
	z_index = 1
	if base_alpha >= 0.0:
		density = base_alpha
	_phase = randf_range(0.0, TAU) if randomize_phase else 0.0
	_setup_material()
	_sync_shader_params()


## Applies room-level light shaft overrides (color, angle, density).
func apply_settings(new_color: Color, new_angle_deg: float, new_density: float) -> void:
	shaft_color = Color(new_color.r, new_color.g, new_color.b, 1.0)
	angle_deg = new_angle_deg
	density = clampf(new_density, 0.0, 1.0)
	_sync_shader_params()


## Legacy mood helper retained for backwards compatibility.
func apply_mood_color(new_color: Color, new_alpha: float) -> void:
	apply_settings(new_color, angle_deg, new_alpha)


func _setup_material() -> void:
	if _shaft_rect == null:
		return
	if _shaft_rect.material is ShaderMaterial:
		_mat = (_shaft_rect.material as ShaderMaterial).duplicate() as ShaderMaterial
	else:
		_mat = ShaderMaterial.new()
		_mat.shader = LIGHT_SHAFT_SHADER
	_shaft_rect.material = _mat


func _sync_shader_params() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter(&"shaft_color", shaft_color)
	_mat.set_shader_parameter(&"angle_deg", angle_deg)
	_mat.set_shader_parameter(&"density", density)
	_mat.set_shader_parameter(&"ray_count", ray_count)
	_mat.set_shader_parameter(&"sway_speed", sway_speed)
	_mat.set_shader_parameter(&"phase", _phase)
