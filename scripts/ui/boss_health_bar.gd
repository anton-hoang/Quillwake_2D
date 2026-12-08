class_name BossHealthBar
extends CanvasLayer
## Bottom-anchored Boss Health Bar UI reacting to EventBus boss signals.

var _active_boss_id: StringName = &""
var _fade_tween: Tween = null
var _trail_tween: Tween = null
var _tick_marks: Array[ColorRect] = []
var _stagger_bar: ColorRect = null
var _stagger_tween: Tween = null

@onready var _container: Control = $BottomMargin
@onready var _name_label: Label = $BottomMargin/VBoxContainer/BossNameLabel
@onready var _bar_frame: Control = $BottomMargin/VBoxContainer/BarFrame
@onready var _trail_bar: ProgressBar = $BottomMargin/VBoxContainer/BarFrame/TrailBar
@onready var _hp_bar: ProgressBar = $BottomMargin/VBoxContainer/BarFrame/HealthBar


func _ready() -> void:
	layer = 20
	_container.visible = false
	_container.modulate.a = 0.0

	EventBus.boss_started.connect(_on_boss_started)
	EventBus.boss_health_changed.connect(_on_boss_health_changed)
	EventBus.boss_defeated.connect(_on_boss_defeated)
	EventBus.boss_phase_ticks_changed.connect(_on_boss_phase_ticks_changed)
	EventBus.boss_stagger_changed.connect(_on_boss_stagger_changed)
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
	_clear_tick_marks()
	_hide_stagger_bar()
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


func _on_boss_phase_ticks_changed(boss_id: StringName, tick_ratios: Array[float]) -> void:
	if boss_id != _active_boss_id:
		return
	_clear_tick_marks()
	if _bar_frame == null:
		return
	# Wait a frame so BarFrame/HealthBar layout width is resolved.
	await get_tree().process_frame
	if not is_instance_valid(_hp_bar):
		return
	var bar_w: float = maxf(_hp_bar.size.x, 200.0)
	var bar_h: float = maxf(_hp_bar.size.y, 6.0)
	for ratio: float in tick_ratios:
		var clamped_r: float = clampf(ratio, 0.02, 0.98)
		var tick := ColorRect.new()
		tick.color = Color(0.98, 0.88, 0.42, 0.95)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.size = Vector2(2.0, bar_h + 2.0)
		tick.position = Vector2(roundf(_hp_bar.position.x + bar_w * clamped_r - 1.0), _hp_bar.position.y - 1.0)
		_bar_frame.add_child(tick)
		_tick_marks.append(tick)


func _clear_tick_marks() -> void:
	for tick: ColorRect in _tick_marks:
		if is_instance_valid(tick):
			tick.queue_free()
	_tick_marks.clear()


func _on_boss_stagger_changed(boss_id: StringName, is_staggered: bool, duration: float) -> void:
	if boss_id != _active_boss_id:
		return
	if not is_staggered or duration <= 0.0:
		_hide_stagger_bar()
		return
	if _bar_frame == null or _hp_bar == null:
		return
	if _stagger_bar == null:
		_stagger_bar = ColorRect.new()
		_stagger_bar.color = Color(1.0, 0.88, 0.24, 0.96)
		_stagger_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar_frame.add_child(_stagger_bar)
	var bar_w: float = maxf(_hp_bar.size.x, 200.0)
	_stagger_bar.visible = true
	_stagger_bar.position = Vector2(_hp_bar.position.x, _hp_bar.position.y - 2.0)
	_stagger_bar.size = Vector2(bar_w, 3.0)
	if _stagger_tween != null and _stagger_tween.is_valid():
		_stagger_tween.kill()
	_stagger_tween = create_tween()
	_stagger_tween.tween_property(_stagger_bar, "size:x", 0.0, duration)
	_stagger_tween.tween_callback(_hide_stagger_bar)


func _hide_stagger_bar() -> void:
	if _stagger_tween != null and _stagger_tween.is_valid():
		_stagger_tween.kill()
	if _stagger_bar != null and is_instance_valid(_stagger_bar):
		_stagger_bar.visible = false
