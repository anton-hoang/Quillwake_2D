class_name MossOrbPickup
extends Area2D
## Small energy/vitality & currency orb dropped by defeated enemies or hidden in ruins.

@export var energy_amount: float = 20.0
@export var heal_amount: int = 0
@export var orb_amount: int = 1
@export var bob_amplitude: float = 2.5
@export var bob_speed: float = 4.0
@export var pickup_sfx: AudioStream = null

const DEFAULT_ORB_SFX_PATH: String = "res://assets/audio/sfx/sfx_pickup.wav"

var _base_y: float = 0.0
var _time: float = 0.0
var _collected: bool = false


func _ready() -> void:
	collision_layer = 64 # Layer 7: interactable
	collision_mask = 2   # Layer 2: player
	_base_y = position.y
	if pickup_sfx == null and ResourceLoader.exists(DEFAULT_ORB_SFX_PATH):
		pickup_sfx = load(DEFAULT_ORB_SFX_PATH) as AudioStream
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if not _collected and GameState.is_charm_equipped(GameState.CHARM_ORB_MAGNET):
		var player: Node2D = get_tree().get_first_node_in_group(RoomManager.PLAYER_GROUP) as Node2D
		if player != null and is_instance_valid(player):
			var dist: float = global_position.distance_to(player.global_position)
			if dist <= 280.0 and dist > 4.0:
				global_position = global_position.move_toward(player.global_position, 340.0 * delta)
				_base_y = position.y
				return
	_time += delta * bob_speed
	position.y = _base_y + sin(_time) * bob_amplitude


func _on_body_entered(body: Node2D) -> void:
	if _collected or not (body is Player):
		return
	_collected = true
	var player: Player = body as Player
	if energy_amount > 0.0:
		player.add_energy(energy_amount)
	if heal_amount > 0:
		player.heal(heal_amount)
	if orb_amount > 0:
		GameState.add_moss_orbs(orb_amount)
		Juice.spawn_floating_text(get_parent(), global_position + Vector2(0.0, -10.0), "+%d" % orb_amount, Color(0.46, 0.98, 0.76, 1.0))
	_play_pickup_sfx()
	queue_free()


func _play_pickup_sfx() -> void:
	if pickup_sfx == null:
		return
	var host: Node = get_parent() if get_parent() != null else get_tree().current_scene
	if host == null:
		return
	var sfx: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
	sfx.stream = pickup_sfx
	sfx.volume_db = -8.0
	sfx.pitch_scale = randf_range(1.18, 1.30)
	sfx.global_position = global_position
	host.add_child(sfx)
	sfx.finished.connect(sfx.queue_free)
	sfx.play()
