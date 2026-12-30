# fedora-base

Fedora images for development and automation, published to GitHub Container Registry for `linux/amd64` and `linux/arm64`.

| Image | Purpose | Definition |
| --- | --- | --- |
| `ghcr.io/scaryrawr/fedora-base:45` | [Dev Containers](https://containers.dev), the Fedora counterpart to `mcr.microsoft.com/devcontainers/base:ubuntu` | [`Dockerfile`](Dockerfile) |
| `ghcr.io/scaryrawr/fedora-base/cua:45` | Generic desktop for [Cua Spaces](https://cua.ai), without a project-specific toolchain | [`images/fedora-cua/`](images/fedora-cua/) |

The Dev Container image keeps its existing name, tags, user, metadata, and build command. Other images have separate packages, contexts, entrypoints, and tests; desktop dependencies are **not** added to the Dev Container image. The Cua package becomes available after these changes are merged and its first successful publishing run completes.

## Dev Container usage

```jsonc
// .devcontainer/devcontainer.json
{
  "image": "ghcr.io/scaryrawr/fedora-base:45"
}
```

`remoteUser` defaults to `vscode` through the image's `devcontainer.metadata` label, so no other settings are required.

| Tag           | Meaning                                                 |
| ------------- | ------------------------------------------------------- |
| `45`          | Newest build of Fedora 45                               |
| `45-YYYYMMDD` | The last build of that day; pin by digest (`@sha256:...`) for an exact image |
| `latest`      | Newest build of the latest Fedora release tracked here  |

Both packages use this tag scheme. Builds are published on every push to `main` that changes more than Markdown, and rebuilt weekly to pick up Fedora updates. Each image has a [build provenance attestation](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations/using-artifact-attestations-to-establish-provenance-for-builds): `gh attestation verify oci://ghcr.io/scaryrawr/fedora-base:45 --owner scaryrawr` (substitute the Cua package to verify that image).

## Cua usage

See [`images/fedora-cua/README.md`](images/fedora-cua/README.md) for Space creation, customization, runtime requirements, and local smoke testing. This is a disposable X11/Openbox desktop, **not** Fedora Workstation or a GNOME extension-development environment. Node, pnpm, browsers, and application source belong in derived images.

## What is different from `fedora:45`

The stock image is a minimal userland with no git, ssh client, `less`, `ps` or locale data, and with documentation disabled. This image adds what Dev Containers tooling and day-to-day development expect, based on the Fedora branch of the `common-utils` feature that the Ubuntu base image is built from:

- **Non-root user** `vscode` (UID/GID 1000, bash) with passwordless `sudo`, and `~/.config` pre-created so bind mounts into it are not left root-owned.
- **Tooling the VS Code server, CLI and Git workflows rely on**: `git`, `gh`, `openssh-clients`, `gnupg2`, `curl`, `wget`, `procps-ng`, `iproute`, `lsof`, `rsync`, `jq`, `less`, `zip`/`unzip`/`xz`, `nano`, `vi`, `zsh`, `htop`, `ncdu`, `strace`, `bash-completion`, plus `libstdc++`, `libicu`, `krb5-libs` and `openssl-libs` for language servers and .NET. `gh` is included because the `github-cli` feature is apt-only.
- **UTF-8 locale**: `glibc-langpack-en` with `LANG=en_US.UTF-8` (the stock image only has `C.UTF-8`).
- **Man pages**: `man-db` and `man-pages`, with the `nodocs` setting removed from `dnf.conf`. Because that setting only affects new installs, packages already in the base image that ship man pages (coreutils, bash, sudo, ...) are reinstalled so `man ls` works.
- **No weak dependencies**: these would add `systemd-networkd`, `systemd-resolved`, `systemd-udev`, `dbus` and `python3` (34 packages, about 60 MB).
- **Fully upgraded** at build time, with dnf caches removed.

Compilers and language runtimes are intentionally left out, matching the Ubuntu base image. Add them with a Dockerfile layer (`dnf install gcc make`) or a feature.

## Features

Dev Container features are written mostly for Debian/Ubuntu. Checked by building this image with each feature using the Dev Containers CLI on arm64:

| Works                                                     | Does not work on Fedora                                                                                     |
| --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| `common-utils`, `git`, `node`, `python`, `go`, `rust`, `java` | `github-cli` (use the bundled `gh`), `aws-cli`, `sshd`, `docker-outside-of-docker` (apt only); `docker-in-docker` (`moby` has no Fedora packages, and the non-moby path uses dnf4-only `config-manager --add-repo`, which fails on Fedora's dnf5) |

For the others, install the tool in a derived image instead, for example `dnf install awscli2`.

## Development

```sh
docker build -t fedora-base:test .
test/smoke.sh fedora-base:test

docker build --build-arg FEDORA_VERSION="$(sed -n 's/^ARG FEDORA_VERSION=//p' Dockerfile)" \
  -t fedora-cua:test images/fedora-cua
test/cua-smoke.sh fedora-cua:test

test/catalog.sh
shellcheck test/*.sh images/*/*.sh
actionlint
```

`test/smoke.sh` checks the Dev Container metadata and runs `test/checks.sh` inside the container as the non-root user. `test/cua-smoke.sh` starts the actual desktop and checks authentication, X11, accessibility, audio, user isolation, restart, and required-service supervision. Neither test needs privileged containers or host desktop access. CI runs the image-specific script on native amd64 and arm64 runners before that image is tagged.

To move to a new Fedora release, change the `FEDORA_VERSION` default in the root `Dockerfile`; the workflow derives every image's build argument and tags from it. The Cua Dockerfile intentionally requires that argument rather than duplicating the version default.

### Adding an image

1. Add a self-contained build context under `images/<name>/`, with a Dockerfile, a restrictive `.dockerignore`, and a README. Keep project checkouts, credentials, and host session data out of it.
2. Add an executable `test/<name>-smoke.sh IMAGE [FEDORA_VERSION]`. Test behavior, not just package presence; clean up only containers the test created. Host scripts must support macOS bash 3.2.
3. Register it in [`images/catalog.json`](images/catalog.json): a unique `id` and `package_suffix`, `context`, repository-relative `dockerfile`, `smoke` script, and `description`. An empty suffix is reserved for the existing Dev Container package; `/cua` publishes under `${GITHUB_REPOSITORY}/cua`. All current entries use Fedora and both native architectures.
4. Run the catalog validator, both linters, and the new image's build and smoke test. No copy of the publishing workflow is needed.

Language stacks, browsers, and specialized desktops can be added independently this way. Do not silently add their dependencies to the existing base image.

## Publishing

`.github/workflows/build.yml` validates the catalog and calls the reusable `.github/workflows/image.yml` for each entry. Each image builds on native runners, pushes each platform to `ghcr.io` by digest, and tests that exact image. Only when both platforms of **that image** pass does its `publish` job tag the multi-arch manifest and attest it. Artifacts are namespaced per image so digests cannot mix. An unrelated image failure does not block a healthy image's release. Pull requests and manual runs off `main` build and test without pushing. A `keepalive` job re-enables `build.yml` on each scheduled run, because GitHub otherwise disables schedules in public repos after 60 days without activity.

Each package is linked to this repository through an `org.opencontainers.image.source` annotation. If GitHub creates a new package as private, change its visibility under the package settings before sharing it. Publishing uses the repository's `GITHUB_TOKEN`; no extra registry secret is needed.
