extends Node
## Persistent background music controller (`MusicManager` autoload).
##
## Plays seamlessly across the Main Menu, room transitions, and Pause Menu.
## Automatically loops MP3/OGG streams, fades in smoothly on launch, ducks
## gently while paused, and routes through the `Master` bus controlled by Options.

const DEFAULT_BGM_PATH: String = "res://assets/audio/bgm_mosswake_main.mp3"
const SETTINGS_PATH: String = "user://settings.cfg"
const SILENT_DB: float = -40.0

## Optional override for the default BGM (loads `DEFAULT_BGM_PATH` automatically if unset).
@export var default_bgm: AudioStream = null
## Normal playback volume in dB (balanced so SFX and skills stay clearly audible).
@export_range(-30.0, 6.0, 0.5) var base_volume_db: float = -6.0
## Extra dB attenuation applied while the game is paused.
@export_range(-24.0, 0.0, 0.5) var pause_duck_db: float = -6.0
## Fade-in duration in seconds when starting BGM on launch.
@export_range(0.0, 5.0, 0.1) var fade_in_duration: float = 1.5
## Audio bus name used for playback (`Music` bus routes into `Master`).
@export var audio_bus: StringName = &"Music"

var _player: AudioStreamPlayer = null
var _fade_tween: Tween = null
var _current_stream: AudioStream = null
var _is_paused_ducked: bool = false
var _is_muted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_user_settings()

	_player = AudioStreamPlayer.new()
	_player.name = "BgmPlayer"
	_player.bus = String(audio_bus) if AudioServer.get_bus_index(audio_bus) >= 0 else "Master"
	_player.volume_db = SILENT_DB
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_player.finished.connect(_on_stream_finished)
	add_child(_player)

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
	return base_volume_db + (pause_duck_db if _is_paused_ducked else 0.0)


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
	if default_bgm != null:
		play_music(default_bgm, fade_time)


## Applies a 0..100 percentage volume to the specified AudioServer bus (`Master`, `Music`, `SFX`).
func set_bus_volume_percent(bus_name: StringName, pct: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	var linear: float = clampf(pct / 100.0, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(linear, 0.001)))


## Reads a 0..100 percentage volume from the specified AudioServer bus.
func get_bus_volume_percent(bus_name: StringName) -> float:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return 100.0
	if AudioServer.is_bus_mute(bus_idx):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(bus_idx)) * 100.0, 0.0, 100.0)


## Persists Master/Music/SFX volume and fullscreen preference to `user://settings.cfg`.
func save_user_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "master", roundi(get_bus_volume_percent(&"Master")))
	cfg.set_value("audio", "music", roundi(get_bus_volume_percent(&"Music")))
	cfg.set_value("audio", "sfx", roundi(get_bus_volume_percent(&"SFX")))
	var is_fs: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	cfg.set_value("display", "fullscreen", is_fs)
	cfg.save(SETTINGS_PATH)


## Loads persisted audio and display preferences from `user://settings.cfg` if present.
func load_user_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	set_bus_volume_percent(&"Master", float(cfg.get_value("audio", "master", 100)))
	set_bus_volume_percent(&"Music", float(cfg.get_value("audio", "music", 100)))
	set_bus_volume_percent(&"SFX", float(cfg.get_value("audio", "sfx", 100)))
	var want_fs: bool = bool(cfg.get_value("display", "fullscreen", false))
	var current_fs: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if want_fs != current_fs:
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED
		)
