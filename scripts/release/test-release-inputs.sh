#!/usr/bin/env bash

set -Eeuo pipefail

if [[ ${0##*/} == gh ]]; then
  echo "$1 $2" >>"$FIXTURE_GH/events"
  case "$1 $2" in
    'release view')
      case $(<"$FIXTURE_GH/state") in
        absent) echo 'release not found' >&2; exit 1 ;;
        unreachable) echo 'HTTP 503' >&2; exit 1 ;;
        draft) echo true ;;
        published) echo false ;;
      esac
      ;;
    'release download')
      [[ $3 == v1.2.3 && $4 == --pattern && $5 == release-manifest.json && $6 == --dir ]]
      cp "$FIXTURE_GH/published-manifest.json" "$7/release-manifest.json"
      ;;
    'release delete')
      [[ $* == 'release delete v1.2.3 --yes' && $(<"$FIXTURE_GH/state") == draft ]]
      ;;
    'release create') printf '%s\n' "${@:3}" >"$FIXTURE_GH/create" ;;
    *) echo "fixture received an unexpected gh command: $*" >&2; exit 1 ;;
  esac
  exit
fi

root_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root_directory"
temporary_directory=$(mktemp -d "${TMPDIR:-/tmp}/cardo-release-inputs.XXXXXX")
trap 'rm -rf "$temporary_directory"' EXIT

expect_failure() {
  local diagnostic=$1
  shift
  if "$@" >"$temporary_directory/failure.log" 2>&1; then
    echo "release input fixture unexpectedly passed: $*" >&2
    exit 1
  fi
  grep --fixed-strings -- "$diagnostic" "$temporary_directory/failure.log" >/dev/null || {
    cat "$temporary_directory/failure.log" >&2
    echo "release input failure omitted '$diagnostic': $*" >&2
    exit 1
  }
}

for version in 0.1.0 1.2.3 10.20.30; do
  scripts/release/validate-version.py "$version"
done
for version in 1.2 01.0.0 1.0.0-rc.1 1.0.0-SNAPSHOT 1.0.0+build v1.0.0 $'1.0.0\n' ''; do
  expect_failure 'must look like 1.2.3' scripts/release/validate-version.py "$version"
done

# A repository whose tags name good and bad release requests.
repository="$temporary_directory/repository"
remote="$temporary_directory/remote.git"
mkdir -p "$repository/scripts/release"
cp scripts/release/validate-tag.sh scripts/release/validate-version.py \
  scripts/release/release-notes.py "$repository/scripts/release/"
cat >"$repository/CHANGELOG.md" <<'MARKDOWN'
# Changelog

## 1.3.0

Newer.

## 1.2.3

### Added

- One thing.

```text
## 1.2.2
```

## 1.2.1

## 1.2.0

- Old.
MARKDOWN
git init --bare --quiet "$remote"
in_repository() { git -C "$repository" "$@"; }
in_repository init --quiet --initial-branch=main
in_repository config user.email release-fixture@example.invalid
in_repository config user.name 'Release fixture'
in_repository config commit.gpgSign false
in_repository config tag.gpgSign false
in_repository remote add origin "$remote"
in_repository add .
in_repository commit --quiet --message initial
released=$(in_repository rev-parse HEAD)
for version in 1.2.0 1.2.1 1.2.2 1.2.3 1.3.0-rc.1; do
  in_repository tag --annotate "v$version" --message "Cardo $version"
done
in_repository tag v1.3.0
in_repository commit --quiet --allow-empty --message advance
in_repository push --quiet --tags origin main
in_repository checkout --quiet -b unmerged
in_repository commit --quiet --allow-empty --message unmerged
in_repository tag --annotate v2.0.0 --message 'Cardo 2.0.0'
in_repository push --quiet origin v2.0.0

