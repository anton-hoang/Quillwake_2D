class_name FogLayer
extends Node2D
## Multi-layered scrolling atmospheric fog using Parallax2D autoscroll.
##
## Combines 3 semi-transparent noise sheets moving at different speeds and
## blend modes (mix & additive) for subtle ruined-forest depth.

@export var far_fog_speed: float = 8.0
@export var mid_fog_speed: float = -13.0
@export var low_fog_speed: float = 18.0

@onready var _far_layer: Parallax2D = $FarHaze
@onready var _mid_layer: Parallax2D = $MidMist
@onready var _low_layer: Parallax2D = $LowGroundFog
@onready var _far_sprite: Sprite2D = $FarHaze/Sprite2D
@onready var _mid_sprite: Sprite2D = $MidMist/Sprite2D
@onready var _low_sprite: Sprite2D = $LowGroundFog/Sprite2D


func _ready() -> void:
	_far_layer.autoscroll = Vector2(far_fog_speed, 0.0)
	_mid_layer.autoscroll = Vector2(mid_fog_speed, 0.0)
	_low_layer.autoscroll = Vector2(low_fog_speed, 0.0)


## Tints the 3 scrolling fog bands to match the room's active mood preset.
func apply_mood_tint(far_color: Color, mid_color: Color, low_color: Color) -> void:
	if _far_sprite != null:
		_far_sprite.modulate = far_color
	if _mid_sprite != null:
		_mid_sprite.modulate = mid_color
	if _low_sprite != null:
		_low_sprite.modulate = low_color
