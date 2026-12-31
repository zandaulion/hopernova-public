extends SceneTree

# What every test extends. Run them all with tools/run-tests.sh. The dice are fixed and the
# game's clock counts frames, so a test does the same thing every time and at any speed.
# A test calls check() for each thing it proves and done() at the end.

# Some tests rely on where this seed puts things (a free spot 9 m up, a cluster on the map
# that no button covers), so after changing it expect to adjust them.
const SEED := 4242

var checks := 0
var fails := 0


func _init() -> void:
	seed(SEED)
	GameClock.use_frames()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + what)


## Prints the line tools/run-tests.sh looks for; without it the test counts as failed.
func done() -> void:
	print("RESULT %s %d checks, %d failed" % ["PASS" if fails == 0 and checks > 0 else "FAIL", checks, fails])
	quit(0 if fails == 0 and checks > 0 else 1)
