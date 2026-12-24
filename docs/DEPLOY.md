# Deploying and rolling back opencode2

The agent container is recreated, never upgraded in place. All state that must
survive lives in named volumes, so recreation is safe once the image carries
every runtime dependency.

## What persists, and where

| Path | Backed by | Contents |
|---|---|---|
| `/root` | volume `opencode2-deploy_opencode2_state` | sessions, agent config, plugins, secrets, SSH keys, `browse` binary |
| `/workspace/projects` | volume `opencode2-deploy_opencode2_workspace` | project files |
| `/etc/opencode` | read-only bind of `etc-opencode/` | MCP server definitions, agent instructions, CA certificate |
| `/node_modules`, `/usr/bin/node` | the image | Node.js runtime and MCP server packages |

Nothing the agent needs lives in the container's writable layer. That is the
property the tests in `tests/` exist to defend.

## Pre-deployment checks

```sh
docker compose -p opencode2-deploy --env-file current/.env -f docker-compose.yml config --quiet
tests/mcp-smoke.sh opencode2-tools:<tag>
tests/persistence.sh opencode2-tools:<tag>
```

Confirm the rollback image is still present locally, because the base image is
not cached and a rebuild needs registry access:

```sh
docker images opencode2-tools
```

Back up the volumes before any recreate:

```sh
mkdir -p backups/$(date +%Y%m%d-%H%M%S)
docker run --rm -v opencode2-deploy_opencode2_state:/src:ro \
  -v "$PWD/backups/$(date +%Y%m%d-%H%M%S)":/dst alpine \
  tar czf /dst/state.tar.gz -C /src .
```

## Deploying

```sh
docker compose -p opencode2-deploy --env-file current/.env -f docker-compose.yml \
  up -d --no-deps --force-recreate --pull never -t 30 opencode2
```

`--no-deps` leaves the Tailscale sidecar running, so the container keeps its
network namespace and remote access is not interrupted. `--pull never` ensures
the locally built and tested image is used rather than a registry fetch.

## Post-deployment verification

```sh
docker compose -p opencode2-deploy ps
A=$(printf 'opencode:%s' "$OPENCODE_SERVER_PASSWORD" | base64 -w0)
docker exec opencode2-deploy-opencode2-1 wget -q -O - \
  --header="Authorization: Basic $A" http://127.0.0.1:4096/api/mcp
```

All seven MCP servers must report `connected`. MCP servers start lazily, so
create a session first if the list comes back empty. Also confirm the session
count is unchanged and that remote access over Tailscale still works.

## Rolling back

Roll back immediately if MCP connectivity, session persistence or remote access
fails. Restore the previous tag in `docker-compose.yml` and recreate:

```sh
docker compose -p opencode2-deploy --env-file current/.env -f docker-compose.yml \
  up -d --no-deps --force-recreate --pull never -t 30 opencode2
```

Volumes are untouched by a rollback, so sessions and configuration return with
the previous image. Restore a volume from backup only if state itself is
damaged, and stop the container first.

## Changing the agent configuration

`etc-opencode/` is the only copy of the agent configuration, and it is bind
mounted as a directory rather than as individual `configs:` files. A `configs:`
entry with a `file:` source renders as a single-file bind that pins the host
inode, so rewriting the file in place leaves the container serving the old
content with no error. A directory mount resolves each lookup at access time.

Edit the file under `etc-opencode/`, then restart the container:

```sh
docker compose -p opencode2-deploy --env-file current/.env -f docker-compose.yml \
  restart opencode2
```

A restart is enough; OpenCode reads the configuration at startup. Note that
`restart` keeps the writable layer, so use it for configuration changes only
and reserve `--force-recreate` for an image change.

Secrets are never stored in this directory. The configuration references them
as `{env:NAME}` or `{file:/path}`, resolved at runtime.

## Network namespace guard

`opencode2` shares the network namespace of `ts-opencode2`. If only the sidecar
restarts, the app is left in a dead namespace: it answers on loopback while the
edge returns 502. Compose restarts both together, and the systemd timer
`opencode2-netns-guard` on vpn4 repairs every other case (`docker restart`,
crash, Docker daemon restart) within about a minute. It is installed on the host:

```sh
install -m 755 host/opencode2-netns-guard /usr/local/sbin/
install -m 644 host/opencode2-netns-guard.{service,timer} /etc/systemd/system/
systemctl daemon-reload && systemctl enable --now opencode2-netns-guard.timer
```

Repairs are logged in `journalctl -u opencode2-netns-guard`. Remove it with
`systemctl disable --now opencode2-netns-guard.timer`.

## Notes

- Recreating this container terminates the `devops-agent` MCP connection that is
  hosted inside it. Run the deploy command detached when driving it from an
  agent session, e.g. `nohup sh -c 'sleep 3; docker compose ... up -d ...' &`.
- `docker restart` keeps the writable layer; `--force-recreate` discards it.
  Only the second one proves the image is self-sufficient.
- Production upgrades are never unattended. CI builds, verifies and publishes;
  deployment waits for a human approval.
