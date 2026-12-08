extends Node
## Persistent background music controller (`MusicManager` autoload).
##
## Plays seamlessly across the Main Menu, room transitions, and Pause Menu.
## Automatically loops MP3/OGG streams, fades in smoothly on launch, ducks
## gently while paused, and routes through the `Master` bus controlled by Options.

const DEFAULT_BGM_PATH: String = "res://assets/audio/bgm_mosswake_main.mp3"
const SILENT_DB: float = -40.0

## Optional override for the default BGM (loads `DEFAULT_BGM_PATH` automatically if unset).
@export var default_bgm: AudioStream = null
## Normal playback volume in dB (balanced so SFX and skills stay clearly audible).
@export_range(-30.0, 6.0, 0.5) var base_volume_db: float = -6.0
## Extra dB attenuation applied while the game is paused.
@export_range(-24.0, 0.0, 0.5) var pause_duck_db: float = -6.0
## Fade-in duration in seconds when starting BGM on launch.
@export_range(0.0, 5.0, 0.1) var fade_in_duration: float = 1.5
## Audio bus name used for playback (`Master` respects PauseMenu Options volume slider).
@export var audio_bus: StringName = &"Master"

var _player: AudioStreamPlayer = null
var _layer_player: AudioStreamPlayer = null
var _stinger_player: AudioStreamPlayer = null
var _fade_tween: Tween = null
var _layer_tween: Tween = null
var _current_stream: AudioStream = null
var _is_paused_ducked: bool = false
var _is_muted: bool = false
var _boss_phase_boost_db: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	_player = AudioStreamPlayer.new()
	_player.name = "BgmPlayer"
	_player.bus = String(audio_bus)
	_player.volume_db = SILENT_DB
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_player.finished.connect(_on_stream_finished)
	add_child(_player)

	_layer_player = AudioStreamPlayer.new()
	_layer_player.name = "BgmLayerPlayer"
	_layer_player.bus = String(audio_bus)
	_layer_player.volume_db = SILENT_DB
	_layer_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer_player)

	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "StingerPlayer"
	_stinger_player.bus = String(audio_bus)
	_stinger_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_stinger_player)

	EventBus.game_paused_changed.connect(_on_game_paused_changed)

	if default_bgm == null and ResourceLoader.exists(DEFAULT_BGM_PATH):
		default_bgm = load(DEFAULT_BGM_PATH) as AudioStream
	if default_bgm != null:
		play_music(default_bgm, fade_in_duration)


## Plays `stream` with looping enabled and optional fade-in/crossfade duration.
## Does nothing if the exact same stream is already playing.
func play_music(stream: AudioStream, fade_time: float = 1.0) -> void:
	if stream == null or _player == null:
		return
	if _current_stream == stream and _player.playing:
		return

	_enable_looping(stream)
	_current_stream = stream

	var target_db: float = _get_target_volume_db()
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()

	if _player.playing and fade_time > 0.05:
		var half: float = fade_time * 0.5
		_fade_tween = create_tween()
		_fade_tween.set_ignore_time_scale(true)
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.tween_property(_player, "volume_db", SILENT_DB, half)
		_fade_tween.tween_callback(_swap_and_start_stream.bind(stream))
		_fade_tween.tween_property(_player, "volume_db", target_db, half)
	else:
		_swap_and_start_stream(stream)
		if fade_time > 0.01:
			_player.volume_db = SILENT_DB
			_fade_tween = create_tween()
			_fade_tween.set_ignore_time_scale(true)
			_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_fade_tween.tween_property(_player, "volume_db", target_db, fade_time)
		else:
			_player.volume_db = target_db


## Smoothly fades out and stops the active background track.
func stop_music(fade_time: float = 0.8) -> void:
	if _player == null or not _player.playing:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if fade_time > 0.01:
		_fade_tween = create_tween()
		_fade_tween.set_ignore_time_scale(true)
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.tween_property(_player, "volume_db", SILENT_DB, fade_time)
		_fade_tween.tween_callback(_player.stop)
	else:
		_player.stop()


