# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy==2.2.6", "soundfile==0.13.1"]
# ///
"""The game's sounds: makes the stand-ins, or a set close to the official one with ElevenLabs.

    uv run tools/sounds/sounds.py COMMAND        (docs/SOUNDS.md explains the whole job)

  plan                    what would be generated and about how many credits it costs
  generate [--only a,b]   asks ElevenLabs for the takes (needs ELEVENLABS_API_KEY; costs credits)
  rank                    which takes are closest to the official sounds
  build                   the closest takes, trimmed, levelled and tuned -> build/sounds/audio
  page                    a page to listen to them -> build/sounds/listen.html
  check [DIR]             are all files there and fit for the game? (default: assets/audio)
  install                 check build/sounds/audio, then copy it to assets/audio
  placeholders DIR        writes the simple stand-ins, made from plain tones
  measure DIR             rewrites the targets in recipe.json from a folder (the official set only)
"""
import argparse, json, os, shutil, sys, time, urllib.error, urllib.request
from pathlib import Path

import numpy as np
import soundfile as sf

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
RECIPE = HERE / "recipe.json"
WORK = REPO / "build" / "sounds"
RAW, AUDIO, PICKS = WORK / "takes", WORK / "audio", WORK / "picks.json"
GAME = REPO / "assets" / "audio"
API = os.environ.get("ELEVENLABS_API", "https://api.elevenlabs.io") + "/v1/sound-generation?output_format=mp3_44100_128"
R = 44100
CREDITS_PER_SECOND = 10  # what it cost in December 2026
NOTES = "C C# D D# E F F# G G# A A# B".split()


def recipe():
    return json.loads(RECIPE.read_text())


def chosen(args):
    all_ = recipe()["sounds"]
    if not getattr(args, "only", None):
        return all_
    want = set(args.only.split(","))
    unknown = want - {s["id"] for s in all_}
    if unknown:
        sys.exit(f"not in recipe.json: {', '.join(sorted(unknown))}")
    return [s for s in all_ if s["id"] in want]


# ---------------------------------------------------------------- turning a take into a game file

def load(path, faster=1.0):
    x, r = sf.read(str(path), always_2d=True)
    n = int(len(x) * R / r / faster)
    t = np.linspace(0, len(x) - 1, n)
    channels = (0, min(1, x.shape[1] - 1))
    return np.stack([np.interp(t, np.arange(len(x)), x[:, c]) for c in channels], 1)


def cents_to_d_major(x):
    """Cents to shift a take so that its strongest tones sit on D major (chord tones count double)."""
    spec = abs(np.fft.rfft(x.mean(1) * np.hanning(len(x)), 1 << 17))
    freq = np.fft.rfftfreq(1 << 17, 1 / R)
    ok = (freq > 180) & (freq < 5000) & (spec > spec.max() * .08)
    place, weight = 1200 * np.log2(freq[ok] / 1174.66), spec[ok]
    scale = ((0, 2), (400, 2), (700, 2), (200, 1), (900, 1), (500, .7), (1100, .7))
    best = (0, -1)
    for c in range(-120, 121, 5):
        d = (place + c) % 1200
        fit = sum(g * (weight * np.exp(-(((d - n + 600) % 1200 - 600) / 22) ** 2)).sum() for n, g in scale)
        fit *= 1 - abs(c) / 1500
        if fit > best[1]:
            best = (c, fit)
    return best[0]


def level(x, target):
    w = R // 10
    rms = np.convolve((x ** 2).mean(1), np.ones(w) / w, "same").max() ** .5
    return x * min(target / rms, 0.84 / abs(x).max())


