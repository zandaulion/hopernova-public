#!/usr/bin/env bash
# For the project's own tests: one visitor who hammers the running server is held back, and an
# address made up in X-Forwarded-For by a visitor does not get round it. Uses up this machine's
# allowance for about a minute.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
port="$(sed -n 's/^WEB_PORT=//p' .env)"
url="http://127.0.0.1:${port:-8080}"
headers=(-H "Connection: Upgrade" -H "Upgrade: websocket" -H "Sec-WebSocket-Version: 13" -H "Sec-WebSocket-Key: SG9wZXJub3ZhQ2hlY2shIQ==")
hammer() { # X-Forwarded-For to send; {} becomes the try's number
	seq 80 | xargs -P 20 -I{} curl -s -o /dev/null -w '%{http_code}\n' --max-time 1 "${headers[@]}" -H "X-Forwarded-For: $1" "$url/ws" | sort | uniq -c || true
}
held_back() { # what, answers
	echo "$1:"; echo "$2"
	grep -q ' 101$' <<<"$2" || { echo "FAIL: nobody got in"; exit 1; }
	(( $(awk '$2 == 429 { print $1 }' <<<"$2") >= 30 )) || { echo "FAIL: not held back"; exit 1; }
}
held_back "80 tries from one address" "$(hammer 203.0.113.7)"
# The proxy in front appends the real address, so the last one counts.
held_back "80 tries from one address that claims to be 80 others" "$(hammer '198.51.100.{}, 203.0.113.8')"
held_back "80 tries from one IPv6 network" "$(hammer '2001:db8:1:2::{}')"
held_back "80 more, written in full" "$(hammer '2001:db8:1:3:a:b:c:{}')"
other="$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 "${headers[@]}" -H 'X-Forwarded-For: 203.0.113.99' "$url/ws" || true)"
[[ "$other" == 101 ]] || { echo "FAIL: another visitor was held back too ($other)"; exit 1; }
[[ "$(curl -s -o /dev/null -w '%{http_code}' "$url/stats/history.json")" == 404 ]] || { echo "FAIL: more than live.json is served"; exit 1; }
other="$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 "${headers[@]}" -H 'X-Forwarded-For: 2001:db8:1:4::1' "$url/ws" || true)"
[[ "$other" == 101 ]] || { echo "FAIL: another IPv6 visitor was held back too ($other)"; exit 1; }
docker compose stop game >/dev/null # breakdowns must not write addresses down either
curl -s -o /dev/null --max-time 10 "${headers[@]}" -H 'X-Forwarded-For: 203.0.113.50' "$url/ws" || true
docker compose start game >/dev/null
! docker compose logs web 2>&1 | grep -E '203\.0\.113|198\.51\.100|2001:db8' || { echo "FAIL: a visitor's address is in the log"; exit 1; }
echo "OK: one visitor is held back, others are not."
