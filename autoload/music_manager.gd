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
## Audio bus name used for playback (`Music` bus routed to `Master`).
@export var audio_bus: StringName = &"Music"

var _player: AudioStreamPlayer = null
var _alt_player: AudioStreamPlayer = null
var _layer_player: AudioStreamPlayer = null
var _stinger_player: AudioStreamPlayer = null
var _fade_tween: Tween = null
var _alt_fade_tween: Tween = null
var _layer_tween: Tween = null
var _current_stream: AudioStream = null
var _is_paused_ducked: bool = false
var _is_muted: bool = false
var _boss_phase_boost_db: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_user_settings()

	var music_bus: String = String(audio_bus) if AudioServer.get_bus_index(audio_bus) >= 0 else "Master"
	var sfx_bus: String = "SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else "Master"

	_player = AudioStreamPlayer.new()
	_player.name = "BgmPlayer"
	_player.bus = music_bus
	_player.volume_db = SILENT_DB
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_player.finished.connect(_on_player_finished.bind(0))
	add_child(_player)

	_alt_player = AudioStreamPlayer.new()
	_alt_player.name = "BgmAltPlayer"
	_alt_player.bus = String(audio_bus)
	_alt_player.volume_db = SILENT_DB
	_alt_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_alt_player.finished.connect(_on_player_finished.bind(1))
	add_child(_alt_player)

	_layer_player = AudioStreamPlayer.new()
	_layer_player.name = "BgmLayerPlayer"
	_layer_player.bus = music_bus
	_layer_player.volume_db = SILENT_DB
	_layer_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer_player)

	_stinger_player = AudioStreamPlayer.new()
	_stinger_player.name = "StingerPlayer"
	_stinger_player.bus = sfx_bus
	_stinger_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_stinger_player)

	EventBus.game_paused_changed.connect(_on_game_paused_changed)

	if default_bgm == null and ResourceLoader.exists(DEFAULT_BGM_PATH):
		default_bgm = load(DEFAULT_BGM_PATH) as AudioStream
	if default_bgm != null:
		play_music(default_bgm, fade_in_duration)


## Plays `stream` with looping enabled and optional fade-in/crossfade duration.
## Uses overlapping dual-player crossfading when another track is already playing.
func play_music(stream: AudioStream, fade_time: float = 1.0) -> void:
	if stream == null or _player == null:
		return
	if _is_same_stream(_current_stream, stream) and _player.playing:
		_ensure_no_extra_players_running()
		return

	_enable_looping(stream)
	_current_stream = stream

	var target_db: float = _get_target_volume_db()
	_kill_fade_tween()

	if _player.playing and _alt_player != null and fade_time > 0.05:
		_kill_alt_fade_tween()
		if _alt_player.playing:
			_alt_player.stop()

		var old_player: AudioStreamPlayer = _player
		_player = _alt_player
		_alt_player = old_player

		_player.stream = stream
		_player.pitch_scale = 1.0
		_player.volume_db = SILENT_DB
		_player.play()

		_alt_fade_tween = create_tween()
		_alt_fade_tween.set_ignore_time_scale(true)
		_alt_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_alt_fade_tween.tween_property(old_player, "volume_db", SILENT_DB, fade_time)
		_alt_fade_tween.tween_callback(old_player.stop)

		_fade_tween = create_tween()
		_fade_tween.set_ignore_time_scale(true)
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.tween_property(_player, "volume_db", target_db, fade_time)
	elif _player.playing and fade_time > 0.05:
		var half: float = fade_time * 0.5
		_fade_tween = create_tween()
		_fade_tween.set_ignore_time_scale(true)
		_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_fade_tween.tween_property(_player, "volume_db", SILENT_DB, half)
		_fade_tween.tween_callback(_swap_and_start_stream.bind(stream))
		_fade_tween.tween_property(_player, "volume_db", target_db, half)
	else:
		_ensure_no_extra_players_running()
		_swap_and_start_stream(stream)
		if fade_time > 0.01:
			_player.volume_db = SILENT_DB
			_fade_tween = create_tween()
			_fade_tween.set_ignore_time_scale(true)
			_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_fade_tween.tween_property(_player, "volume_db", target_db, fade_time)
		else:
			_player.volume_db = target_db


## Smoothly crossfades to `stream` without dipping to silence between tracks.
func crossfade_music(stream: AudioStream, fade_time: float = 1.2) -> void:
	play_music(stream, fade_time)


