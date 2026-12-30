#!/usr/bin/env bash
# Validate the catalog before using it as a workflow matrix.
set -euo pipefail
cd "$(dirname "$0")/.."

jq -e '
  type == "array" and length > 0 and
  all(.[];
    (.id | test("^[a-z0-9]+(-[a-z0-9]+)*$")) and
    (.description | type == "string" and length > 0) and
    (.package_suffix | test("^(/[a-z0-9]+(-[a-z0-9]+)*)?$")) and
    ([.context, .dockerfile, .smoke] | all(.[]; type == "string" and length > 0))
  ) and
  ([.[].id] | length == (unique | length)) and
  ([.[].package_suffix] | length == (unique | length)) and
  any(.[]; .id == "fedora-base" and .package_suffix == "" and
    .context == "." and .dockerfile == "Dockerfile" and .smoke == "test/smoke.sh")
' images/catalog.json >/dev/null

while IFS=$'\t' read -r context dockerfile smoke; do
    test -d "$context"
    test -f "$dockerfile"
    test -x "$smoke"
done < <(jq -r '.[] | [.context, .dockerfile, .smoke] | @tsv' images/catalog.json)
test "$(sed -n 's/^ARG FEDORA_VERSION=//p' Dockerfile | grep -Ec '^[0-9]+$')" -eq 1
echo 'ok   image catalog (unique packages, build contexts, executable smoke tests, legacy image preserved)'
