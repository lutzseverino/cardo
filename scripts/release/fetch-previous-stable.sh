#!/usr/bin/env bash

# Writes the manifest of the latest stable release before <version>, or an empty
# file when there is none.

set -Eeuo pipefail

root_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <version> <output-manifest>" >&2
  exit 2
fi

: "${GITHUB_TOKEN:?GITHUB_TOKEN is required}"
version=$1
output=$2
releases=$(mktemp)
trap 'rm -f "$releases"' EXIT
curl --fail --location --silent --show-error \
  --header "Authorization: Bearer $GITHUB_TOKEN" \
  --header 'Accept: application/vnd.github+json' \
  'https://api.github.com/repos/lutzseverino/cardo/releases?per_page=100' \
  --output "$releases"
# The 0.1.0-rc releases stay marked as pre-releases and are no baseline. A re-run
# after publication must not compare the release with itself.
url=$(jq --raw-output --arg tag "v$version" \
  '[.[] | select(.draft == false and .prerelease == false and .tag_name != $tag)
    | .assets[] | select(.name == "release-manifest.json")][0].browser_download_url // empty' \
  "$releases")
if [[ -z $url ]]; then
  : >"$output"
  echo "no previous stable release baseline exists"
else
  curl --fail --location --silent --show-error \
    --header "Authorization: Bearer $GITHUB_TOKEN" "$url" --output "$output"
  "$root_directory/scripts/release/check-previous-manifest.py" "$output"
  echo "selected previous stable Cardo $(jq --raw-output .version "$output")"
fi
