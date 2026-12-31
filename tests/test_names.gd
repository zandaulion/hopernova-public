extends "res://tests/test_case.gd"

# Room codes are consonant-vowel-consonant-vowel and never on the blocklist; names in a
# room are unique; the name lists give plenty of combinations.

func _initialize() -> void:
	var srv := MatchServer.new(null)
	var seen := {}
	var bad := 0
	var re := RegEx.create_from_string("^[BDFGKLMNPRSTVZ][AEIOU][BDFGKLMNPRSTVZ][AEIOU]$")
	for i in 5000:
		var c := srv._new_code()
		if re.search(c) == null or MatchServer.CODE_BLOCKLIST.has(c):
			bad += 1
		seen[c] = true
	check(bad == 0, "5000 codes all spoken syllables, none blocked (bad %d), %d different, e.g. %s" % [bad, seen.size(), str(seen.keys().slice(0, 6))])
	var room := MatchServer.Room.new()
	room.players[0] = {"name": "SNEAKY OTTER"}
	room.players[1] = {"name": "SNEAKY OTTER 2"}
	var n := srv._unique_name(room, 2, "SNEAKY OTTER")
	check(n == "SNEAKY OTTER 3", "a third SNEAKY OTTER becomes " + n)
	var same := srv._unique_name(room, 0, "SNEAKY OTTER")
	check(same == "SNEAKY OTTER", "rejoining keeps its own name: " + same)
	var combos := PlayerIdentity.ADJECTIVES.size() * PlayerIdentity.NOUNS.size()
	check(combos > 4000, "%d name combinations" % combos)
	# The server passes on only names the game makes up.
	var wrong := 0
	for a in PlayerIdentity.ADJECTIVES:
		for w in PlayerIdentity.NOUNS:
			var full := "%s %s" % [a, w]
			if MatchServer._clean_name(full, "x") != full or not PlayerIdentity.is_made_up("%s 7" % full.left(15), true):
				wrong += 1
	check(wrong == 0, "every made-up name gets through, numbered ones too (%d do not)" % wrong)
	var got_through := []
	for bad_name in ["FREE TEXT HERE 123", "BRAVE", "COMET BRAVE", "BRAVE COMET 2", "BRAVE COMET X", "brave comet", " BRAVE COMET", "BRAVE  COMET", "", "BRAVE\nCOMET"]:
		var made := MatchServer._clean_name(bad_name, "dev-1")
		if made == bad_name or not PlayerIdentity.is_made_up(made) or made != MatchServer._clean_name("SOMETHING ELSE", "dev-1"):
			got_through.append(bad_name)
	check(got_through.is_empty(), "anything else becomes a made-up name, the same one each time (%s)" % [got_through])
	check(not PlayerIdentity.is_made_up("FREE TEXT 2", true) and not PlayerIdentity.is_made_up("BRAVE COMET 999", true) and not PlayerIdentity.is_made_up("BRAVE COMET -5", true), "a number does not help")
	done()
