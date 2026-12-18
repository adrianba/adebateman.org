#!/bin/sh
set -eu

image="${1:?Usage: test-nginx.sh IMAGE}"
container=$(docker run -d --rm -p 127.0.0.1::80 \
    --read-only \
    --tmpfs /var/cache/nginx --tmpfs /var/run --tmpfs /tmp \
    --cap-drop ALL --cap-add CHOWN --cap-add SETUID --cap-add SETGID --cap-add NET_BIND_SERVICE \
    --security-opt no-new-privileges \
    "$image")
trap 'docker stop "$container" >/dev/null' EXIT
port=$(docker port "$container" 80/tcp | head -n 1)
base="http://$port"

docker exec "$container" nginx -t
curl -sS --retry 10 --retry-all-errors --retry-delay 1 --max-time 2 -o /dev/null "$base/healthz"
docker exec "$container" wget -q --spider http://127.0.0.1/healthz

fail() {
    echo "$*" >&2
    exit 1
}

check() {
    host=$1
    path=$2
    expected_status=$3
    expected_location=$4
    response=$(curl -sS -D - -o /dev/null -H "Host: $host" \
        -H 'X-Forwarded-Proto: https' "$base$path" | tr -d '\r')
    status=$(printf '%s\n' "$response" | awk 'NR == 1 {print $2}')
    location=$(printf '%s\n' "$response" | awk 'tolower($1) == "location:" {print $2}')
    if [ "$status" != "$expected_status" ] || [ "$location" != "$expected_location" ]; then
        fail "Unexpected response for $host$path: status=$status location=$location"
    fi
    case "$location" in
        http://*) fail "Insecure Location for $host$path: $location" ;;
    esac
}

header() {
    curl -sS -D - -o /dev/null -H "Host: $1" "$base$2" | tr -d '\r' |
        awk -v h="$3" 'tolower($1) == tolower(h) ":" {sub(/^[^:]*: */, ""); print}'
}

check localhost /healthz 200 ''
check unknown.example /healthz 200 ''
check unknown.example / 404 ''

check adebateman.org / 200 ''
check adebateman.org /index.html 200 ''
check adebateman.org /images/arrow-left.png 200 ''
check adebateman.org /BingSiteAuth.xml 200 ''
check adebateman.org '/missing?x=1' 301 'https://adebateman.org/'
check adebateman.org /404.html 301 'https://adebateman.org/'
check adebateman.org /web.config 403 ''
check adebateman.org /images 301 '/images/'
check adebateman.org /images/ 403 ''

for host in www.adebateman.org adrianbateman.org www.adrianbateman.org \
    legallysignificant.com www.legallysignificant.com \
    bloghound.com www.bloghound.com lostcake.com www.lostcake.com; do
    check "$host" '/a/b?q=1&r=2' 301 'https://adebateman.org/a/b?q=1&r=2'
    check "$host" / 301 'https://adebateman.org/'
done

[ "$(header adebateman.org / cache-control)" = 'public, max-age=7200' ] || fail 'missing cache-control'
[ "$(header adebateman.org / x-xss-protection)" = '1; mode=block' ] || fail 'missing X-Xss-Protection'
[ "$(header adebateman.org / content-type)" = 'text/html' ] || fail 'wrong content-type for /'
[ "$(header adebateman.org /BingSiteAuth.xml content-type)" = 'text/xml' ] || fail 'wrong content-type for xml'
for h in x-frame-options x-content-type-options referrer-policy strict-transport-security; do
    [ -z "$(header adebateman.org / "$h")" ] || fail "unexpected $h header (set by Traefik)"
done
[ -z "$(header adebateman.org / server | grep '[0-9]')" ] || fail 'server version exposed'

echo 'nginx checks passed'
