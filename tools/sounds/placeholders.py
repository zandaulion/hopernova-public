"""Simple stand-ins for the game's sounds, made from plain tones and noise. No samples, no AI:
everything is computed here, so they come under the MIT licence, like the code.
Each keeps the length, the mood and the notes the game counts on (D major; the orb is a clean D).
Used by sounds.py."""
import numpy as np

R = 44100
STEP = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(note):
    if not isinstance(note, str):
        return float(note)
    n = STEP[note[0]] + (1 if "#" in note else -1 if "b" in note else 0)
    return 440.0 * 2 ** ((n + 12 * (int(note[-1]) + 1) - 69) / 12)


def t_(s):
    return np.arange(int(s * R)) / R


def env(t, decay, attack=.004):
    return np.minimum(t / attack, 1) * np.exp(-t / decay)


def tone(freq, t, parts):
    """freq: a number or a curve over t; parts: (ratio, loudness, decay)."""
    phase = 2 * np.pi * np.cumsum(np.broadcast_to(freq, t.shape)) / R
    return sum(a * np.sin(r * phase) * np.exp(-t / d) for r, a, d in parts)


def marimba(note, s=.6, bend=0):
    t = t_(s)
    f = hz(note) * 2 ** (bend * np.minimum(t / .12, 1) / 12)
    return tone(f, t, ((1, 1, .16), (3.93, .22, .04), (9.2, .05, .015))) * np.minimum(t / .003, 1)


def bell(note, s=1.2):
    t = t_(s)
    k = s / 1.2
    return tone(hz(note), t, ((1, 1, .38 * k), (2, .35, .25 * k), (3.01, .16, .14 * k), (5.4, .05, .06))) * np.minimum(t / .004, 1)


def wood(freq, s=.25, decay=.035):
    t = t_(s)
    f = freq * (1 + .5 * np.exp(-t / .008))
    return tone(f, t, ((1, 1, decay), (2.6, .3, decay / 2))) * np.minimum(t / .002, 1)


def glide(a, b, s, decay=None, wobble=0.0, soft=.02):
    """A tone sliding from a to b."""
    t = t_(s)
    k = 1 - (1 - t / s) ** 2
    f = hz(a) * (hz(b) / hz(a)) ** k * (1 + wobble * np.sin(2 * np.pi * 11 * t))
    out = tone(f, t, ((1, 1, 9), (2, .25, 9), (3, .08, 9)))
    return out * np.minimum(t / soft, 1) * np.minimum((s - t) / (s * .5), 1) * (np.exp(-t / decay) if decay else 1)


def noise(s, low, high, seed=1):
    n = int(s * R)
    x = np.fft.rfft(np.random.default_rng(seed).standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / R)
    x[(f < low) | (f > high)] = 0
    x = np.fft.irfft(x, n)
    return x / abs(x).max()


def puff(s, low, high, decay, attack=.004, seed=1):
    return noise(s, low, high, seed) * env(t_(s), decay, attack)


def mix(*parts):
    """(start in seconds, sound, loudness) laid over each other."""
    n = max(int(a * R) + len(x) for a, x, _ in parts)
    out = np.zeros(n)
    for a, x, g in parts:
        i = int(a * R)
        out[i:i + len(x)] += g * x
    return out


def run(notes, gap, voice=marimba, last=None, **k):
    """Notes one after another; the last one may ring longer."""
    names = notes.split()
    return mix(*((i * gap, voice(n, last if last and i == len(names) - 1 else k.get("s", .6)), 1) for i, n in enumerate(names)))


def chord(notes, s, voice=bell):
    return mix(*((i * .018, voice(n, s), .6) for i, n in enumerate(notes.split())))


def swell(notes, s):
    t = t_(s)
    shape = np.sin(np.pi * np.minimum(t / s, 1)) ** 1.5
    return sum(tone(hz(n), t, ((1, 1, 9), (2, .2, 9))) for n in notes.split()) * shape * .3


