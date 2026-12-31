#!/usr/bin/env bash

# Publishes the GitHub release with all its assets. A published release is
# immutable, so a re-run accepts an identical one and only replaces a draft
# that an interrupted attempt left behind.

set -Eeuo pipefail

if [[ $# -ne 3 ]]; then
  echo "usage: $0 <version> <notes-file> <asset-directory>" >&2
  exit 2
fi

version=$1
notes=$2
assets=$3
tag="v$version"
temporary_directory=$(mktemp -d "${TMPDIR:-/tmp}/cardo-github-release.XXXXXX")
trap 'rm -rf "$temporary_directory"' EXIT

if draft=$(gh release view "$tag" --json isDraft --jq .isDraft 2>"$temporary_directory/error"); then
  if [[ $draft == false ]]; then
    gh release download "$tag" --pattern release-manifest.json --dir "$temporary_directory"
    cmp --silent "$assets/release-manifest.json" "$temporary_directory/release-manifest.json" \
      || { echo "$tag is already published with a different release manifest" >&2; exit 1; }
    echo "Cardo $version is already published"
    exit 0
  fi
  gh release delete "$tag" --yes
elif ! grep --fixed-strings 'release not found' "$temporary_directory/error" >/dev/null; then
  cat "$temporary_directory/error" >&2
  echo "could not tell whether $tag is already published" >&2
  exit 1
fi

gh release create "$tag" --verify-tag \
  --title "Cardo $version" --notes-file "$notes" "$assets"/*
