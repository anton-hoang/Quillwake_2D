class_name EmberShardPickup
extends Area2D
## Persistent Ember Shard collectible (0/4) dropped by bosses or hidden in ruins.

## Unique pickup ID stored in GameState so collected shards do not respawn.
@export var pickup_id: StringName = &"ember_shard_01"
@export var bob_amplitude: float = 3.5
@export var bob_speed: float = 3.2

var _base_y: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player
	if GameState.has_collected_item(pickup_id):
		queue_free()
		return
	_base_y = position.y
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time += delta * bob_speed
	position.y = _base_y + sin(_time) * bob_amplitude


func _on_body_entered(body: Node2D) -> void:
	if not (body is Player):
		return
	if GameState.collect_ember_shard(pickup_id):
		(body as Player).heal((body as Player).stats.max_health)
		queue_free()
