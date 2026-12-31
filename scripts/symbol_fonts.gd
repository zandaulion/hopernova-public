extends Node

## Symbols the game writes in its text (★ ⚡ ✦ ⚠ ☀ arrows, ...) are not in Godot's built-in
## font. A phone finds them in its own system fonts; a browser offers Godot none, so they
## would show as empty boxes. These small subsets of the Noto symbol fonts (SIL OFL,
## assets/fonts/OFL-Noto.txt) back up the default font everywhere, in this order.
const FALLBACKS: Array[String] = [
	"res://assets/fonts/NotoSansSymbols2-subset.ttf",
	"res://assets/fonts/NotoSansSymbols-subset.ttf",
	"res://assets/fonts/NotoSansMath-subset.ttf",
]


func _enter_tree() -> void:
	var base := ThemeDB.fallback_font
	if base == null:
		return
	var list: Array[Font] = base.fallbacks.duplicate()
	for path in FALLBACKS:
		if not ResourceLoader.exists(path):
			continue  # the match server copy carries no fonts
		var f := load(path) as Font
		if f != null and not list.has(f):
			list.append(f)
	base.fallbacks = list
	I18n.setup()  # the language, and its script fonts after these
