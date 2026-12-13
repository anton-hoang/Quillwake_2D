class_name MapScreen
extends Control
## World map screen displaying all rooms recorded in `GameState.visited_rooms`.

signal closed()

const CELL_SIZE: Vector2 = Vector2(30.0, 18.0)
const CELL_GAP: Vector2 = Vector2(5.0, 5.0)

## Room filename -> true for rooms containing a Checkpoint stone tablet.
const CHECKPOINT_ROOMS: Dictionary = {
	"room_01_mosswake_yards.tscn": true,
	"room_03_sunken_hollow.tscn": true,
	"room_05_skyfall_crypt.tscn": true,
	"room_06_rust_foundry.tscn": true,
	"room_07_mycelium_cistern.tscn": true,
	"room_10_ashen_canopy_bridge.tscn": true,
	"room_11_ashen_canopy_hollow.tscn": true,
	"room_14_iron_gantry_approach.tscn": true,
}

## Room filename -> Skill ID for rooms containing a Skill Shrine.
const SHRINE_ROOMS: Dictionary = {
	"room_01_mosswake_yards.tscn": &"ember_crescent",
	"room_02_whispering_arch.tscn": &"spore_bloom",
	"room_05_skyfall_crypt.tscn": &"skyfall_talon",
	"room_06_rust_foundry.tscn": &"rootsnare",
}

## Room filename -> true for rooms containing the Moss Orb Shop NPC.
const SHOP_ROOMS: Dictionary = {
	"room_01_mosswake_yards.tscn": true,
}

## Room filename -> World flag indicating the room's boss was defeated.
const BOSS_ROOMS: Dictionary = {
	"room_04_rootmother_sanctum.tscn": &"boss_rootmother_defeated",
	"room_12_cinder_warden_arena.tscn": &"cinder_warden_defeated",
	"CraneYardArena.tscn": &"boss_gantry_defeated",
}

var _pulse_time: float = 0.0
var _player_marker: ColorRect = null
var _shrine_markers: Array[ColorRect] = []

@onready var _title_label: Label = $MapPanel/MarginContainer/VBoxContainer/TitleLabel
@onready var _map_canvas: Control = $MapPanel/MarginContainer/VBoxContainer/MapViewport/MapCanvas
@onready var _info_label: Label = $MapPanel/MarginContainer/VBoxContainer/InfoLabel
@onready var _back_button: Button = $MapPanel/MarginContainer/VBoxContainer/BackButton


func _ready() -> void:
	_back_button.pressed.connect(_on_back_pressed)
	EventBus.room_discovered.connect(_on_room_discovered)


