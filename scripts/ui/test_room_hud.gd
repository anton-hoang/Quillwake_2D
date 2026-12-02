extends CanvasLayer
## Live HUD and debug shortcut controller for `scenes/rooms/test_room.tscn`.
##
## Connects to the Player's `health_changed`, `energy_changed`, and `state_changed`
## signals so every mechanic can be verified visually while playtesting.

var _player: Player = null

@onready var _health_label: Label = $MarginContainer/VBoxContainer/HealthLabel
@onready var _energy_bar: ProgressBar = $MarginContainer/VBoxContainer/EnergyRow/EnergyBar
@onready var _energy_value: Label = $MarginContainer/VBoxContainer/EnergyRow/EnergyValue
@onready var _state_label: Label = $MarginContainer/VBoxContainer/StateLabel
@onready var _abilities_label: Label = $MarginContainer/VBoxContainer/AbilitiesLabel


func _ready() -> void:
	EventBus.room_entered.connect(_on_room_entered)
	EventBus.ability_unlocked.connect(_on_ability_unlocked)
	call_deferred("_bind_player")
	_refresh_abilities_text()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	match key_event.physical_keycode:
		KEY_1:
			_toggle_ability(GameState.ABILITY_DOUBLE_JUMP)
		KEY_2:
			_toggle_ability(GameState.ABILITY_DASH)
		KEY_3:
			if _player != null:
				_player.heal(_player.stats.max_health)
		KEY_4:
			if _player != null:
				_player.consume_energy(_player.stats.special_skill_cost)
		KEY_R:
			RoomManager.respawn_at_checkpoint()


func _on_room_entered(_room_path: String, _spawn_id: StringName) -> void:
	call_deferred("_bind_player")


func _on_ability_unlocked(_ability_name: StringName) -> void:
	_refresh_abilities_text()


func _bind_player() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP)
	if players.is_empty() or not (players[0] is Player):
		return

	var found: Player = players[0] as Player
	if _player == found:
		return

	_player = found
	_player.health_changed.connect(_on_player_health_changed)
	_player.energy_changed.connect(_on_player_energy_changed)
	_player.state_changed.connect(_on_player_state_changed)

	_on_player_health_changed(_player.health, _player.stats.max_health)
	_on_player_energy_changed(_player.energy, _player.stats.max_energy)
	_on_player_state_changed(_player.current_state, _player.current_state)
	_refresh_abilities_text()


func _toggle_ability(ability_name: StringName) -> void:
	var key: String = String(ability_name)
	var next_val: bool = not bool(GameState.abilities.get(key, false))
	GameState.abilities[key] = next_val
	_refresh_abilities_text()


func _on_player_health_changed(current_health: int, max_health: int) -> void:
	var masks: String = ""
	for i: int in range(max_health):
		masks += "[O] " if i < current_health else "[ ] "
	_health_label.text = "Masks: %s(%d/%d)" % [masks, current_health, max_health]


func _on_player_energy_changed(current_energy: float, max_energy: float) -> void:
	_energy_bar.max_value = max_energy
	_energy_bar.value = current_energy
	_energy_value.text = "%d/%d" % [roundi(current_energy), roundi(max_energy)]


func _on_player_state_changed(_previous: Player.State, new_state: Player.State) -> void:
	if _player != null:
		_state_label.text = "State: %s" % _player.get_state_name(new_state)


func _refresh_abilities_text() -> void:
	var dj: String = "ON" if GameState.has_ability(GameState.ABILITY_DOUBLE_JUMP) else "LOCKED"
	var dsh: String = "ON" if GameState.has_ability(GameState.ABILITY_DASH) else "LOCKED"
	_abilities_label.text = "DoubleJump[1]: %s | Dash[2]: %s | Heal[3] | Skill[4] | Respawn[R]" % [dj, dsh]