validate_tag() { "$repository/scripts/release/validate-tag.sh" "$1"; }
expect_failure 'not on main' validate_tag v2.0.0
# main may have moved on since the tagged merge.
in_repository checkout --quiet --detach "$released"
[[ $(validate_tag v1.2.3) == "version=1.2.3
revision=$released" ]] || { echo "valid release tag was not identified" >&2; exit 1; }
expect_failure 'must look like v1.2.3' validate_tag 1.2.3
expect_failure 'must look like 1.2.3' validate_tag v1.3.0-rc.1
expect_failure 'not an annotated tag' validate_tag v1.3.0
expect_failure 'not an annotated tag' validate_tag v1.2.4
expect_failure 'not the checked-out' validate_tag v2.0.0
expect_failure 'is empty' validate_tag v1.2.1
expect_failure "exactly one '## 1.2.2' section" validate_tag v1.2.2

release_notes() { (cd "$repository" && scripts/release/release-notes.py "$1"); }
[[ $(release_notes 1.2.3) == '### Added

- One thing.

```text
## 1.2.2
```' ]] || { echo "release notes are not exactly the changelog section" >&2; exit 1; }
[[ $(release_notes 1.2.0) == '- Old.' ]] \
  || { echo "the oldest changelog section was not found" >&2; exit 1; }
printf '\n## 1.2.0\n\n- Again.\n' >>"$repository/CHANGELOG.md"
expect_failure 'found 2' release_notes 1.2.0
rm "$repository/CHANGELOG.md"
expect_failure 'CHANGELOG.md is missing' release_notes 1.2.0

python3 - "$temporary_directory" <<'PY'
import pathlib
import sys
import zipfile

directory = pathlib.Path(sys.argv[1])
candidate = {"a.pom": b"pom", "a.pom.sha1": b"sum", "a.jar": b"jar"}
signed = {**candidate, "a.pom.asc": b"one", "a.jar.asc": b"two", "a.pom.asc.sha1": b"sum"}
bundles = {
    "candidate": candidate,
    "signed": signed,
    "changed": {**signed, "a.jar": b"other"},
    "extra": {**signed, "b.jar": b"jar", "b.jar.asc": b"three"},
    "missing": {name: data for name, data in signed.items() if not name.startswith("a.jar")},
    "unsigned": {name: data for name, data in signed.items() if name != "a.jar.asc"},
}
for name, entries in bundles.items():
    with zipfile.ZipFile(directory / f"{name}.zip", "w") as archive:
        for entry, data in entries.items():
            archive.writestr(entry, data)
PY
verify_bundle() {
  scripts/release/verify-signed-bundle.py \
    "$temporary_directory/candidate.zip" "$temporary_directory/$1.zip"
}
verify_bundle signed
for bundle in changed extra missing; do
  expect_failure 'differs from the validated candidate' verify_bundle "$bundle"
done
expect_failure 'one signature per file' verify_bundle unsigned
printf 'no archive' >"$temporary_directory/broken.zip"
expect_failure 'cannot read Central bundle' verify_bundle broken

mkdir -p "$temporary_directory/bin" "$temporary_directory/assets"
ln -s "$root_directory/scripts/release/test-release-inputs.sh" "$temporary_directory/bin/gh"
echo '{"version":"1.2.3"}' >"$temporary_directory/assets/release-manifest.json"
echo sums >"$temporary_directory/assets/checksums.sha256"
echo notes >"$temporary_directory/notes.md"
github_release() {
  PATH="$temporary_directory/bin:$PATH" FIXTURE_GH="$temporary_directory/gh" \
    scripts/release/create-github-release.sh 1.2.3 \
    "$temporary_directory/notes.md" "$temporary_directory/assets"
}
github_state() {
  rm -rf "$temporary_directory/gh"
  mkdir "$temporary_directory/gh"
  echo "$1" >"$temporary_directory/gh/state"
  cp "$temporary_directory/assets/release-manifest.json" \
    "$temporary_directory/gh/published-manifest.json"
}
expect_events() {
  [[ $(<"$temporary_directory/gh/events") == "$1" ]] \
    || { echo "unexpected GitHub release calls:" >&2; cat "$temporary_directory/gh/events" >&2; exit 1; }
}

github_state absent
github_release
expect_events $'release view\nrelease create'
[[ $(<"$temporary_directory/gh/create") == "v1.2.3
--verify-tag
--title
Cardo 1.2.3
--notes-file
$temporary_directory/notes.md
$temporary_directory/assets/checksums.sha256
$temporary_directory/assets/release-manifest.json" ]] \
  || { echo "GitHub release was not created with its notes and every asset" >&2; exit 1; }
github_state draft
github_release
expect_events $'release view\nrelease delete\nrelease create'
github_state published
github_release >/dev/null
expect_events $'release view\nrelease download'
github_state published
echo other >"$temporary_directory/gh/published-manifest.json"
expect_failure 'already published with a different' github_release
expect_events $'release view\nrelease download'
github_state unreachable
expect_failure 'could not tell' github_release
expect_events 'release view'

echo "release input fixtures passed"
