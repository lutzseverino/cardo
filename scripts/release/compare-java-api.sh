#!/usr/bin/env bash

# Compares the artifacts the previous release manifest lists. Anything else is new.

set -Eeuo pipefail

root_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root_directory"

if [[ $# -ne 5 ]]; then
  echo "usage: $0 <previous-release-manifest> <old-repository> <new-repository> <new-version> <report-directory>" >&2
  exit 2
fi

manifest=$1
old_repository=$(cd "$2" && pwd)
new_repository=$(cd "$3" && pwd)
new_version=$4
report_directory=$(mkdir -p "$5" && cd "$5" && pwd)
scripts/release/check-previous-manifest.py "$manifest"
old_version=$(jq --raw-output .version "$manifest")
previous_revision=$(jq --raw-output .sourceRevision "$manifest")
current_revision=$(git rev-parse HEAD)
group_path=io/github/lutzseverino/cardo
previous_artifacts=$(jq --raw-output '.maven.artifacts[].artifactId' "$manifest")
breaking=0

while IFS= read -r artifact; do
  grep --fixed-strings --line-regexp --quiet -- "$artifact" <<<"$previous_artifacts" \
    || echo "$artifact is new since $old_version; nothing to compare"
done <release/supported-artifacts.txt

while IFS= read -r artifact; do
  if ! grep --fixed-strings --line-regexp --quiet -- "$artifact" release/supported-artifacts.txt; then
    echo "$artifact was published in $old_version and is now missing" >&2
    breaking=1
    continue
  fi
  [[ $artifact == cardo-openapi-contracts ]] && continue
  old_jar="$old_repository/$group_path/$artifact/$old_version/$artifact-$old_version.jar"
  new_jar="$new_repository/$group_path/$artifact/$new_version/$artifact-$new_version.jar"
  set +e
  scripts/release/run-japicmp.sh "$old_jar" "$new_jar" "$report_directory/$artifact" </dev/null
  status=$?
  set -e
  if [[ $status -eq 10 ]]; then
    breaking=1
  elif [[ $status -ne 0 ]]; then
    exit "$status"
  fi
done <<<"$previous_artifacts"

if [[ $breaking -eq 1 ]]; then
  scripts/release/check-break-policy.py Java-Migration "$previous_revision" "$current_revision"
fi
