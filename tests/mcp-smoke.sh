#!/usr/bin/env bash
# Verify that every runtime dependency the MCP servers need is present in the
# image itself, with the package registry unreachable.
#
# This is the regression test for the outage this image fixes: `node` was only
# ever installed by hand into a container's writable layer, so recreating the
# container silently removed it and the npx-based MCP servers stopped starting.
set -euo pipefail

# Resolve the repository from this script's own location: a caller invoking it
# by absolute path from another directory must get the same result.
REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

IMG="${1:?usage: mcp-smoke.sh <image>}"
INIT='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"smoke","version":"1"}}}'
pass=0; fail=0
check() {
  if [ "$2" = PASS ]; then printf '  %-54s PASS\n' "$1"; pass=$((pass+1))
  else printf '  %-54s FAIL\n' "$1"; fail=$((fail+1)); fi
}

# --network none is the whole point: it proves startup needs no download.
run_offline() { docker run --rm --network none -w /workspace/projects --entrypoint sh "$IMG" -c "$1" 2>/dev/null; }

for bin in node npm npx opencode git ssh jq gh; do
  out="$(run_offline "command -v $bin >/dev/null && echo ok" || true)"
  [ "$out" = ok ] && check "runtime present: $bin" PASS || check "runtime present: $bin" FAIL
done

# Pinned versions must match what the lockfile and Dockerfile declare, so an
# unnoticed base-image bump cannot change the Node major under the MCP servers.
want_node="v$(grep -oE 'NODEJS_VERSION=[0-9.]+' "$REPO/Dockerfile" | cut -d= -f2)"
got_node="$(run_offline 'node -v' || true)"
[ "$got_node" = "$want_node" ] && check "node pinned at $want_node" PASS || check "node is $got_node, expected $want_node" FAIL

# The two npx-launched servers, using the exact specs Zenox invokes.
out="$(run_offline "printf '%s\n' '$INIT' | timeout 20 npx -y @modelcontextprotocol/server-sequential-thinking | grep -c serverInfo" || true)"
[ "$out" = 1 ] && check "sequential-thinking starts offline" PASS || check "sequential-thinking starts offline" FAIL

out="$(run_offline 'timeout 20 npx -y mcp-remote --help >/dev/null 2>&1 && echo ok' || true)"
[ "$out" = ok ] && check "exa (mcp-remote) starts offline" PASS || check "exa (mcp-remote) starts offline" FAIL

# An _npx directory would mean npx fell back to a registry download.
out="$(run_offline '[ -d /root/.npm/_npx ] && echo used || echo clean' || true)"
[ "$out" = clean ] && check "no registry download at startup" PASS || check "no registry download at startup" FAIL

printf '\n  %d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
