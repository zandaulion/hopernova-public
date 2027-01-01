class_name PlayerIdentity
extends RefCounted

## This phone's match identity, made once per install: a random id (so a dropped phone gets
## its slot back) and a made-up pilot name (65 × 64 combinations; NEW NAME picks another).
## No real names, no accounts. Kept in user://player.cfg.

const PATH := "user://player.cfg"
## The match server takes only names made of these words (is_made_up), so nobody can write to
## the children who play. Add words freely; never remove one, or phones that carry it get
## another name.
const ADJECTIVES: Array[String] = [
	"BRAVE", "SWIFT", "COSMIC", "LUCKY", "SILENT", "BRIGHT", "WILD", "CLEVER", "GENTLE", "FIERCE",
	"JOLLY", "MIGHTY", "SNEAKY", "DIZZY", "STARRY", "ZIPPY", "SLEEPY", "SPARKLY", "BOUNCY", "CHEEKY",
	"COZY", "DARING", "EAGER", "FIZZY", "FLUFFY", "FROSTY", "FUNKY", "GIGGLY", "GOLDEN", "GROOVY",
	"HAPPY", "HASTY", "HUMBLE", "ICY", "JAZZY", "JUMPY", "KIND", "LOOPY", "MAGIC", "MERRY", "MISTY",
	"NIFTY", "NOBLE", "PLUCKY", "PROUD", "QUICK", "QUIRKY", "RADIANT", "ROYAL", "RUSTY", "SHINY",
	"SILLY", "SNAPPY", "SNOWY", "SOLAR", "SPEEDY", "SPICY", "SUNNY", "TINY", "TURBO", "VELVET",
	"WACKY", "WINDY", "WOBBLY", "ZESTY"
]
const NOUNS: Array[String] = [
	"COMET", "NEBULA", "PULSAR", "ROCKET", "QUASAR", "METEOR", "ORBIT", "NOVA", "GALAXY", "PHOTON",
	"ASTEROID", "SATURN", "LUNA", "STARDUST", "VORTEX", "ECLIPSE", "AURORA", "ZENITH", "ATOM",
	"BEACON", "BLAZAR", "CRATER", "COSMO", "DRIFTER", "FALCON", "FLARE", "GEMINI", "GLIMMER", "HALO",
	"HELIX", "JUPITER", "LANTERN", "MARS", "MOON", "NEPTUNE", "OTTER", "PANDA", "PENGUIN", "PHOENIX",
	"PIXEL", "PLANET", "PLUTO", "PROBE", "RAVEN", "SATELLITE", "SPARK", "SPROCKET", "STAR", "SUN",
	"TITAN", "TWINKLE", "VENUS", "VOYAGER", "WALRUS", "WHALE", "WOMBAT", "YETI", "ZEPHYR", "KOALA",
	"LYNX", "FOX", "OWL", "TIGER", "DRAGON"
]

var device_id: String = ""
var pilot_name: String = ""
## The last game joined, so a phone that was closed mid-game can find its way back.
## The ship flown (a ShipCatalog id) and its colour (an index into Factions.COLORS).
var ship: String = ShipCatalog.DEFAULT
var color: int = 0
## The match settings last chosen here as a host (MatchHud.settings).
var match_settings: Dictionary = {}
var last_room: String = ""
var last_room_unix: int = 0
const LAST_ROOM_FRESH_S := 15 * 60


static var _known: Dictionary = {} # every name there is -> true


## Is this a name the game makes up, exactly? With `numbered`, also as the server passes it on
## when two share one ("SNEAKY OTTER 2", the name cut to 15 letters).
static func is_made_up(name: String, numbered: bool = false) -> bool:
	if _known.is_empty():
		for a in ADJECTIVES:
			for n in NOUNS:
				_known["%s %s" % [a, n]] = true
				_known["%s 2" % ("%s %s" % [a, n]).left(15)] = false # known only with its number
	if _known.get(name, false):
		return true
	if not numbered:
		return false
	var cut := name.rfind(" ")
	var number := name.substr(cut + 1)
	return cut > 0 and number.length() <= 2 and number.is_valid_int() and int(number) >= 2 \
		and _known.has(name.left(cut) + " 2")


## The same made-up name every time for the same id.
static func name_for(id: String) -> String:
	var h := id.hash()
	return "%s %s" % [ADJECTIVES[h % ADJECTIVES.size()], NOUNS[(h / ADJECTIVES.size()) % NOUNS.size()]]


static func load_or_create() -> PlayerIdentity:
	var me := PlayerIdentity.new()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		me.device_id = str(cfg.get_value("pilot", "id", ""))
		me.pilot_name = str(cfg.get_value("pilot", "name", ""))
		me.last_room = str(cfg.get_value("pilot", "last_room", ""))
		me.last_room_unix = int(cfg.get_value("pilot", "last_room_unix", 0))
		me.ship = str(cfg.get_value("pilot", "ship", ShipCatalog.DEFAULT))
		var chosen: Variant = cfg.get_value("match", "settings", {})
		me.match_settings = chosen if chosen is Dictionary else {}
		me.color = int(cfg.get_value("pilot", "color", 0))
	if not ShipCatalog.is_known(me.ship):
		me.ship = ShipCatalog.DEFAULT
	me.color = clampi(me.color, 0, Factions.COLORS.size() - 1)
	if me.device_id == "":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		for i in range(4):
			me.device_id += "%08x" % rng.randi()
	if me.pilot_name == "":
		me.reroll_name()
	me.save()
	return me


func reroll_name() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var n := pilot_name
	while n == pilot_name:
		n = "%s %s" % [ADJECTIVES[rng.randi_range(0, ADJECTIVES.size() - 1)], NOUNS[rng.randi_range(0, NOUNS.size() - 1)]]
	pilot_name = n


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("pilot", "id", device_id)
	cfg.set_value("pilot", "name", pilot_name)
	cfg.set_value("pilot", "last_room", last_room)
	cfg.set_value("pilot", "last_room_unix", last_room_unix)
	cfg.set_value("pilot", "ship", ship)
	cfg.set_value("pilot", "color", color)
	if not match_settings.is_empty():
		cfg.set_value("match", "settings", match_settings)
	cfg.save(PATH)


func remember_room(code: String) -> void:
	last_room = code
	last_room_unix = int(Time.get_unix_time_from_system())
	save()


## The last game's code if it is recent enough to still be running, else "".
func recent_room() -> String:
	if last_room != "" and Time.get_unix_time_from_system() - last_room_unix < LAST_ROOM_FRESH_S:
		return last_room
	return ""
