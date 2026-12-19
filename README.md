# fedora-base

A Fedora 45 base image for [Dev Containers](https://containers.dev), published to GitHub Container Registry as a multi-arch (`linux/amd64`, `linux/arm64`) image. It is the Fedora counterpart to `mcr.microsoft.com/devcontainers/base:ubuntu`.

## Usage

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

Builds are published on every push to `main` that changes more than Markdown, and rebuilt weekly to pick up Fedora updates. Each image has a [build provenance attestation](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations/using-artifact-attestations-to-establish-provenance-for-builds): `gh attestation verify oci://ghcr.io/scaryrawr/fedora-base:45 --owner scaryrawr`.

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
```

`test/smoke.sh` checks the image metadata and runs `test/checks.sh` inside the container as the non-root user. CI runs the same script on native amd64 and arm64 runners before anything is tagged.

To move to a new Fedora release, change the `FEDORA_VERSION` default in the `Dockerfile`; the workflow derives the tags from it.

## Publishing

`.github/workflows/build.yml` builds each platform on a native runner, pushes it to `ghcr.io` by digest, and tests that exact image. Only when both pass does the `publish` job tag the multi-arch manifest and attest it. Pull requests build and test without pushing. A `keepalive` job re-enables the workflow on each scheduled run, because GitHub otherwise disables schedules in public repos after 60 days without activity.

The package is linked to this repository through an `org.opencontainers.image.source` annotation. If GitHub creates it as private, change its visibility under the package settings before sharing it.