## Smoothly fades out and stops all active background tracks.
func stop_music(fade_time: float = 0.8) -> void:
	_current_stream = null
	_kill_fade_tween()
	_kill_alt_fade_tween()
	if _alt_player != null and _alt_player.playing:
		_alt_player.stop()
	if _layer_player != null and _layer_player.playing:
		_layer_player.stop()
	if _player == null or not _player.playing:
		return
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


func _on_player_finished(slot: int) -> void:
	# Safety fallback loop if stream format did not honor native loop flag.
	var target_player: AudioStreamPlayer = _player if ((slot == 0 and _player != null and _player.name == "BgmPlayer") or (slot == 1 and _player != null and _player.name == "BgmAltPlayer")) else null
	if target_player != null and _current_stream != null and target_player.stream == _current_stream and not target_player.playing:
		target_player.play()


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


## Starts boss music after cleanly stopping exploration BGM so tracks never overlap.
func play_boss_music(stream: AudioStream, layer_stream: AudioStream = null, fade_time: float = 0.5) -> void:
	_boss_phase_boost_db = 0.0
	if _player != null:
		_player.pitch_scale = 1.0
	if stream != null and _is_same_stream(_current_stream, stream) and _player != null and _player.playing:
		_ensure_no_extra_players_running()
		return

	# Hard-stop exploration/outgoing BGM immediately so normal game music never overlaps boss music.
	_kill_fade_tween()
	_kill_alt_fade_tween()
	if _player != null and _player.playing:
		_player.stop()
	if _alt_player != null and _alt_player.playing:
		_alt_player.stop()
	if _layer_player != null and _layer_player.playing:
		_layer_player.stop()
	_current_stream = null

	if stream != null:
		play_music(stream, fade_time)
	if _layer_player != null and layer_stream != null:
		_enable_looping(layer_stream)
		_layer_player.stream = layer_stream
		_layer_player.volume_db = SILENT_DB
		_layer_player.play()


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _kill_alt_fade_tween() -> void:
	if _alt_fade_tween != null and _alt_fade_tween.is_valid():
		_alt_fade_tween.kill()
	_alt_fade_tween = null


func _ensure_no_extra_players_running() -> void:
	_kill_alt_fade_tween()
	if _alt_player != null and _alt_player.playing:
		_alt_player.stop()


func _is_same_stream(a: AudioStream, b: AudioStream) -> bool:
	if a == null or b == null:
		return false
	if a == b:
		return true
	return not a.resource_path.is_empty() and a.resource_path == b.resource_path


## Adjusts boss music intensity at Phase 2 and Phase 3 without detuning D-minor pitch.
func set_boss_intensity(phase: int) -> void:
	if phase >= 3:
		_boss_phase_boost_db = 2.5
	elif phase == 2:
		_boss_phase_boost_db = 1.5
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


## Sets an audio bus (`Master`, `Music`, `SFX`) volume from a 0..100 percentage.
func set_bus_volume_percent(bus_name: StringName, percent: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	var linear: float = clampf(percent / 100.0, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(linear, 0.001)))


## Returns an audio bus volume as a 0..100 percentage.
func get_bus_volume_percent(bus_name: StringName) -> float:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return 100.0
	if AudioServer.is_bus_mute(bus_idx):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(bus_idx)) * 100.0, 0.0, 100.0)


## Persists Master/Music/SFX volume percentages and fullscreen preference to `user://settings.cfg`.
func save_user_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "master_percent", roundi(get_bus_volume_percent(&"Master")))
	cfg.set_value("audio", "music_percent", roundi(get_bus_volume_percent(&"Music")))
	cfg.set_value("audio", "sfx_percent", roundi(get_bus_volume_percent(&"SFX")))
	var is_fs: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	cfg.set_value("display", "fullscreen", is_fs)
	cfg.save(SETTINGS_PATH)


## Loads persisted audio and display preferences from `user://settings.cfg` if present.
func load_user_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	set_bus_volume_percent(&"Master", float(cfg.get_value("audio", "master_percent", 100.0)))
	set_bus_volume_percent(&"Music", float(cfg.get_value("audio", "music_percent", 100.0)))
	set_bus_volume_percent(&"SFX", float(cfg.get_value("audio", "sfx_percent", 100.0)))
	if cfg.has_section_key("display", "fullscreen"):
		var want_fs: bool = bool(cfg.get_value("display", "fullscreen", false))
		var mode: DisplayServer.WindowMode = (
			DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED
		)
		DisplayServer.window_set_mode(mode)
