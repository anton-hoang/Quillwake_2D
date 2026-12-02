class_name ContactHitbox
extends Area2D
## Lightweight enemy contact-damage hitbox on physics layer 5 (`enemy_hitbox`).

## Health masks dealt to the player on contact.
@export_range(1, 5, 1) var damage: int = 1


func _ready() -> void:
	collision_layer = 16 # Layer 5: enemy_hitbox
	collision_mask = 0
