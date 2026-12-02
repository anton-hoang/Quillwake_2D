class_name SkillMossBloom
extends Node2D
## Special Skill 2 ("Moss Bloom"): channels moss energy to restore player health masks.

@export_range(1, 5, 1) var heal_amount: int = 1
@export var flash_color: Color = Color(0.45, 0.96, 0.72, 1.0)
@export_range(0.0, 0.5, 0.02) var flash_alpha: float = 0.14
@export_range(0.05, 0.6, 0.02) var flash_duration: float = 0.16

var _caster: Node2D = null

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _light: PointLight2D = $PointLight2D


func _ready() -> void:
	if _sprite != null:
		_sprite.play(&"spore_burst")
		_sprite.animation_finished.connect(queue_free)
	if _light != null:
		var tween: Tween = create_tween()
		tween.tween_property(_light, "energy", 0.0, 0.36)


func setup_skill(caster: Node2D, _facing_dir: int, _skill_data: SkillData) -> void:
	_caster = caster
	if _caster != null:
		global_position = (_caster.global_position + Vector2(0.0, -10.0)).round()
		if _caster.has_method("heal"):
			_caster.call("heal", heal_amount)
	Juice.flash_screen(flash_color, flash_alpha, flash_duration)


func _process(_delta: float) -> void:
	if _caster != null and is_instance_valid(_caster):
		global_position = (_caster.global_position + Vector2(0.0, -10.0)).round()
