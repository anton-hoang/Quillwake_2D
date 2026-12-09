class_name SkillDebugPanel
extends Control
## Toggleable developer debug overlay (F10) for testing Special Skills and Energy.
##
## Allows unlocking all equipped/registered skills (saved via SaveManager),
## refilling energy to max, and clearing active skill cooldowns at runtime.

## Primary key used to show/hide the debug panel.
@export var toggle_key: Key = KEY_F10
## Alternate toggle key (useful on Windows/Godot Editor if F10 triggers window menu focus).
@export var alt_toggle_key: Key = KEY_F8
## Fallback skill IDs unlocked when no active Player/SkillCaster is in the tree.
@export var fallback_skill_ids: Array[StringName] = [
	&"ember_crescent",
	&"spore_bloom",
	&"rootsnare",
	&"skyfall_talon",
]

const TELEPORT_MAPS: Array[Dictionary] = [
	{"label": "01 - Mosswake Yards", "path": "res://scenes/rooms/room_01_mosswake_yards.tscn"},
	{"label": "02 - Whispering Arch", "path": "res://scenes/rooms/room_02_whispering_arch.tscn"},
	{"label": "03 - Sunken Hollow", "path": "res://scenes/rooms/room_03_sunken_hollow.tscn"},
	{"label": "04 - Rootmother Sanctum (Boss 1)", "path": "res://scenes/rooms/room_04_rootmother_sanctum.tscn"},
	{"label": "05 - Skyfall Crypt", "path": "res://scenes/rooms/room_05_skyfall_crypt.tscn"},
	{"label": "06 - Rust Foundry", "path": "res://scenes/rooms/room_06_rust_foundry.tscn"},
	{"label": "07 - Mycelium Cistern", "path": "res://scenes/rooms/room_07_mycelium_cistern.tscn"},
	{"label": "08 - Ember Belfry", "path": "res://scenes/rooms/room_08_ember_belfry.tscn"},
	{"label": "09 - Ashen Canopy: Entry", "path": "res://scenes/rooms/room_09_ashen_canopy_entry.tscn"},
	{"label": "10 - Ashen Canopy: Bridge", "path": "res://scenes/rooms/room_10_ashen_canopy_bridge.tscn"},
	{"label": "11 - Ashen Canopy: Hollow", "path": "res://scenes/rooms/room_11_ashen_canopy_hollow.tscn"},
	{"label": "12 - Cinder Sanctum (Boss 2)", "path": "res://scenes/rooms/room_12_cinder_warden_arena.tscn"},
	{"label": "13 - CraneYardArena (Test Boss)", "path": "res://scenes/rooms/CraneYardArena.tscn"},
	{"label": "14 - BossTestCraneYard (Test HUD)", "path": "res://scenes/rooms/BossTestCraneYard.tscn"},
	{"label": "15 - Crane Yard Test Room", "path": "res://scenes/rooms/room_test_crane_yard.tscn"},
]

var _unlock_movement_btn: Button
var _god_mode_btn: Button
var _map_select: OptionButton
var _teleport_btn: Button

@onready var _vbox: VBoxContainer = $Panel/Margin/VBox
@onready var _status_label: Label = $Panel/Margin/VBox/StatusLabel
@onready var _unlock_all_btn: Button = $Panel/Margin/VBox/UnlockAllButton
@onready var _refill_energy_btn: Button = $Panel/Margin/VBox/RefillEnergyButton
@onready var _reset_cd_btn: Button = $Panel/Margin/VBox/ResetCooldownsButton
@onready var _close_btn: Button = $Panel/Margin/VBox/CloseButton


func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

	_unlock_all_btn.pressed.connect(_on_unlock_all_pressed)
	_refill_energy_btn.pressed.connect(_on_refill_energy_pressed)
	_reset_cd_btn.pressed.connect(_on_reset_cooldowns_pressed)
	_close_btn.pressed.connect(_on_close_pressed)

	_build_extra_debug_controls()

	EventBus.player_energy_changed.connect(_on_state_updated)
	EventBus.skill_unlocked.connect(_on_skill_event)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var is_toggle: bool = (
				key_event.keycode == toggle_key
				or key_event.physical_keycode == toggle_key
				or key_event.keycode == alt_toggle_key
				or key_event.physical_keycode == alt_toggle_key
			)
			if is_toggle:
				visible = not visible
				if visible:
					_refresh_status()
					_unlock_all_btn.grab_focus()
				get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible:
		_refresh_status()


func _on_unlock_all_pressed() -> void:
	var ids: Array[StringName] = []
	var caster: SkillCaster = _find_active_skill_caster()
	if caster != null:
		for i: int in range(SkillCaster.MAX_SLOTS):
			var skill: SkillData = caster.get_skill(i)
			if skill == null:
				continue
			if not String(skill.id).is_empty() and not ids.has(skill.id):
				ids.append(skill.id)
			if not skill.unlock_flag.is_empty():
				GameState.set_flag(StringName(skill.unlock_flag), true)

	for fallback_id: StringName in fallback_skill_ids:
		if not ids.has(fallback_id):
			ids.append(fallback_id)

	GameState.unlock_skills_batch(ids, true)
	_refresh_status()


