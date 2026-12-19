#!/usr/bin/env bash
# Usage: test/smoke.sh IMAGE [FEDORA_VERSION]
set -euo pipefail

image=${1:?usage: test/smoke.sh IMAGE [FEDORA_VERSION]}
here=$(cd "$(dirname "$0")" && pwd)
fedora=${2:-$(sed -n 's/^ARG FEDORA_VERSION=//p' "${here}/../Dockerfile")}

metadata=$(docker image inspect "${image}" --format '{{ index .Config.Labels "devcontainer.metadata" }}' 2>/dev/null || {
    docker pull -q "${image}" >/dev/null
    docker image inspect "${image}" --format '{{ index .Config.Labels "devcontainer.metadata" }}'
})
if jq -e '.[0].remoteUser == "vscode"' <<<"${metadata}" >/dev/null; then
    echo "ok   devcontainer.metadata sets remoteUser vscode"
else
    echo "FAIL devcontainer.metadata sets remoteUser vscode (got: ${metadata})"
    exit 1
fi

docker run --rm -i --user vscode -e EXPECT_FEDORA="${fedora}" "${image}" bash -s <"${here}/checks.sh"