EFFECTS = {
    "hop_1": lambda: marimba("A4", .45, 5),
    "hop_2": lambda: marimba("F#4", .45, 5),
    "hop_3": lambda: marimba("B4", .45, 4),
    "fizzle": lambda: wood(190, .3, .03),
    "land_1": lambda: mix((0, wood(230, .35, .05), 1), (0, puff(.2, 100, 900, .03), .3)),
    "land_2": lambda: mix((0, wood(260, .35, .045), 1), (0, puff(.2, 100, 900, .03, seed=2), .3)),
    "land_3": lambda: mix((0, wood(205, .35, .055), 1), (0, puff(.2, 100, 700, .04, seed=3), .3)),
    "land_ice": lambda: mix((0, wood(240, .3, .04), 1), (.01, puff(.3, 1500, 5000, .05), .25), (.05, bell("A6", .4), .2)),
    "land_crystal": lambda: mix((0, wood(240, .3, .04), .7), (.01, bell("D6", .6), .5)),
    "land_lava_1": lambda: mix((0, glide(130, 260, .16), 1), (.12, glide(180, 420, .12), .6)),
    "land_lava_2": lambda: mix((0, glide(150, 230, .18), 1), (.15, glide(210, 380, .12), .5)),
    "jet": lambda: mix((0, glide("D3", "D5", 1.2, soft=.05), .8), (0, noise(1.2, 200, 2500) * np.sin(np.pi * t_(1.2) / 1.2) ** 2, .45)),
    "flip_1": lambda: glide("A4", "D4", .5),
    "flip_2": lambda: glide("B4", "E4", .5),
    "sling": lambda: mix((0, marimba("D4", .5), .8), (.05, glide("D4", "D6", .7), .7)),
    "slip": lambda: glide("A4", "E5", .8, soft=.15),
    "well": lambda: mix((0, glide("D4", "D3", 1.2, wobble=.04, soft=.12), 1), (0, noise(1.2, 150, 900) * np.sin(np.pi * t_(1.2) / 1.2) ** 2, .4)),
    "fling_1": lambda: glide("D4", "A5", .55, wobble=.05),
    "fling_2": lambda: glide("E4", "B5", .55, wobble=.05),
    "inkfade_1": lambda: run("A5 E5", .09, s=.3),
    "inkfade_2": lambda: run("B5 F#5", .09, s=.3),
    "empty": lambda: run("A3 F#3", .19, s=.5),
    "slide": lambda: glide("D5", "D6", .45),
    "orb": lambda: bell("D6", .7),
    "relic": lambda: mix((0, run("D5 F#5 A5 D6 F#6", .09, s=.5), .8), (.46, bell("A6", 1.0), .7)),
    "claim": lambda: mix((0, wood(170, .3, .06), .8), (.1, run("D5 F#5 A5", .1, bell, last=1.0, s=.5), .8)),
    "take": lambda: mix((0, wood(130, .4, .08), 1), (.12, run("D4 A4 D5 F#5", .1, last=.6), .8), (.42, bell("A5", .9), .7)),
    "beacon": lambda: mix((0, swell("D3 A3 D4", 1.2), 1), (.6, run("D5 F#5 A5", .08, bell, s=1.0), .5), (.86, chord("D5 A5 D6", 1.3), .7)),
    "cluster": lambda: mix((0, run("D4 F#4 A4 D5 F#5", .12, last=.6), .7), (.6, chord("D5 F#5 A5 D6", 2.2), .8), (.6, swell("D4 A4 F#5", 2.2), .5)),
    "bank": lambda: mix((0, run("D5 F#5 A5 D6", .11, s=.45), .8), (.55, wood(210, .4, .06), 1)),
    "comet": lambda: run("D6 A5 F#5 D6 F#6 A6", .07, bell, last=.8, s=.4),
    "discover": lambda: mix((0, swell("D4 F#4 A4", 1.8), .8), (.15, run("D5 A5 E6", .2, bell, last=1.2, s=.8), .5)),
    "achievement": lambda: mix((0, run("A4 D5 F#5 A5", .14, s=.5), .8), (.58, chord("D5 F#5 D6", 1.2), .8)),
    "upgrade": lambda: mix((0, wood(900, .08, .01), .5), (.09, wood(1100, .08, .01), .5), (.2, run("D5 F#5 A5", .1, last=.7), .9)),
    "hit": lambda: mix((0, wood(180, .35, .06), 1), (.02, glide(260, 150, .35, wobble=.08), .5)),
    "absorb_1": lambda: mix((0, glide(220, 440, .2), 1), (.05, bell("A5", .5), .35)),
    "absorb_2": lambda: mix((0, glide(200, 390, .22), 1), (.05, bell("F#5", .5), .35)),
    "breach": lambda: mix((0, puff(.3, 80, 500, .08), .8), (.08, glide("A4", "D3", 1.4, soft=.05), .8), (.1, puff(1.0, 500, 2500, .35, .05), .2)),
    "warning": lambda: mix((0, glide("A3", "A3", .3), 1), (.34, glide("A3", "A3", .3), 1)),
    "warp": lambda: mix((0, glide("D4", "D6", 1.0, wobble=.06, soft=.1), .7), (.9, bell("D4", .6), .9)),
    "teleport": lambda: mix((0, glide(300, 700, .1), 1), (.1, bell("A5", .5)[::-1], .4), (.58, glide(400, 900, .1), 1)),
    "magnet": lambda: glide("D3", "F#3", .9, wobble=.03, soft=.08),
    "bounce_1": lambda: mix((0, glide("D4", "D5", .4, wobble=.07), .8), (0, marimba("D5", .4), .6)),
    "bounce_2": lambda: mix((0, glide("E4", "E5", .4, wobble=.07), .8), (0, marimba("E5", .4), .6)),
    "sticky_1": lambda: mix((0, glide(320, 120, .16), 1), (.12, glide(150, 480, .09), .8)),
    "sticky_2": lambda: mix((0, glide(280, 110, .18), 1), (.15, glide(140, 420, .09), .8)),
    "repel": lambda: glide(110, 330, .5, wobble=.08),
    "repair": lambda: run("D5 F#5 A5", .18, bell, s=.6),
    "charge": lambda: run("D4 E4 F#4 A4 B4 D5", .1, s=.35),
    "heat": lambda: mix(*((sum(.15 * .86 ** j for j in range(i)), wood(120, .25, .05), .5 + .05 * i) for i in range(9)), (.76, marimba("A4", .4), .8)),
    "supernova": lambda: mix((0, puff(2.2, 40, 400, .5, .02), 1.6), (0, glide(110, 55, 1.2), .8),
                             *((.35 + .11 * i, bell(n, .8), .22) for i, n in enumerate("D7 A6 F#6 D7 E6 A6 D6 F#6 B5 A5 D6".split()))),
    "harvest": lambda: mix((0, glide("D4", "A4", .2), .5), (.18, run("A4 D5", .11, last=.5), 1)),
    "bump": lambda: mix((0, wood(240, .3, .05), 1), (.05, glide(320, 480, .25, wobble=.12), .3)),
    "defended": lambda: mix((0, wood(200, .3, .05), 1), (.16, wood(165, .4, .06), 1)),
    "lost": lambda: run("A4 F4 D4", .19, s=.5),
    "cluster_lost": lambda: run("A4 F4 E4 D4", .32, bell, last=1.0, s=.8),
    "start": lambda: mix((0, run("D4 D4 A4", .2, s=.4), 1), (.62, chord("D5 F#5 A5", 1.1), .8)),
    "tick": lambda: mix((0, wood(1000, .1, .012), .5), (0, marimba("D4", .3), .8)),
    "win": lambda: mix((0, run("D4 F#4 A4 D5 A4 D5 F#5 A5", .19, s=.6), .8), (1.55, chord("D5 F#5 A5 D6", 2.2), .8),
                       (1.4, swell("D4 A4 F#5", 2.4), .5), (2.1, run("D6 F#6 A6", .16, bell, s=1.0), .25)),
    "over": lambda: mix((0, run("A4 F#4 G4 E4 D4", .3, last=1.0, s=.7), .9), (.9, swell("D3 A3 F#4", 1.6), .5)),
    "tap": lambda: marimba("D6", .14),
    "back": lambda: marimba("A5", .16, -2),
    "open": lambda: glide("A5", "D6", .22),
    "select": lambda: run("D5 A5", .07, s=.25),
    "join": lambda: run("A4 D5", .17, bell, s=.7),
}


