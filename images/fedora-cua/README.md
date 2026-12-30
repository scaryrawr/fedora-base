# Fedora Cua desktop

`ghcr.io/scaryrawr/fedora-base/cua:45` is a generic, disposable Fedora desktop for Cua Spaces. It is separate from the Dev Container image and built directly from Fedora, so neither image changes the other's runtime contract.

## Included

- Non-root `cua` user, UID/GID 1000, with a writable home and UTF-8 locale. No passwordless sudo.
- Authenticated Xvfb display (`:1`, 1440×1000), Openbox, compositor, xterm, clipboard utilities, and accessibility D-Bus.
- Software rendering; no host GPU, desktop session, devices, or capabilities need to be passed through.
- PipeWire/WirePlumber with Pulse compatibility, virtual `cua_desktop` output and `cua_mic` input.
- Full desktop-enabled `cua-spacesd` v0.28.3, downloaded from its release with architecture-specific SHA-256 verification. The image records the expected version in the `ai.cua.spacesd.version` label and smoke-tests it. License and third-party notices are retained in `/usr/share/licenses/cua-spacesd/`.
- A root volume helper restricted to UID 1000; the command/desktop daemon runs as `cua`.
- Git, curl, and ffmpeg. No Node/pnpm pin, application checkout, browser profile, nested GNOME session, or project-specific setup.

This is not a full Fedora Workstation session. GNOME extension development should use a derivative with GNOME/Mutter and its own session setup, rather than changing the generic desktop for everyone.

## Create a Space

Use the installed Cua tool's current `create_space` signature with:

```json
{
  "on": "local",
  "name": "fedora-desktop",
  "image": "ghcr.io/scaryrawr/fedora-base/cua:45",
  "kind": "container",
  "spacesd": true,
  "cpus": 2,
  "memory_mb": 4096
}
```

The package must have completed its first publish and be accessible to your runtime. Local images must be built/imported into the engine Cua actually uses; consult `cua runtime doctor` rather than switching Docker's global context. Only use cloud provisioning if you intend to incur its costs.

Cua supplies `CUA_ENV_TOKEN` or `/run/cua/env-token`. Startup without either is rejected. The entrypoint writes the token as `root:cua` mode `0640`, removes token environment variables before launching applications, and starts the daemon on TCP 3211 with UDP 3212 reserved for media. Let Cua manage networking and credentials; do not expose these ports publicly or bake tokens into a derived image. The daemon must be able to read its token file; UID 1000 is the trusted Space user, not an isolation boundary from agents running as that same user.

The container initially starts as root to initialize D-Bus, the runtime directory, and the volume helper; do not override `USER` or the entrypoint. Desktop applications and agent commands run as `cua`. It does not need `--privileged`, host networking, host session mounts, or a Docker socket. For direct Docker use, allow at least 256 MiB of shared memory. The package install uses `tsflags=nocaps` for gVisor compatibility, and the volume helper avoids relying on setuid/sudo under gVisor.

Logs live in `/home/cua/.local/state/cua-desktop/`. A required service exiting stops the whole container with failure. SIGTERM shuts down the managed process groups.

## Build and test locally

From the repository root:

```sh
docker build \
  --build-arg FEDORA_VERSION="$(sed -n 's/^ARG FEDORA_VERSION=//p' Dockerfile)" \
  -t fedora-cua:test images/fedora-cua
test/cua-smoke.sh fedora-cua:test
```

The smoke test uses a throwaway token with no published host ports or mounted credentials, checks the running desktop, restarts it, kills Xvfb to verify supervision, and removes only its own container. Native amd64 and arm64 runs in CI gate publication. Local Docker testing does not by itself verify Cua's viewer/relay or every backend's volume mounting; those integrations also depend on the installed Cua runtime.

## Customize

Build derivatives after the base image is published:

```dockerfile
FROM ghcr.io/scaryrawr/fedora-base/cua:45
RUN dnf -y install --setopt=install_weak_deps=False --setopt=tsflags=nocaps firefox \
    && dnf clean all
# Keep root as the startup user and retain the inherited entrypoint.
# Launch applications/commands through Cua, which runs them as uid 1000.
```

Install language runtimes and application dependencies the same way. Pin the parent by digest when reproducibility is needed; the Fedora-version and date tags are rebuilt, not immutable.

When updating `cua-spacesd`, bump `CUA_SPACESD_VERSION` and update **both** archive hashes together from that release's `SHA256SUMS`, retain the notices, and rerun native smoke tests. The full GNU/Linux build is intentional: the injected static/headless daemon cannot provide the same desktop features.