func _process(delta: float) -> void:
	if not visible:
		return
	_pulse_time += delta * 6.0
	var alpha: float = 0.65 + sin(_pulse_time) * 0.35
	if _player_marker != null and is_instance_valid(_player_marker):
		_player_marker.color = Color(1.0, 0.94, 0.56, alpha)
	var shrine_alpha: float = 0.72 + sin(_pulse_time * 0.85 + 1.2) * 0.28
	for marker: ColorRect in _shrine_markers:
		if is_instance_valid(marker):
			marker.color = Color(1.0, 0.78, 0.24, shrine_alpha)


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
	_shrine_markers.clear()

	var visited: Dictionary = GameState.get_visited_rooms()
	var room_count: int = visited.size()
	var denom: int = maxi(GameState.TOTAL_WORLD_ROOMS, room_count)
	var explored_pct: int = clampi(roundi(float(room_count) / float(denom) * 100.0), 0, 100)
	var bosses_defeated: int = _get_defeated_boss_count()
	var total_bosses: int = BOSS_ROOMS.size()
	if _title_label != null:
		_title_label.text = "WORLD MAP  |  BOSSES: %d/%d" % [bosses_defeated, total_bosses]
	_info_label.text = "EXPLORED: %d/%d (%d%%) | BOSSES: %d/%d | SHARDS: %d/%d" % [
		room_count,
		denom,
		explored_pct,
		bosses_defeated,
		total_bosses,
		GameState.ember_shards,
		GameState.MAX_EMBER_SHARDS,
	]

	if visited.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "NO ROOMS CHARTED YET"
		empty_lbl.add_theme_font_size_override(&"font_size", 8)
		empty_lbl.position = Vector2(84.0, 52.0)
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
		canvas_size = Vector2(320.0, 120.0)
	var origin: Vector2 = ((canvas_size - grid_span) * 0.5).round()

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

	# Draw each visited room cell + POI markers (Checkpoint, Unclaimed Shrine, Shop, Boss).
	for room_key: Variant in visited.keys():
		var key_str: String = String(room_key)
		var entry: Dictionary = visited[room_key] as Dictionary
		var c: Vector2i = coords_by_id[key_str] as Vector2i
		var pos: Vector2 = origin + Vector2(float(c.x - min_c.x) * step.x, float(c.y - min_c.y) * step.y)
		var area_name: String = String(entry.get("area_name", "")).to_upper()
		var room_path: String = String(entry.get("path", ""))
		var room_file: String = room_path.get_file()
		var is_current: bool = (room_path == GameState.current_room)

		var act_idx: int = _get_act_for_room(area_name, room_file)
		var border: ColorRect = ColorRect.new()
		border.position = pos
		border.size = CELL_SIZE
		border.color = Color(0.98, 0.92, 0.54, 1.0) if is_current else _border_color_for_act(act_idx)
		_map_canvas.add_child(border)

		var fill: ColorRect = ColorRect.new()
		fill.position = Vector2(1.0, 1.0)
		fill.size = CELL_SIZE - Vector2(2.0, 2.0)
		fill.color = _fill_color_for_act(act_idx)
		border.add_child(fill)

		# Checkpoint icon (bottom-left teal stone tablet pip)
		if CHECKPOINT_ROOMS.has(room_file):
			_add_pip(border, Vector2(3.0, CELL_SIZE.y - 8.0), Vector2(4.0, 5.0), Color(0.28, 0.94, 0.84, 1.0))

		# Shop NPC icon (bottom-right bright emerald pip)
		if SHOP_ROOMS.has(room_file):
			_add_pip(border, Vector2(CELL_SIZE.x - 8.0, CELL_SIZE.y - 7.0), Vector2(5.0, 4.0), Color(0.42, 0.96, 0.46, 1.0))

		# Unclaimed Skill Shrine icon (top-right pulsing gold pip)
		if SHRINE_ROOMS.has(room_file):
			var skill_id: StringName = SHRINE_ROOMS[room_file] as StringName
			if not GameState.has_skill(skill_id):
				var shrine_pip: ColorRect = _add_pip(
					border,
					Vector2(CELL_SIZE.x - 8.0, 3.0),
					Vector2(5.0, 5.0),
					Color(1.0, 0.78, 0.24, 1.0)
				)
				_shrine_markers.append(shrine_pip)

		# Boss icon (top-left crimson pip; turns muted emerald once defeated)
		if BOSS_ROOMS.has(room_file):
			var boss_flag: StringName = BOSS_ROOMS[room_file] as StringName
			var boss_color: Color = (
				Color(0.36, 0.78, 0.48, 0.92)
				if GameState.get_flag(boss_flag)
				else Color(0.96, 0.26, 0.30, 1.0)
			)
			_add_pip(border, Vector2(3.0, 3.0), Vector2(5.0, 5.0), boss_color)

		# Current player location marker (centered pulsing yellow pip)
		if is_current:
			var marker: ColorRect = _add_pip(
				border,
				((CELL_SIZE - Vector2(6.0, 6.0)) * 0.5).round(),
				Vector2(6.0, 6.0),
				Color(1.0, 0.96, 0.62, 1.0)
			)
			_player_marker = marker


func _add_pip(parent: Control, pos: Vector2, pip_size: Vector2, color: Color) -> ColorRect:
	var outline: ColorRect = ColorRect.new()
	outline.position = pos - Vector2(1.0, 1.0)
	outline.size = pip_size + Vector2(2.0, 2.0)
	outline.color = Color(0.04, 0.06, 0.06, 0.95)
	parent.add_child(outline)

	var pip: ColorRect = ColorRect.new()
	pip.position = Vector2(1.0, 1.0)
	pip.size = pip_size
	pip.color = color
	outline.add_child(pip)
	return pip


func _get_defeated_boss_count() -> int:
	var count: int = 0
	for boss_flag: StringName in BOSS_ROOMS.values():
		if GameState.get_flag(boss_flag):
			count += 1
	return count


func _get_act_for_room(area_upper: String, room_file: String) -> int:
	if (
		area_upper.contains("IRON")
		or area_upper.contains("SCAFFOLD")
		or area_upper.contains("CRANE")
		or area_upper.contains("GANTRY")
		or room_file == "CraneYardArena.tscn"
		or room_file.begins_with("room_13_")
		or room_file.begins_with("room_14_")
	):
		return 3
	if (
		area_upper.contains("ASHEN")
		or area_upper.contains("CANOPY")
		or area_upper.contains("CINDER")
		or room_file.begins_with("room_09_")
		or room_file.begins_with("room_10_")
		or room_file.begins_with("room_11_")
		or room_file.begins_with("room_12_")
	):
		return 2
	return 1


func _fill_color_for_act(act_idx: int) -> Color:
	match act_idx:
		2:
			return Color(0.54, 0.18, 0.16, 0.96) # Act 2: Ashen Canopy (red ash)
		3:
			return Color(0.18, 0.34, 0.48, 0.96) # Act 3: Iron Scaffold (steel blue)
		_:
			return Color(0.18, 0.42, 0.24, 0.96) # Act 1: Mosswake (moss green)


func _border_color_for_act(act_idx: int) -> Color:
	match act_idx:
		2:
			return Color(0.92, 0.46, 0.30, 0.95)
		3:
			return Color(0.48, 0.80, 0.96, 0.95)
		_:
			return Color(0.46, 0.78, 0.52, 0.95)
