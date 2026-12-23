#!/usr/bin/env bash
set -euo pipefail
image=${1:-renderer}
docker run --rm --init "$image" sh -ec 'test "$(id -u)" != 0; prove -v t'

tmp=$(mktemp -d)
cid=$(docker run --detach --init -p 127.0.0.1::5000 "$image")
cleanup() {
    docker logs "$cid" || true
    docker rm -f "$cid" >/dev/null || true
    rm -rf "$tmp"
}
trap cleanup EXIT
url="http://$(docker port "$cid" 5000/tcp)/render/mermaid"
curl --retry 8 --retry-connrefused --retry-delay 1 -sS --max-time 5 -o /dev/null "$url"

post() {
    curl -sS --max-time 40 -H 'Content-Type: text/plain' --data-binary "$1" \
        -o "$tmp/body" -w '%{http_code} %{content_type}' "$url"
}
result=$(post @t/example.mmd)
echo "Valid input: $result"
[[ "$result" == '200 image/svg+xml' ]]
grep -q '<svg' "$tmp/body"
grep -q 'Return HTML' "$tmp/body"

result=$(post $'flowchart TD\n    A[Start] --> B[Something is wrong\n    B --> C[End]')
echo "Invalid input: $result"
[[ "$result" == '422 text/plain'* ]]
grep -qi 'parse error' "$tmp/body"
if grep -Eq $'\033|Parser[.]parseError|node_modules|^[[:space:]]+at ' "$tmp/body"; then
    echo 'Unexpected terminal escapes or stack trace in response' >&2
    exit 1
fi
