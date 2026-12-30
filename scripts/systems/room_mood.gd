class_name RoomMood
extends RefCounted
## Centralized mood preset system for Mosswake rooms ("warm_fog" and "glow_dark").
##
## Applies a cohesive value hierarchy (far = lightest/foggiest cool haze,
## mid = medium, near/foreground = darkest & highest contrast) along with
## CanvasModulate, fog alpha, particles, column/girder darkening, and PostFX values.

const PRESET_WARM_FOG: String = "warm_fog"
const PRESET_GLOW_DARK: String = "glow_dark"
const PRESET_DIM_AMBER_RED: String = "dim_amber_red"
const PRESET_CUSTOM: String = "custom"

var mood_name: String = PRESET_WARM_FOG
var ambient_color: Color = Color(0.84, 0.86, 0.68, 1.0)

# Parallax value hierarchy (far hazy depth -> mid muted -> foreground crisp high contrast).
var far_sky_tint: Color = Color(0.74, 0.82, 0.78, 1.0)
var distant_ruins_tint: Color = Color(0.50, 0.58, 0.54, 1.0)
var mid_trees_tint: Color = Color(0.38, 0.44, 0.38, 1.0)
var near_ruins_tint: Color = Color(0.40, 0.44, 0.36, 1.0)
var foreground_silhouette_tint: Color = Color(0.32, 0.35, 0.26, 1.0)

# Tile layer contrast: architectural columns/girders clearly darker than playable platforms.
var decoration_layer_modulate: Color = Color(0.48, 0.52, 0.46, 0.92)
var ground_layer_modulate: Color = Color(1.0, 1.0, 1.0, 1.0)

# Inter-parallax scrolling fog tints & low alphas.
var far_fog_color: Color = Color(0.76, 0.86, 0.76, 0.18)
var mid_fog_color: Color = Color(0.86, 0.90, 0.66, 0.13)
var low_fog_color: Color = Color(0.70, 0.76, 0.52, 0.08)

# Ambient GPUParticles2D selection.
var dust_enabled: bool = true
var spore_enabled: bool = true
var spore_color: Color = Color(0.90, 0.94, 0.64, 0.72)
var firefly_enabled: bool = false

# WorldEnvironment 2D glow & room vignette.
var glow_intensity: float = 0.34
var glow_bloom: float = 0.08
var glow_hdr_threshold: float = 1.0
var vignette_intensity: float = 0.28
var vignette_color: Color = Color(0.05, 0.07, 0.04, 1.0)

# Fullscreen PostFXSettings preset values.
var post_fx_settings: PostFXSettings = null


