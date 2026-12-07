class_name MapScreen
extends Control
## World map screen displaying all rooms recorded in `GameState.visited_rooms`.

signal closed()

const CELL_SIZE: Vector2 = Vector2(36.0, 22.0)
const CELL_GAP: Vector2 = Vector2(8.0, 8.0)

var _pulse_time: float = 0.0
var _player_marker: ColorRect = null

@onready var _map_canvas: Control = $MapPanel/MarginContainer/VBoxContainer/MapViewport/MapCanvas
@onready var _info_label: Label = $MapPanel/MarginContainer/VBoxContainer/InfoLabel
@onready var _back_button: Button = $MapPanel/MarginContainer/VBoxContainer/BackButton


func _ready() -> void:
	_back_button.pressed.connect(_on_back_pressed)
	EventBus.room_discovered.connect(_on_room_discovered)


func _process(delta: float) -> void:
	if visible and _player_marker != null and is_instance_valid(_player_marker):
		_pulse_time += delta * 6.0
		var alpha: float = 0.65 + sin(_pulse_time) * 0.35
		_player_marker.color = Color(1.0, 0.94, 0.56, alpha)


## Rebuilds the map grid from `GameState.get_visited_rooms()` and focuses Back.
func open_map() -> void:
	visible = true
	_rebuild_map()
	_back_button.grab_focus()


func _on_room_discovered(_room_id: String, _room_data: Dictionary) -> void:
	if visible:
		_rebuild_map()


func _on_back_pressed() -> void:
	visible = false
	closed.emit()


func _rebuild_map() -> void:
	for child: Node in _map_canvas.get_children():
		child.queue_free()
	_player_marker = null

	var visited: Dictionary = GameState.get_visited_rooms()
	var room_count: int = visited.size()
	_info_label.text = "VISITED: %d   |   EMBER SHARDS: %d/%d" % [
		room_count,
		GameState.ember_shards,
		GameState.MAX_EMBER_SHARDS,
	]

	if visited.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "NO ROOMS CHARTED YET"
		empty_lbl.position = Vector2(54.0, 44.0)
		_map_canvas.add_child(empty_lbl)
		return

	# Collect coordinates to center the discovered map inside the viewport.
	var coords_by_id: Dictionary = {}
	var min_c: Vector2i = Vector2i(999, 999)
	var max_c: Vector2i = Vector2i(-999, -999)

	for room_key: Variant in visited.keys():
		var entry: Dictionary = visited[room_key] as Dictionary
		var raw_coords: Variant = entry.get("coords", [0, 0])
		var coord: Vector2i = Vector2i.ZERO
		if raw_coords is Array and (raw_coords as Array).size() >= 2:
			coord = Vector2i(int((raw_coords as Array)[0]), int((raw_coords as Array)[1]))
		coords_by_id[String(room_key)] = coord
		min_c.x = mini(min_c.x, coord.x)
		min_c.y = mini(min_c.y, coord.y)
		max_c.x = maxi(max_c.x, coord.x)
		max_c.y = maxi(max_c.y, coord.y)

	var step: Vector2 = CELL_SIZE + CELL_GAP
	var grid_span: Vector2 = Vector2(
		float(max_c.x - min_c.x) * step.x + CELL_SIZE.x,
		float(max_c.y - min_c.y) * step.y + CELL_SIZE.y
	)
	var canvas_size: Vector2 = _map_canvas.size
	if canvas_size.x <= 1.0:
		canvas_size = Vector2(236.0, 96.0)
	var origin: Vector2 = (canvas_size - grid_span) * 0.5

	# Draw horizontal/vertical connectors between adjacent visited rooms.
	var occupied: Dictionary = {}
	for key: Variant in coords_by_id.keys():
		occupied[coords_by_id[key]] = true

	for key: Variant in coords_by_id.keys():
		var c: Vector2i = coords_by_id[key] as Vector2i
		var pos: Vector2 = origin + Vector2(float(c.x - min_c.x) * step.x, float(c.y - min_c.y) * step.y)
		if occupied.has(c + Vector2i(1, 0)):
			var h_link: ColorRect = ColorRect.new()
			h_link.position = pos + Vector2(CELL_SIZE.x, CELL_SIZE.y * 0.5 - 2.0)
			h_link.size = Vector2(CELL_GAP.x, 4.0)
			h_link.color = Color(0.54, 0.72, 0.56, 0.9)
			_map_canvas.add_child(h_link)
		if occupied.has(c + Vector2i(0, 1)):
			var v_link: ColorRect = ColorRect.new()
			v_link.position = pos + Vector2(CELL_SIZE.x * 0.5 - 2.0, CELL_SIZE.y)
			v_link.size = Vector2(4.0, CELL_GAP.y)
			v_link.color = Color(0.54, 0.72, 0.56, 0.9)
			_map_canvas.add_child(v_link)

	# Draw each visited room cell.
	for room_key: Variant in visited.keys():
		var key_str: String = String(room_key)
		var entry: Dictionary = visited[room_key] as Dictionary
		var c: Vector2i = coords_by_id[key_str] as Vector2i
		var pos: Vector2 = origin + Vector2(float(c.x - min_c.x) * step.x, float(c.y - min_c.y) * step.y)
		var area_name: String = String(entry.get("area_name", "")).to_upper()
		var room_path: String = String(entry.get("path", ""))
		var is_current: bool = (room_path == GameState.current_room)

		var border: ColorRect = ColorRect.new()
		border.position = pos
		border.size = CELL_SIZE
		border.color = Color(0.98, 0.92, 0.54, 1.0) if is_current else Color(0.56, 0.72, 0.6, 0.95)
		_map_canvas.add_child(border)

		var fill: ColorRect = ColorRect.new()
		fill.position = Vector2(1.0, 1.0)
		fill.size = CELL_SIZE - Vector2(2.0, 2.0)
		fill.color = _color_for_area(area_name)
		border.add_child(fill)

		if is_current:
			var marker: ColorRect = ColorRect.new()
			marker.size = Vector2(6.0, 6.0)
			marker.position = (CELL_SIZE - marker.size) * 0.5
			marker.color = Color(1.0, 0.96, 0.62, 1.0)
			border.add_child(marker)
			_player_marker = marker


func _color_for_area(area_upper: String) -> Color:
	if area_upper.contains("SUNKEN"):
		return Color(0.36, 0.25, 0.18, 0.95)
	if area_upper.contains("HEARTROOT"):
		return Color(0.42, 0.18, 0.22, 0.95)
	return Color(0.20, 0.36, 0.25, 0.95)
