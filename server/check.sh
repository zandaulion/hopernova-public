#!/usr/bin/env bash
# Tests a running Hopernova server from the inside out and says what is wrong and what to do.
# Changes nothing. Ends with exit code 0 only if people can play.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1

saved() { sed -n "s/^$1=//p" .env 2>/dev/null | tail -1 | sed -e 's/^"\(.*\)"$/\1/'; }
bad=0
ok() { printf 'OK    %s\n' "$1"; }
fail() { printf 'FAIL  %s\n      -> %s\n' "$1" "$2"; bad=1; }
finish() {
	if (( bad )); then echo "Not ready yet: fix the first FAIL, then run ./check.sh again."; exit 1; fi
	echo "Ready. Open $url in a browser, choose PLAY WITH FRIENDS, and send a friend the link."
	exit 0
}

[[ -f .env ]] || { fail "no .env here" "run ./setup.sh first"; finish; }
mode="$(saved MODE)" domain="$(saved DOMAIN)" port="$(saved WEB_PORT)"; port="${port:-8080}"
near="http://127.0.0.1:$port"
if [[ "$mode" == lan ]]; then
	ip="$(ip -4 route get 192.0.2.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')"
	url="http://${ip:-<this machine>}:$port/"
else
	url="https://$domain/"
fi

docker compose ps >/dev/null 2>&1 || { fail "Docker does not answer" "start Docker, or run this as a user who may use it (sudo ./check.sh)"; finish; }
services=(game web)
[[ "$mode" == domain ]] && services+=(https)
[[ "$mode" == tunnel ]] && services+=(tunnel)
running="$(docker compose ps --status running --services)"
for s in "${services[@]}"; do
	if grep -qx "$s" <<<"$running"; then ok "service $s is running"
	else fail "service $s is not running" "see why: docker compose logs --tail 40 $s"; fi
done
(( bad )) && finish

page="$(curl -fsS --max-time 10 "$near/" 2>&1)" && grep -q index.start.js <<<"$page" \
	&& ok "the game's page answers on $near" \
	|| { fail "the game's page does not answer on $near" "docker compose logs --tail 40 web"; finish; }

# Plays the first seconds of a match: two players, one game.
play() { docker compose exec -T -e HOPERNOVA_SERVER="$1" game \
	godot --headless --path /app --script res://scripts/net/server_check.gd 2>&1 </dev/null | grep '^CHECK' ; }
result="$(play ws://web:8080/ws)"
[[ "$result" == "CHECK OK"* ]] && ok "inside: ${result#CHECK OK: }" \
	|| { fail "the match server does not let players in (${result:-no answer})" "docker compose logs --tail 40 game web"; finish; }
if [[ "$mode" == lan ]]; then
	curl -fsS --max-time 10 "$url" 2>/dev/null | grep -q index.start.js && ok "$url answers from this machine" \
		|| { fail "$url does not answer" "WEB_BIND must be 0.0.0.0 in .env; run ./setup.sh again"; finish; }
	echo "NOTE  now open it on another device. If only this machine can, open TCP port $port in its firewall;"
	echo "      a virtual machine also needs a 'bridged' network."
	finish
fi

if [[ -z "$(getent ahosts "$domain")" ]]; then
	case "$mode" in
		tunnel) fail "$domain does not exist yet" "in Cloudflare's dashboard give the tunnel a public hostname $domain with the service http://web:8080" ;;
		*) fail "$domain does not exist yet" "at your domain's DNS settings add an A record for $domain with this machine's public address; it can take a few minutes" ;;
	esac
	finish
fi
ok "$domain has an address"

answer() { curl -sS -o /dev/null -w '%{http_code}' --max-time 20 "$url" 2>/dev/null; }
code="$(answer)"
if [[ "$code" != 200 && "$mode" =~ ^(domain|tunnel)$ ]]; then # the first certificate takes a moment
	echo "...   waiting up to a minute for $url"
	for _ in {1..12}; do sleep 5; code="$(answer)"; [[ "$code" == 200 ]] && break; done
fi
if [[ "$code" != 200 ]]; then
	case "$mode" in
		domain) hint="open ports 80 and 443 in this machine's firewall AND in the hosting company's; check that the A record is this machine's address; then: docker compose logs --tail 40 https" ;;
		tunnel) hint="check the public hostname's service is http://web:8080; then: docker compose logs --tail 40 tunnel" ;;
		*) hint="make your web server pass https://$domain/ to $near (docs/SELF_HOSTING.md has examples)" ;;
	esac
	why="$(curl -sS -o /dev/null --max-time 20 "$url" 2>&1 | head -1)"
	fail "$url answers ${code}${why:+ ($why)}" "$hint"; finish
fi
curl -fsS --max-time 20 "$url" | grep -q index.start.js && ok "$url shows the game" \
	|| { fail "$url shows something else" "the name points at another site; check DNS and your web server"; finish; }

headers=(-H "Connection: Upgrade" -H "Upgrade: websocket" -H "Sec-WebSocket-Version: 13" -H "Sec-WebSocket-Key: SG9wZXJub3ZhQ2hlY2shIQ==")
ws="$(curl -s --http1.1 -o /dev/null -w '%{http_code}' --max-time 4 "${headers[@]}" "${url}ws")"
[[ "$ws" == 101 ]] && ok "matches are reachable at wss://$domain/ws" \
	|| fail "https works, but wss://$domain/ws answers $ws instead of 101" "whatever is in front must pass WebSockets through (see your proxy's documentation)"
finish
