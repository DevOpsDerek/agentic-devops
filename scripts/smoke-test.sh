#!/usr/bin/env bash
# Start the image locked down, as it would run in production, and use the API once.
#
#   scripts/smoke-test.sh <image>
set -euo pipefail

image="${1:?Usage: scripts/smoke-test.sh <image>}"
name="smoke-test-$$"
trap 'docker rm --force "${name}" >/dev/null 2>&1 || true' EXIT

docker run --detach --name "${name}" --publish 127.0.0.1::8080 --read-only --tmpfs /tmp \
  --cap-drop ALL --security-opt no-new-privileges "${image}" >/dev/null
url="http://$(docker port "${name}" 8080/tcp | head -n1)"

for _ in $(seq 1 20); do
  if curl -fsS "${url}/healthz"; then
    curl -fsS -X POST -H 'Content-Type: application/json' -d '{"title":"smoke test"}' "${url}/tasks"
    echo
    echo "OK: ${image} starts locked down and responds"
    exit 0
  fi
  sleep 1
done
docker logs "${name}"
exit 1
