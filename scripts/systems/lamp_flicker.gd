class_name LampFlicker
extends PointLight2D
## Organic flicker / breathing pulse controller for lanterns, candles, and glowing mushrooms.
##
## Set `pulse_only = true` on bioluminescent mushrooms for a smooth slow pulse;
## leave `pulse_only = false` on lanterns and candles for warm irregular flame flicker.

## Baseline energy around which flicker or pulse oscillates.
@export_range(0.0, 1.0, 0.01) var base_energy: float = 0.78
## Peak +/- energy variation applied around `base_energy`.
@export_range(0.0, 0.5, 0.01) var flicker_amplitude: float = 0.08
## Hard upper energy clamp so oscillating lights never blow out highlights.
@export_range(0.1, 1.2, 0.01) var max_energy: float = 1.0
## Oscillation speed (lower for calm mushroom pulse, higher for flame flicker).
@export_range(0.1, 12.0, 0.1) var flicker_speed: float = 3.6
## Subtle +/- texture_scale breathing ratio (0.0 disables radius pulse).
@export_range(0.0, 0.2, 0.005) var scale_pulse_amplitude: float = 0.03
## When true, uses a single calm sinusoidal pulse (for glowing mushrooms) instead of flame flicker.
@export var pulse_only: bool = false
## Randomizes starting phase per instance so multiple lights never flicker in lockstep.
@export var randomize_phase: bool = true

var _base_scale: float = 1.0
var _time: float = 0.0


func _ready() -> void:
	_base_scale = texture_scale
	if randomize_phase:
		_time = randf_range(0.0, TAU * 4.0)
	energy = clampf(base_energy, 0.0, max_energy)


func _process(delta: float) -> void:
	_time += delta * flicker_speed
	var wave: float = 0.0
	if pulse_only:
		wave = sin(_time)
	else:
		# Layered irrational harmonics emulate organic lantern/candle flame drafts.
		wave = (
			sin(_time) * 0.50
			+ sin(_time * 2.41 + 1.1) * 0.30
			+ sin(_time * 5.37 + 2.6) * 0.20
		)

	energy = clampf(base_energy + wave * flicker_amplitude, 0.0, max_energy)
	if scale_pulse_amplitude > 0.0:
		texture_scale = maxf(0.05, _base_scale * (1.0 + wave * scale_pulse_amplitude))
