# opencode2-tools image

The container image that runs the OpenCode agent: the upstream OpenCode release
plus the CLI tooling and MCP server packages the agent depends on.

## Why this image exists

OpenCode's agent reaches its MCP servers through processes it spawns at startup.
Two of them are launched by Zenox as `npx -y <package>`, so they need Node.js and
their packages present *before* OpenCode starts. For a period those dependencies
existed only because someone had installed them by hand inside a running
container, which meant:

- recreating the container silently removed `node`, and the `exa` and
  `sequential-thinking` MCP servers stopped working with no error at the
  Compose or image level;
- the surviving `npx` cache was reachable only because `/root` happens to be a
  named volume, so the setup looked healthy for the wrong reason;
- `npx -y` resolved package versions from the npm registry on every start, so a
  registry outage or a new upstream release could change behaviour unannounced.

Everything the agent needs at runtime is now installed at build time, in the
image, at pinned versions.

## What is pinned, and where

| Dependency | Pin | Declared in |
|---|---|---|
| Upstream OpenCode | `ghcr.io/anomalyco/opencode:<version>` | `docker-compose.yml` build arg `OPENCODE_IMAGE` |
| Node.js | `nodejs=24.22.3-r0` | `Dockerfile` ARG `NODEJS_VERSION` |
| npm | `npm=11.12.1-r0` | `Dockerfile` ARG `NPM_VERSION` |
| `mcp-remote` (exa) | `0.17.2` | `mcp-deps/package-lock.json` |
| `@modelcontextprotocol/server-sequential-thinking` | `2.2.0` | `mcp-deps/package-lock.json` |

Alpine 3.24 ships exactly these Node.js and npm versions, so `apk add` with `=`
pins is sufficient and no NodeSource repository or nvm is involved. The `=` pins
mean a rebuild either reproduces the same image or fails loudly.

## Why the MCP packages live in `/node_modules`

`npx` prefers an already-installed package over a download, but how it looks for
one depends on the spec:

- `npx -y mcp-remote` — package name equals the binary name, so a match on
  `PATH` is enough.
- `npx -y @modelcontextprotocol/server-sequential-thinking` — the binary is
  called `mcp-server-sequential-thinking`, so `PATH` is never consulted. npx
  instead walks `node_modules` upward from the working directory.

Installing into `/node_modules` satisfies both, because the upward walk from the
production working directory `/workspace/projects` always reaches `/`. It also
sits in an image layer that no volume shadows: the state volume covers `/root`
and the workspace volume covers `/workspace/projects`, so neither can hide it.

## Building

```sh
scripts/build-image.sh                 # tag taken from docker-compose.yml
scripts/build-image.sh 2.4.3-p1.1      # or pass one explicitly
```

The build fails if `node`, `npm`, `npx`, `opencode` or either MCP package is
missing, and it performs a real MCP `initialize` handshake with
`npm_config_offline=true`. A broken image therefore cannot be tagged, published
or deployed.

## Verifying

```sh
tests/mcp-smoke.sh opencode2-tools:<tag>     # runtimes + offline MCP startup
tests/persistence.sh opencode2-tools:<tag>   # restart / recreate / empty volume
```

Both run throwaway containers with `--network none` and never touch production.
`--network none` is the point: it proves container startup needs no registry.

Against a running container, `tests/mcp-live-check.sh` asks OpenCode which MCP
servers actually connected:

```sh
tests/mcp-live-check.sh                      # defaults to the production container
CONTAINER=<name> tests/mcp-live-check.sh     # or a staging one
```

This is the check a health probe cannot replace. During the outage the container
was healthy and the API answered correctly while two MCP servers could not start
at all. It also asserts that `mcp-server-sequential-thinking` is running from
`/node_modules` in the image rather than from an npx cache in the state volume,
which is what distinguishes a real fix from a container that merely still has a
warm cache.

## Upgrading the OpenCode release

1. Change `OPENCODE_IMAGE` and `image:` in `docker-compose.yml` (the
   auto-update workflow does this).
2. Run `scripts/build-image.sh`.
3. Run both test scripts against the new tag.
4. If Alpine in the new base no longer carries the pinned Node.js or npm, the
   build fails at `apk add`. Check the available version with
   `docker run --rm --entrypoint apk <base> policy nodejs` and update
   `NODEJS_VERSION` / `NPM_VERSION`, then re-verify.
5. Deploy only after both test scripts pass. See `docs/DEPLOY.md`.

## Upgrading an MCP package

```sh
cd mcp-deps
npm install --package-lock-only <package>@<version>
```

Commit both `package.json` and `package-lock.json`, rebuild, and re-run the
tests. `npm ci` installs strictly from the lockfile, so the committed lockfile
is the single source of truth for what ends up in the image.
