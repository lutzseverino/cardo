#!/usr/bin/env bash

# Downloads every artifact the previous release manifest lists.

set -Eeuo pipefail

root_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root_directory"

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <previous-release-manifest> <repository-output>" >&2
  exit 2
fi

manifest=$1
output=$(mkdir -p "$2" && cd "$2" && pwd)
scripts/release/check-previous-manifest.py "$manifest"
version=$(jq --raw-output .version "$manifest")
group_path=io/github/lutzseverino/cardo
while IFS=$'\t' read -r artifact url expected; do
  destination="$output/$group_path/$artifact/$version/$artifact-$version.jar"
  mkdir -p "$(dirname "$destination")"
  curl --fail --location --silent --show-error "$url" --output "$destination" \
    || { echo "cannot download $artifact:$version, which its release manifest lists" >&2; exit 1; }
  actual=$(shasum -a 256 "$destination" | awk '{print $1}')
  [[ $actual == "$expected" ]] \
    || { echo "$artifact:$version differs from its release manifest" >&2; exit 1; }
done < <(jq --raw-output '.maven.artifacts[] | [.artifactId, .url, .sha256] | @tsv' "$manifest")