## Updates the base BGM volume in dB smoothly.
func set_base_volume_db(db: float) -> void:
	base_volume_db = clampf(db, -40.0, 6.0)
	_tween_to_target_volume(0.15)


## Mutes or unmutes BGM without interrupting playback position.
func set_muted(muted: bool) -> void:
	_is_muted = muted
	_tween_to_target_volume(0.12)


func _swap_and_start_stream(stream: AudioStream) -> void:
	if _player == null:
		return
	_player.stream = stream
	_player.play()


func _on_stream_finished() -> void:
	# Safety fallback loop if stream format did not honor native loop flag.
	if _player != null and _current_stream != null and not _player.playing:
		_player.play()


func _on_game_paused_changed(is_paused: bool) -> void:
	_is_paused_ducked = is_paused
	_tween_to_target_volume(0.22)


func _get_target_volume_db() -> float:
	if _is_muted:
		return SILENT_DB
	return clampf(base_volume_db + _boss_phase_boost_db + (pause_duck_db if _is_paused_ducked else 0.0), SILENT_DB, 4.0)


func _tween_to_target_volume(duration: float) -> void:
	if _player == null or not _player.playing:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_ignore_time_scale(true)
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(_player, "volume_db", _get_target_volume_db(), duration)


func _enable_looping(stream: AudioStream) -> void:
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		if wav.mix_rate > 0 and not wav.data.is_empty():
			var bytes_per_sample: int = 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var channels: int = 2 if wav.stereo else 1
			wav.loop_begin = 0
			wav.loop_end = wav.data.size() / maxi(bytes_per_sample * channels, 1)


## Crossfades back to the default exploration BGM if currently playing another track.
func play_default_music(fade_time: float = 1.2) -> void:
	_boss_phase_boost_db = 0.0
	if _layer_player != null and _layer_player.playing:
		_layer_player.stop()
	if _player != null:
		_player.pitch_scale = 1.0
	if default_bgm != null:
		play_music(default_bgm, fade_time)


## Starts boss music with an optional secondary stem layer for higher phases.
func play_boss_music(stream: AudioStream, layer_stream: AudioStream = null, fade_time: float = 0.9) -> void:
	_boss_phase_boost_db = 0.0
	if _player != null:
		_player.pitch_scale = 1.0
	play_music(stream, fade_time)
	if _layer_player != null:
		_layer_player.stop()
		if layer_stream != null:
			_enable_looping(layer_stream)
			_layer_player.stream = layer_stream
			_layer_player.volume_db = SILENT_DB
			_layer_player.play()


## Adjusts boss music intensity at Phase 2 and Phase 3.
func set_boss_intensity(phase: int) -> void:
	if phase >= 3:
		_boss_phase_boost_db = 3.5
		if _player != null:
			_player.pitch_scale = 1.04
	elif phase == 2:
		_boss_phase_boost_db = 2.0
		if _player != null:
			_player.pitch_scale = 1.02
	else:
		_boss_phase_boost_db = 0.0
		if _player != null:
			_player.pitch_scale = 1.0
	_tween_to_target_volume(0.6)
	if _layer_player != null and _layer_player.playing:
		if _layer_tween != null and _layer_tween.is_valid():
			_layer_tween.kill()
		var target_layer_db: float = base_volume_db - 2.0 if phase >= 2 else SILENT_DB
		_layer_tween = create_tween()
		_layer_tween.set_ignore_time_scale(true)
		_layer_tween.tween_property(_layer_player, "volume_db", target_layer_db, 0.7)


## Plays a one-shot audio stinger (death, victory, phase transition).
func play_stinger(stream: AudioStream, volume_db: float = -1.0) -> void:
	if _stinger_player == null or stream == null:
		return
	_stinger_player.stream = stream
	_stinger_player.volume_db = volume_db
	_stinger_player.play()
