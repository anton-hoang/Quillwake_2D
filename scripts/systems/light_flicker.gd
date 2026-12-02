class_name LightFlicker
extends PointLight2D
## Subtle organic flicker for lanterns, glowing mushrooms, and torchlight.
##
## Uses layered sine harmonics for natural fire/bioluminescence breathing
## without distracting harsh strobing or exceeding `max_energy`.

## Baseline light energy around which the flicker oscillates.
@export var base_energy: float = 0.82
## Peak +/- energy variation applied to `base_energy`.
@export var flicker_amplitude: float = 0.08
## Hard upper clamp so oscillating lights never blow out highlights.
@export var max_energy: float = 1.0
## Flicker cadence multiplier (higher = livelier flame, lower = calm mushroom pulse).
@export var flicker_speed: float = 3.2
## Subtle +/- texture_scale breathing ratio (0.0 disables scale pulse).
@export var scale_pulse_amplitude: float = 0.03
## Randomizes starting phase so multiple lights in one room never pulse in lockstep.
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
	# Layered irrational frequency ratios avoid repetitive mechanical pulsing.
	var wave: float = (
		sin(_time) * 0.55
		+ sin(_time * 2.37 + 1.1) * 0.30
		+ sin(_time * 4.91 + 2.4) * 0.15
	)
	energy = clampf(base_energy + wave * flicker_amplitude, 0.0, max_energy)
	if scale_pulse_amplitude > 0.0:
		texture_scale = maxf(0.05, _base_scale * (1.0 + wave * scale_pulse_amplitude))
