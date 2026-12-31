# Contributing

Bug reports and small fixes are welcome. For anything bigger, open an issue first, so nobody
works for nothing.

1. Get Godot 4.8 and read [docs/DEVELOPING.md](docs/DEVELOPING.md).
2. Change one thing at a time. A change to the rules needs a test in `tests/`.
3. Run `GODOT_BIN=/path/to/godot tools/run-tests.sh`; everything must pass.
4. Open a pull request that says what changes for the player.

This repository is a copy of the one the official game is made from. An accepted change is put in
there under your name and comes back here with the next release, so the pull request itself is
closed, not merged.

Things to keep in mind:

- Children play this. No chat, ads, tracking or links out of the game. Playing alone must
  never use the network.
- Players do not all update on the same day. An older game must still get into a match, or be
  told to update: see "Older games" in [AGENTS.md](AGENTS.md).
- Every text on the screen needs all its translations (`python3 tools/i18n.py check` says what is missing).
- Never commit keys, passwords, `.env` files, or anything personal.
- Your code comes under the [MIT licence](LICENSE), your pictures under CC BY 4.0. Only send
  sounds and pictures that you may license that way, and say how they were made.
