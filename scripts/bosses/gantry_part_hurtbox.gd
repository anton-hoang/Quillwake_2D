class_name GantryPartHurtbox
extends Area2D
## Part-specific hurtbox for The Gantry Warden (body armor vs. exposed amber Core).

@export var part_name: StringName = &"body"
@export var is_core: bool = false
@export var warden_path: NodePath = NodePath("")

var _warden: Node = null


func _ready() -> void:
	collision_layer = 4 # Layer 3: enemy
	collision_mask = 8  # Layer 4: player_hitbox
	if not warden_path.is_empty():
		_warden = get_node_or_null(warden_path)
	if _warden == null:
		var p: Node = get_parent()
		while p != null:
			if p.has_method(&"take_part_damage"):
				_warden = p
				break
			p = p.get_parent()


func take_damage(amount: int, knockback: Vector2 = Vector2.ZERO, source_position: Vector2 = Vector2.ZERO) -> void:
	if _warden != null and is_instance_valid(_warden) and _warden.has_method(&"take_part_damage"):
		_warden.call(&"take_part_damage", part_name, is_core, amount, knockback, source_position, global_position)


func apply_root_or_stagger(effect_id: StringName, root_duration: float, stagger_duration: float = 0.4) -> bool:
	if _warden != null and is_instance_valid(_warden) and _warden.has_method(&"apply_root_or_stagger"):
		return bool(_warden.call(&"apply_root_or_stagger", effect_id, root_duration, stagger_duration))
	return false
