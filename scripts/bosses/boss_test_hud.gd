class_name BossTestHUD
extends CanvasLayer
## Debug HUD for `BossTestCraneYard.tscn` displaying live boss state, phase,
## time since last attack, and a button to heal the player to full HP & energy.

@export var boss_path: NodePath = NodePath("../Props/BossArena/GantryWarden")

var _boss: Node = null
var _status_label: Label = null
var _heal_btn: Button = null


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	_boss = get_node_or_null(boss_path)
	_build_ui()


func _process(_delta: float) -> void:
	if _status_label == null:
		return
	if _boss == null or not is_instance_valid(_boss):
		_boss = get_node_or_null(boss_path)
	if _boss == null or not is_instance_valid(_boss) or not _boss.has_method(&"get_debug_info"):
		_status_label.text = "BOSS TEST HUD\nState: DEFEATED / NONE"
		return
	var info: Dictionary = _boss.call(&"get_debug_info") as Dictionary
	_status_label.text = (
		"BOSS TEST HUD\n"
		+ "State: %s\n"
		+ "Phase: %d  |  HP: %d/%d\n"
		+ "Since Last Attack: %.2fs"
	) % [
		String(info.get("state", "?")),
		int(info.get("phase", 1)),
		int(info.get("hp", 0)),
		int(info.get("max_hp", 60)),
		float(info.get("time_since_attack", 0.0)),
	]


func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.offset_left = 8.0
	panel.offset_top = 80.0
	panel.offset_right = 188.0
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 4)
	panel.add_child(vbox)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override(&"font_size", 8)
	_status_label.text = "BOSS TEST HUD"
	vbox.add_child(_status_label)

	_heal_btn = Button.new()
	_heal_btn.text = "Heal Player"
	_heal_btn.add_theme_font_size_override(&"font_size", 8)
	_heal_btn.pressed.connect(_on_heal_pressed)
	vbox.add_child(_heal_btn)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override(&"separation", 4)
	vbox.add_child(p_row)
	for p: int in [1, 2, 3]:
		var p_btn := Button.new()
		p_btn.text = "P%d" % p
		p_btn.add_theme_font_size_override(&"font_size", 8)
		p_btn.pressed.connect(func() -> void:
			if _boss != null and is_instance_valid(_boss) and _boss.has_method(&"debug_jump_to_phase"):
				_boss.call(&"debug_jump_to_phase", p)
		)
		p_row.add_child(p_btn)


func _on_heal_pressed() -> void:
	var player: Player = get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) as Player
	if player != null and is_instance_valid(player):
		player.heal(maxi(GameState.max_hp, player.stats.max_health))
	GameState.refill_energy()
