class_name DropEntry
extends Resource
## Single weighted entry in an enemy's drop table.

## Pickup scene to instantiate when this drop rolls successfully.
@export var pickup_scene: PackedScene
## Probability (0.0..1.0) that this entry drops upon enemy death.
@export_range(0.0, 1.0, 0.05) var drop_chance: float = 0.5
## Minimum number of instances spawned when triggered.
@export_range(1, 10, 1) var min_count: int = 1
## Maximum number of instances spawned when triggered.
@export_range(1, 10, 1) var max_count: int = 1
