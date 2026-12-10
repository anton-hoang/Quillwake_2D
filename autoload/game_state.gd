extends Node
## Central persistent game state for Mosswake.
##
## Registered as the `GameState` autoload singleton. Stores unlocked movement
## abilities, collected items (including ember shards), current room/spawn info,
## active checkpoint, and arbitrary world progression flags.

const MAX_EMBER_SHARDS: int = 4
const MAX_EQUIPPED_CHARMS: int = 2
const TOTAL_WORLD_ROOMS: int = 15
const WORLD_ROOM_IDS: Array[String] = [
	"mosswake_yards_01",
	"mosswake_yards_02",
	"sunken_hollow_01",
	"rootmother_sanctum_01",
	"skyfall_crypt_05",
	"rust_foundry_01",
	"crane_yard_arena",
	"mycelium_cistern_01",
	"ember_belfry_01",
	"ashen_canopy_01",
	"ashen_canopy_02",
	"ashen_canopy_03",
	"ashen_canopy_04",
	"iron_scaffold_01",
	"iron_scaffold_02",
]
const DEFAULT_MAX_HP: int = 5
const DEFAULT_MAX_ENERGY: float = 100.0
const DEFAULT_STARTING_ENERGY: float = 50.0
const DEFAULT_ROOM_PATH: String = "res://scenes/rooms/room_01_mosswake_yards.tscn"
const DEFAULT_SPAWN_ID: StringName = &"default"

const ABILITY_DOUBLE_JUMP: StringName = &"double_jump"
const ABILITY_DASH: StringName = &"dash"
const ABILITY_WALL_CLING: StringName = &"wall_cling"

const UPGRADE_BLADE_FORGING: StringName = &"blade_forging"
const UPGRADE_MOSS_VEIN: StringName = &"moss_vein"
const UPGRADE_STILL_MIND: StringName = &"still_mind"

const CHARM_LONG_BLADE: StringName = &"long_blade"
const CHARM_ORB_MAGNET: StringName = &"orb_magnet"
const CHARM_EMBER_DASH: StringName = &"ember_dash"
const CHARM_IRON_SHELL: StringName = &"iron_shell"

@export_group("Energy & Regen")
## Maximum special-skill energy pool.
@export_range(10.0, 300.0, 5.0) var max_energy: float = DEFAULT_MAX_ENERGY
## Slow passive energy regeneration per second (active ONLY out of combat).
@export_range(0.0, 30.0, 0.5) var passive_energy_regen_rate: float = 4.5
## Seconds after combat activity before out-of-combat passive energy regen resumes.
@export_range(0.5, 15.0, 0.25) var combat_regen_delay: float = 3.5
## Small energy gain awarded whenever the player hits an enemy.
@export_range(0.0, 50.0, 1.0) var hit_energy_gain: float = 10.0

## Unlocked Metroidvania traversal abilities (String -> bool).
var abilities: Dictionary = {
	"double_jump": false,
	"dash": false,
	"wall_cling": false,
}

## Unlocked special skill IDs persisted via SaveManager.
var unlocked_skills: Array[String] = []

## Count of collected Ember Shards (0..MAX_EMBER_SHARDS).
var ember_shards: int = 0

## Spendable Moss Orbs currency dropped by enemies and found in caches.
var moss_orbs: int = 0

## Total player deaths recorded in this save slot.
var death_count: int = 0

## Permanent shop upgrades purchased by the player.
var purchased_upgrades: Array[String] = []

## Unlocked Charm IDs collected in secret rooms.
var unlocked_charms: Array[String] = []

## Currently equipped Charm IDs (max MAX_EQUIPPED_CHARMS = 2).
var equipped_charms: Array[String] = []

## Whether Challenge Mode (unlocked by defeating Boss #2 Cinder Warden) is available/active.
var challenge_mode_unlocked: bool = false
var challenge_mode_active: bool = false

## Developer God Mode (invulnerability) toggled from the F10 debug panel.
var god_mode: bool = false

## Unique world pickup IDs already collected so items do not respawn.
var collected_items: Array[String] = []

## Player health values persisted across rooms and checkpoints.
var max_hp: int = DEFAULT_MAX_HP
var current_hp: int = DEFAULT_MAX_HP
var current_hp_exact: float = float(DEFAULT_MAX_HP)

