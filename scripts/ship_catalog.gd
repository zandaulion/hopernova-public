class_name ShipCatalog
extends RefCounted

## The ships a pilot can fly. Each is a Meshy model in res://assets/models/ships/ (the
## shuttle is the original res://assets/models/ship.glb), turned by `yaw` about Y so its
## nose points +X. Ids are what phones and the server pass around; unknown ids fall back
## to the shuttle.

const DEFAULT := "shuttle"

## [id, display name, yaw]
const SHIPS: Array = [
	["shuttle", "SHUTTLE", PI],  # i18n
	["dart", "DART", PI],  # i18n
	["arrowhead", "ARROWHEAD", PI],  # i18n
	["racer", "RACER", PI],  # i18n
	["manta", "MANTA", PI],  # i18n
	["twinboom", "TWIN BOOM", PI],  # i18n
	["hammerhead", "HAMMERHEAD", PI],  # i18n
	["ringwing", "RING WING", PI],  # i18n
	["saucer", "SAUCER", 0.0],  # i18n
	["beetle", "BEETLE", PI * 0.5],  # i18n
	["pod", "POD", PI * 0.5],  # i18n
	["swallow", "SWALLOW", PI],  # i18n
	["whale", "WHALE", PI],  # i18n
	["dragonfly", "DRAGONFLY", PI],  # i18n
	["crescent", "CRESCENT", PI],  # i18n
	["rocket", "ROCKET", PI],  # i18n
	["sled", "SLED", PI],  # i18n
	["shark", "SHARK", PI],  # i18n
	["gull", "GULL", PI],  # i18n
	["lantern", "LANTERN", PI],  # i18n
	["comet", "COMET", PI],  # i18n
	["crab", "CRAB", PI],  # i18n
]


static func count() -> int:
	return SHIPS.size()


static func index_of(id: String) -> int:
	for i in SHIPS.size():
		if SHIPS[i][0] == id:
			return i
	return 0


static func id_at(i: int) -> String:
	return SHIPS[posmod(i, SHIPS.size())][0]


static func is_known(id: String) -> bool:
	for s in SHIPS:
		if s[0] == id:
			return true
	return false


static func display_name(id: String) -> String:
	return SHIPS[index_of(id)][1]


static func yaw_of(id: String) -> float:
	return SHIPS[index_of(id)][2]


static func path_of(id: String) -> String:
	if id == DEFAULT or not is_known(id):
		return "res://assets/models/ship.glb"
	return "res://assets/models/ships/%s.glb" % id


## A picture of the ship (white hull, nose right, 256×160, transparent), made by
## notes/shot_ship_icons.gd. Show it with modulate = icon_tint(colour) to match the hull.
static func icon_of(id: String) -> Texture2D:
	var path := "res://assets/textures/ships/%s.png" % (id if is_known(id) else DEFAULT)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## The same pull toward the pilot's colour as ModelLibrary.tint_model.
static func icon_tint(col: Color) -> Color:
	return Color.WHITE.lerp(col, 0.78)


## A ready-made icon for lists: `height` pixels tall, tinted.
static func icon_rect(id: String, col: Color, height: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon_of(id)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(height * 1.6, height)
	r.modulate = icon_tint(col)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
