class_name AreaBanner
extends CanvasLayer
## Centered area title banner that fades in and out when entering a new region.
##
## Managed by RoomManager so it persists across room transitions.

@export var fade_in_duration: float = 0.45
@export var hold_duration: float = 1.8
@export var fade_out_duration: float = 0.65

var _banner_tween: Tween = null

@onready var _content: Control = $CenterContainer/BannerFrame
@onready var _area_label: Label = $CenterContainer/BannerFrame/MarginContainer/Content/AreaLabel
@onready var _divider: ColorRect = $CenterContainer/BannerFrame/MarginContainer/Content/Divider
@onready var _subarea_label: Label = $CenterContainer/BannerFrame/MarginContainer/Content/SubareaLabel


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_content.modulate.a = 0.0
	_content.visible = false


## Displays the centered area banner with a smooth fade-in, hold, and fade-out.
func show_area(area_title: String, subarea_title: String) -> void:
	var clean_area: String = area_title.strip_edges()
	var clean_subarea: String = subarea_title.strip_edges()
	if clean_area.is_empty() and clean_subarea.is_empty():
		return

	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()

	_area_label.text = clean_area
	_area_label.visible = not clean_area.is_empty()
	_subarea_label.text = clean_subarea
	_subarea_label.visible = not clean_subarea.is_empty()
	_divider.visible = not clean_area.is_empty() and not clean_subarea.is_empty()

	_content.visible = true
	_content.modulate.a = 0.0

	_banner_tween = create_tween()
	_banner_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_banner_tween.tween_property(_content, "modulate:a", 1.0, fade_in_duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(hold_duration)
	_banner_tween.tween_property(_content, "modulate:a", 0.0, fade_out_duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN)
	_banner_tween.tween_callback(_on_banner_finished)


func _on_banner_finished() -> void:
	_content.visible = false
