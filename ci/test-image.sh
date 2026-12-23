#!/usr/bin/env bash
set -euo pipefail
image=${1:-renderer}
profile=$(mktemp)
trap 'rm -f "$profile"' EXIT
# Allow Chromium to create its own user, PID and network namespaces.
curl -fsSL --retry 3 https://raw.githubusercontent.com/moby/profiles/8c7b0d245fcc96dcb12ded02e1c2a976933cda90/seccomp/default.json -o "$profile"
[[ $(git hash-object "$profile") == 9c0fcd1c2ab524e1044af172b003b8b5563388f5 ]]
jq '.syscalls += [{"names":["clone","setns","unshare"],"action":"SCMP_ACT_ALLOW"}]' "$profile" > "$profile.json"
opts=(--init --security-opt "seccomp=$profile.json" --security-opt no-new-privileges)
trap 'rm -f "$profile" "$profile.json"' EXIT
docker run --rm "${opts[@]}" "$image" sh -ec 'test "$(id -u)" != 0; prove -v t'

tmp=$(mktemp -d)
cid=$(docker run --detach "${opts[@]}" -p 127.0.0.1::5000 "$image")
cleanup() {
    docker logs "$cid" || true
    docker rm -f "$cid" >/dev/null || true
    rm -f "$profile" "$profile.json"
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
