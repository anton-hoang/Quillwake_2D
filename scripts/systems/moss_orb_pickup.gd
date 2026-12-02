class_name MossOrbPickup
extends Area2D
## Small energy/vitality orb dropped by defeated enemies.

@export var energy_amount: float = 20.0
@export var heal_amount: int = 0
@export var bob_amplitude: float = 2.5
@export var bob_speed: float = 4.0

var _base_y: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player
	_base_y = position.y
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time += delta * bob_speed
	position.y = _base_y + sin(_time) * bob_amplitude


func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		var player: Player = body as Player
		if energy_amount > 0.0:
			player.add_energy(energy_amount)
		if heal_amount > 0:
			player.heal(heal_amount)
		queue_free()
