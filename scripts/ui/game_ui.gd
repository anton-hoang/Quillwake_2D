class_name GameUI
extends CanvasLayer
## Persistent in-game UI container hosting the top-left HUD, item pickup popup,
## bottom-center BossHealthBar, and PauseMenu (with Map & Options).

@onready var hud_overlay: HudOverlay = $HudOverlay
@onready var item_popup: ItemPopup = $ItemPopup
@onready var boss_health_bar: BossHealthBar = $BossHealthBar
@onready var pause_menu: PauseMenu = $PauseMenu


func _ready() -> void:
	layer = 15


## Toggles all in-game UI elements (hidden on Main Menu, active in gameplay rooms).
func set_gameplay_active(active: bool) -> void:
	visible = active
	if pause_menu != null:
		pause_menu.pause_enabled = active
		if not active:
			pause_menu.set_paused(false)
	if active and hud_overlay != null:
		hud_overlay.refresh_all()
