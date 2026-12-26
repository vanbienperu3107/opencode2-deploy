#!/usr/bin/env python3
"""Validate the effective Docker Compose JSON contract without printing secrets."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import NoReturn


def fail(message: str) -> NoReturn:
    print(f"Compose contract error: {message}", file=sys.stderr)
    raise SystemExit(1)


def required_service(services: object, name: str) -> dict[str, object]:
    if not isinstance(services, dict):
        fail("services must be an object")
    service = services.get(name)
    if not isinstance(service, dict):
        fail(f"required service {name!r} is missing")
    return service


def environment(service: dict[str, object], service_name: str) -> dict[str, str]:
    values = service.get("environment")
    if not isinstance(values, dict) or not all(isinstance(key, str) and isinstance(value, str) for key, value in values.items()):
        fail(f"{service_name} environment must render as string values")
    return values


def has_volume(service: dict[str, object], source: str, target: str) -> bool:
    volumes = service.get("volumes")
    if not isinstance(volumes, list):
        return False
    return any(
        isinstance(volume, dict)
        and volume.get("type") == "volume"
        and volume.get("source") == source
        and volume.get("target") == target
        for volume in volumes
    )


def file_mode(value: object) -> int | None:
    """Normalize a Compose file mode; Compose renders it as an octal string such as "0444"."""
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, str) and value and all(character in "01234567" for character in value):
        return int(value, 8)
    return None


def validate(compose: dict[str, object]) -> None:
    services = compose.get("services")
    sidecar = required_service(services, "ts-opencode2")
    app = required_service(services, "opencode2")

    if sidecar.get("image") != "tailscale/tailscale:v1.106.6":
        fail("sidecar image must be pinned")
    # The application runs an image built from this repository so the agent
    # keeps its CLI tooling. Both the derived tag and the upstream base it is
    # built from must stay pinned to an exact version.
    if not re.fullmatch(r"opencode2-tools:([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z.]+)?", str(app.get("image", ""))):
        fail("application image must be pinned")
    build = app.get("build")
    if not isinstance(build, dict):
        fail("application must be built from this repository")
    if build.get("dockerfile") not in ("Dockerfile", str(Path(build.get("context", "")) / "Dockerfile")):
        fail("application must build from the repository Dockerfile")
    build_args = build.get("args")
    if not isinstance(build_args, dict):
        fail("application build arguments must render as an object")
    upstream = str(build_args.get("OPENCODE_IMAGE", ""))
    if not re.fullmatch(r"ghcr\.io/anomalyco/opencode:[0-9]+\.[0-9]+\.[0-9]+", upstream):
        fail("application upstream base image must be pinned")
    deployed_tag = str(app.get("image", "")).rsplit(":", maxsplit=1)[1]
    if deployed_tag.split("-", maxsplit=1)[0] != upstream.rsplit(":", maxsplit=1)[1]:
        fail("derived image tag must track the pinned upstream version")
    if app.get("network_mode") not in ("service:ts-opencode2", "service:opencode2-ts-opencode2"):
        fail("application must share only the sidecar network namespace")
    if any(field in app for field in ("ports", "devices", "cap_add", "privileged", "networks")):
        fail("application must not receive ports, devices, capabilities, privileged mode, or a separate network")

    app_volumes = app.get("volumes")
    CONFIG_BIND = "/etc/opencode"
    if isinstance(app_volumes, list):
        for volume in app_volumes:
            if not isinstance(volume, dict) or volume.get("type") != "bind":
                continue
            if str(volume.get("target")) != CONFIG_BIND:
                fail(f"application must not receive host bind mounts other than {CONFIG_BIND}")
            if volume.get("read_only") is not True:
                fail(f"the {CONFIG_BIND} bind mount must be read-only")
    if not has_volume(app, "opencode2_workspace", "/workspace/projects") or not has_volume(app, "opencode2_state", "/root"):
        fail("application persistent named volumes are incomplete")
    if not has_volume(sidecar, "opencode2_tailscale_state", "/var/lib/tailscale"):
        fail("sidecar state volume is missing")

    devices = sidecar.get("devices")
    if not isinstance(devices, list) or not any(
        (isinstance(device, str) and device.split(":", maxsplit=1)[0] == "/dev/net/tun")
        or (
            isinstance(device, dict)
            and (
                device.get("path") == "/dev/net/tun"
                or (device.get("source") == "/dev/net/tun" and device.get("target") == "/dev/net/tun")
            )
        )
        for device in devices
    ):
        fail("sidecar must receive the TUN device")
    capabilities = sidecar.get("cap_add")
    if not isinstance(capabilities, list) or "NET_ADMIN" not in capabilities:
        fail("sidecar must receive NET_ADMIN")
    networks = sidecar.get("networks")
    if not isinstance(networks, dict) or "edge" not in networks:
        fail("sidecar must join the edge network")
    edge = networks.get("edge") or {}
    if not isinstance(edge, dict) or "opencode2" not in (edge.get("aliases") or []):
        fail("sidecar must expose the opencode2 alias on edge for the Caddy upstream")

    # The agent configuration arrives as a read-only bind of the whole
    # etc-opencode directory. Compose renders a `configs:` entry with a `file:`
    # source as a single-file bind, which pins the host inode: rewriting the
    # file in place replaces the inode and the container silently keeps serving
    # the old content. A directory mount resolves each lookup at access time.
    mounts = app.get("volumes")
    if not isinstance(mounts, list) or not any(
        isinstance(mount, dict)
        and mount.get("type") == "bind"
        and str(mount.get("target")) == "/etc/opencode"
        and mount.get("read_only") is True
        for mount in mounts
    ):
        fail("application must receive /etc/opencode as a read-only bind mount")
    if app.get("configs") or compose.get("configs"):
        fail("application must not use single-file configs for /etc/opencode")
    security_options = app.get("security_opt")
    if not isinstance(security_options, list) or app.get("cap_drop") != ["ALL"] or "no-new-privileges:true" not in security_options:
        fail("application hardening controls are incomplete")
    healthcheck = app.get("healthcheck")
    healthcheck_test = healthcheck.get("test") if isinstance(healthcheck, dict) else None
    if not isinstance(healthcheck_test, list) or not all(isinstance(part, str) for part in healthcheck_test) or "/api/info" not in " ".join(healthcheck_test) or "@127.0.0.1" in " ".join(healthcheck_test) or "Authorization: Basic" not in " ".join(healthcheck_test):
        fail("application healthcheck is missing")
    if "eth0: /proc/net/dev" not in " ".join(healthcheck_test):
        fail("application healthcheck must detect an orphaned network namespace")
    depends_on = app.get("depends_on")
    dependency = depends_on.get("ts-opencode2") if isinstance(depends_on, dict) else None
    if not isinstance(dependency, dict) or dependency.get("restart") is not True:
        fail("application must restart together with the sidecar")

    if app.get("secrets") or compose.get("secrets"):
        fail("application must not mount unsupported SSH secrets")

    app_environment = environment(app, "application")
    sidecar_environment = environment(sidecar, "sidecar")
    if not app_environment.get("OPENCODE_SERVER_PASSWORD"):
        fail("application server password must be nonempty after rendering")
    if not sidecar_environment.get("TS_AUTHKEY"):
        fail("sidecar auth key must be nonempty after rendering")
    if app_environment.get("OPENCODE_CONFIG") != "/etc/opencode/opencode.jsonc":
        fail("application must select the managed OpenCode config")
    if app_environment.get("OPENCODE_CONFIG_CONTENT") != '{"model":"cliproxy/claude-opus-5"}':
        fail("application must enforce the Claude default at runtime")


def main() -> None:
    if len(sys.argv) != 2:
        fail("usage: compose-contract.py PATH_TO_RENDERED_COMPOSE_JSON")
    try:
        rendered = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        fail(f"cannot parse rendered Compose JSON: {error}")
    if not isinstance(rendered, dict):
        fail("rendered Compose root must be an object")
    validate(rendered)


if __name__ == "__main__":
    main()
