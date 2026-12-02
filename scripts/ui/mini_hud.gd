extends CanvasLayer
## Minimal live HUD showing health masks, energy, unlocked abilities, and minimap visited count.

var _player: Player = null

@onready var _status_label: Label = $StatusLabel


func _ready() -> void:
	EventBus.room_entered.connect(_on_world_updated)
	EventBus.room_discovered.connect(_on_room_discovered)
	EventBus.ability_unlocked.connect(_on_ability_unlocked)
	EventBus.item_collected.connect(_on_item_collected)
	EventBus.save_completed.connect(_on_save_completed)
	call_deferred("_bind_player")


func _on_world_updated(_room_path: String, _spawn_id: StringName) -> void:
	call_deferred("_bind_player")


func _on_room_discovered(_room_id: String, _room_data: Dictionary) -> void:
	_refresh()


func _on_ability_unlocked(_ability_name: StringName) -> void:
	_refresh()


func _on_item_collected(_item_id: StringName, _item_type: StringName, _amount: int) -> void:
	_refresh()


func _on_save_completed(_slot: int, _success: bool) -> void:
	_refresh()


func _bind_player() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group(RoomManager.PLAYER_GROUP)
	if players.is_empty() or not (players[0] is Player):
		_refresh()
		return

	var found: Player = players[0] as Player
	if _player != found:
		_player = found
		_player.health_changed.connect(_on_health_changed)
		_player.energy_changed.connect(_on_energy_changed)
	_refresh()


func _on_health_changed(_current: int, _max_hp: int) -> void:
	_refresh()


func _on_energy_changed(_current: float, _max_energy: float) -> void:
	_refresh()


func _refresh() -> void:
	if _status_label == null:
		return
	var hp: int = _player.health if _player != null else GameState.current_hp
	var max_hp: int = _player.stats.max_health if _player != null else GameState.max_hp
	var masks: String = ""
	for i: int in range(max_hp):
		masks += "O" if i < hp else "."
	var dj: String = "DJ" if GameState.has_ability(GameState.ABILITY_DOUBLE_JUMP) else "--"
	var dsh: String = "DASH" if GameState.has_ability(GameState.ABILITY_DASH) else "----"
	var visited: int = GameState.get_visited_room_count()
	_status_label.text = "HP [%s]  |  %s/%s  |  Shards: %d/%d  |  Rooms: %d" % [
		masks,
		dj,
		dsh,
		GameState.ember_shards,
		GameState.MAX_EMBER_SHARDS,
		visited,
	]
