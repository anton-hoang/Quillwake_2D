class_name GameUI
extends CanvasLayer
## Persistent in-game UI container hosting the top-left HUD, item pickup popup,
## bottom-center BossHealthBar, DialogueBox, ShopMenu, VictoryScreen, and PauseMenu.

const GROUP_NAME: StringName = &"game_ui"

@onready var hud_overlay: HudOverlay = $HudOverlay
@onready var item_popup: ItemPopup = $ItemPopup
@onready var boss_health_bar: BossHealthBar = $BossHealthBar
@onready var dialogue_box: DialogueBox = get_node_or_null("DialogueBox") as DialogueBox
@onready var shop_menu: ShopMenu = get_node_or_null("ShopMenu") as ShopMenu
@onready var victory_screen: VictoryScreen = get_node_or_null("VictoryScreen") as VictoryScreen
@onready var pause_menu: PauseMenu = $PauseMenu


func _ready() -> void:
	layer = 15
	if not is_in_group(GROUP_NAME):
		add_to_group(GROUP_NAME)


## Returns true if any modal gameplay overlay (Dialogue, Shop, Victory) is currently open.
func is_modal_ui_open() -> bool:
	if dialogue_box != null and dialogue_box.is_open():
		return true
	if shop_menu != null and shop_menu.is_open():
		return true
	if victory_screen != null and victory_screen.is_open():
		return true
	return false


## Toggles all in-game UI elements (hidden on Main Menu, active in gameplay rooms).
func set_gameplay_active(active: bool) -> void:
	visible = active
	if pause_menu != null:
		pause_menu.pause_enabled = active
		if not active:
			pause_menu.set_paused(false)
	if active and hud_overlay != null:
		hud_overlay.refresh_all()
