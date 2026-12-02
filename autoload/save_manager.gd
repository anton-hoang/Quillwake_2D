extends Node
## Multi-slot JSON save/load system for Mosswake.
##
## Registered as the `SaveManager` autoload singleton. Persists all 3 save slots
## inside a single `user://save.json` file using atomic temp-file replacement so
## unexpected crashes cannot leave a half-written save file behind.

const SAVE_FILE_PATH: String = "user://save.json"
const TEMP_FILE_PATH: String = "user://save.json.tmp"
const SLOT_COUNT: int = 3
const SCHEMA_VERSION: int = 1

## Currently active 1-based save slot (1..SLOT_COUNT).
var active_slot: int = 1


## Returns true if the given 1-based slot index is within 1..SLOT_COUNT.
func is_valid_slot(slot: int) -> bool:
	return slot >= 1 and slot <= SLOT_COUNT


## Saves the current GameState into the specified 1-based slot (1..3).
func save_game(slot: int = active_slot) -> bool:
	if not is_valid_slot(slot):
		push_error("SaveManager: Invalid save slot %d (expected 1..%d)." % [slot, SLOT_COUNT])
		EventBus.save_completed.emit(slot, false)
		return false

	active_slot = slot
	var root_data: Dictionary = _read_save_container()
	var slots_dict: Dictionary = root_data["slots"] as Dictionary

	slots_dict[String.num_int64(slot)] = {
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"state": GameState.to_dict(),
	}

	var ok: bool = _write_save_container(root_data)
	EventBus.save_completed.emit(slot, ok)
	return ok


## Loads GameState from the specified 1-based slot (1..3).
## Does not automatically change rooms; call `RoomManager.load_from_game_state()` afterward.
func load_game(slot: int) -> bool:
	if not is_valid_slot(slot):
		push_error("SaveManager: Invalid load slot %d (expected 1..%d)." % [slot, SLOT_COUNT])
		EventBus.load_completed.emit(slot, false)
		return false

	var root_data: Dictionary = _read_save_container()
	var slots_dict: Dictionary = root_data["slots"] as Dictionary
	var slot_key: String = String.num_int64(slot)
	var slot_entry: Variant = slots_dict.get(slot_key, null)

	if not (slot_entry is Dictionary):
		push_warning("SaveManager: Slot %d is empty." % slot)
		EventBus.load_completed.emit(slot, false)
		return false

	var state_data: Variant = (slot_entry as Dictionary).get("state", null)
	if not (state_data is Dictionary):
		push_error("SaveManager: Slot %d is missing valid state data." % slot)
		EventBus.load_completed.emit(slot, false)
		return false

	GameState.from_dict(state_data as Dictionary)
	active_slot = slot
	EventBus.load_completed.emit(slot, true)
	return true


## Erases data stored in the given 1-based save slot while keeping other slots intact.
func delete_slot(slot: int) -> bool:
	if not is_valid_slot(slot):
		push_error("SaveManager: Invalid delete slot %d (expected 1..%d)." % [slot, SLOT_COUNT])
		return false

	var root_data: Dictionary = _read_save_container()
	var slots_dict: Dictionary = root_data["slots"] as Dictionary
	slots_dict[String.num_int64(slot)] = null
	return _write_save_container(root_data)


## Returns true if the given 1-based slot contains saved data.
func has_save(slot: int) -> bool:
	if not is_valid_slot(slot):
		return false
	var root_data: Dictionary = _read_save_container()
	var slots_dict: Dictionary = root_data["slots"] as Dictionary
	return slots_dict.get(String.num_int64(slot), null) is Dictionary


