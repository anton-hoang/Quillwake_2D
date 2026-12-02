class_name BackgroundSet
extends Node2D
## Reusable 5-layer horizontal-tiling Parallax2D backdrop for Mosswake's ruined forest.
##
## Assign custom pixel-art textures to any layer in the Inspector. Any unassigned
## layer falls back to a crisp, tileable 480x270 procedural ruined-forest silhouette.

const LAYER_WIDTH: int = 480
const LAYER_HEIGHT: int = 270

@export_group("Layer Textures")
## Layer 1 (motion_scale 0.10): Far sky / deep mist horizon.
@export var far_sky_texture: Texture2D:
	set(value):
		far_sky_texture = value
		if is_node_ready():
			_apply_textures()
## Layer 2 (motion_scale 0.25): Distant ruined towers & mountain canopy.
@export var distant_ruins_texture: Texture2D:
	set(value):
		distant_ruins_texture = value
		if is_node_ready():
			_apply_textures()
## Layer 3 (motion_scale 0.45): Midground gnarled forest trunks & branches.
@export var mid_trees_texture: Texture2D:
	set(value):
		mid_trees_texture = value
		if is_node_ready():
			_apply_textures()
## Layer 4 (motion_scale 0.62): Near stone arches, broken columns & hanging vines.
@export var near_ruins_texture: Texture2D:
	set(value):
		near_ruins_texture = value
		if is_node_ready():
			_apply_textures()
## Layer 5 (motion_scale 0.80): Foreground overhanging mossy boughs.
@export var foreground_canopy_texture: Texture2D:
	set(value):
		foreground_canopy_texture = value
		if is_node_ready():
			_apply_textures()

# Cached procedural fallback textures shared across rooms for fast room transitions.
static var _fallback_cache: Dictionary = {}

@onready var _far_sky_layer: Parallax2D = $FarSkyLayer
@onready var _distant_ruins_layer: Parallax2D = $DistantRuinsLayer
@onready var _mid_trees_layer: Parallax2D = $MidTreesLayer
@onready var _near_ruins_layer: Parallax2D = $NearRuinsLayer
@onready var _foreground_canopy_layer: Parallax2D = $ForegroundCanopyLayer

@onready var _far_sky_sprite: Sprite2D = $FarSkyLayer/Sprite2D
@onready var _distant_ruins_sprite: Sprite2D = $DistantRuinsLayer/Sprite2D
@onready var _mid_trees_sprite: Sprite2D = $MidTreesLayer/Sprite2D
@onready var _near_ruins_sprite: Sprite2D = $NearRuinsLayer/Sprite2D
@onready var _foreground_canopy_sprite: Sprite2D = $ForegroundCanopyLayer/Sprite2D


func _ready() -> void:
	_apply_textures()


## Applies mood-driven atmospheric color grading across all 5 parallax layers.
func apply_mood_colors(
	sky_tint: Color,
	distant_tint: Color,
	mid_tint: Color,
	near_tint: Color,
	canopy_tint: Color
) -> void:
	if _far_sky_sprite != null:
		_far_sky_sprite.modulate = sky_tint
	if _distant_ruins_sprite != null:
		_distant_ruins_sprite.modulate = distant_tint
	if _mid_trees_sprite != null:
		_mid_trees_sprite.modulate = mid_tint
	if _near_ruins_sprite != null:
		_near_ruins_sprite.modulate = near_tint
	if _foreground_canopy_sprite != null:
		_foreground_canopy_sprite.modulate = canopy_tint


func _apply_textures() -> void:
	_assign_layer_texture(_far_sky_layer, _far_sky_sprite, far_sky_texture, &"far_sky")
	_assign_layer_texture(_distant_ruins_layer, _distant_ruins_sprite, distant_ruins_texture, &"distant_ruins")
	_assign_layer_texture(_mid_trees_layer, _mid_trees_sprite, mid_trees_texture, &"mid_trees")
	# Hide optional 5th mid-near slot unless a custom texture is explicitly assigned.
	if near_ruins_texture != null:
		_near_ruins_layer.visible = true
		_assign_layer_texture(_near_ruins_layer, _near_ruins_sprite, near_ruins_texture, &"near_ruins")
	else:
		_near_ruins_layer.visible = false
	_assign_layer_texture(_foreground_canopy_layer, _foreground_canopy_sprite, foreground_canopy_texture, &"foreground_canopy")


## Assigns a layer texture (or procedural fallback) at integer 1:1 pixel scale
## and matches Parallax2D repeat_size to the texture's exact integer width.
func _assign_layer_texture(
	layer: Parallax2D,
	sprite: Sprite2D,
	custom_tex: Texture2D,
	fallback_key: StringName
) -> void:
	var tex: Texture2D = custom_tex if custom_tex != null else _get_or_build_fallback(fallback_key)
	sprite.texture = tex
	if tex != null and tex.get_height() > 0:
		var int_scale: int = maxi(1, roundi(float(LAYER_HEIGHT) / float(tex.get_height())))
		sprite.scale = Vector2(float(int_scale), float(int_scale))
		layer.repeat_size = Vector2(float(tex.get_width() * int_scale), 0.0)


