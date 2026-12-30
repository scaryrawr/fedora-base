# fedora-base

Fedora image family. The root `Dockerfile` remains the Dev Container image published as `ghcr.io/scaryrawr/fedora-base`. Additional isolated contexts live under `images/`; `images/catalog.json` drives `.github/workflows/build.yml`, which calls the reusable `image.yml` to build, test and publish each image independently.

## Commands

```sh
docker build -t fedora-base:test .
test/smoke.sh fedora-base:test   # optional 2nd arg overrides the expected Fedora version
docker build --build-arg FEDORA_VERSION="$(sed -n 's/^ARG FEDORA_VERSION=//p' Dockerfile)" -t fedora-cua:test images/fedora-cua
test/cua-smoke.sh fedora-cua:test
test/catalog.sh
shellcheck test/*.sh images/*/*.sh
actionlint
```

CI validates the catalog, builds each image, and runs its catalog-selected smoke test natively on amd64 and arm64. Run `shellcheck` and `actionlint` yourself when touching scripts or workflows.

A new check in `test/checks.sh` should fail on the stock image:

```sh
docker run --rm -i -e EXPECT_FEDORA=45 quay.io/fedora/fedora:45 bash -s < test/checks.sh
```

## Invariants

- `ARG FEDORA_VERSION=NN` in the `Dockerfile` is the single source of the Fedora version. The workflow and `test/smoke.sh` parse it with `sed -n 's/^ARG FEDORA_VERSION=//p'`, so keep that exact line form. Moving to a new release is a one-line change.
- Install packages in the relevant image's existing package `RUN` layer, with `--setopt=install_weak_deps=False` and before the cache cleanup. In the Dev Container image, weak dependencies pull in unwanted systemd services, dbus and python3. Desktop packages belong only in the Cua context.
- The `vscode` user (UID/GID 1000) is hardcoded in `test/checks.sh` and the `devcontainer.metadata` label. `test/smoke.sh` reads `.[0].remoteUser`, so keep that label entry first.
- When adding a tool users rely on, add it to the `has` loop in that image's checks (`test/checks.sh` or `test/cua-checks.sh`).
- `test/checks.sh` is piped into the container on stdin. `check` redirects each command's stdin to `/dev/null`, but `$(...)` in its arguments runs outside that redirect and can swallow the rest of the script.
- `test/smoke.sh` runs on the host, including macOS bash 3.2: no `mapfile`, `${var,,}` or associative arrays. Workflow `run:` steps get the runner's bash 5.
- The same bash 3.2 restriction applies to every host test script. `images/fedora-cua/desktop.sh` runs on Fedora bash and may use `wait -n -p`.
- Preserve the root build context and Dev Container package contract. New images use isolated contexts, unique catalog IDs/package suffixes, and executable behavioral smoke tests. Never mix image digests: artifact names and download patterns include the image ID.
- The root Dockerfile owns the Fedora version for all catalog entries; the Cua build requires it as a build argument. Keep the Cua daemon version and both verified release hashes together when updating it.

## Publishing

- Pushes to `main` (unless only `**.md` changed), the weekly schedule and manual dispatch on `main` publish. Pull requests only build and test.
- Each platform is pushed by digest and smoke-tested. Only each image's `publish` job tags `NN`, `NN-YYYYMMDD` and `latest` and attests its index, after both of its platforms pass. Other images can publish independently.
- The `keepalive` job re-enables the workflow by filename (`build.yml`). Update it if the file is renamed.
- Pin actions to full commit SHAs with a `# vX.Y.Z` comment. Dependabot bumps them weekly.
