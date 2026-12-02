class_name VfxBurst
extends AnimatedSprite2D
## Reusable one-shot pixel-art VFX node backed by `VfxSpriteFrames.tres`.
##
## Plays the requested animation once and frees itself automatically on completion.

var _queued_anim: StringName = &"hit_spark"
var _queued_flip_h: bool = false


## Configures the effect before or after entering the scene tree.
func setup(anim_name: StringName, flip_horizontal: bool = false, effect_scale: Vector2 = Vector2.ONE) -> void:
	_queued_anim = anim_name
	_queued_flip_h = flip_horizontal
	scale = effect_scale
	if is_inside_tree():
		_start_playback()


func _ready() -> void:
	animation_finished.connect(_on_animation_finished)
	_start_playback()


func _start_playback() -> void:
	flip_h = _queued_flip_h
	if sprite_frames != null and sprite_frames.has_animation(_queued_anim):
		frame = 0
		play(_queued_anim)
	else:
		queue_free()


func _on_animation_finished() -> void:
	queue_free()
