#!/usr/bin/env bash

set -euo pipefail

grep -Eq '^        OPENCODE_IMAGE: ghcr\.io/anomalyco/opencode:[0-9]+\.[0-9]+\.[0-9]+$' docker-compose.yml
# The deployed tag is the upstream version plus an optional image-recipe
# revision, e.g. 2.4.3-p1.1.
grep -Eq '^    image: opencode2-tools:[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$' docker-compose.yml
test ! -e .env
python3 scripts/validate-v2-contract.py etc-opencode/opencode.jsonc
python3 scripts/scan-secrets.py .