## Returns display metadata for a single slot (for title/save-select UI).
func get_slot_summary(slot: int) -> Dictionary:
	if not is_valid_slot(slot):
		return {"slot": slot, "exists": false}

	var root_data: Dictionary = _read_save_container()
	var slots_dict: Dictionary = root_data["slots"] as Dictionary
	var entry: Variant = slots_dict.get(String.num_int64(slot), null)
	if not (entry is Dictionary):
		return {"slot": slot, "exists": false}

	var entry_dict: Dictionary = entry as Dictionary
	var state_dict: Dictionary = entry_dict.get("state", {}) as Dictionary
	return {
		"slot": slot,
		"exists": true,
		"saved_at": String(entry_dict.get("saved_at", "")),
		"current_room": String(state_dict.get("current_room", GameState.DEFAULT_ROOM_PATH)),
		"ember_shards": int(state_dict.get("ember_shards", 0)),
		"max_ember_shards": GameState.MAX_EMBER_SHARDS,
		"abilities": (state_dict.get("abilities", {}) as Dictionary).duplicate(true),
		"play_time_seconds": float(state_dict.get("play_time_seconds", 0.0)),
	}


## Returns display summaries for all 3 save slots in order (1..SLOT_COUNT).
func get_all_slot_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for slot: int in range(1, SLOT_COUNT + 1):
		summaries.append(get_slot_summary(slot))
	return summaries


## Creates an empty default save container structure for all slots.
func _create_empty_container() -> Dictionary:
	var slots: Dictionary = {}
	for slot: int in range(1, SLOT_COUNT + 1):
		slots[String.num_int64(slot)] = null
	return {
		"schema_version": SCHEMA_VERSION,
		"slots": slots,
	}


## Reads and validates the root save container from disk, falling back to empty if absent.
func _read_save_container() -> Dictionary:
	var fallback: Dictionary = _create_empty_container()
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return fallback

	var file: FileAccess = FileAccess.open(SAVE_FILE_PATH, FileAccess.READ)
	if file == null:
		push_error("SaveManager: Failed to open '%s' for reading (error %d)." % [
			SAVE_FILE_PATH,
			FileAccess.get_open_error(),
		])
		return fallback

	var raw_text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		push_error("SaveManager: JSON parse error in '%s' at line %d: %s" % [
			SAVE_FILE_PATH,
			json.get_error_line(),
			json.get_error_message(),
		])
		return fallback

	if not (json.data is Dictionary):
		push_error("SaveManager: Root JSON value in '%s' is not a Dictionary." % SAVE_FILE_PATH)
		return fallback

	var parsed: Dictionary = json.data as Dictionary
	var loaded_slots: Variant = parsed.get("slots", {})
	if loaded_slots is Dictionary:
		var fallback_slots: Dictionary = fallback["slots"] as Dictionary
		for slot: int in range(1, SLOT_COUNT + 1):
			var key: String = String.num_int64(slot)
			if (loaded_slots as Dictionary).has(key):
				fallback_slots[key] = (loaded_slots as Dictionary)[key]

	return fallback


## Writes the root save container atomically to `user://save.json`.
func _write_save_container(root_data: Dictionary) -> bool:
	var json_text: String = JSON.stringify(root_data, "\t")

	var temp_file: FileAccess = FileAccess.open(TEMP_FILE_PATH, FileAccess.WRITE)
	if temp_file == null:
		push_error("SaveManager: Failed to open '%s' for writing (error %d)." % [
			TEMP_FILE_PATH,
			FileAccess.get_open_error(),
		])
		return false

	temp_file.store_string(json_text)
	temp_file.flush()
	temp_file.close()

	var abs_temp: String = ProjectSettings.globalize_path(TEMP_FILE_PATH)
	var abs_target: String = ProjectSettings.globalize_path(SAVE_FILE_PATH)
	var rename_err: Error = DirAccess.rename_absolute(abs_temp, abs_target)
	if rename_err != OK and FileAccess.file_exists(SAVE_FILE_PATH):
		# On Windows, renaming onto an existing file can fail unless removed first.
		DirAccess.remove_absolute(abs_target)
		rename_err = DirAccess.rename_absolute(abs_temp, abs_target)
	if rename_err != OK:
		push_error("SaveManager: Failed to replace '%s' with temp save (error %d)." % [
			SAVE_FILE_PATH,
			rename_err,
		])
		return false

	return true
