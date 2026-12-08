class_name GantryDebugOverlay
extends Node2D
## Developer debug overlay (F11) for The Gantry Warden.
##
## Draws live hurtboxes/hitboxes, displays FSM state & cooldowns,
## and allows jumping to Phase 1, 2, or 3 via keys [1], [2], [3].

@export var toggle_key: Key = KEY_F11

var active: bool = false
var _warden: Node = null
var _hud_layer: CanvasLayer = null
var _info_label: Label = null


func _ready() -> void:
	z_index = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_warden = get_parent()
	_build_hud_label()
	_set_overlay_active(false)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	if key_event.keycode == toggle_key or key_event.physical_keycode == toggle_key:
		_set_overlay_active(not active)
		get_viewport().set_input_as_handled()
		return

	if active and _warden != null and is_instance_valid(_warden) and _warden.has_method(&"debug_jump_to_phase"):
		if key_event.keycode == KEY_1:
			_warden.call(&"debug_jump_to_phase", 1)
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_2:
			_warden.call(&"debug_jump_to_phase", 2)
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_3:
			_warden.call(&"debug_jump_to_phase", 3)
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not active or _warden == null or not is_instance_valid(_warden):
		return
	queue_redraw()
	if _info_label != null and _warden.has_method(&"get_debug_info"):
		var info: Dictionary = _warden.call(&"get_debug_info") as Dictionary
		_info_label.text = (
			"[F11] GANTRY DEBUG\n"
			+ "State: %s | Phase: %d | HP: %d/%d\n"
			+ "Timer: %.2fs | IdleCD: %.2fs | P3Cnt: %d\n"
			+ "PhaseDmg: %d/%d | Jump: [1] P1 [2] P2 [3] P3"
		) % [
			String(info.get("state", "?")),
			int(info.get("phase", 1)),
			int(info.get("hp", 0)),
			int(info.get("max_hp", 60)),
			maxf(float(info.get("state_timer", 0.0)), 0.0),
			maxf(float(info.get("idle_cooldown", 0.0)), 0.0),
			int(info.get("p3_counter", 0)),
			int(info.get("phase_dmg", 0)),
			int(info.get("phase_dmg_cap", 0)),
		]


func _draw() -> void:
	if not active or _warden == null or not is_instance_valid(_warden) or not _warden.has_method(&"get_debug_boxes"):
		return
	var boxes: Array = _warden.call(&"get_debug_boxes") as Array
	for entry: Dictionary in boxes:
		var world_rect: Rect2 = entry.get("rect", Rect2())
		var local_rect := Rect2(to_local(world_rect.position), world_rect.size)
		var col: Color = entry.get("color", Color.RED)
		draw_rect(local_rect, Color(col.r, col.g, col.b, 0.22), true)
		draw_rect(local_rect, Color(col.r, col.g, col.b, 0.95), false, 1.5)


func _set_overlay_active(enabled: bool) -> void:
	active = enabled
	visible = enabled
	if _hud_layer != null:
		_hud_layer.visible = enabled
	queue_redraw()


func _build_hud_label() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 50
	add_child(_hud_layer)

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -268.0
	panel.offset_top = 8.0
	panel.offset_right = -8.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(panel)

	_info_label = Label.new()
	_info_label.add_theme_font_size_override(&"font_size", 8)
	_info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_info_label)
