class_name HazardZone
extends Area2D
## Environmental hazard trigger (spikes, thorns, acid) on physics layer 6 (`hazard`).

## Health masks removed when the player contacts this hazard.
@export_range(1, 5, 1) var damage: int = 1
## If true, touching this hazard (e.g. bottomless pit spikes) immediately kills and respawns the player.
@export var lethal_pit: bool = false


func _ready() -> void:
	collision_layer = 32 # Layer 6: hazard
	collision_mask = 0
