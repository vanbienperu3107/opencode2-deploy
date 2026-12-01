#!/usr/bin/env bash
# Verify the running opencode2 container has every MCP server connected.
#
# This is the check that would have caught the outage this image fixes: the
# container was healthy, Compose was valid and the web UI answered, yet two MCP
# servers could not start because `node` was missing. Health checks alone do
# not see that, so a deploy must ask OpenCode which servers actually connected.
set -euo pipefail

CONTAINER="${CONTAINER:-opencode2-deploy-opencode2-1}"
EXPECTED="${EXPECTED:-7}"

in_container() { docker exec -e A="$AUTH" "$CONTAINER" sh -c "$1"; }

AUTH="$(docker exec "$CONTAINER" sh -c \
  'printf "opencode:%s" "$OPENCODE_SERVER_PASSWORD" | base64 -w0')"

# MCP servers are started lazily, so the list stays empty until a session
# exists. Creating one is what forces OpenCode to spawn them.
in_container 'wget -q -O /tmp/sess.json --header="Authorization: Basic $A" \
  --header="Content-Type: application/json" \
  --post-data="{\"title\":\"deploy mcp check\",\"location\":{\"directory\":\"/workspace/projects\"}}" \
  http://127.0.0.1:4096/api/session' >/dev/null

for _ in $(seq 1 30); do
  in_container 'wget -q -O /tmp/mcp.json --header="Authorization: Basic $A" \
    http://127.0.0.1:4096/api/mcp' >/dev/null || true
  connected="$(in_container 'node -e "
    const d = require(\"/tmp/mcp.json\").data || [];
    const st = s => (s.status && s.status.status) || s.status;
    console.log(d.filter(s => st(s) === \"connected\").length);
  "' 2>/dev/null || echo 0)"
  echo "  connected MCP servers: $connected/$EXPECTED"
  [ "$connected" -ge "$EXPECTED" ] && break
  sleep 5
done

if [ "${connected:-0}" -lt "$EXPECTED" ]; then
  echo "MCP servers that are not connected:" >&2
  in_container 'node -e "
    const d = require(\"/tmp/mcp.json\").data || [];
    const st = s => (s.status && s.status.status) || s.status;
    for (const s of d) if (st(s) !== \"connected\")
      console.log(\"  \" + s.name + \": \" + JSON.stringify(s.status));
  "' >&2 || true
  echo "::error::expected $EXPECTED connected MCP servers, got ${connected:-0}" >&2
  exit 1
fi

# The npx-launched server must run from the image, not from an npx cache in the
# state volume. The cache path ends in the same
# `node_modules/.bin/mcp-server-sequential-thinking`, so the leading space is
# what distinguishes the absolute `/node_modules` install from
# `/root/.npm/_npx/<hash>/node_modules`. Without it this assertion passes on
# the very image it is meant to reject.
if in_container 'ps -o args | grep -q " /node_modules/\.bin/mcp-server-sequential-thinking"'; then
  echo "  sequential-thinking running from the image layer"
else
  echo "::error::sequential-thinking is not running from /node_modules in the image" >&2
  in_container 'ps -o args | grep sequential | grep -v grep' >&2 || true
  exit 1
fi

# The same evidence from the other direction: an npx cache means some start
# resolved a package over the network instead of using the image.
if in_container '[ -d /root/.npm/_npx ]'; then
  echo "  note: /root/.npm/_npx exists in the state volume (stale cache from before this image)"
fi

SESSION="$(in_container 'node -e "console.log(require(\"/tmp/sess.json\").data.id)"' 2>/dev/null || true)"
if [ -n "$SESSION" ]; then
  in_container "wget -q -O /dev/null --method=DELETE \
    --header=\"Authorization: Basic \$A\" \
    http://127.0.0.1:4096/api/session/$SESSION" >/dev/null 2>&1 \
    && echo "  verification session removed" || true
fi

echo "  all $EXPECTED MCP servers connected"
