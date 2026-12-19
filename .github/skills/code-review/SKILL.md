---
name: code-review
description: Review pull requests for fedora-base, the Fedora Dev Container base image. Use when reviewing a pull request or diff that changes the Dockerfile, test/checks.sh, test/smoke.sh, .github/workflows/build.yml, .github/dependabot.yml or the image documentation in README.md.
---

# Code review for fedora-base

`AGENTS.md` holds the commands and invariants. This skill maps changed paths to what to check and when a finding is worth raising.

## Evidence

- The `Build linux/amd64` and `Build linux/arm64` checks build the image and run `test/smoke.sh`. A green run proves only what `test/smoke.sh` and `test/checks.sh` assert; treat anything else as unverified.
- Pull requests never publish. Changes to the `publish` and `keepalive` jobs, or to steps gated on `env.PUBLISH`, are not exercised by PR CI and must be reasoned through from the diff.

## `Dockerfile`

Raise a finding when:

- A `dnf install` or `dnf reinstall` lacks `--setopt=install_weak_deps=False`, or packages are installed in a new `RUN` layer or after `dnf clean all`, leaving dnf caches in a layer.
- The `ARG FEDORA_VERSION=NN` line changes form, which breaks version parsing in the workflow and `test/smoke.sh`.
- The user name, UID/GID or `devcontainer.metadata` label changes without matching changes in `test/checks.sh` and `test/smoke.sh`, or the label's first entry no longer sets `remoteUser`.
- A tool users are expected to rely on is added without a `has` check in `test/checks.sh`.

## `test/checks.sh`

- A new check must fail on the stock image. Ask for that evidence, or run the stock-image command in `AGENTS.md`.
- A command that reads stdin, whether outside `check` or inside `$(...)` in a `check` argument, consumes the rest of the piped script. The symptom is a run that passes with fewer `ok` lines. Compare the count with the base branch's CI log when checks were added or reordered.
- Flag new checks that need the network; they can block publishing on a mirror outage.

## `test/smoke.sh`

- It must stay bash 3.2 compatible.
- It must handle both a local tag (PR CI) and an `IMAGE@sha256:...` reference that is not yet pulled (publish path), so keep the pull fallback.
- It must exit non-zero when any check fails.

## `.github/workflows/build.yml`

Raise a finding when:

- An action is referenced by tag or branch instead of a full commit SHA with a `# vX.Y.Z` comment.
- A job gets permissions it does not use. `packages: write` belongs only to `build` and `publish`, `id-token: write` and `attestations: write` only to `publish`, and `actions: write` only to `keepalive`.
- A tag could be pushed before both platforms pass. `build` must push by digest only, and `publish` must keep `needs: build` and its `main`-only `if`.
- A pull request run could log in to or push to `ghcr.io`.
- Tags stop deriving from `FEDORA_VERSION`, or the attestation subject stops being the index digest.
- The workflow file is renamed without updating the path in `keepalive`.

Run `actionlint` on any workflow change.

## `README.md`

- The tag table must match the `publish` job's `tags:`.
- A feature listed as working must have been checked with a Dev Containers CLI build on this image. Reject untested additions.

## Not findings

Formatting, package order and comment wording, unless they change behavior.
