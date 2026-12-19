# fedora-base

Fedora Dev Container base image published as `ghcr.io/scaryrawr/fedora-base`. The repo is one `Dockerfile`, smoke tests in `test/`, and `.github/workflows/build.yml`, which builds, tests and publishes it.

## Commands

```sh
docker build -t fedora-base:test .
test/smoke.sh fedora-base:test   # optional 2nd arg overrides the expected Fedora version
shellcheck test/*.sh
actionlint
```

CI runs only the build and `test/smoke.sh`, natively on amd64 and arm64. Run `shellcheck` and `actionlint` yourself when touching `test/` or the workflow.

A new check in `test/checks.sh` should fail on the stock image:

```sh
docker run --rm -i -e EXPECT_FEDORA=45 quay.io/fedora/fedora:45 bash -s < test/checks.sh
```

## Invariants

- `ARG FEDORA_VERSION=NN` in the `Dockerfile` is the single source of the Fedora version. The workflow and `test/smoke.sh` parse it with `sed -n 's/^ARG FEDORA_VERSION=//p'`, so keep that exact line form. Moving to a new release is a one-line change.
- Install packages in the existing package `RUN` layer, with `--setopt=install_weak_deps=False` and before the cache cleanup. Weak dependencies pull in systemd services, dbus and python3.
- The `vscode` user (UID/GID 1000) is hardcoded in `test/checks.sh` and the `devcontainer.metadata` label. `test/smoke.sh` reads `.[0].remoteUser`, so keep that label entry first.
- When adding a tool users rely on, add it to the `has` loop in `test/checks.sh`.
- `test/checks.sh` is piped into the container on stdin. `check` redirects each command's stdin to `/dev/null`, but `$(...)` in its arguments runs outside that redirect and can swallow the rest of the script.
- `test/smoke.sh` runs on the host, including macOS bash 3.2: no `mapfile`, `${var,,}` or associative arrays. Workflow `run:` steps get the runner's bash 5.

## Publishing

- Pushes to `main` (unless only `**.md` changed), the weekly schedule and manual dispatch on `main` publish. Pull requests only build and test.
- Each platform is pushed by digest and smoke-tested. Only the `publish` job tags `NN`, `NN-YYYYMMDD` and `latest` and attests the index, after both platforms pass.
- The `keepalive` job re-enables the workflow by filename (`build.yml`). Update it if the file is renamed.
- Pin actions to full commit SHAs with a `# vX.Y.Z` comment. Dependabot bumps them weekly.
