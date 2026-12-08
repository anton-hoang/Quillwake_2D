extends Node
## Global signal bus for decoupled communication across gameplay, UI, and rooms.
##
## Registered as the `EventBus` autoload singleton. Emit signals directly using
## Godot 4 typed signal emission (e.g., `EventBus.room_entered.emit(path, id)`).

## Emitted when the player takes damage from an enemy, hazard, or boss.
@warning_ignore("unused_signal")
signal player_damaged(amount: int, current_hp: int, max_hp: int, source_position: Vector2)

## Emitted whenever the player's current/max health masks update (spawn, heal, damage).
@warning_ignore("unused_signal")
signal player_health_changed(current_hp: int, max_hp: int)

## Emitted whenever the player's special-skill energy updates.
@warning_ignore("unused_signal")
signal player_energy_changed(current_energy: float, max_energy: float)

## Emitted when a boss encounter begins (used by HUD health bars, music, and doors).
@warning_ignore("unused_signal")
signal boss_started(boss_id: StringName, boss_name: String, max_hp: int)

## Emitted to configure phase tick mark ratios (e.g., [0.65, 0.30]) on the boss HP bar.
@warning_ignore("unused_signal")
signal boss_phase_ticks_changed(boss_id: StringName, tick_ratios: Array[float])

## Emitted when a boss enters or exits its stagger weak-point window.
@warning_ignore("unused_signal")
signal boss_stagger_changed(boss_id: StringName, is_staggered: bool, duration: float)

## Emitted whenever an active boss's health changes.
@warning_ignore("unused_signal")
signal boss_health_changed(boss_id: StringName, current_hp: int, max_hp: int)

## Emitted when a boss is defeated.
@warning_ignore("unused_signal")
signal boss_defeated(boss_id: StringName)

## Emitted when the player picks up an item (e.g., ember shard, key, relic).
@warning_ignore("unused_signal")
signal item_collected(item_id: StringName, item_type: StringName, amount: int)

## Emitted after a room finishes loading and the player is positioned at a spawn point.
@warning_ignore("unused_signal")
signal room_entered(room_path: String, spawn_point_id: StringName)

## Emitted the first time a room is visited (consumed by future minimap UI).
@warning_ignore("unused_signal")
signal room_discovered(room_id: String, room_data: Dictionary)

## Emitted when a movement or combat ability is unlocked in GameState.
@warning_ignore("unused_signal")
signal ability_unlocked(ability_name: StringName)

## Emitted when the player activates or rests at a checkpoint.
@warning_ignore("unused_signal")
signal checkpoint_activated(room_path: String, spawn_point_id: StringName)

## Emitted when a world progression flag is updated.
@warning_ignore("unused_signal")
signal flag_changed(flag_name: StringName, value: bool)

## Emitted after SaveManager finishes writing a save slot.
@warning_ignore("unused_signal")
signal save_completed(slot: int, success: bool)

## Emitted after SaveManager finishes loading a save slot.
@warning_ignore("unused_signal")
signal load_completed(slot: int, success: bool)

## Emitted when the game is paused or resumed via PauseMenu.
@warning_ignore("unused_signal")
signal game_paused_changed(is_paused: bool)

## Emitted when the player chooses Save & Quit to return to the Main Menu.
@warning_ignore("unused_signal")
signal return_to_main_menu_requested()

## Emitted when a special skill is unlocked in GameState.
@warning_ignore("unused_signal")
signal skill_unlocked(skill_id: StringName)

## Emitted whenever the player casts a special skill from a slot.
@warning_ignore("unused_signal")
signal skill_cast(skill_id: StringName, slot_index: int)

## Emitted whenever a skill cast attempt fails (locked, energy, cooldown, state).
@warning_ignore("unused_signal")
signal skill_failed(skill_id: StringName, reason: StringName)

## Emitted when a skill slot's cooldown remaining time updates.
@warning_ignore("unused_signal")
signal skill_cooldown_changed(slot_index: int, skill_id: StringName, remaining: float, duration: float)

## Emitted when the player's equipped skill slots are bound or updated for HUD display.
@warning_ignore("unused_signal")
signal skill_slots_changed(slots: Array)

## Emitted whenever the player's collected Moss Orbs currency changes.
@warning_ignore("unused_signal")
signal moss_orbs_changed(current_orbs: int)

## Emitted when a permanent shop upgrade is purchased.
@warning_ignore("unused_signal")
signal upgrade_purchased(upgrade_id: StringName)

## Emitted when a DialogueBox conversation opens or closes.
@warning_ignore("unused_signal")
signal dialogue_active_changed(is_active: bool)

## Emitted when a Charm is unlocked.
@warning_ignore("unused_signal")
signal charm_unlocked(charm_id: StringName)

## Emitted when the player's equipped Charms change.
@warning_ignore("unused_signal")
signal equipped_charms_changed(equipped: Array)
signal dialogue_started()

@warning_ignore("unused_signal")
signal dialogue_finished()
