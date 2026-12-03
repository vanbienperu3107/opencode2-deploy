# The deployed image is this repository's OpenCode release plus the CLI
# tooling the agent needs. The base pin is supplied by Compose so the
# auto-update workflow only has to rewrite one place.
ARG OPENCODE_IMAGE=ghcr.io/anomalyco/opencode:2.3.2
FROM ${OPENCODE_IMAGE}

USER root

# Take the Alpine security fixes the upstream base has not rebuilt with yet
# (busybox, openssl, ...); the security workflow fails on fixed HIGH CVEs.
RUN apk upgrade --no-cache

# Alpine 3.24 ships exactly the Node.js LTS and npm that the npx-based MCP
# servers were previously given by hand, so apk is the right installer here:
# it needs no extra toolchain, comes from the same mirror as the rest of the
# image, and `apk policy` offers a single candidate version to pin against.
# Versions are pinned with `=` so a rebuild either reproduces this image or
# fails loudly instead of drifting to a new major release.
ARG NODEJS_VERSION=24.22.3-r0
ARG NPM_VERSION=11.12.1-r0

RUN apk add --no-cache \
    openssh-client \
    jq \
    github-cli \
    git \
    ncurses-terminfo-base \
    "nodejs=${NODEJS_VERSION}" \
    "npm=${NPM_VERSION}"

# MCP server packages are baked into the image instead of downloaded at startup.
#
# Zenox launches two MCP servers with an `npx -y <package>` command:
#   exa                  -> npx -y mcp-remote ...
#   sequential-thinking  -> npx -y @modelcontextprotocol/server-sequential-thinking
#
# Unmodified, `npx -y` resolves those specs against the npm registry on every
# container start, so a working container depends on the registry being up and
# on whichever version it serves that day.
#
# The install therefore goes to /node_modules, the root of Node's resolution
# walk. npx checks for an already-installed package by walking `node_modules`
# upward from the working directory, so a tree at / is found from any cwd,
# including the production working_dir /workspace/projects. PATH alone is not
# enough: npx only matches PATH when the package name equals the binary name,
# which is true for `mcp-remote` but not for the scoped sequential-thinking
# package, whose binary is `mcp-server-sequential-thinking`.
#
# / is an image layer and is not shadowed by the opencode2_state (/root) or
# opencode2_workspace (/workspace/projects) volumes, so the packages survive
# container recreation without any volume carrying them.
COPY mcp-deps/package.json mcp-deps/package-lock.json /
RUN npm ci --prefix / --omit=dev --no-audit --no-fund \
    && npm cache clean --force

# Fail the build if anything the MCP servers need is missing, so a broken
# image can never be tagged, published or deployed. The npx checks exercise
# the exact specs Zenox launches, with the registry made unreachable, which
# is what proves startup no longer depends on a download.
RUN set -eu; \
    mkdir -p /workspace/projects; \
    cd /workspace/projects; \
    node --version; npm --version; npx --version; opencode --version; \
    test -x /node_modules/.bin/mcp-remote; \
    test -x /node_modules/.bin/mcp-server-sequential-thinking; \
    export npm_config_offline=true; \
    npx -y mcp-remote --help >/dev/null 2>&1; \
    printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"build-check","version":"1"}}}' \
      | npx -y @modelcontextprotocol/server-sequential-thinking \
      | grep -q serverInfo
