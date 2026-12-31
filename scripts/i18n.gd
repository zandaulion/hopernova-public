class_name I18n
extends RefCounted

## The game's languages. English text is the key: i18n/<code>.json maps each English string
## to its translation, and a missing entry falls back to the English. Write whole phrases
## with %s/%d placeholders as keys, never pieces glued together, so every language can
## order the sentence its own way.
##
##   I18n.t("WAYPOINT CLEARED")         translate now (text built at runtime, formatted)
##   I18n.k("EXPLORE THE UNIVERSE")     only marks a key for tools/i18n.py: a Control whose
##                                      text is an English key translates itself, and
##                                      changes language with the game.
##
## The first run picks the device's (or browser's) language when the game has it; the
## globe button on the title card changes it, and the choice is kept in user://hud.cfg.

signal language_changed(code: String)

## Static state: the game and the headless test scripts reach it the same way, with no
## autoload. setup() runs on first use; SymbolFonts calls it at start so the fonts are
## in place before any text is drawn.
static var language := "en"
static var _fonts: Dictionary = {}
static var _done := false
## Holds the language_changed signal (static functions cannot own one).
static var events: I18n

## Code, name in its own language. Codes match OS.get_locale_language().
const LANGUAGES: Array = [
	["en", "English"],
	["ar", "العربية"],
	["zh", "中文"],
	["fr", "Français"],
	["de", "Deutsch"],
	["hi", "हिन्दी"],
	["ja", "日本語"],
	["ko", "한국어"],
	["pt", "Português"],
	["ro", "Română"],
	["es", "Español"],
	["uk", "Українська"],
]
const CFG := "user://hud.cfg"

## Script fonts the web build needs (a phone could use its own, but their line metrics
## would make every line taller). Subsets of Noto, cut to the characters in i18n/ by
## tools/i18n.py fonts, with the same line metrics as the symbol fonts.
const SCRIPT_FONTS := {
	"ar": "res://assets/fonts/NotoSansArabic-subset.ttf",
	"hi": "res://assets/fonts/NotoSansDevanagari-subset.ttf",
	"zh": "res://assets/fonts/NotoSansSC-subset.ttf",
	"ja": "res://assets/fonts/NotoSansJP-subset.ttf",
	"ko": "res://assets/fonts/NotoSansKR-subset.ttf",
}
## Han characters look different in Chinese and Japanese: the current language's font
## goes first, then the others in this order.
const CJK_ORDER := ["zh", "ja", "ko"]

static func setup() -> void:
	if _done:
		return
	_done = true
	events = I18n.new()
	for entry in LANGUAGES:
		var code: String = entry[0]
		if code == "en":
			continue
		var path := "res://i18n/%s.json" % code
		if not FileAccess.file_exists(path):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(data) != TYPE_DICTIONARY:
			push_warning("i18n: cannot read " + path)
			continue
		var tr_res := Translation.new()
		tr_res.locale = code
		for key in data:
			var val := str(data[key])
			if not val.is_empty():
				tr_res.add_message(str(key), val)
		TranslationServer.add_translation(tr_res)
	for code in SCRIPT_FONTS:
		if ResourceLoader.exists(SCRIPT_FONTS[code]):
			_fonts[code] = load(SCRIPT_FONTS[code])
	var saved := ""
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		saved = str(cfg.get_value("hud", "language", ""))
	_apply(saved if has_language(saved) else detect())


static func detect() -> String:
	var lang := OS.get_locale_language()
	return lang if has_language(lang) else "en"


static func has_language(code: String) -> bool:
	for entry in LANGUAGES:
		if entry[0] == code:
			return true
	return false


static func language_name(code: String) -> String:
	for entry in LANGUAGES:
		if entry[0] == code:
			return entry[1]
	return code


static func set_language(code: String) -> void:
	setup()
	if not has_language(code) or code == language:
		return
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("hud", "language", code)
	cfg.save(CFG)
	_apply(code)
	events.language_changed.emit(code)


static func is_rtl() -> bool:
	return language == "ar"


static func t(text: String) -> String:
	setup()
	return String(TranslationServer.translate(text))


static func k(text: String) -> String:
	return text


## The match server and the network layer write their messages in English; each is a key,
## and the one with a code in it is matched by its start.
static func server(text: String) -> String:
	const NO_GAME := "NO GAME WITH CODE "
	if text.begins_with(NO_GAME):
		return t("NO GAME WITH CODE %s") % text.trim_prefix(NO_GAME)
	return t(text)


static func _apply(code: String) -> void:
	language = code
	TranslationServer.set_locale(code)
	_order_fonts()


## Script fonts go after the symbol fonts, the current language's first.
static func _order_fonts() -> void:
	var base := ThemeDB.fallback_font
	if base == null or _fonts.is_empty():
		return
	var list: Array[Font] = []
	for f in base.fallbacks:
		if not _fonts.values().has(f):
			list.append(f)
	var order: Array = []
	if _fonts.has(language):
		order.append(language)
	for code in ["ar", "hi"] + CJK_ORDER:
		if not order.has(code):
			order.append(code)
	for code in order:
		if _fonts.has(code):
			list.append(_fonts[code])
	base.fallbacks = list
