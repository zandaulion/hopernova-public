# Hopernova: Planet Conquest

**A space game about hopping between tiny planets, in a universe that is new every time.**
Play it now in your browser: **[hopernova.space/play](https://hopernova.space/play/)**

![Ships racing for planets in a Hopernova match](site/img/shot-match.webp)

Tap to hop from planet to planet. Draw with a starlight brush to do what a hop can't: a path
the ship follows out of a planet's pull, a loop that becomes a vortex to fling yourself out of.
Touch every planet in a cluster and awaken its beacon to capture it. Alone it works offline;
with friends, 2–10 pilots race the clock in the same universe, on phones and in browsers
together. No accounts, ads, chat or tracking. In 12 languages.

## Run it yourself

| I want to… | |
|---|---|
| **Play with friends on a server of my own** | [docs/SELF_HOSTING.md](docs/SELF_HOSTING.md): one script on a Linux machine with Docker. The game then runs in every browser, iPhones included |
| **Have an Android or iPhone app for my server** | [docs/BUILD_APPS.md](docs/BUILD_APPS.md): fill in five settings, GitHub builds it |
| **Let an AI helper do it** | Give it this repository and say *"Read AGENTS.md and set up a Hopernova server for me"* ([AGENTS.md](AGENTS.md)) |

```bash
git clone https://github.com/zandaulion/hopernova-public.git && cd hopernova-public/server
./setup.sh --build        # asks a few questions, starts everything, tests it
```

**This is the complete source code; only the sounds differ.** The licence of the official sounds
does not allow sharing them as files, so here are simple stand-ins, and a game you build sounds
different. The official apps, hopernova.space and the
ready-made server packages (*Releases*) have the real ones; [docs/SOUNDS.md](docs/SOUNDS.md) shows
how to make a similar set for your own builds.

The official apps play only on the official server.

## Look inside

- [docs/GAME.md](docs/GAME.md): the rules in detail, and the controls
- [docs/DEVELOPING.md](docs/DEVELOPING.md): how it is built, tested and put together
  (Godot 4.8, GDScript). To start: open `project.godot` in Godot 4.8 and press **F5**.
- [CONTRIBUTING.md](CONTRIBUTING.md) · [SECURITY.md](SECURITY.md)
- [docs/AUDIT.md](docs/AUDIT.md): the security audit before the first release, and what remains

## Licence

The code is [MIT](LICENSE). The models and paintings are CC BY 4.0. The name "Hopernova" and its
icon are reserved: an app or a game you publish needs its own. The sounds in the public repository are
simple stand-ins, MIT like the code. [LICENSE-ASSETS.md](LICENSE-ASSETS.md) has the details.