def ring(s, notes, rng, breath=2):
    """A pad that repeats exactly after s seconds: every tone and every swell fits whole times."""
    t = t_(s)
    out = np.zeros((len(t), 2))
    for i, n in enumerate(notes.split()):
        for side in (0, 1):
            f = round((hz(n) * (1 + .0012 * (side * 2 - 1))) * s) / s
            slow = .65 + .35 * np.sin(2 * np.pi * (1 + i % breath) * t / s + rng.uniform(0, 6.28))
            out[:, side] += (np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) + .15 * np.sin(4 * np.pi * f * t)) * slow / (1 + .35 * i)
    return out


def sprinkle(out, s, voice, notes, count, rng, loud):
    """Rare far-off notes, wrapped round the end of the loop."""
    names = notes.split()
    for i in range(count):
        x = voice(names[rng.integers(len(names))]) * loud
        at = (np.arange(len(x)) + int((i + rng.uniform(.1, .7)) / count * s * R)) % len(out)
        side = rng.uniform(.25, .75)
        out[at, 0] += x * (1 - side)
        out[at, 1] += x * side
    return out


def background(name):
    s, rng = 16.0, np.random.default_rng(sum(map(ord, name)))
    if name == "sanctuary":
        return sprinkle(ring(s, "D3 A3 F#4 D4", rng), s, lambda n: bell(n, 2.5), "D6 A5 F#6", 4, rng, .3)
    if name == "amethyst":
        return sprinkle(ring(s, "D4 A4 E5 B4", rng, 3), s, lambda n: bell(n, 3.0), "A5 D6 E6 B5", 6, rng, .35)
    if name == "crimson":
        return ring(s, "D3 A3 D4 F#4 C#5", rng, 2)
    if name == "tempest":
        return sprinkle(ring(s, "D3 A3 E4 B4", rng, 4), s, lambda n: glide(n, hz(n) * 1.5, .5, .15, .1), "D6 A6 E6", 7, rng, .16)
    return sprinkle(ring(s, "D3 A3 D4 F#4", rng, 1), s, lambda n: bell(n, 1.2), "D6 F#6 A6 B5 A5", 16, rng, .25)


def singing_line():
    s, rng = 2.0, np.random.default_rng(7)
    return ring(s, "D5 A5", rng, 1)


def make(name):
    """The stand-in for one file of the game, two channels."""
    if name.startswith("amb_"):
        return background(name[4:])
    if name == "ink":
        return singing_line()
    x = EFFECTS[name]()
    return np.stack([x, x], 1)
