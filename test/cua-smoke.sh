#!/usr/bin/env bash
# Usage: test/cua-smoke.sh IMAGE [FEDORA_VERSION]
# Runs an isolated disposable container; no host ports, devices or credentials.
set -euo pipefail

image=${1:?usage: test/cua-smoke.sh IMAGE [FEDORA_VERSION]}
here=$(cd "$(dirname "$0")" && pwd)
fedora=${2:-$(sed -n 's/^ARG FEDORA_VERSION=//p' "${here}/../Dockerfile")}
container=
# shellcheck disable=SC2329 # Invoked by the EXIT trap.
cleanup() {
    local status=$?
    trap - EXIT
    if [ -n "$container" ]; then
        if [ "$status" -ne 0 ]; then
            docker logs "$container" >&2 || true
            docker exec "$container" bash -c 'tail -n 40 /home/cua/.local/state/cua-desktop/*.log' >&2 || true
        fi
        docker rm -f "$container" >/dev/null
    fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# A failed inspect can still emit a newline on stdout, so never capture its
# output in the same command substitution as the fallback pull.
if ! docker image inspect "$image" >/dev/null 2>&1; then
    echo "Pulling $image"
    docker pull -q "$image"
fi
label=$(docker image inspect "$image" --format '{{ index .Config.Labels "ai.cua.spacesd" }}')
if [ "$label" != true ]; then
    echo "FAIL Cua desktop image label (got: $label)" >&2
    exit 1
fi
echo 'ok   Cua desktop image label'
expected_version=$(docker image inspect "$image" --format '{{ index .Config.Labels "ai.cua.spacesd.version" }}')
if [ -z "$expected_version" ]; then
    echo 'FAIL Cua daemon version label is missing' >&2
    exit 1
fi
actual_version=$(docker run --rm --entrypoint cua-spacesd "$image" --version)
if [ "$actual_version" != "cua-spacesd $expected_version" ]; then
    echo "FAIL Cua daemon version (expected: cua-spacesd $expected_version, got: $actual_version)" >&2
    exit 1
fi
echo "ok   Cua daemon version $actual_version matches label"

# Startup without an auth token must fail closed.
if output=$(docker run --rm "$image" 2>&1); then
    echo 'FAIL image accepted startup without a token' >&2
    exit 1
fi
grep -q 'Cua must supply CUA_ENV_TOKEN or /run/cua/env-token before startup.' <<<"$output"
echo 'ok   startup requires a token'

# This is a throwaway test token, not a user credential. No ports are published.
container=$(docker run -d --shm-size=256m -e CUA_ENV_TOKEN=fedora-cua-smoke-test "$image")
ready=false
for ((attempt=0; attempt<90; attempt++)); do
    if docker exec "$container" curl -fsS --max-time 2 http://127.0.0.1:3211/health >/dev/null 2>&1; then
        ready=true
        break
    fi
    if [ "$(docker inspect --format '{{.State.Running}}' "$container")" != true ]; then break; fi
    sleep 1
done
test "$ready" = true
echo 'ok   desktop daemon responds to /health'

status=$(docker exec "$container" curl -sS --max-time 5 -o /dev/null -w '%{http_code}' \
    -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"ping"}' \
    http://127.0.0.1:3211/mcp)
test "$status" = 401
echo 'ok   command API rejects unauthenticated requests'
docker exec "$container" curl -fsS --max-time 10 \
    -H 'Authorization: Bearer fedora-cua-smoke-test' -H 'Content-Type: application/json' \
    -d '{"jsonrpc":"2.0","id":1,"method":"ping"}' http://127.0.0.1:3211/mcp \
    | jq -e '.id == 1 and has("result") and (has("error") | not)' >/dev/null
echo 'ok   authenticated command API responds'

docker exec -i --user cua -e EXPECT_FEDORA="$fedora" "$container" bash -s <"$here/cua-checks.sh"

# Exercise restart on the same filesystem (/run and X sockets may survive).
docker restart --time 10 "$container" >/dev/null
ready=false
for ((attempt=0; attempt<90; attempt++)); do
    if docker exec "$container" curl -fsS --max-time 2 http://127.0.0.1:3211/health >/dev/null 2>&1; then
        ready=true
        break
    fi
    if [ "$(docker inspect --format '{{.State.Running}}' "$container")" != true ]; then break; fi
    sleep 1
done
test "$ready" = true
echo 'ok   desktop restarts with existing token file'

# Supervision must notice required-service death and terminate the container.
docker exec "$container" pkill -x Xvfb
for ((attempt=0; attempt<20; attempt++)); do
    if [ "$(docker inspect --format '{{.State.Running}}' "$container")" = false ]; then break; fi
    sleep 1
done
test "$(docker inspect --format '{{.State.Running}}' "$container")" = false
test "$(docker inspect --format '{{.State.ExitCode}}' "$container")" -ne 0
echo 'ok   required-service failure stops the container'
