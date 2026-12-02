class_name PostFXSettings
extends Resource
## Reusable configuration resource for the fullscreen pixel-art PostFX grade pass.
##
## Assign a custom instance to `Room.post_fx_override` to override grading per room.

## Soft highlight ceiling that prevents additive lights from blowing out the frame.
@export_range(0.5, 1.5, 0.01) var highlight_clamp: float = 0.92
## Midtone contrast multiplier applied before dithering and quantization.
@export_range(0.5, 2.0, 0.01) var contrast: float = 1.14
## Per-channel quantization levels (lower = chunkier retro pixel bands).
@export_range(4.0, 64.0, 1.0) var levels: float = 16.0
## 4x4 Bayer ordered dithering strength aligned to virtual pixel resolution.
@export_range(0.0, 1.0, 0.01) var dither_strength: float = 0.42
## Radial edge darkening intensity applied before quantization.
@export_range(0.0, 1.0, 0.01) var vignette: float = 0.28
