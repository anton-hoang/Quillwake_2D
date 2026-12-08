class_name CharmPickup
extends Area2D
## Collectible Charm placed in secret rooms. Unlocks a passive Charm in GameState.

@export var charm_id: StringName = &"long_blade"
@export var pickup_id: String = ""
@export var display_name: String = "Longblade Charm"
@export var description: String = "Increases melee slash reach by 35%."

var _collected: bool = false
var _bob_time: float = 0.0
var _base_y: float = 0.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	if _visual != null:
		_base_y = _visual.position.y

	var effective_id: String = pickup_id if not pickup_id.is_empty() else "charm_" + String(charm_id)
	if GameState.is_item_collected(effective_id) or GameState.has_charm(charm_id):
		queue_free()
		return

	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if _collected or _visual == null:
		return
	_bob_time += delta * 2.6
	_visual.position.y = _base_y + sin(_bob_time) * 4.0


func _on_body_entered(body: Node2D) -> void:
	if _collected or not (body is Player):
		return
	_collected = true
	var effective_id: String = pickup_id if not pickup_id.is_empty() else "charm_" + String(charm_id)
	GameState.mark_item_collected(effective_id)
	GameState.unlock_charm(charm_id)
	EventBus.item_collected.emit(charm_id, &"charm", 1)
	if Juice != null:
		Juice.camera_shake(2.5, 0.14)
	queue_free()