## Player special-skill energy persisted across rooms and checkpoints.
var energy: float = DEFAULT_STARTING_ENERGY

## Current active room scene path and the spawn point ID used to enter it.
var current_room: String = DEFAULT_ROOM_PATH
var current_spawn_id: StringName = DEFAULT_SPAWN_ID

## Last activated checkpoint room scene path and spawn point ID.
var checkpoint_room: String = DEFAULT_ROOM_PATH
var checkpoint_spawn_id: StringName = DEFAULT_SPAWN_ID

## Arbitrary story, boss, door, and world-state boolean flags (String -> bool).
var flags: Dictionary = {}

## Minimap exploration data: room_id (String) -> room metadata Dictionary.
## Stores `{ "path", "area_name", "subarea_name", "coords": [x, y], "visited": true }`.
var visited_rooms: Dictionary = {}

## Total accumulated play time in seconds for the current save slot.
var play_time_seconds: float = 0.0

## Counts down to 0.0 after hitting/taking damage; passive regen runs only when <= 0.
var _combat_timer: float = 0.0


func _ready() -> void:
	EventBus.player_damaged.connect(_on_player_damaged_combat)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	play_time_seconds += delta

	if _combat_timer > 0.0:
		_combat_timer = maxf(_combat_timer - delta, 0.0)
	else:
		var regen_rate: float = get_effective_passive_energy_regen_rate()
		if regen_rate > 0.0 and energy < max_energy:
			# Passive regen only while out of combat inside a gameplay room.
			if get_tree().current_scene is Room:
				add_energy(regen_rate * delta)


## Resets all progression state to a fresh new-game baseline.
func reset_new_game() -> void:
	abilities = {
		"double_jump": false,
		"dash": false,
		"wall_cling": false,
	}
	unlocked_skills.clear()
	ember_shards = 0
	moss_orbs = 0
	death_count = 0
	purchased_upgrades.clear()
	collected_items.clear()
	max_hp = DEFAULT_MAX_HP
	current_hp = DEFAULT_MAX_HP
	current_hp_exact = float(DEFAULT_MAX_HP)
	max_energy = DEFAULT_MAX_ENERGY
	energy = DEFAULT_STARTING_ENERGY
	_combat_timer = 0.0
	current_room = DEFAULT_ROOM_PATH
	current_spawn_id = DEFAULT_SPAWN_ID
	checkpoint_room = DEFAULT_ROOM_PATH
	checkpoint_spawn_id = DEFAULT_SPAWN_ID
	flags.clear()
	visited_rooms.clear()
	play_time_seconds = 0.0
	EventBus.player_energy_changed.emit(energy, max_energy)
	EventBus.moss_orbs_changed.emit(moss_orbs)


## Returns true if the specified ability is unlocked.
func has_ability(ability_name: StringName) -> bool:
	return bool(abilities.get(String(ability_name), false))


## Unlocks a known ability and notifies listeners via EventBus.
## Returns true if the ability was newly unlocked, false if invalid or already owned.
func unlock_ability(ability_name: StringName) -> bool:
	var key: String = String(ability_name)
	if not abilities.has(key):
		push_warning("GameState: Attempted to unlock unknown ability '%s'." % key)
		return false
	if bool(abilities[key]):
		return false

	abilities[key] = true
	EventBus.ability_unlocked.emit(ability_name)
	return true


## Returns true if a unique world pickup ID has already been collected.
func has_collected_item(item_id: StringName) -> bool:
	return collected_items.has(String(item_id))


## Records collection of an Ember Shard up to MAX_EMBER_SHARDS.
## Returns true if newly collected, false if already collected or at capacity.
func collect_ember_shard(pickup_id: StringName) -> bool:
	var id_str: String = String(pickup_id)
	if id_str.is_empty():
		push_warning("GameState: collect_ember_shard() called with empty pickup_id.")
		return false
	if collected_items.has(id_str):
		return false

	collected_items.append(id_str)
	ember_shards = mini(ember_shards + 1, MAX_EMBER_SHARDS)
	EventBus.item_collected.emit(pickup_id, &"ember_shard", 1)

	# Completing all 4 Ember Shards empowers the player's vessel (+1 Max HP & full heal).
	if ember_shards >= MAX_EMBER_SHARDS and not get_flag(&"ember_vessel_upgraded"):
		set_flag(&"ember_vessel_upgraded", true)
		max_hp += 1
		current_hp = max_hp
		EventBus.player_health_changed.emit(current_hp, max_hp)
		if SaveManager != null:
			SaveManager.save_game(SaveManager.active_slot)
	return true