## Builds and returns the `RoomMood` preset matching `preset_name` ("warm_fog" or "glow_dark").
static func get_preset(preset_name: String) -> RoomMood:
	var preset: RoomMood = RoomMood.new()
	match preset_name:
		PRESET_GLOW_DARK:
			preset.mood_name = PRESET_GLOW_DARK
			preset.ambient_color = Color(0.24, 0.36, 0.38, 1.0)

			# Far = lightest blue-green cavern mist; near/fg = darkest high-contrast silhouette.
			preset.far_sky_tint = Color(0.36, 0.54, 0.58, 1.0)
			preset.distant_ruins_tint = Color(0.28, 0.44, 0.47, 1.0)
			preset.mid_trees_tint = Color(0.21, 0.34, 0.35, 1.0)
			preset.near_ruins_tint = Color(0.16, 0.26, 0.27, 1.0)
			preset.foreground_silhouette_tint = Color(0.12, 0.20, 0.22, 1.0)

			preset.decoration_layer_modulate = Color(0.50, 0.56, 0.58, 0.92)
			preset.ground_layer_modulate = Color(1.0, 1.0, 1.0, 1.0)

			preset.far_fog_color = Color(0.14, 0.42, 0.44, 0.18)
			preset.mid_fog_color = Color(0.16, 0.60, 0.46, 0.12)
			preset.low_fog_color = Color(0.08, 0.26, 0.26, 0.09)

			preset.dust_enabled = false
			preset.spore_enabled = true
			preset.spore_color = Color(0.32, 1.0, 0.64, 0.95)
			preset.firefly_enabled = true

			preset.glow_intensity = 0.64
			preset.glow_bloom = 0.16
			preset.glow_hdr_threshold = 0.90
			preset.vignette_intensity = 0.44
			preset.vignette_color = Color(0.01, 0.04, 0.05, 1.0)

			preset.post_fx_settings = _build_post_fx(0.96, 1.18, 18.0, 0.46, 0.32)

		PRESET_DIM_AMBER_RED:
			preset.mood_name = PRESET_DIM_AMBER_RED
			preset.ambient_color = Color(0.62, 0.32, 0.24, 1.0)

			preset.far_sky_tint = Color(0.58, 0.34, 0.28, 1.0)
			preset.distant_ruins_tint = Color(0.46, 0.26, 0.22, 1.0)
			preset.mid_trees_tint = Color(0.36, 0.20, 0.16, 1.0)
			preset.near_ruins_tint = Color(0.28, 0.14, 0.12, 1.0)
			preset.foreground_silhouette_tint = Color(0.18, 0.08, 0.08, 1.0)

			preset.decoration_layer_modulate = Color(0.54, 0.34, 0.30, 0.92)
			preset.ground_layer_modulate = Color(1.0, 0.86, 0.80, 1.0)

			preset.far_fog_color = Color(0.56, 0.24, 0.18, 0.24)
			preset.mid_fog_color = Color(0.68, 0.28, 0.16, 0.20)
			preset.low_fog_color = Color(0.42, 0.14, 0.10, 0.16)

			preset.dust_enabled = false
			preset.spore_enabled = true
			preset.spore_color = Color(1.0, 0.46, 0.22, 0.92)
			preset.firefly_enabled = true

			preset.glow_intensity = 0.56
			preset.glow_bloom = 0.14
			preset.glow_hdr_threshold = 0.88
			preset.vignette_intensity = 0.46
			preset.vignette_color = Color(0.10, 0.02, 0.02, 1.0)

			preset.post_fx_settings = _build_post_fx(0.94, 1.16, 16.0, 0.44, 0.34)

		_:
			# Default: "warm_fog" — cool hazy pale far distance warming and darkening toward foreground.
			preset.mood_name = PRESET_WARM_FOG
			preset.ambient_color = Color(0.84, 0.86, 0.68, 1.0)

			preset.far_sky_tint = Color(0.74, 0.82, 0.78, 1.0)
			preset.distant_ruins_tint = Color(0.50, 0.58, 0.54, 1.0)
			preset.mid_trees_tint = Color(0.38, 0.44, 0.38, 1.0)
			preset.near_ruins_tint = Color(0.40, 0.44, 0.36, 1.0)
			preset.foreground_silhouette_tint = Color(0.32, 0.35, 0.26, 1.0)

			preset.decoration_layer_modulate = Color(0.48, 0.52, 0.46, 0.92)
			preset.ground_layer_modulate = Color(1.0, 1.0, 1.0, 1.0)

			preset.far_fog_color = Color(0.76, 0.86, 0.76, 0.18)
			preset.mid_fog_color = Color(0.86, 0.90, 0.66, 0.13)
			preset.low_fog_color = Color(0.70, 0.76, 0.52, 0.08)

			preset.dust_enabled = true
			preset.spore_enabled = true
			preset.spore_color = Color(0.90, 0.94, 0.64, 0.72)
			preset.firefly_enabled = false

			preset.glow_intensity = 0.34
			preset.glow_bloom = 0.08
			preset.glow_hdr_threshold = 1.0
			preset.vignette_intensity = 0.28
			preset.vignette_color = Color(0.05, 0.07, 0.04, 1.0)

			preset.post_fx_settings = _build_post_fx(0.92, 1.12, 16.0, 0.40, 0.24)

	return preset


## Applies the room's selected mood preset across AtmosphereRig, tile layers, and global PostFX.
static func apply_to_room(room: Room) -> void:
	if room == null:
		return

	var preset: RoomMood = get_preset(room.mood)
	var use_custom: bool = room.use_custom_ambient or room.mood == PRESET_CUSTOM

	if room.atmosphere_rig != null:
		room.atmosphere_rig.apply_mood_preset(
			preset,
			room.ambient_color,
			use_custom,
			room.enable_post_process,
			room.enable_vignette,
			room.camera_limits
		)

	# Keep large foreground/architectural columns & girders darker than playable platforms.
	if room.decoration_layer != null:
		room.decoration_layer.modulate = preset.decoration_layer_modulate
	if room.ground_layer != null:
		room.ground_layer.modulate = preset.ground_layer_modulate

	# Push mood PostFX preset unless the room explicitly specifies a custom `post_fx_override`.
	var post_fx_node: Node = room.get_node_or_null("/root/PostFX")
	if post_fx_node is PostFXController:
		var target_fx: PostFXSettings = room.post_fx_override if room.post_fx_override != null else preset.post_fx_settings
		(post_fx_node as PostFXController).apply_settings(target_fx)


static func _build_post_fx(
	highlight_clamp: float,
	contrast: float,
	levels: float,
	dither_strength: float,
	vignette: float
) -> PostFXSettings:
	var fx: PostFXSettings = PostFXSettings.new()
	fx.highlight_clamp = highlight_clamp
	fx.contrast = contrast
	fx.levels = levels
	fx.dither_strength = dither_strength
	fx.vignette = vignette
	return fx