static func _get_or_build_fallback(layer_key: StringName) -> Texture2D:
	if _fallback_cache.has(layer_key):
		return _fallback_cache[layer_key] as Texture2D

	var img: Image = Image.create(LAYER_WIDTH, LAYER_HEIGHT, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	match layer_key:
		&"far_sky":
			_draw_far_sky(img)
		&"distant_ruins":
			_draw_distant_ruins(img)
		&"mid_trees":
			_draw_mid_trees(img)
		&"near_ruins":
			_draw_near_ruins(img)
		&"foreground_canopy":
			_draw_foreground_canopy(img)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_fallback_cache[layer_key] = tex
	return tex


static func _draw_far_sky(img: Image) -> void:
	for y: int in range(LAYER_HEIGHT):
		var t: float = float(y) / float(LAYER_HEIGHT - 1)
		var v: float = lerpf(0.55, 1.0, t)
		var row_color: Color = Color(v, v, v, 1.0)
		for x: int in range(LAYER_WIDTH):
			img.set_pixel(x, y, row_color)


static func _draw_distant_ruins(img: Image) -> void:
	var solid: Color = Color(1.0, 1.0, 1.0, 1.0)
	# Rolling misty tree line that wraps seamlessly (period = 480px).
	for x: int in range(LAYER_WIDTH):
		var angle: float = (float(x) / float(LAYER_WIDTH)) * TAU
		var ridge_y: int = int(152.0 + sin(angle * 2.0) * 16.0 + sin(angle * 5.0 + 0.8) * 7.0)
		for y: int in range(clampi(ridge_y, 0, LAYER_HEIGHT), LAYER_HEIGHT):
			img.set_pixel(x, y, solid)

	# Distant ruined monoliths / broken spires.
	var spires: Array[Vector4i] = [
		Vector4i(54, 78, 22, 120),
		Vector4i(196, 62, 28, 130),
		Vector4i(340, 86, 20, 110),
		Vector4i(412, 72, 26, 125),
	]
	for s: Vector4i in spires:
		_fill_rect_wrapped(img, s.x, s.y, s.z, s.w, solid)
		# Jagged broken parapet notch.
		_fill_rect_wrapped(img, s.x + 5, s.y, 7, 10, Color(0, 0, 0, 0))


static func _draw_mid_trees(img: Image) -> void:
	var solid: Color = Color(1.0, 1.0, 1.0, 1.0)
	var trunks: Array[Vector3i] = [
		Vector3i(32, 16, 0),
		Vector3i(118, 22, 6),
		Vector3i(210, 14, -4),
		Vector3i(298, 26, 8),
		Vector3i(392, 18, -5),
		Vector3i(456, 15, 3),
	]
	for t: Vector3i in trunks:
		var base_x: int = t.x
		var width: int = t.y
		var lean: int = t.z
		for y: int in range(0, LAYER_HEIGHT):
			var progress: float = float(y) / float(LAYER_HEIGHT)
			var cx: int = base_x + int(sin(progress * PI) * float(lean))
			var flare: int = int(pow(progress, 3.0) * 10.0)
			_fill_rect_wrapped(img, cx - width / 2 - flare / 2, y, width + flare, 1, solid)
		# High branches connecting canopy.
		_fill_rect_wrapped(img, base_x - 28, 36, 56, 8, solid)
		_fill_rect_wrapped(img, base_x - 16, 64, 44, 6, solid)


static func _draw_near_ruins(img: Image) -> void:
	var solid: Color = Color(1.0, 1.0, 1.0, 1.0)
	# Ruined stone archway frames & hanging vines.
	var arches: Array[int] = [84, 308]
	for ax: int in arches:
		_fill_rect_wrapped(img, ax, 44, 18, LAYER_HEIGHT - 44, solid)
		_fill_rect_wrapped(img, ax + 72, 58, 18, LAYER_HEIGHT - 58, solid)
		_fill_rect_wrapped(img, ax - 4, 40, 98, 14, solid)
		# Weathered broken gap on lintel.
		_fill_rect_wrapped(img, ax + 34, 40, 22, 8, Color(0, 0, 0, 0))

	# Hanging vine strips.
	var vines: Array[Vector2i] = [
		Vector2i(114, 78), Vector2i(136, 62), Vector2i(238, 86),
		Vector2i(336, 72), Vector2i(362, 92), Vector2i(442, 64),
	]
	for v: Vector2i in vines:
		_fill_rect_wrapped(img, v.x, 0, 3, v.y, solid)
		_fill_rect_wrapped(img, v.x + 1, v.y, 1, 14, solid)


static func _draw_foreground_canopy(img: Image) -> void:
	var solid: Color = Color(1.0, 1.0, 1.0, 1.0)
	# Overhanging upper mossy foliage framing the top edge of the forest.
	for x: int in range(LAYER_WIDTH):
		var angle: float = (float(x) / float(LAYER_WIDTH)) * TAU
		var depth: int = int(22.0 + sin(angle * 3.0) * 10.0 + cos(angle * 7.0) * 6.0)
		for y: int in range(0, clampi(depth, 4, 56)):
			img.set_pixel(x, y, solid)


static func _fill_rect_wrapped(img: Image, rx: int, ry: int, rw: int, rh: int, col: Color) -> void:
	for dy: int in range(rh):
		var py: int = ry + dy
		if py < 0 or py >= LAYER_HEIGHT:
			continue
		for dx: int in range(rw):
			var px: int = posmod(rx + dx, LAYER_WIDTH)
			img.set_pixel(px, py, col)
