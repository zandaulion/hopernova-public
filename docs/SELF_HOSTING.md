# A Hopernova server of your own

You get the whole thing: the game in a browser at your address, and the matches behind it.
Friends open a link and play; nobody installs anything. For phone apps that use your server,
continue with [BUILD_APPS.md](BUILD_APPS.md).

**In a hurry, or not a Linux person?** Give an AI helper that can use a terminal (Claude Code,
for example) this repository and say: *"Read AGENTS.md and set up a Hopernova server for me."*

## What you need

- **A Linux machine that stays on**, Intel/AMD or ARM (a Raspberry Pi 4 or 5 with a 64-bit
  system works): 2 GB of memory and 2 GB of free disk; 10 GB if you build it yourself.
- **[Docker](https://docs.docker.com/engine/install/)** with its compose plugin.
- **A way in**, one of:

| Mode | When | You also need |
|---|---|---|
| `domain` | A rented server, or any machine with a public address | A domain name (free ones, such as DuckDNS, work too) whose A record is the machine's address; ports 80 and 443 open |
| `tunnel` | At home. Nothing to open on your router | A domain that uses Cloudflare (the free plan is enough) |
| `proxy` | You already run a web server with HTTPS | Four lines in its settings |
| `lan` | Only for the people on your home network | Nothing |

## Set it up

From a release (*Releases → hopernova-server-….tar.gz*):

```bash
tar -xzf hopernova-server-*.tar.gz && cd hopernova-server-*/
./setup.sh
```

Or from this repository, building everything yourself (2–15 minutes):

```bash
git clone https://github.com/zandaulion/hopernova-public.git && cd hopernova-public/server
./setup.sh --build
```

**The two sound different.** The release has the official sounds. What you build has simple
stand-ins, because the official ones may not be shared as separate files; [SOUNDS.md](SOUNDS.md)
shows how to make a similar set. The game is the same otherwise.

It asks a few questions, starts the server and tests it: two make-believe players meet in a
match. The last line is either `Ready. Open https://…` or what to fix. Without questions:

```bash
./setup.sh --yes --mode domain --domain play.example.org --operator "Sam" --email sam@example.org
./setup.sh --yes --mode lan --operator "Sam" --email sam@example.org
```

The operator name and e-mail are public: they appear on `/privacy.html`, because players must be
able to ask somebody about their data. `./setup.sh --help` lists every option. Answers are kept
in `.env`; run it again to change them.

`./check.sh` repeats the test whenever you like, and says what is wrong and what to do.

## The four ways in

### domain

At your domain's DNS settings add an **A record** for the name (say `play.example.org`) with the
machine's public address. Open **TCP 80 and 443** (and UDP 443) in the machine's firewall and,
with a rented server, in the hosting company's control panel too. The certificate is fetched and
renewed by itself.

### tunnel

1. In the [Cloudflare dashboard](https://one.dash.cloudflare.com/): *Networks → Tunnels →
   Create a tunnel → Cloudflared*. Give it a name.
2. Copy the **token**: the long text after `--token` in the command it shows. Do not run that
   command. The token is a password for the tunnel.
3. Add a **public hostname**: your name (`play.example.org`), type `HTTP`, URL `web:8080`.
4. `./setup.sh`, choose `tunnel`, and paste the token when asked. It is not shown.

### proxy

The game listens on `127.0.0.1:8080` (change it with `--port`). Pass your name to it,
WebSockets and the visitor's address included, or the limits below treat everybody as one
visitor.

Caddy does both by itself:

```
play.example.org {
	reverse_proxy 127.0.0.1:8080
}
```

nginx, inside the `server` block that has your certificate:

```nginx
location / {
	proxy_pass http://127.0.0.1:8080;
	proxy_http_version 1.1;
	proxy_set_header Host $host;
	proxy_set_header Upgrade $http_upgrade;
	proxy_set_header Connection "upgrade";
	proxy_set_header X-Forwarded-For $remote_addr;
	proxy_read_timeout 1h;
}
```

### lan

Open `http://<the machine's address>:8080/`; `./check.sh` prints it. There is no HTTPS, so
use it only at home. Apps cannot use it: phones refuse unencrypted connections.
**Not on a rented server:** the port would be open to the whole internet, and Docker opens it even
where `ufw` is on.

- Try it from a second device. If it only opens on the server itself, its firewall is closed: for
  example `sudo ufw allow 8080/tcp`, or `sudo firewall-cmd --add-port=8080/tcp --permanent
  && sudo firewall-cmd --reload`. Guest Wi-Fi often keeps devices apart, too.
- The address can change when the router restarts. Reserve it for the machine in the router's
  settings (often called *DHCP reservation* or *static lease*).

## Playing

Open your address, choose **PLAY WITH FRIENDS → START!** and then **COPY LINK**. Whoever opens
the link lands in your game. The four letters work too. On an iPhone, *Share → Add to Home
Screen* gives the game an icon.

### Games everyone can join

With `lan`, the setup asks whether to show every new game to everyone on the network. Say *yes* for
a home, a class or a club: open **PLAY WITH FRIENDS** and every game is there with a **JOIN**
button, no code or link needed. Whoever starts a game can still choose FRIENDS ONLY, and can send
somebody away. To change it later, run `./setup.sh` again, or:

```bash
./setup.sh --yes --open-games yes      # or no
```

On a server with a public address the setup doesn't offer this: anybody who finds the address could
join. If everybody who has the address may see and join, switch on
`open_games` and `usual_open` by hand ([MATCH_TUNING.md](MATCH_TUNING.md)).

## Living with it

All of these run in the folder with `setup.sh`:

| | |
|---|---|
| Is it well? | `./check.sh` |
| What does it say? | `docker compose logs --tail 50` |
| Who is playing? | `/stats/live.json` at your address: numbers, no names, and the codes of games opened to everyone |
| Let hosts open a game to everyone? | Off at first. At home: [Games everyone can join](#games-everyone-can-join); elsewhere `open_games=true`, see [MATCH_TUNING.md](MATCH_TUNING.md) |
| Stop / start | `docker compose stop` / `docker compose up -d --wait` |
| Remove it, results included | `docker compose down --volumes` |

It starts again by itself after a reboot.

### Changing the rules

Prices of powers, fuel, AI pilots, what a new game starts with: [MATCH_TUNING.md](MATCH_TUNING.md).
No restart, no new app.

### Updating

Matches in play end when the server restarts. From a release: `docker compose pull && docker
compose up -d --wait`. From the repository: `git pull && ./setup.sh --yes --build`. Without git: download the new version,
copy `server/.env` from the old folder into the new one, and run `./setup.sh --yes --build` there.
Old build leftovers go with `docker builder prune`. To stay on one version, set `HOPERNOVA_VERSION=1.2.3` in `.env`.

Browser players always get the version that fits. Apps you built keep working after an update;
if one day an app is too old, it tells the player to update it.

### Backup

The leaderboard, and the rules you changed:

```bash
docker compose exec -T game tar -cf - -C /data . > hopernova-backup.tar
```

### Limits

Set in `.env`, then `docker compose up -d --wait`:

- `JOINS_PER_MINUTE` (60) and `CONNECTIONS_PER_ADDRESS` (40), per visitor's address. A school or
  a club shares one address: raise them if many play from one place.
- `GAME_CPUS` (2): processor cores for matches.

The server itself stops at 300 players and 60 matches. A small rented machine is enough for a
group of friends.

### Privacy and safety

- The server keeps a random device id, a made-up pilot name and match totals for the
  leaderboard. No accounts, no chat, no tracking, no addresses in the logs.
- You are the one responsible for that data. Read `/privacy.html` on your server and check that
  it is true for you; if you put anything else in front, such as Cloudflare, it sees the
  visitors' addresses.
- `.env` can hold the tunnel's token. Never share or commit it.
- Keep the machine and Docker up to date, and update the game now and then even if nothing seems
  new: that also brings the security fixes of nginx, Caddy and the system inside the images.
- A game in play needs only its four letters to join. Share the link with friends, not in public.

## When something is wrong

Run `./check.sh` first: it names the first thing that fails. Common ones:

| It says | Usually |
|---|---|
| Works on the server, not on other devices (`lan`) | A firewall, guest Wi-Fi, or a virtual machine without a *bridged* network |
| Cannot talk to Docker | `sudo ./setup.sh`, or add your user to the `docker` group and log in again (whoever is in it can do anything on the machine) |
| The name does not exist yet | The DNS record is missing or a few minutes old |
| HTTPS answers 000 | Port 80 or 443 is closed, in the machine or at the hosting company |
| HTTPS answers 502 or 530 (tunnel) | The public hostname's URL is not `web:8080` |
| `/ws` answers 400 or 404 | Your own proxy does not pass WebSockets |
| Port is already in use | Another web server is running: use `--mode proxy` |
| Could not download the images | `./setup.sh --build` makes them here, with stand-in sounds |
