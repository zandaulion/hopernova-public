# For AI helpers (and people in a hurry)

Hopernova is a space game made with Godot 4.8 (GDScript): solo offline, or matches of 2–10
through a small server. Three jobs come up. Find yours:

1. [**Set up a server**](#1-set-up-a-server) so that somebody can play with friends.
2. [**Build an app**](#2-build-an-app) for Android or iPhone that uses their server.
3. [**Change the code**](#3-change-the-code).

Rules for all three:

- Never print, log or commit a token, password, key or `.env`. Ask people to type secrets
  into the script's own prompt or into GitHub's secrets page, not into the chat.
- Never point a build, a test or a script at `play.hopernova.space`. That is the official
  server and only the official game uses it.
- Say what you will change on somebody's machine, DNS or accounts before you do it.
- Done means the check at the end of the job passed. Show the person its output.

## 1. Set up a server

Everything is in `server/`. Details, and each way in explained: [docs/SELF_HOSTING.md](docs/SELF_HOSTING.md).

**Ask the person** (all at once):

1. Which machine should run it, and how do you get there? It must stay on.
2. Who plays: only people at home, or anybody with the link?
3. Is there a domain name for it, and where is its DNS managed?
4. A name and an e-mail for the public privacy page.

**Look at the machine:**

```bash
uname -sm; free -m; df -h .; docker version --format '{{.Server.Version}}'; docker compose version
ss -tln | grep -E ':(80|443|8080) '                    # something already listening?
ip -4 addr
curl -4 -s https://ifconfig.me; echo                   # not for lan: is that public address its own?
```

It needs Linux on x86_64 or arm64, 2 GB of memory, Docker with compose, 2 GB of disk (10 GB with
`--build`). If Docker is missing, ask, then install Docker's own packages
(https://docs.docker.com/engine/install/: `docker-ce docker-compose-plugin docker-buildx-plugin`);
a distribution's own often lack compose or buildx.

**Choose the mode**, the first that fits:

- Only at home → `lan`.
- Ports 80 and 443 taken by a web server the person runs → `proxy`, and add the site to it.
- The machine has the public address, or the router forwards 80 and 443 to it → `domain`.
- Otherwise (home, no public address) → `tunnel`; the domain has to be on Cloudflare.

Without a domain only `lan` works. Say so, and what one costs (about 10 dollars a year; a free name,
such as DuckDNS, is enough for `domain` but not for `tunnel`).

**Tell them about the sound:** a release has the official sounds; anything built from this
repository (`--build`, and every app) has simple stand-ins and sounds different. Prefer the
release if there is one. A similar set can be made: [docs/SOUNDS.md](docs/SOUNDS.md).

**Do it** (from a release's `hopernova-server-*.tar.gz` leave out `--build`; in this repository
keep it, which takes 2–15 minutes: run it in the background and look at the log's end):

```bash
cd server
nohup ./setup.sh --yes --build --mode lan --operator "NAME" --email MAIL > ~/setup.log 2>&1 &
# or: --mode domain --domain play.example.org
tail -n 15 ~/setup.log
```

- `domain`: first the A record, and ports 80 and 443 open in the machine's firewall **and** at the
  hosting company. Do not start before the name resolves: failed certificate requests are limited.
- `tunnel`: the person makes the tunnel and its public hostname (service `http://web:8080`) in
  Cloudflare's dashboard, then runs `./setup.sh` themselves and pastes the token at its prompt.
- `proxy`: examples for Caddy and nginx are in the guide. WebSockets and `X-Forwarded-For` matter.
- `lan`: no `--domain`. Ask whether every new game may be shown to everyone on the network, so that
  nobody needs a code; if so add `--open-games yes`. Tell the person to reserve the machine's address in the
  router, and open TCP 8080 if the machine has a firewall.

**Check:** the setup ends by running `./check.sh`; run it again any time, in `server/`. It must end
with `Ready. Open …` and exit code 0. It plays the first seconds of a match with two players, then
tests the address players use. On a failure it prints the next thing to do after `->`: do that and
run it again. For `lan` it cannot see the other devices, so have the person open the address on a
phone. Then tell them: *PLAY WITH FRIENDS → START! → COPY LINK*, and how to update
(`docs/SELF_HOSTING.md`, "Updating").

`.env` has the settings. Do not edit `compose.yaml`, the `Caddyfile` or the images' insides: an
update would undo it.

## 2. Build an app

Only needed for apps; the browser game already works with the server. Details:
[docs/BUILD_APPS.md](docs/BUILD_APPS.md).

**First:** the person's server passes `./check.sh`, in any mode but `lan`.

**Ask:** Android, iPhone or both? The app's name (not "Hopernova", and with an icon of its own
if it will be published: [LICENSE-ASSETS.md](LICENSE-ASSETS.md))? A domain they own, for the app
id? For iPhone: do they have Apple's paid developer membership? Without it, stop there and
suggest the browser game on the home screen.

**The easy way is GitHub**, in the person's fork, with `gh` logged in as them:

```bash
gh variable set APP_NAME --body "My Star Game"
gh variable set APP_ID --body "org.example.mystargame"
gh variable set HOPERNOVA_SERVER --body "wss://play.example.org/ws"
gh variable set HOPERNOVA_PLAY_URL --body "https://play.example.org/"
tools/make-android-key.sh --github        # once; tell them to back up the folder it names
gh workflow run android-app.yml && sleep 5 && gh run watch
gh run download --name android-app        # hopernova-release.apk
```

Actions must be enabled in the fork first (its *Actions* tab, one click by the person).

**iPhone:** the person makes the App ID, the app record and the API key at Apple and puts the
four secrets into the `testflight` environment; the guide has the steps. Then
`gh workflow run ios-testflight.yml`. Its first job, `check`, says exactly what is missing.

**Check:** the run is green, the app opens on a phone, and a game started in it can be joined
from the browser with the code.

**Common mistakes:** `ws://` instead of `wss://` (phones refuse it); a dash or capital in
`APP_ID`; a new signing key for an update (the phone refuses it: uninstall, or use the old key).

## 3. Change the code

[docs/DEVELOPING.md](docs/DEVELOPING.md) has the builds, the parts and the file list;
[docs/GAME.md](docs/GAME.md) the rules of the game.

```bash
GODOT_BIN=/path/to/godot-4.8 tools/run-tests.sh          # everything, under a minute; must pass
GODOT_BIN=/path/to/godot-4.8 tools/run-tests.sh invite   # one test
python3 tools/i18n.py check                              # translations
```

- **Solo never uses the network**, and there is no chat, tracking, ad or outside link: children
  play this.
- **Texts** go through `I18n.t()` or `I18n.k()` with the English as the key, and need all the
  files in `i18n/`. New letters may be missing from the cut-down fonts: `tools/i18n.py fonts`.
- **Older games.** Players update on different days, and Godot numbers network calls by sorted
  name. In `scripts/net/net.gd` never rename, remove or change the arguments of an `@rpc`
  function; give a new one a name that sorts after all others, call it only for games whose
  `_xs_caps` level knows it, and raise `CAPS`. `MatchServer.OLDEST_CAPS` is the last resort: it
  tells older games to update.
- **Pilot names** come only from the word lists in `player_identity.gd`, and the server replaces
  any other. Add words, never remove one. Never let free text reach other players.
- **The server decides.** A phone only says what it did; `match_server.gd` checks it. Every new
  message needs its limits (`server_guard.gd`).
- **Matches are tuned from the server.** Whatever the server can decide about a match (a price, a
  time, a size, a switch) comes from it and is never a constant of the app, so it can change
  without a new build: `scripts/net/match_tuning.gd`, [docs/MATCH_TUNING.md](docs/MATCH_TUNING.md).
  Design every new multiplayer feature that way.
- **Time** in the rules is `GameClock`, never the system's, so tests can skip ahead.
- **After running Godot**, `git status` may show rewritten `*.import` files:
  `git checkout -- '*.import'` unless you changed the asset.
- **Sounds** in the public repository are stand-ins. To make a set close to the official one:
  [docs/SOUNDS.md](docs/SOUNDS.md). Never commit sounds made with ElevenLabs to a public one.
- The public repository is a copy of the official one, renewed with each release. The website and
  the store pages are not in it.
