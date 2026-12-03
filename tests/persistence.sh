#!/usr/bin/env bash
# Verify the image's dependencies survive the container lifecycle events that
# used to break them: restart, force-recreate, and a completely fresh container
# with empty volumes.
#
# Uses throwaway containers and volumes only; it never touches production.
set -euo pipefail

IMG="${1:?usage: persistence.sh <image>}"
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"persist","version":"1"}}}'
NAME=p1-persist-$$
VOL_STATE=${NAME}_state
VOL_WS=${NAME}_ws
pass=0; fail=0
check() {
  if [ "$2" = PASS ]; then printf '  %-54s PASS\n' "$1"; pass=$((pass+1))
  else printf '  %-54s FAIL\n' "$1"; fail=$((fail+1)); fi
}
cleanup() {
  docker rm -f "$NAME" >/dev/null 2>&1 || true
  docker volume rm "$VOL_STATE" "$VOL_WS" >/dev/null 2>&1 || true
}
trap cleanup EXIT

docker volume create "$VOL_STATE" >/dev/null
docker volume create "$VOL_WS" >/dev/null

start() {
  docker run -d --name "$NAME" --network none \
    -v "$VOL_STATE":/root -v "$VOL_WS":/workspace/projects \
    -w /workspace/projects --entrypoint sh "$IMG" -c 'sleep 600' >/dev/null
}

deps_ok() {
  docker exec -w /workspace/projects "$NAME" sh -c \
    "command -v node >/dev/null && printf '%s\n' '$INIT' | timeout 20 npx -y @modelcontextprotocol/server-sequential-thinking 2>/dev/null | grep -q serverInfo && echo ok" 2>/dev/null || true
}

start
[ "$(deps_ok)" = ok ] && check "deps work in a fresh container" PASS || check "deps work in a fresh container" FAIL

docker restart -t 5 "$NAME" >/dev/null; sleep 2
[ "$(deps_ok)" = ok ] && check "deps survive docker restart" PASS || check "deps survive docker restart" FAIL

# The regression scenario: the container is destroyed and rebuilt from the
# image while the named volumes are kept.
docker rm -f "$NAME" >/dev/null; start; sleep 2
[ "$(deps_ok)" = ok ] && check "deps survive force-recreate (volumes kept)" PASS || check "deps survive force-recreate" FAIL

# Prove the dependencies come from the image and not from the state volume,
# by mounting an empty volume over /root.
docker rm -f "$NAME" >/dev/null
docker volume rm "$VOL_STATE" >/dev/null; docker volume create "$VOL_STATE" >/dev/null
start; sleep 2
[ "$(deps_ok)" = ok ] && check "deps work with an empty state volume" PASS || check "deps work with an empty state volume" FAIL

printf '\n  %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
