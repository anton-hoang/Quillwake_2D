class_name BaseBoss
extends "res://scripts/enemies/BaseEnemy.gd"
## Shared base class for Mosswake boss encounters.
##
## Standardizes boss identity, encounter lifecycle (`start_encounter`,
## `reset_boss`), phase tracking, and `boss_immune` Root/stagger handling.

@export_group("Boss Identity")
@export var boss_id: StringName = &"boss"
@export var boss_display_name: String = "BOSS"
@export var boss_flag: StringName = &"boss_defeated"

var encounter_active: bool = false
var current_phase: int = 1


func _on_enemy_ready() -> void:
	uses_gravity = false
	knockback_resistance = 1.0
	boss_immune = true
	_on_boss_ready()


## Virtual hook for boss subclasses.
func _on_boss_ready() -> void:
	pass


## Starts the boss encounter (called by BossArena when the player enters).
func start_encounter() -> void:
	if encounter_active or current_state == State.DEAD:
		return
	encounter_active = true
	current_phase = 1


## Resets the boss to its pre-encounter state (e.g., on player death).
func reset_boss() -> void:
	encounter_active = false
	current_phase = 1
	health = max_health
	current_state = State.IDLE if "IDLE" in State else State.PATROL
	health_changed.emit(health, max_health)
