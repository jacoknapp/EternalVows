#!/usr/bin/env bash
# Freeze the official multi-platform index and read only the amd64 version metadata.
set -euo pipefail
manifest=$(mktemp)
trap 'rm -f "$manifest"' EXIT
pin() {
  local name="$1" ref hash
  for ref in "mirror.gcr.io/library/$name" "docker.io/library/$name"; do
    if docker buildx imagetools inspect --raw "$ref" > "$manifest" &&
       jq -e '.manifests | length > 0' "$manifest" >/dev/null; then
      hash=$(sha256sum "$manifest")
      printf '%s@sha256:%s\n' "$ref" "${hash%% *}"
      return
    fi
  done
  echo "Could not resolve $name" >&2
  return 1
}
version() {
  local value amd
  amd=$(jq -er '.manifests[] | select(.platform.os=="linux" and .platform.architecture=="amd64") | .digest' "$manifest")
  [[ "$amd" =~ ^sha256:[0-9a-f]{64}$ ]] || return 1
  value=$(docker buildx imagetools inspect "${1%%:*}@$amd" --format '{{json .Image}}' |
    jq -er --arg key "$2" '.config.Env[] | select(startswith($key+"=")) | split("=")[1]')
  [[ "$value" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  printf '%s\n' "$value"
}
NODE_IMAGE=$(pin node:lts-alpine)
printf 'NODE_IMAGE=%s\n' "$NODE_IMAGE"
NODE_VERSION=$(version "$NODE_IMAGE" NODE_VERSION)
printf 'NODE_VERSION=%s\n' "$NODE_VERSION"
ARM_IMAGE=$(pin node:22-alpine)
printf 'ARM_IMAGE=%s\n' "$ARM_IMAGE"