## Records collection of a generic unique item and emits EventBus.item_collected.
func collect_item(pickup_id: StringName, item_type: StringName, amount: int = 1) -> bool:
	var id_str: String = String(pickup_id)
	if id_str.is_empty() or collected_items.has(id_str):
		return false

	collected_items.append(id_str)
	EventBus.item_collected.emit(pickup_id, item_type, amount)
	return true


## Updates the active checkpoint and restores player HP.
func set_checkpoint(room_path: String, spawn_point_id: StringName) -> void:
	checkpoint_room = room_path
	checkpoint_spawn_id = spawn_point_id
	current_hp = max_hp
	EventBus.checkpoint_activated.emit(room_path, spawn_point_id)


## Sets a world progression flag and emits EventBus.flag_changed if its value changed.
func set_flag(flag_name: StringName, value: bool = true) -> void:
	var key: String = String(flag_name)
	var previous: bool = bool(flags.get(key, false))
	flags[key] = value
	if previous != value:
		EventBus.flag_changed.emit(flag_name, value)


## Returns the boolean value of a world progression flag.
func get_flag(flag_name: StringName, default_value: bool = false) -> bool:
	return bool(flags.get(String(flag_name), default_value))


## Records a room as visited for minimap exploration data.
## Returns true if this room was discovered for the first time.
func mark_room_visited(
	room_id: String,
	room_path: String,
	area_name: String = "",
	subarea_name: String = "",
	minimap_coords: Vector2i = Vector2i.ZERO
) -> bool:
	var key: String = room_id if not room_id.is_empty() else room_path
	if key.is_empty():
		return false

	var is_new: bool = not visited_rooms.has(key)
	var entry: Dictionary = {
		"path": room_path,
		"area_name": area_name,
		"subarea_name": subarea_name,
		"coords": [minimap_coords.x, minimap_coords.y],
		"visited": true,
	}
	visited_rooms[key] = entry
	if is_new:
		EventBus.room_discovered.emit(key, entry)
	return is_new


## Returns true if the given room_id (or path fallback) has been visited.
func has_visited_room(room_id: String) -> bool:
	return visited_rooms.has(room_id)


## Returns a copy of all visited room records for minimap rendering.
func get_visited_rooms() -> Dictionary:
	return visited_rooms.duplicate(true)


## Returns the total number of distinct rooms discovered so far.
func get_visited_room_count() -> int:
	return visited_rooms.size()


## Returns how many of the canonical world rooms have been visited.
func get_world_visited_room_count() -> int:
	var count: int = 0
	for id_str: String in WORLD_ROOM_IDS:
		if visited_rooms.has(id_str):
			count += 1
	if count == 0 and not visited_rooms.is_empty():
		return mini(visited_rooms.size(), TOTAL_WORLD_ROOMS)
	return mini(count, TOTAL_WORLD_ROOMS)


## Adds spendable Moss Orbs and notifies HUD/shop listeners.
func add_moss_orbs(amount: int) -> void:
	if amount <= 0:
		return
	moss_orbs += amount
	EventBus.moss_orbs_changed.emit(moss_orbs)


## Spends `amount` Moss Orbs if available; returns true on success.
func spend_moss_orbs(amount: int) -> bool:
	if amount < 0 or moss_orbs < amount:
		return false
	if amount == 0:
		return true
	moss_orbs -= amount
	EventBus.moss_orbs_changed.emit(moss_orbs)
	return true


## Returns true if the permanent shop upgrade `upgrade_id` has been purchased.
func has_upgrade(upgrade_id: StringName) -> bool:
	var key: String = String(upgrade_id)
	return purchased_upgrades.has(key) or get_flag(StringName("upgrade_" + key))


