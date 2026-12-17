#!/usr/bin/env bash
set -euo pipefail

repository=docker.io/library/node
manifest=$(mktemp)
trap 'rm -f "$manifest"' EXIT

# Look at supported LTS lines, newest first. An LTS tag can omit older CPUs.
schedule=$(curl --fail --silent --show-error --retry 3 --max-time 30 \
  https://raw.githubusercontent.com/nodejs/Release/main/schedule.json)
majors=$(jq -er --arg today "$(date -u +%F)" '
  [to_entries[]
  | select((.value.lts // "9999") <= $today and .value.end > $today)
  | .key[1:] | tonumber | select(. >= 22)]
  | sort | reverse | .[]
' <<< "$schedule")

declare -A images
for major in $majors; do
  docker buildx imagetools inspect --raw "$repository:$major-alpine" > "$manifest"
  jq -e '.manifests | length > 0' "$manifest" >/dev/null
  hash=$(sha256sum "$manifest")
  image="$repository@sha256:${hash%% *}"

  for target in amd64 arm64 arm/v6 arm/v7; do
    [[ -z ${images[$target]:-} ]] || continue
    child=$(jq -r --arg arch "${target%/*}" --arg target "$target" '
      .manifests[]
      | select(.platform.os == "linux" and .platform.architecture == $arch)
      | select($arch == $target or .platform.variant == ($target | split("/")[1]))
      | .digest
    ' "$manifest")
    [[ -n $child ]] || continue
    [[ $child =~ ^sha256:[a-f0-9]{64}$ ]]
    version=$(docker buildx imagetools inspect "$repository@$child" --format '{{json .Image}}' |
      jq -er '.config.Env[] | select(startswith("NODE_VERSION=")) | split("=")[1]')
    [[ $version =~ ^$major\.[0-9]+\.[0-9]+$ ]]
    images[$target]=$image
    echo "linux/$target uses Node $version ($image)" >&2
    if [[ $target == amd64 ]]; then
      printf 'NODE_VERSION=%s\n' "$version"
    fi
  done
  if [[ ${#images[@]} -eq 4 ]]; then
    printf 'NODE_IMAGE=%s\n' "${images[amd64]}"
    printf 'NODE_ARM64_IMAGE=%s\n' "${images[arm64]}"
    printf 'NODE_ARM_V6_IMAGE=%s\n' "${images[arm/v6]}"
    printf 'NODE_ARM_V7_IMAGE=%s\n' "${images[arm/v7]}"
    exit 0
  fi
done

echo "No supported Alpine Node LTS image for all four release targets" >&2
exit 1
