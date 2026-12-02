class_name BreakableFloor
extends StaticBody2D
## Cracked floor slab in group `"breakable_floor"` destroyed by plunge attacks (Skyfall Talon).
##
## Sets a persistent GameState flag (`floor_id`) and saves via SaveManager so the revealed area
## stays open across room reloads and save/load cycles.

signal floor_broken(floor_id: StringName)

## Unique persistent flag stored in GameState so this floor remains broken after save/load.
@export var floor_id: StringName = &"breakable_floor_default"
## Automatically persist broken state through SaveManager when shattered.
@export var auto_save_on_break: bool = true
## Optional shatter sound override (procedural crack/shatter used if unset).
@export var shatter_sfx: AudioStream = null

const SKYFALL_FRAMES: SpriteFrames = preload("res://resources/SkyfallTalonSpriteFrames.tres")

static var _cached_shatter_sfx: AudioStreamWAV = null

var _is_broken: bool = false
var _chunks: Array[Dictionary] = []

@onready var _visual_root: Node2D = $VisualRoot
@onready var _collision: CollisionShape2D = $CollisionShape2D
@onready var _debris: GPUParticles2D = $DebrisParticles
@onready var _sfx_player: AudioStreamPlayer2D = $SfxPlayer


func _ready() -> void:
	if not is_in_group(&"breakable_floor"):
		add_to_group(&"breakable_floor")

	# Stay broken across room reloads and save/load.
	if not String(floor_id).is_empty() and GameState.get_flag(floor_id):
		queue_free()
		return

	if _debris != null:
		_debris.emitting = false


## Shatters the cracked floor, emits debris particles, reveals the space below, and persists state.
func break_floor() -> void:
	if _is_broken:
		return
	_is_broken = true

	if not String(floor_id).is_empty():
		GameState.set_flag(floor_id, true)
		if auto_save_on_break and SaveManager != null:
			SaveManager.save_game(SaveManager.active_slot)

	floor_broken.emit(floor_id)

	# Immediately disable solid collision so a plunging player drops straight through.
	collision_layer = 0
	if _collision != null:
		_collision.set_deferred(&"disabled", true)
	if _visual_root != null:
		_visual_root.visible = false
	if _debris != null:
		_debris.emitting = true
	_spawn_debris_chunks()

	if _sfx_player != null:
		_sfx_player.stream = shatter_sfx if shatter_sfx != null else _get_shatter_sfx()
		_sfx_player.play()

	get_tree().create_timer(0.85).timeout.connect(queue_free)


func _physics_process(delta: float) -> void:
	if _chunks.is_empty():
		return
	for entry: Dictionary in _chunks:
		var sp: Sprite2D = entry["sprite"] as Sprite2D
		if not is_instance_valid(sp):
			continue
		var vel: Vector2 = entry["vel"] as Vector2
		vel.y += 380.0 * delta
		entry["vel"] = vel
		sp.position += vel * delta
		sp.rotation += float(entry["spin"]) * delta


func _spawn_debris_chunks() -> void:
	var offsets: Array[Vector2] = [
		Vector2(-15.0, 6.0),
		Vector2(-5.0, 9.0),
		Vector2(6.0, 7.0),
		Vector2(16.0, 8.0),
	]
	var vels: Array[Vector2] = [
		Vector2(-52.0, -58.0),
		Vector2(-24.0, -25.0),
		Vector2(26.0, -32.0),
		Vector2(56.0, -54.0),
	]
	var spins: Array[float] = [-6.5, -3.5, 4.0, 7.0]
	for i: int in range(4):
		var sp: Sprite2D = Sprite2D.new()
		sp.texture = SKYFALL_FRAMES.get_frame_texture(&"debris_chunks", i)
		sp.position = offsets[i]
		sp.z_index = 6
		add_child(sp)
		_chunks.append({ "sprite": sp, "vel": vels[i], "spin": spins[i] })
		var tween: Tween = create_tween()
		tween.tween_interval(0.45)
		tween.tween_property(sp, "modulate:a", 0.0, 0.35)


static func _get_shatter_sfx() -> AudioStreamWAV:
	if _cached_shatter_sfx == null:
		var mix_rate: int = 22050
		var dur: float = 0.26
		var count: int = int(dur * float(mix_rate))
		var data: PackedByteArray = PackedByteArray()
		data.resize(count * 2)
		for i: int in range(count):
			var t: float = float(i) / float(mix_rate)
			var env: float = pow(1.0 - t / dur, 1.8)
			var impact: float = sin(t * TAU * 85.0) * 0.55
			var crunch: float = sin(t * 3191.0) * cos(t * 5471.0) * 0.45
			var val: float = clampf((impact + crunch) * env * 0.55, -1.0, 1.0)
			var s16: int = int(roundf(val * 32767.0))
			data[i * 2] = s16 & 0xFF
			data[i * 2 + 1] = (s16 >> 8) & 0xFF
		var wav: AudioStreamWAV = AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = mix_rate
		wav.stereo = false
		wav.data = data
		_cached_shatter_sfx = wav
	return _cached_shatter_sfx