## Purchases a permanent upgrade for `cost` Moss Orbs; returns true on success.
func purchase_upgrade(upgrade_id: StringName, cost: int) -> bool:
	var key: String = String(upgrade_id).strip_edges()
	if key.is_empty() or has_upgrade(upgrade_id):
		return false
	if not spend_moss_orbs(cost):
		return false
	purchased_upgrades.append(key)
	set_flag(StringName("upgrade_" + key), true)
	EventBus.upgrade_purchased.emit(upgrade_id)
	if SaveManager != null:
		SaveManager.save_game(SaveManager.active_slot)
	return true


## Increments the persistent player death counter.
func register_player_death() -> void:
	death_count += 1


## Returns passive out-of-combat energy regeneration rate including Moss Vein upgrade.
func get_effective_passive_energy_regen_rate() -> float:
	var mult: float = 1.5 if has_upgrade(UPGRADE_MOSS_VEIN) else 1.0
	return passive_energy_regen_rate * mult


## Applies damage to the player, clamps HP, and emits EventBus.player_damaged.
func damage_player(amount: int, source_position: Vector2 = Vector2.ZERO) -> void:
	if amount <= 0:
		return
	current_hp = maxi(current_hp - amount, 0)
	EventBus.player_damaged.emit(amount, current_hp, max_hp, source_position)


## Restores player health up to max_hp.
func heal_player(amount: int) -> void:
	if amount <= 0:
		return
	current_hp = mini(current_hp + amount, max_hp)


## Marks the player as in combat for `combat_regen_delay` seconds (pausing passive regen).
func notify_combat_activity(duration_override: float = -1.0) -> void:
	var delay: float = duration_override if duration_override > 0.0 else combat_regen_delay
	_combat_timer = maxf(_combat_timer, delay)


## Returns true while the player is considered in combat.
func is_in_combat() -> bool:
	return _combat_timer > 0.0


## Adds special-skill energy up to `max_energy` and notifies the HUD.
func add_energy(amount: float) -> void:
	if amount <= 0.0:
		return
	var next_val: float = minf(energy + amount, max_energy)
	if not is_equal_approx(next_val, energy):
		energy = next_val
		EventBus.player_energy_changed.emit(energy, max_energy)


