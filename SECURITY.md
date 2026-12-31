# Security

Please report a security problem **privately**: on GitHub, *Security → Report a vulnerability*,
or by e-mail to zandaulion@gmail.com. Do not open a public issue for it. Say what an attacker
could do and how to see it happen.

Of interest are the match server (`scripts/net/`), the server package (`server/`), the browser
page and the build scripts. Do not test against `play.hopernova.space`: children play there.
`server/setup.sh --mode lan` gives you a server of your own to test in a few minutes.

Fixes go into the newest release only. If you run a server, follow the releases (*Watch →
Custom → Releases*) and update as [docs/SELF_HOSTING.md](docs/SELF_HOSTING.md#updating) says.

What was checked before the first release, what was found and what remains:
[docs/AUDIT.md](docs/AUDIT.md).
