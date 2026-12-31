class_name GameClock
extends Object

## The clock the game's rules read: how long a stroke lives, when a trap cools, when a match
## ends. In the game it is the real time since the start. A test switches it to count frames
## (tests/test_case.gd), because tests run faster than real time; it can then also skip ahead.
## Network timeouts (net.gd, server_guard.gd) keep using the real time.

const TEST_START_MS := 1000000 # 0 and small values mean "never" in several rules

static var _by_frames := false
static var _skipped_ms := 0


static func msec() -> int:
	if _by_frames:
		return TEST_START_MS + _skipped_ms + Engine.get_process_frames() * 1000 / 60
	return Time.get_ticks_msec()


static func sec() -> float:
	return msec() * 0.001


## Tests only: one frame is 1/60 s from now on (run with --fixed-fps 60).
static func use_frames() -> void:
	_by_frames = true


## Tests only: jump ahead without playing the frames.
static func skip(ms: int) -> void:
	_skipped_ms += ms
