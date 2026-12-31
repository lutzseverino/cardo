#!/usr/bin/env bash

# Proves that a pushed tag is a release request and prints its version and revision.

set -Eeuo pipefail

root_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root_directory"

if [[ $# -ne 1 ]]; then
  echo "usage: $0 <tag>" >&2
  exit 2
fi

tag=$1
[[ $tag == v* ]] || { echo "release tag must look like v1.2.3: $tag" >&2; exit 1; }
version=${tag#v}
scripts/release/validate-version.py "$version"
revision=$(git rev-parse HEAD)

tag_revision=$(git ls-remote --tags origin "refs/tags/$tag^{}" | awk '{print $1}')
[[ -n $tag_revision ]] || { echo "$tag is not an annotated tag on the remote" >&2; exit 1; }
[[ $tag_revision == "$revision" ]] \
  || { echo "$tag identifies $tag_revision, not the checked-out $revision" >&2; exit 1; }
git fetch --quiet --no-tags origin main
git merge-base --is-ancestor "$revision" FETCH_HEAD \
  || { echo "$tag identifies a revision that is not on main" >&2; exit 1; }

scripts/release/release-notes.py "$version" >/dev/null

printf 'version=%s\nrevision=%s\n' "$version" "$revision"
