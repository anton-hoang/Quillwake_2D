class_name WallDecal
extends Sprite2D
## Pixel-art wall decal Sprite2D (moss patches, stone cracks, and thin roots).
##
## Picks a random decal from `wall_decals_sheet.png` (or a specific `decal_variant`)
## and applies optional random horizontal/vertical flip and strict 90-degree step
## rotations only so pixel edges remain razor-sharp.

const DECAL_REGIONS: Array[Rect2] = [
	Rect2(0.0, 0.0, 32.0, 32.0),   # 0: Moss Patch A
	Rect2(32.0, 0.0, 32.0, 32.0),  # 1: Moss Patch B
	Rect2(64.0, 0.0, 32.0, 32.0),  # 2: Stone Crack A
	Rect2(96.0, 0.0, 32.0, 32.0),  # 3: Stone Crack B
	Rect2(0.0, 32.0, 32.0, 32.0),  # 4: Thin Roots A
	Rect2(32.0, 32.0, 32.0, 32.0), # 5: Thin Roots B
]

## Specific decal index (0..5), or -1 to choose randomly at runtime.
@export_range(-1, 5, 1) var decal_variant: int = -1
## Allows random horizontal and vertical flip per instance.
@export var allow_random_flip: bool = true
## Allows random rotation in exact 90-degree increments (0, 90, 180, 270) only.
@export var allow_90_deg_rotation: bool = true


func _ready() -> void:
	region_enabled = true
	var idx: int = decal_variant if (decal_variant >= 0 and decal_variant < DECAL_REGIONS.size()) else randi() % DECAL_REGIONS.size()
	region_rect = DECAL_REGIONS[idx]

	if allow_random_flip:
		flip_h = randf() < 0.5
		flip_v = randf() < 0.5

	if allow_90_deg_rotation:
		var steps: int = randi() % 4
		rotation = deg_to_rad(float(steps) * 90.0)
