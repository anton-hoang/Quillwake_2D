class_name AtmosphereRig
extends Node2D
## Coordinates parallax colors, scrolling fog, ambient CanvasModulate, mood
## particles, optional WorldEnvironment glow, vignette, and shadow-light budgeting.

const MOOD_WARM_FOG: String = "warm_fog"
const MOOD_GLOW_DARK: String = "glow_dark"
const MOOD_CUSTOM: String = "custom"

@onready var background_set: BackgroundSet = $BackgroundSet
@onready var fog_layer: FogLayer = $FogLayer
@onready var ambient_modulate: CanvasModulate = $AmbientModulate
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var vignette_layer: CanvasLayer = $VignetteLayer
@onready var vignette_rect: ColorRect = $VignetteLayer/VignetteRect
@onready var dust_particles: GPUParticles2D = $Particles/DustMotesParticles
@onready var spore_particles: GPUParticles2D = $Particles/SporeParticles
@onready var firefly_particles: GPUParticles2D = $Particles/FireflyParticles


## Applies a named mood preset ("warm_fog", "glow_dark", or "custom") to all
## atmospheric subsystems, with optional ambient override and post-process toggles.
func apply_atmosphere(
	mood_name: String,
	custom_ambient: Color,
	use_custom_ambient: bool,
	enable_post_process: bool,
	enable_vignette: bool,
	room_rect: Rect2i
) -> void:
	var preset: RoomMood = RoomMood.get_preset(mood_name)
	apply_mood_preset(
		preset,
		custom_ambient,
		use_custom_ambient or mood_name == MOOD_CUSTOM,
		enable_post_process,
		enable_vignette,
		room_rect
	)


## Applies a resolved `RoomMood` preset across parallax value hierarchy, fog,
## CanvasModulate, ambient particles, WorldEnvironment glow, and vignette.
func apply_mood_preset(
	preset: RoomMood,
	custom_ambient: Color,
	use_custom_ambient: bool,
	enable_post_process: bool,
	enable_vignette: bool,
	room_rect: Rect2i
) -> void:
	if preset == null:
		preset = RoomMood.get_preset(MOOD_WARM_FOG)

	# Center ambient particle emitters on the room's playable bounds.
	var center: Vector2 = Vector2(room_rect.position) + Vector2(room_rect.size) * 0.5
	$Particles.position = center

	var env: Environment = _get_unique_environment()

	ambient_modulate.color = custom_ambient if use_custom_ambient else preset.ambient_color
	background_set.apply_mood_colors(
		preset.far_sky_tint,
		preset.distant_ruins_tint,
		preset.mid_trees_tint,
		preset.near_ruins_tint,
		preset.foreground_silhouette_tint
	)
	fog_layer.apply_mood_tint(
		preset.far_fog_color,
		preset.mid_fog_color,
		preset.low_fog_color
	)

	dust_particles.emitting = preset.dust_enabled
	dust_particles.visible = preset.dust_enabled
	spore_particles.emitting = preset.spore_enabled
	spore_particles.visible = preset.spore_enabled
	spore_particles.modulate = preset.spore_color
	firefly_particles.emitting = preset.firefly_enabled
	firefly_particles.visible = preset.firefly_enabled

	if env != null:
		env.glow_enabled = enable_post_process
		env.glow_intensity = preset.glow_intensity
		env.glow_bloom = preset.glow_bloom
		env.glow_hdr_threshold = preset.glow_hdr_threshold

	_apply_vignette(enable_post_process and enable_vignette, preset.vignette_intensity, preset.vignette_color)


## Enforces a hard cap on shadow-casting PointLight2D nodes inside `root_node`
## to keep 2D shadow rendering fast on low-end GPUs.
func enforce_shadow_light_budget(root_node: Node, max_shadow_lights: int) -> void:
	var shadow_lights: Array[PointLight2D] = []
	_collect_shadow_lights(root_node, shadow_lights)
	if shadow_lights.size() <= max_shadow_lights:
		return

	for idx: int in range(max_shadow_lights, shadow_lights.size()):
		shadow_lights[idx].shadow_enabled = false

	push_warning(
		"AtmosphereRig: Disabled shadows on %d PointLight2D node(s) in '%s' to respect max_shadow_casting_lights=%d." % [
			shadow_lights.size() - max_shadow_lights,
			root_node.name,
			max_shadow_lights,
		]
	)


func _collect_shadow_lights(node: Node, out_lights: Array[PointLight2D]) -> void:
	if node is PointLight2D and (node as PointLight2D).shadow_enabled:
		out_lights.append(node as PointLight2D)
	for child: Node in node.get_children():
		_collect_shadow_lights(child, out_lights)


func _get_unique_environment() -> Environment:
	if world_environment == null or world_environment.environment == null:
		return null
	if not world_environment.environment.resource_local_to_scene:
		world_environment.environment = world_environment.environment.duplicate() as Environment
	return world_environment.environment


func _apply_vignette(enabled: bool, intensity: float, color: Color) -> void:
	vignette_layer.visible = enabled
	if not enabled or vignette_rect == null:
		return
	var mat: ShaderMaterial = vignette_rect.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter(&"intensity", intensity)
	mat.set_shader_parameter(&"vignette_color", color)
