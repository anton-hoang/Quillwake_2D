class_name BossHealthBar
extends CanvasLayer
## Bottom-anchored Boss Health Bar UI reacting to EventBus boss signals.

var _active_boss_id: StringName = &""
var _fade_tween: Tween = null
var _trail_tween: Tween = null

@onready var _container: Control = $BottomMargin
@onready var _name_label: Label = $BottomMargin/VBoxContainer/BossNameLabel
@onready var _trail_bar: ProgressBar = $BottomMargin/VBoxContainer/BarFrame/TrailBar
@onready var _hp_bar: ProgressBar = $BottomMargin/VBoxContainer/BarFrame/HealthBar


func _ready() -> void:
	layer = 20
	_container.visible = false
	_container.modulate.a = 0.0

	EventBus.boss_started.connect(_on_boss_started)
	EventBus.boss_health_changed.connect(_on_boss_health_changed)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.room_entered.connect(_on_room_entered)


func _on_boss_started(boss_id: StringName, boss_name: String, max_hp: int) -> void:
	_active_boss_id = boss_id
	_name_label.text = boss_name
	_hp_bar.max_value = max_hp
	_hp_bar.value = max_hp
	_trail_bar.max_value = max_hp
	_trail_bar.value = max_hp

	_container.visible = true
	_fade_to(1.0, 0.35)


func _on_boss_health_changed(boss_id: StringName, current_hp: int, max_hp: int) -> void:
	if boss_id != _active_boss_id:
		return
	_hp_bar.max_value = max_hp
	_hp_bar.value = current_hp
	_trail_bar.max_value = max_hp

	if _trail_tween != null and _trail_tween.is_valid():
		_trail_tween.kill()
	_trail_tween = create_tween()
	_trail_tween.tween_property(_trail_bar, "value", float(current_hp), 0.38) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_OUT)


func _on_boss_defeated(boss_id: StringName) -> void:
	if boss_id != _active_boss_id:
		return
	_active_boss_id = &""
	_hp_bar.value = 0
	_fade_to(0.0, 0.6)


func _on_room_entered(_room_path: String, _spawn_id: StringName) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _trail_tween != null and _trail_tween.is_valid():
		_trail_tween.kill()
	_active_boss_id = &""
	_container.modulate.a = 0.0
	_container.visible = false


func _fade_to(target_alpha: float, duration: float) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_container, "modulate:a", target_alpha, duration) \
		.set_trans(Tween.TRANS_SINE)
	if is_zero_approx(target_alpha):
		_fade_tween.tween_callback(_hide_container)


func _hide_container() -> void:
	_container.visible = false