func _on_refill_energy_pressed() -> void:
	GameState.refill_energy()
	_refresh_status()


func _on_reset_cooldowns_pressed() -> void:
	var caster: SkillCaster = _find_active_skill_caster()
	if caster != null:
		caster.reset_all_cooldowns()
	_refresh_status()


func _on_close_pressed() -> void:
	visible = false


func _on_state_updated(_cur: float, _max_val: float) -> void:
	if visible:
		_refresh_status()


func _on_skill_event(_skill_id: StringName) -> void:
	if visible:
		_refresh_status()


func _find_active_skill_caster() -> SkillCaster:
	var player: Player = get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) as Player
	if player == null:
		return null
	return player.get_skill_caster()


func _refresh_status() -> void:
	if _status_label == null:
		return
	var combat_text: String = "IN COMBAT" if GameState.is_in_combat() else "REGEN OK"
	var god_text: String = "GOD: ON" if GameState.god_mode else "GOD: OFF"
	var has_dj: bool = GameState.has_ability(GameState.ABILITY_DOUBLE_JUMP)
	var has_dash: bool = GameState.has_ability(GameState.ABILITY_DASH)
	var has_wall: bool = GameState.has_ability(GameState.ABILITY_WALL_CLING)
	var mov_text: String = "DJ:%s K:%s WALL:%s" % [
		"ON" if has_dj else "OFF",
		"ON" if has_dash else "OFF",
		"ON" if has_wall else "OFF",
	]
	_status_label.text = "EN %d/%d | %s | %s\nSKILLS %d | %s" % [
		int(roundf(GameState.energy)),
		int(roundf(GameState.max_energy)),
		combat_text,
		god_text,
		GameState.unlocked_skills.size(),
		mov_text,
	]
	if _unlock_movement_btn != null:
		var all_mov: bool = has_dj and has_dash and has_wall
		_unlock_movement_btn.text = "Movement (DJ + Dash K + Wall): ON" if all_mov else "Unlock Movement (DJ + Dash K + Wall)"
	if _god_mode_btn != null:
		_god_mode_btn.text = "God Mode: ON (Invincible)" if GameState.god_mode else "God Mode: OFF"


func _build_extra_debug_controls() -> void:
	if _vbox == null:
		return

	_unlock_movement_btn = Button.new()
	_unlock_movement_btn.add_theme_font_size_override(&"font_size", 8)
	_unlock_movement_btn.text = "Unlock Movement (DJ + Dash K + Wall)"
	_unlock_movement_btn.pressed.connect(_on_unlock_movement_pressed)
	_vbox.add_child(_unlock_movement_btn)
	_vbox.move_child(_unlock_movement_btn, _unlock_all_btn.get_index() + 1)

	_god_mode_btn = Button.new()
	_god_mode_btn.add_theme_font_size_override(&"font_size", 8)
	_god_mode_btn.text = "God Mode: OFF"
	_god_mode_btn.pressed.connect(_on_god_mode_pressed)
	_vbox.add_child(_god_mode_btn)

	_map_select = OptionButton.new()
	_map_select.add_theme_font_size_override(&"font_size", 8)
	for entry: Dictionary in TELEPORT_MAPS:
		_map_select.add_item(String(entry["label"]))
	_vbox.add_child(_map_select)

	_teleport_btn = Button.new()
	_teleport_btn.add_theme_font_size_override(&"font_size", 8)
	_teleport_btn.text = "Teleport to Map"
	_teleport_btn.pressed.connect(_on_teleport_pressed)
	_vbox.add_child(_teleport_btn)

	if _close_btn != null:
		_vbox.move_child(_close_btn, _vbox.get_child_count() - 1)


func _on_unlock_movement_pressed() -> void:
	var all_unlocked: bool = (
		GameState.has_ability(GameState.ABILITY_DOUBLE_JUMP)
		and GameState.has_ability(GameState.ABILITY_DASH)
		and GameState.has_ability(GameState.ABILITY_WALL_CLING)
	)
	if all_unlocked:
		GameState.abilities[String(GameState.ABILITY_DOUBLE_JUMP)] = false
		GameState.abilities[String(GameState.ABILITY_DASH)] = false
		GameState.abilities[String(GameState.ABILITY_WALL_CLING)] = false
	else:
		GameState.unlock_ability(GameState.ABILITY_DOUBLE_JUMP)
		GameState.unlock_ability(GameState.ABILITY_DASH)
		GameState.unlock_ability(GameState.ABILITY_WALL_CLING)
	_refresh_status()


func _on_god_mode_pressed() -> void:
	GameState.god_mode = not GameState.god_mode
	_refresh_status()


func _on_teleport_pressed() -> void:
	if _map_select == null:
		return
	var idx: int = _map_select.selected
	if idx < 0 or idx >= TELEPORT_MAPS.size():
		return
	var room_path: String = String(TELEPORT_MAPS[idx]["path"])
	visible = false
	RoomManager.change_room(room_path, GameState.DEFAULT_SPAWN_ID)
