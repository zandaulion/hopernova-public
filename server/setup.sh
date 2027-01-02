#!/usr/bin/env bash
# Sets up a Hopernova server on this machine: asks a few questions, writes .env, starts the
# containers and tests them. Safe to run again: it keeps what you do not change.
#
#   ./setup.sh                                  asks
#   ./setup.sh --yes --mode domain --domain play.example.org --operator "Sam" --email sam@example.org
#   ./setup.sh --yes --mode lan --operator "Sam" --email sam@example.org
#   ... --mode proxy --domain ...               you already have a web server for HTTPS
#   TUNNEL_TOKEN=... ./setup.sh --yes --mode tunnel --domain ...    (a token is never an argument)
#   --open-games yes|no   lan only: new games are listed for everyone on the network, no code needed
#   --port N      where the web service listens for proxy and lan (default 8080)
#   --build       build the images from this checkout instead of downloading them
#   --no-start    only write .env
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }
# One setting out of .env, without running the file.
saved() { [[ -f .env ]] && sed -n "s/^$1=//p" .env | tail -1 | sed -e 's/^"\(.*\)"$/\1/' || true; }

mode="$(saved MODE)" domain="$(saved DOMAIN)" operator="$(saved OPERATOR_NAME)" email="$(saved CONTACT_EMAIL)"
port="$(saved WEB_PORT)" open_games="$(saved OPEN_GAMES)" token="${TUNNEL_TOKEN:-$(saved TUNNEL_TOKEN)}"
[[ "$domain" == hopernova.example.org ]] && domain=""
ask=1 build=0 start=1 open_asked=0
while [[ $# -gt 0 ]]; do
	case "$1" in
		--yes) ask=0 ;;
		--build) build=1 ;;
		--no-start) start=0 ;;
		--mode|--domain|--operator|--email|--port)
			[[ $# -ge 2 ]] || die "$1 needs a value"
			printf -v "${1#--}" '%s' "$2"; shift ;;
		--open-games)
			[[ $# -ge 2 ]] || die "$1 needs a value"
			open_games="$2" open_asked=1; shift ;;
		-h|--help) sed -n '2,/^set -euo/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; exit 0 ;;
		*) die "unknown option $1 (see --help)" ;;
	esac
	shift
done

prompt() { # variable, question, default
	local answer
	read -r -p "$2${3:+ [$3]}: " answer || die "no answer (use --yes with options when nobody can type)"
	printf -v "$1" '%s' "${answer:-$3}"
}

if (( ask )); then
	say "How will players reach this server?"
	say "  domain  this machine has a public address, and a domain name points at it"
	say "  tunnel  at home without a public address, through a free Cloudflare Tunnel"
	say "  proxy   I already run a web server with HTTPS here"
	say "  lan     only on the network at home"
	prompt mode "domain, tunnel, proxy or lan" "${mode:-domain}"
	[[ "$mode" == lan ]] || prompt domain "Domain name players will open" "$domain"
	[[ "$mode" != lan ]] || prompt open_games "Show every new game to everyone on this network, so that nobody needs a code? yes or no" "${open_games:-no}"
	prompt operator "Your name or your group's, for the privacy page" "$operator"
	prompt email "Contact e-mail, for the privacy page and certificates" "$email"
	if [[ "$mode" == tunnel && -z "$token" ]]; then
		read -r -s -p "Cloudflare tunnel token (not shown): " token; say ""
	fi
fi

domain="${domain,,}"; domain="${domain#https://}"; domain="${domain#http://}"; domain="${domain%%/*}"
port="${port:-8080}"
[[ "$mode" =~ ^(domain|tunnel|proxy|lan)$ ]] || die "the mode must be domain, tunnel, proxy or lan"
if [[ "$mode" != lan ]]; then
	[[ "$domain" =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]] || die "'$domain' is not a domain name (example: play.example.org)"
else
	domain=""
fi
case "${open_games,,}" in y|yes) open_games=yes ;; n|no|"") open_games=no ;; *) die "open games: yes or no, not '$open_games'" ;; esac
if [[ "$mode" != lan && "$open_games" == yes ]]; then
	(( ! open_asked )) || die "--open-games is for a network at home (lan): here the whole internet would see the games. docs/SELF_HOSTING.md, \"Games everyone can join\""
	open_games=no
	say "Note: games are for friends only again: this server is not only for the network at home any more."
