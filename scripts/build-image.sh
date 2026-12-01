#!/usr/bin/env bash
# Build the opencode2-tools image reproducibly.
#
# The upstream OpenCode release is read from docker-compose.yml so that this
# script and Compose can never disagree about which base is being built.
set -euo pipefail

cd "$(dirname "$0")/.."

# Resolve the repository from this script's own location: a caller invoking it
# by absolute path from another directory must get the same result.
REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"

OPENCODE_IMAGE="$(grep -oE 'OPENCODE_IMAGE: *\S+' docker-compose.yml | awk '{print $2}')"
TAG="${1:-$(grep -oE 'image: opencode2-tools:\S+' docker-compose.yml | cut -d: -f3-)}"

if [ -z "$OPENCODE_IMAGE" ] || [ -z "$TAG" ]; then
  echo "could not determine OPENCODE_IMAGE or tag from docker-compose.yml" >&2
  exit 1
fi

echo "base:   $OPENCODE_IMAGE"
echo "target: opencode2-tools:$TAG"

docker build \
  --build-arg "OPENCODE_IMAGE=$OPENCODE_IMAGE" \
  -t "opencode2-tools:$TAG" \
  -f Dockerfile .

docker image inspect "opencode2-tools:$TAG" \
  --format 'built {{.Id}} ({{len .RootFS.Layers}} layers)'
