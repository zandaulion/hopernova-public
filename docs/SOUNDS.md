# Sounds

The game needs 71 sound files in `assets/audio/`: effects, the singing of the drawn line, and a
background for each region. `scripts/audio_manager.gd` says when and how loud each one plays.

There are two sets:

- **Stand-ins**, in the public repository: plain tones computed by
  [tools/sounds/placeholders.py](../tools/sounds/placeholders.py). They fit the game and are
  under the MIT licence, like the code.
- **The official set**, in the official apps, at hopernova.space and in the ready-made server
  packages of the official releases. It was made with ElevenLabs, whose terms allow the sounds
  inside a game but not as separate files, so they cannot be in a public repository.

**So whatever you build from the public repository, a server with `--build` or an app, has the
stand-ins and does not sound like the official game.** Everything else is the same.

You can make your own set, close to the official one, with an ElevenLabs account. It will not be
the same: ElevenLabs gives a different result each time, even for the same words.
[tools/sounds/recipe.json](../tools/sounds/recipe.json) has the exact words and settings of every
official sound and rough measurements of the result, and the tool uses them to find your closest
takes.

## For an AI helper: make the set

You need [uv](https://docs.astral.sh/uv/) (it fetches Python and the two packages) and about
25 MB of disk. Everything runs from the top folder of the repository. `S` below stands for
`uv run tools/sounds/sounds.py`.

**1. Ask the person** (all at once):

- Do they have an ElevenLabs account, and on which plan? A free plan does not allow commercial
  use and may ask for a credit; they should read the
  [sound effects terms](https://elevenlabs.io/sound-effects-terms) themselves.
- May you spend the credits? `S plan` prints the number: about 4,800 for everything, with
  repeats up to 8,000. ElevenLabs may have changed its prices; have them compare with the balance
  on their account page.

**2. The key.** The person makes one at ElevenLabs (*Developers → API keys*) with access to
**Sound Effects** only and a credit limit. It must not go into the chat, a file in this
repository or a command you print. They type it into the terminal that will run the tool:

```bash
read -rs ELEVENLABS_API_KEY && export ELEVENLABS_API_KEY
```

If you run commands in a terminal of your own, have them save it in a file only they can read
outside the repository, and load it in the same command that needs it.

**3. Try three first**, and let the person listen (`S page` prints the page to open):

```bash
S generate --only hop,orb,claim --yes      # about 120 credits
S rank --only hop,orb,claim
S page
```

**4. Then all of them.** It skips what is there, so it can be stopped and started again:

```bash
S generate --yes
S rank
```

`rank` measures how far each take is from the official sound. 0 is the same; new takes of the same
words usually get 8 to 20, and under 10 is close. Where the best is above 15, make more:

```bash
S generate --only slide,sticky --takes 8 --yes
```

Stop at 8 takes. **Do not reword the prompts first**: they were already the second or third try. If a
sound stays wrong, change its words in `recipe.json` using what we learned:

- Name an instrument and a movement ("one soft marimba pluck bending quickly upward").
- *Whoosh*, *sparkle*, *ink* and *airy* gave hiss. "Clear midrange, clean, dry. No bass, no hiss,
  no voice" took it away.
- `influence` 0.5 to 0.6 follows the words; lower wanders. The shortest length is 0.5 seconds.

**5. Build and listen:**

```bash
S build        # picks the closest takes, then trims, levels and tunes them; checks the result
S page
```

The numbers find the likely ones; **a person must decide**, since you probably cannot hear them.
Ask them to listen first to what plays most: `hop`, `land`, `orb`, `claim`, `tap` and the five
backgrounds. The set should feel like one: soft, round, wood and glass, for children of 9 to 12;
nothing harsh, nothing frightening. To use another take, write it down in
`build/sounds/picks.json` and build again:

```json
{ "hop_1": "hop_3", "claim": "claim_2" }
```

**6. Put it in the game:**

```bash
S install
GODOT_BIN=/path/to/godot-4.8 tools/run-tests.sh sound
```

Then play a few minutes with the sound on. If one sound is too loud or too quiet, change its volume in
the table in `scripts/audio_manager.gd`, not the file.

**7. Keep them apart.** Do not commit the ElevenLabs files, or the takes in `build/`, to a public
repository or fork; build your app or server from a private copy that has them.
`git update-index --skip-worktree assets/audio/*.ogg` keeps git from picking them up by accident.

**Done means:** `S check` says all 71 sounds are fine, the sound test passes, and the person has
listened and agreed.

## What the tool does to a take

| | Effects | Line (`ink`) | Backgrounds |
|---|---|---|---|
| Silence at the ends | cut | | |
| Tuned to D major (`"tune": true`) | by at most 120 cents | | |
| End faded into the beginning | | 0.25 s | 3 s |
| Loudness (highest over 0.1 s) | 0.16 | 0.10 | 0.10 |
| File | mono Ogg | mono Ogg | stereo Ogg |

## Changing the stand-ins

Edit `tools/sounds/placeholders.py`, then `S placeholders assets/audio` in the public repository.