fi
[[ "$email" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || die "'$email' is not an e-mail address"
[[ -n "$operator" ]] || die "an operator name is needed for the privacy page"
# It goes into .env, a web server's settings and a page: keep it to plain characters.
[[ ! "$operator" =~ [\'\"\\\$\<\>\;\{\}\`\&\#] ]] || die "the operator name may not contain quotes or any of \\ \$ < > ; { } & #"
[[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1024 && port <= 65535 )) || die "the port must be between 1024 and 65535"
if [[ "$mode" == tunnel ]]; then
	[[ "$token" =~ ^[A-Za-z0-9+/=_-]{40,}$ ]] || die "MODE=tunnel needs the token from Cloudflare's dashboard (docs/SELF_HOSTING.md)"
fi

umask 077 # .env can hold the tunnel's token
[[ -f .env ]] || cp .env.example .env
chmod 600 .env
put() { # setting, value: replaces the line or adds it
	SET_KEY="$1" SET_VALUE="$2" awk '
		BEGIN { k = ENVIRON["SET_KEY"]; v = ENVIRON["SET_VALUE"] }
		index($0, k "=") == 1 { if (!done) print k "=" v; done = 1; next }
		{ print }
		END { if (!done) print k "=" v }' .env > .env.new
	chmod 600 .env.new && mv .env.new .env
}
put MODE "$mode"
case "$mode" in domain|tunnel) put COMPOSE_PROFILES "$mode" ;; *) put COMPOSE_PROFILES "" ;; esac
put DOMAIN "$domain"
put OPERATOR_NAME "\"$operator\""
put CONTACT_EMAIL "$email"
put TUNNEL_TOKEN "$([[ "$mode" == tunnel ]] && printf %s "$token" || true)"
put WEB_BIND "$([[ "$mode" == lan ]] && echo 0.0.0.0 || echo 127.0.0.1)"
put WEB_PORT "$port"
# Own builds get names of their own, so that downloading a release never replaces them unnoticed.
put OPEN_GAMES "$open_games"
put GAME_IMAGE "$( (( build )) && echo hopernova-own/server || true)"
put WEB_IMAGE "$( (( build )) && echo hopernova-own/web || true)"
say "Wrote $(pwd)/.env"
if [[ "$mode" == lan ]]; then
	ip="$(ip -4 route get 192.0.2.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')" || ip=""
	if [[ -n "$ip" && ! "$ip" =~ ^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.) ]]; then
		say "WARNING: this machine is on the internet ($ip). With 'lan' anybody there can open the game, without HTTPS."
		say "         Docker opens the port even if ufw is on. Use --mode domain here."
		[[ "$open_games" == no ]] || say "         Strangers would also see every new game and could join it: ./setup.sh --yes --open-games no"
	fi
fi
(( start )) || exit 0

command -v docker >/dev/null || die "Docker is not installed. See https://docs.docker.com/engine/install/ and run this again."
docker compose version >/dev/null 2>&1 || die "this Docker has no 'docker compose'. Install the docker-compose-plugin package."
docker info >/dev/null 2>&1 || die "cannot talk to Docker. Is it running, and may this user use it? (try: sudo ./setup.sh)"

if (( build )); then
	docker buildx version >/dev/null 2>&1 || die "building needs the docker-buildx-plugin package"
	say "Building the images from this checkout (about 2 GB of downloads the first time)..."
	docker compose build --pull # with the newest base images: they bring the security fixes
	docker compose pull --ignore-buildable
	# Only the official repository has the folder public/, and with it the official sounds.
	[[ -d ../public ]] || say "Note: built from this repository, the game has simple stand-in sounds, not the official ones: docs/SOUNDS.md"
else
	say "Downloading the images..."
	docker compose pull || die "could not download the images. Check the connection, or build them: ./setup.sh --build"
fi
docker compose up -d --remove-orphans --wait --wait-timeout 180 \
	|| { docker compose ps; docker compose logs --tail 30; die "a service did not start; its last lines are above"; }
exec ./check.sh