## Consumes `amount` energy if available; returns true on success.
func consume_energy(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if energy < amount:
		return false
	energy = maxf(energy - amount, 0.0)
	EventBus.player_energy_changed.emit(energy, max_energy)
	return true


## Refills energy to `max_energy` immediately (used by checkpoints and debug panel).
func refill_energy() -> void:
	energy = max_energy
	EventBus.player_energy_changed.emit(energy, max_energy)


## Awards hit energy gain and pauses out-of-combat passive regeneration.
func register_enemy_hit(bonus_energy: float = -1.0) -> void:
	notify_combat_activity()
	var gain: float = bonus_energy if bonus_energy >= 0.0 else hit_energy_gain
	if gain > 0.0:
		add_energy(gain)


## Unlocks a special skill, sets its flag, emits EventBus.skill_unlocked, and saves via SaveManager.
func unlock_skill(skill_id: StringName, auto_save: bool = true) -> bool:
	var id_str: String = String(skill_id).strip_edges()
	if id_str.is_empty():
		return false
	var newly_unlocked: bool = false
	if not unlocked_skills.has(id_str):
		unlocked_skills.append(id_str)
		newly_unlocked = true
	set_flag(skill_id, true)
	if newly_unlocked:
		EventBus.skill_unlocked.emit(skill_id)
		if auto_save and SaveManager != null:
			SaveManager.save_game(SaveManager.active_slot)
	return newly_unlocked


## Returns true if `skill_id` (or its optional `unlock_flag`) is unlocked in GameState.
func has_skill(skill_id: StringName, unlock_flag: String = "") -> bool:
	var id_str: String = String(skill_id)
	if not id_str.is_empty() and unlocked_skills.has(id_str):
		return true
	if not unlock_flag.is_empty():
		if get_flag(StringName(unlock_flag)):
			return true
		if has_ability(StringName(unlock_flag)):
			return true
	return false


## Unlocks multiple skills at once and persists once via SaveManager.
func unlock_skills_batch(skill_ids: Array[StringName], auto_save: bool = true) -> void:
	var changed: bool = false
	for sid: StringName in skill_ids:
		if unlock_skill(sid, false):
			changed = true
	if changed and auto_save and SaveManager != null:
		SaveManager.save_game(SaveManager.active_slot)


func _on_player_damaged_combat(_amount: int, _hp: int, _max_hp: int, _src: Vector2) -> void:
	notify_combat_activity()


## Serializes GameState into a JSON-compatible Dictionary.
func to_dict() -> Dictionary:
	return {
		"abilities": abilities.duplicate(true),
		"unlocked_skills": unlocked_skills.duplicate(),
		"ember_shards": ember_shards,
		"moss_orbs": moss_orbs,
		"death_count": death_count,
		"purchased_upgrades": purchased_upgrades.duplicate(),
		"unlocked_charms": unlocked_charms.duplicate(),
		"equipped_charms": equipped_charms.duplicate(),
		"challenge_mode_unlocked": challenge_mode_unlocked,
		"challenge_mode_active": challenge_mode_active,
		"collected_items": collected_items.duplicate(),
		"max_hp": max_hp,
		"current_hp": current_hp,
		"max_energy": max_energy,
		"energy": energy,
		"current_room": current_room,
		"current_spawn_id": String(current_spawn_id),
		"checkpoint": {
			"room": checkpoint_room,
			"spawn_id": String(checkpoint_spawn_id),
		},
		"flags": flags.duplicate(true),
		"visited_rooms": visited_rooms.duplicate(true),
		"play_time_seconds": play_time_seconds,
	}


## Populates GameState from a Dictionary loaded by SaveManager.
## Safely handles missing keys to remain forward-compatible with older saves.
func from_dict(data: Dictionary) -> void:
	reset_new_game()

	var loaded_abilities: Variant = data.get("abilities", {})
	if loaded_abilities is Dictionary:
		for key: Variant in abilities.keys():
			abilities[key] = bool((loaded_abilities as Dictionary).get(key, false))

	var loaded_skills: Variant = data.get("unlocked_skills", [])
	if loaded_skills is Array:
		for entry: Variant in (loaded_skills as Array):
			var sid: String = String(entry)
			if not sid.is_empty() and not unlocked_skills.has(sid):
				unlocked_skills.append(sid)

	ember_shards = clampi(int(data.get("ember_shards", 0)), 0, MAX_EMBER_SHARDS)
	moss_orbs = maxi(int(data.get("moss_orbs", 0)), 0)
	death_count = maxi(int(data.get("death_count", 0)), 0)

	var loaded_upgrades: Variant = data.get("purchased_upgrades", [])
	if loaded_upgrades is Array:
		for upg: Variant in (loaded_upgrades as Array):
			var upg_str: String = String(upg).strip_edges()
			if not upg_str.is_empty() and not purchased_upgrades.has(upg_str):
				purchased_upgrades.append(upg_str)

	EventBus.moss_orbs_changed.emit(moss_orbs)

	var loaded_items: Variant = data.get("collected_items", [])
	if loaded_items is Array:
		for item: Variant in (loaded_items as Array):
			var item_str: String = String(item)
			if not item_str.is_empty() and not collected_items.has(item_str):
				collected_items.append(item_str)

	var loaded_charms: Variant = data.get("unlocked_charms", [])
	if loaded_charms is Array:
		for c: Variant in (loaded_charms as Array):
			var c_str: String = String(c)
			if not c_str.is_empty() and not unlocked_charms.has(c_str):
				unlocked_charms.append(c_str)

	var loaded_eq_charms: Variant = data.get("equipped_charms", [])
	if loaded_eq_charms is Array:
		for c: Variant in (loaded_eq_charms as Array):
			var c_str: String = String(c)
			if unlocked_charms.has(c_str) and not equipped_charms.has(c_str) and equipped_charms.size() < MAX_EQUIPPED_CHARMS:
				equipped_charms.append(c_str)

	challenge_mode_unlocked = bool(data.get("challenge_mode_unlocked", false))
	challenge_mode_active = bool(data.get("challenge_mode_active", false))

	max_hp = maxi(int(data.get("max_hp", DEFAULT_MAX_HP)), 1)
	current_hp = clampi(int(data.get("current_hp", max_hp)), 1, max_hp)
	current_hp_exact = clampf(float(data.get("current_hp_exact", float(current_hp))), 0.5, float(max_hp))
	max_energy = maxf(float(data.get("max_energy", DEFAULT_MAX_ENERGY)), 1.0)
	energy = clampf(float(data.get("energy", DEFAULT_STARTING_ENERGY)), 0.0, max_energy)
	EventBus.player_energy_changed.emit(energy, max_energy)
	current_room = String(data.get("current_room", DEFAULT_ROOM_PATH))
	current_spawn_id = StringName(String(data.get("current_spawn_id", String(DEFAULT_SPAWN_ID))))

	var loaded_checkpoint: Variant = data.get("checkpoint", {})
	if loaded_checkpoint is Dictionary:
		var cp_dict: Dictionary = loaded_checkpoint as Dictionary
		checkpoint_room = String(cp_dict.get("room", DEFAULT_ROOM_PATH))
		checkpoint_spawn_id = StringName(String(cp_dict.get("spawn_id", String(DEFAULT_SPAWN_ID))))

	var loaded_flags: Variant = data.get("flags", {})
	if loaded_flags is Dictionary:
		for flag_key: Variant in (loaded_flags as Dictionary).keys():
			flags[String(flag_key)] = bool((loaded_flags as Dictionary)[flag_key])

	var loaded_visited: Variant = data.get("visited_rooms", {})
	if loaded_visited is Dictionary:
		for room_key: Variant in (loaded_visited as Dictionary).keys():
			var raw_entry: Variant = (loaded_visited as Dictionary)[room_key]
			if raw_entry is Dictionary:
				visited_rooms[String(room_key)] = (raw_entry as Dictionary).duplicate(true)

	play_time_seconds = maxf(float(data.get("play_time_seconds", 0.0)), 0.0)


func unlock_charm(charm_id: StringName) -> void:
	var key: String = String(charm_id)
	if not unlocked_charms.has(key):
		unlocked_charms.append(key)
		EventBus.charm_unlocked.emit(charm_id)


func has_charm(charm_id: StringName) -> bool:
	return unlocked_charms.has(String(charm_id))


func is_charm_equipped(charm_id: StringName) -> bool:
	return equipped_charms.has(String(charm_id))


func equip_charm(charm_id: StringName) -> bool:
	var key: String = String(charm_id)
	if not unlocked_charms.has(key):
		return false
	if equipped_charms.has(key):
		return true
	if equipped_charms.size() >= MAX_EQUIPPED_CHARMS:
		return false
	equipped_charms.append(key)
	_apply_charm_stat_bonuses()
	EventBus.equipped_charms_changed.emit(equipped_charms.duplicate())
	return true


func unequip_charm(charm_id: StringName) -> bool:
	var key: String = String(charm_id)
	if not equipped_charms.has(key):
		return false
	equipped_charms.erase(key)
	_apply_charm_stat_bonuses()
	EventBus.equipped_charms_changed.emit(equipped_charms.duplicate())
	return true


func toggle_charm(charm_id: StringName) -> bool:
	if is_charm_equipped(charm_id):
		return unequip_charm(charm_id)
	return equip_charm(charm_id)


func _apply_charm_stat_bonuses() -> void:
	var bonus_hp: int = 1 if is_charm_equipped(CHARM_IRON_SHELL) else 0
	var upgrade_hp: int = 1 if purchased_upgrades.has(String(UPGRADE_MOSS_VEIN)) else 0
	var target_max: int = DEFAULT_MAX_HP + ember_shards + upgrade_hp + bonus_hp
	if max_hp != target_max:
		max_hp = target_max
		current_hp = mini(current_hp, max_hp)
		EventBus.player_health_changed.emit(current_hp, max_hp)


func is_item_collected(item_id: String) -> bool:
	return has_collected_item(StringName(item_id))


func mark_item_collected(item_id: String) -> void:
	var id_str: String = item_id.strip_edges()
	if not id_str.is_empty() and not collected_items.has(id_str):
		collected_items.append(id_str)