def trim(x):
    peak = abs(x).max()
    a = np.flatnonzero(abs(x).max(1) > .02 * peak)
    b = np.flatnonzero(abs(x).max(1) > .003 * peak)
    x = x[max(0, a[0] - 40):min(len(x), b[-1] + R // 50)].copy()
    n = R // 60
    x[-n:] *= np.linspace(1, 0, n)[:, None]
    x[:40] *= np.linspace(0, 1, 40)[:, None]
    return x


def close_loop(x, seconds):
    """Fades the end into the beginning, so that the loop has no seam."""
    n, c = int(seconds * R), R // 20
    x = x[c:-c]
    k = np.linspace(0, 1, n)[:, None]
    y = x[:-n].copy()
    y[:n] = x[:n] * np.sqrt(k) + x[-n:] * np.sqrt(1 - k)
    return y


def finish(sound, path):
    """A raw take as the game wants it: effects levelled alike, loops quieter and seamless."""
    if sound["kind"] == "effect":
        cents = cents_to_d_major(load(path)) if sound["tune"] else 0
        return level(trim(load(path, 2 ** (cents / 1200))), .16)
    return level(close_loop(load(path), 3.0 if sound["kind"] == "background" else .25), .10)


def save(path, x, kind):
    if kind != "background":
        x = x.mean(1, keepdims=True)
    quality = .75 if kind == "background" else .4
    with sf.SoundFile(str(path), "w", R, x.shape[1], "VORBIS", format="OGG", compression_level=quality) as o:
        for i in range(0, len(x), 4096):
            o.write(x[i:i + 4096])


# ---------------------------------------------------------------- how close is it?

BANDS = np.geomspace(80, 12000, 13)
SLICES = 10


def fingerprint(x):
    """A few rough numbers: loudness in 12 bands over 10 slices of the sound, in dB below its
    loudest cell. Enough to compare takes, far too little to rebuild a sound from."""
    x = x.mean(1) if x.ndim > 1 else x
    grid = []
    for part in np.array_split(x, SLICES):
        p = abs(np.fft.rfft(part * np.hanning(len(part)))) ** 2 / len(part)
        f = np.fft.rfftfreq(len(part), 1 / R)
        grid.append([p[(f >= lo) & (f < hi)].sum() for lo, hi in zip(BANDS, BANDS[1:])])
    db = 10 * np.log10(np.array(grid) + 1e-12)
    return np.maximum(np.round(db - db.max()), -50).astype(int)


def describe(x):
    m = x.mean(1) if x.ndim > 1 else x
    env = np.array([np.sqrt((p ** 2).mean()) for p in np.array_split(m, max(1, len(m) // (R // 100)))])
    p, f = abs(np.fft.rfft(m)) ** 2, np.fft.rfftfreq(len(m), 1 / R)
    notes = []
    for part in np.array_split(m, 6):
        s, g = abs(np.fft.rfft(part * np.hanning(len(part)), 1 << 16)), np.fft.rfftfreq(1 << 16, 1 / R)
        s[(g < 100) | (g > 4500)] = 0
        k = int(round(12 * np.log2(g[s.argmax()] / 440) + 69))
        name = f"{NOTES[k % 12]}{k // 12 - 1}"
        if np.sqrt((part ** 2).mean()) > .1 * env.max() and (not notes or notes[-1] != name):
            notes.append(name)
    return {"seconds": round(len(m) / R, 2), "loudest_at_ms": int(env.argmax() * 10),
            "brightness_hz": int((p * f).sum() / p.sum()), "strongest_notes": notes}


def distance(x, target):
    """0 = the same; the average difference in dB, plus a little for a different length."""
    a, b = fingerprint(x), np.array(target["grid"])
    heard = np.maximum(a, b) > -45
    return abs(a - b)[heard].mean() + 6 * abs(np.log2(len(x) / R / target["seconds"]))


def rank(sounds):
    """For every file of the game: its takes, closest first, as (distance, path)."""
    out = {}
    for s in sounds:
        takes = sorted((RAW).glob(f"{s['id']}_[0-9]*.mp3"), key=lambda p: int(p.stem.rsplit("_", 1)[1]))
        takes = [t for t in takes if t.stem.rsplit("_", 1)[0] == s["id"]]
        done = []
        for t in takes:
            try:
                done.append((finish(s, t), t))
            except Exception as e:  # silent or cut off
                print(f"  {t.name}: not usable ({e})", file=sys.stderr)
        for name, target in s["files"].items():
            out[name] = sorted(((round(float(distance(x, target)), 1), t) for x, t in done), key=lambda q: q[0])
    return out


def pick(sounds):
    """One take per file; the files of one sound get different takes. picks.json overrides."""
    ranked, mine = rank(sounds), json.loads(PICKS.read_text()) if PICKS.exists() else {}
    out = {}
    for s in sounds:
        used = {mine[n] for n in s["files"] if n in mine}
        for name in s["files"]:
            if name in mine:
                out[name] = RAW / (mine[name] + ".mp3")
                if not out[name].exists():
                    sys.exit(f"{PICKS}: there is no take {mine[name]}")
                continue
            free = [t for _, t in ranked[name] if t.stem not in used]
            if not free:
                sys.exit(f"no take for {name}: run generate --only {s['id']}")
            out[name] = free[0]
            used.add(free[0].stem)
    return out


# ---------------------------------------------------------------- commands

def cost(sounds):
    return sum(max(s["seconds"], .5) * s["takes"] for s in sounds) * CREDITS_PER_SECOND


def cmd_plan(args):
    for s in chosen(args):
        have = len([t for t in range(1, s["takes"] + 1) if (RAW / f"{s['id']}_{t}.mp3").exists()])
        print(f"{s['id']:18} {s['takes']} takes of {s['seconds']:4} s, {have} there   {s['when']}")
    print(f"\nEverything from nothing: about {cost(chosen(args)):.0f} credits.")


def cmd_generate(args):
    todo = [(s, t) for s in chosen(args) for t in range(1, (args.takes or s["takes"]) + 1)
            if not (RAW / f"{s['id']}_{t}.mp3").exists()]
    credits = sum(s["seconds"] for s, _ in todo) * CREDITS_PER_SECOND
    print(f"{len(todo)} takes to make, about {credits:.0f} credits.")
    if not todo or args.dry_run:
        return
    key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if not key:
        sys.exit("Set ELEVENLABS_API_KEY first (docs/SOUNDS.md).")
    if not args.yes and (not sys.stdin.isatty() or input("Go on? [y/N] ").lower() != "y"):
        sys.exit("Nothing made. Answer y, or add --yes.")
    RAW.mkdir(parents=True, exist_ok=True)
    model = recipe()["model"]
    for s, t in todo:
        body = {"text": s["prompt"], "duration_seconds": s["seconds"], "prompt_influence": s["influence"], "model_id": model}
        if s["loop"]:
            body["loop"] = True
        for attempt in range(5):
            req = urllib.request.Request(API, json.dumps(body).encode(), {"xi-api-key": key, "Content-Type": "application/json"})
            try:
                with urllib.request.urlopen(req, timeout=180) as r:
                    data = r.read()
                break
            except urllib.error.HTTPError as e:
                text = e.read()[:300].decode(errors="replace")
                if e.code not in (429, 500, 502, 503) or attempt == 4:
                    sys.exit(f"ElevenLabs said {e.code}: {text}\nWhat is made is kept; run it again to go on.")
            except (urllib.error.URLError, TimeoutError) as e:
                if attempt == 4:
                    sys.exit(f"No answer from ElevenLabs ({e}). What is made is kept; run it again to go on.")
            time.sleep(2 ** attempt * 2)
        out = RAW / f"{s['id']}_{t}.mp3"
        out.with_suffix(".part").write_bytes(data)
        out.with_suffix(".part").rename(out)
        print(f"  {out.name}")


def cmd_rank(args):
    for name, takes in rank(chosen(args)).items():
        print(f"{name:16}", "  ".join(f"{t.stem} {d}" for d, t in takes) or "no takes yet")
    print("\n0 is the same sound. New takes of the same words usually get 8 to 20; under 10 is close.\nAbove 15, more takes may help: generate --only ID --takes 8. Then let a person listen.")


def cmd_build(args):
    sounds = recipe()["sounds"]
    picks = pick(sounds)
    AUDIO.mkdir(parents=True, exist_ok=True)
    for s in sounds:
        for name in s["files"]:
            x = finish(s, picks[name])
            save(AUDIO / f"{name}.ogg", x, s["kind"])
            print(f"{name:16} from {picks[name].stem:18} distance {distance(x, s['files'][name]):.1f}")
    return cmd_check(argparse.Namespace(dir=str(AUDIO)))


def cmd_check(args):
    folder, bad, total = Path(args.dir), [], 0
    want = {n: s for s in recipe()["sounds"] for n in s["files"]}
    for name, s in want.items():
        f = folder / f"{name}.ogg"
        if not f.exists():
            bad.append(f"{name}.ogg is missing")
            continue
        total += f.stat().st_size
        x, r = sf.read(str(f), always_2d=True)
        peak, secs = abs(x).max(), len(x) / r
        goal = s["files"][name]["seconds"]
        if r != R:
            bad.append(f"{name}: {r} Hz, not {R}")
        if peak < .05 or peak > 1.0:
            bad.append(f"{name}: peak {peak:.2f}, should be 0.05 to 1")
        if s["kind"] == "effect" and not goal / 4 <= secs <= goal * 2 + .3:
            bad.append(f"{name}: {secs:.2f} s, the game expects about {goal} s")
        if s["kind"] != "effect" and abs(x[0] - x[-1]).max() > .08:
            bad.append(f"{name}: the loop has a click at its seam")
    extra = sorted(f.name for f in folder.glob("*.ogg") if f.stem not in want)
    bad += [f"{e} is not a sound of the game" for e in extra]
    print("\n".join(bad) if bad else f"All {len(want)} sounds are fine ({total // 1024} KB).")
    if bad:
        sys.exit(1)


def cmd_install(args):
    cmd_check(argparse.Namespace(dir=str(AUDIO)))
    for f in sorted(AUDIO.glob("*.ogg")):
        shutil.copyfile(f, GAME / f.name)
    print(f"Copied to {GAME}. Now run tools/run-tests.sh sound, and play the game.")


def cmd_page(args):
    rows = []
    for s in recipe()["sounds"]:
        for name in s["files"]:
            takes = "".join(f'<label>{t.stem.rsplit("_", 1)[1]}<audio controls preload=none src="takes/{t.name}"></audio></label>'
                            for t in sorted(RAW.glob(f"{s['id']}_[0-9]*.mp3")) if t.stem.rsplit("_", 1)[0] == s["id"])
            rows.append(f'<tr><th>{name}<td>{s["when"]}<td><audio controls preload=none src="audio/{name}.ogg"></audio><td>{takes}')
    WORK.mkdir(parents=True, exist_ok=True)
    (WORK / "listen.html").write_text(
        "<!doctype html><meta charset=utf-8><title>Sounds</title><style>body{font:16px system-ui;margin:2rem}"
        "td,th{padding:.4rem;text-align:left;vertical-align:top;border-top:1px solid #ccc}audio{height:32px;width:220px}"
        "label{display:inline-flex;align-items:center;gap:.3rem;margin-right:.6rem}</style>"
        "<h1>Sounds</h1><p>The chosen version, then every take.<table><tr><th>File<th>When<th>Chosen<th>Takes"
        + "\n".join(rows) + "</table>")
    print(WORK / "listen.html")


def cmd_measure(args):
    data = recipe()
    for s in data["sounds"]:
        for name in s["files"]:
            x, _ = sf.read(str(Path(args.dir) / f"{name}.ogg"), always_2d=True)
            s["files"][name] = {**describe(x), "grid": fingerprint(x).tolist()}
    write_recipe(data)


def write_recipe(data):
    text = json.dumps(data, indent=1, ensure_ascii=False)
    import re
    text = re.sub(r"\[[\s\d,\-\[\]]+\]", lambda m: re.sub(r"\s+", "", m[0]), text)  # numbers on one line
    text = re.sub(r'"strongest_notes": \[[^\]]*\]', lambda m: re.sub(r"\s+", " ", m[0]).replace("[ ", "[").replace(" ]", "]"), text)
    RECIPE.write_text(text + "\n")


def cmd_placeholders(args):
    from placeholders import make
    out = Path(args.dir)
    out.mkdir(parents=True, exist_ok=True)
    for s in recipe()["sounds"]:
        for name in s["files"]:
            x = make(name)
            save(out / f"{name}.ogg", level(x if s["kind"] != "effect" else trim(x), .16 if s["kind"] == "effect" else .10), s["kind"])
    cmd_check(argparse.Namespace(dir=str(out)))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True, metavar="COMMAND")
    for name in ("plan", "generate", "rank", "build", "page", "check", "install", "placeholders", "measure"):
        q = sub.add_parser(name)
        if name in ("plan", "generate", "rank"):
            q.add_argument("--only", help="ids from recipe.json, with commas between them")
        if name == "generate":
            q.add_argument("--takes", type=int, help="takes per sound instead of the recipe's number")
            q.add_argument("--dry-run", action="store_true")
            q.add_argument("--yes", action="store_true", help="do not ask before spending credits")
        if name == "check":
            q.add_argument("dir", nargs="?", default=str(GAME))
        if name in ("placeholders", "measure"):
            q.add_argument("dir")
    a = p.parse_args()
    globals()["cmd_" + a.cmd](a)
