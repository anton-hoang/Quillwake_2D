class_name CharmMenu
extends CanvasLayer
## Overlay panel opened at a Checkpoint to equip/unequip up to 2 unlocked Charms.

const CHARM_CATALOG: Array[Dictionary] = [
	{
		"id": &"long_blade",
		"name": "Longblade Charm",
		"desc": "Increases melee slash reach by 35%.",
	},
	{
		"id": &"orb_magnet",
		"name": "Moss Magnet",
		"desc": "Pulls Moss Orbs toward you from afar.",
	},
	{
		"id": &"ember_dash",
		"name": "Ember Dash",
		"desc": "Dash leaves a searing trail that burns enemies.",
	},
	{
		"id": &"iron_shell",
		"name": "Ironbark Shell",
		"desc": "Grants +1 Max Health while equipped.",
	},
]

var _buttons: Dictionary = {}

@onready var _panel: PanelContainer = $CenterContainer/PanelContainer
@onready var _slots_label: Label = $CenterContainer/PanelContainer/VBox/SlotsLabel
@onready var _list_box: VBoxContainer = $CenterContainer/PanelContainer/VBox/CharmList
@onready var _close_button: Button = $CenterContainer/PanelContainer/VBox/CloseButton


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	if _close_button != null:
		_close_button.pressed.connect(close_menu)
	_build_charm_rows()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"interact"):
		close_menu()
		get_viewport().set_input_as_handled()


func open_menu() -> void:
	visible = true
	get_tree().paused = true
	_refresh()


func close_menu() -> void:
	visible = false
	get_tree().paused = false


func _build_charm_rows() -> void:
	if _list_box == null:
		return
	for child: Node in _list_box.get_children():
		child.queue_free()
	_buttons.clear()

	for entry: Dictionary in CHARM_CATALOG:
		var cid: StringName = entry["id"]
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(380, 44)
		btn.pressed.connect(func() -> void:
			GameState.toggle_charm(cid)
			_refresh()
		)
		_list_box.add_child(btn)
		_buttons[cid] = btn


func _refresh() -> void:
	if _slots_label != null:
		_slots_label.text = "Equipped: %d / %d" % [GameState.equipped_charms.size(), GameState.MAX_EQUIPPED_CHARMS]

	for entry: Dictionary in CHARM_CATALOG:
		var cid: StringName = entry["id"]
		var btn: Button = _buttons.get(cid)
		if btn == null:
			continue
		var unlocked: bool = GameState.has_charm(cid)
		var equipped: bool = GameState.is_charm_equipped(cid)
		btn.disabled = not unlocked
		if not unlocked:
			btn.text = "[Locked] ??? — Find in secret rooms"
		elif equipped:
			btn.text = "[EQUIPPED] %s — %s" % [entry["name"], entry["desc"]]
		else:
			btn.text = "%s — %s" % [entry["name"], entry["desc"]]
