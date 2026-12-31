# Licences of what is not code

The code and the text in this repository are under the [MIT licence](LICENSE). Pictures,
sounds, fonts and the name have their own terms:

| What | Where | Terms |
|---|---|---|
| Models and paintings | `assets/models/`, `assets/textures/` | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/): use and change them, also commercially, and credit "Hopernova by Zandaulion" with a link to the licence and a note of your changes |
| Sounds | `assets/audio/` in the public repository | [MIT](LICENSE), like the code. The official game has other sounds, see below |
| Fonts | `assets/fonts/` | [SIL Open Font License](assets/fonts/OFL-Noto.txt) |
| Name, icon, screenshots | `icons/`, `icon.svg`, `site/img/` | All rights reserved, see below |

## Sounds

The sounds in the public repository are simple stand-ins, computed by
`tools/sounds/placeholders.py`.

The official game has sounds made with ElevenLabs, and so do the ready-made server packages and
images on the official releases page. **A game built from the public repository does not sound the
same.** The ElevenLabs sounds are **not** under MIT or CC BY: play them and pass them on only as part of the game, never
as separate files. [docs/SOUNDS.md](docs/SOUNDS.md) shows how to make a similar set of your own.

## Name and icon

"Hopernova" and its icon belong to the official game.

- **Running a server** with the game as it is: keep the name and the icon.
- **Publishing a game or an app of your own** made from this code, changed or not, in a store
  or anywhere else: give it another name, icon and store pictures. You may say that it is
  "based on Hopernova".

[docs/BUILD_APPS.md](docs/BUILD_APPS.md) shows where the name and icon are set.

## Engine

The game runs on [Godot Engine](https://godotengine.org/license), MIT licence, which is part
of every build and container.
