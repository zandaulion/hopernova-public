# Security audit, December 2026

Done on 30 and 31 December 2026, before this repository was first published (version 1.0.8). The
question was: does Hopernova endanger anybody who runs the server package, builds the game from
source, or plays on somebody's server?

**Who did it:** Claude, Anthropic's AI model, in Claude Code, at the maintainer's request. It also
helped to write the code and the fixes, so this is a careful self-check, **not an independent
professional audit**, and no proof that nothing is left. If you find something, please tell us:
[SECURITY.md](../SECURITY.md).

**Result:** nothing was found that lets an attacker take over the computer or phone of somebody who
runs, builds or plays the game. Ten smaller problems were found, and all are fixed in this version.

## What was looked at

| Part | How |
|---|---|
| Match server (`scripts/net/`) | Read, above all what it does with data from players. Attacked on a test machine: 480 connections, most of them sending random bytes and wrong values, and a cheater in a running match; guessing codes; hammering the leaderboard |
| Server package (`server/`) | Read. The web server's limits tested with made-up addresses, over IPv4 and IPv6. Base images scanned with Trivy |
| Build scripts and GitHub workflows | Read. Scanned with ShellCheck, Bandit and zizmor. Pinned actions compared with their tags, and the checksums in `godot.sha512` with Godot's own |
| The game as a client | Searched for ways to run code, open links or load files because of something received |
| The repository | Searched for keys, passwords, private addresses and personal data |

Attacks ran only on local test servers, never on the official one.

## What was found and fixed

| Problem | What it allowed | Now |
|---|---|---|
| The server took any letters and digits as a pilot name | Writing messages to other players, many of them children | Only names the game makes up; others are replaced |
| Each leaderboard request sorted the whole list | One connection could freeze all matches once the list was full | Sorted only after a change, and requests are limited |
| Wrong codes were not counted while guessing was paused | Many more guesses at the four-letter codes | Always counted; the connection is dropped after 8 |
| Absurd positions were passed on | A cheater could send "infinity" to the other players' games | Ignored |
| A connection replaced by a newer one was never closed for idling | Slowly filling up the server | Closed like any idle one |
| Limits per visitor counted single IPv6 addresses | One visitor with many addresses got round them | One IPv6 network (/64) counts as one visitor |
| Error messages of nginx and Caddy held visitors' addresses | Personal data in logs, against the privacy page | Not written any more |
| The nginx version no longer got security fixes, and `--build` could keep old base images | Known holes staying open | A supported nginx; builds fetch the newest base images |
| `.env` was readable by other users of the machine for a moment while it was written | Reading the Cloudflare tunnel's token | Private from the start |
| `lan` mode on a machine that is on the internet opened the game to everybody, without a word | Playing unencrypted over the internet without knowing | `setup.sh` warns |

Most of these have tests, which run on every change: `tests/test_server_guard.gd`,
`tests/test_names.gd` and `server/test-limits.sh`.

## What was fine already

- The containers run with a read-only system, no added privileges and no new ones (Caddy may
  open ports 80 and 443). The game server and the web server do not run as root. Only the web server
  can reach the game server.
- Everything a build downloads from Godot is checked against a fixed checksum.
- Data from the network is never turned into code or objects, and players' connections cannot
  reach each other except through the server.
- Workflows started by a stranger's pull request get no secrets.

## What remains

- **Known holes without a fix** in the system parts of the base images. The game does not appear to
  use the parts concerned. Updating brings the fixes once they exist.
- **The engine** itself (Godot 4.8) and the other programs were not audited, only their versions.
- **A flood from very many addresses** can fill a server. Protection against that belongs in front of
  it, at the hosting company or a service such as Cloudflare.
- **`lan` mode has no encryption.** Use it only on a network you trust.
- **A game's four letters are all it takes to join it.** Codes can be guessed with luck and patience;
  a stranger who gets in can play, but cannot write or say anything.
- **You trust this repository** when you run it or sync a fork: its scripts then run with your
  keys. Look at the changes first.
