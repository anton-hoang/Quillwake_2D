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
	_status_label.text = "EN %d/%d | %s\nSKILLS %d UNLOCKED" % [
		int(roundf(GameState.energy)),
		int(roundf(GameState.max_energy)),
		combat_text,
		GameState.unlocked_skills.size(),
	]
