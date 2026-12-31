#!/usr/bin/env bash

set -Eeuo pipefail

root_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root_directory"

temporary_directory=$(mktemp -d "${TMPDIR:-/tmp}/cardo-compatibility.XXXXXX")
trap 'rm -rf "$temporary_directory"' EXIT
# The previous release manifest alone decides what the previous release held.
# These fixtures run the comparison scripts in a small repository against a
# release of three artifacts and two service contracts.
fixture="$temporary_directory/repository"
central="$temporary_directory/central"
fixture_bin="$temporary_directory/bin"
mkdir -p "$fixture/scripts/release" "$fixture/.github/scripts" "$fixture/release" "$fixture_bin"
for script in check-break-policy.py check-previous-manifest.py compare-java-api.sh \
  compare-released-openapi.sh download-previous-maven.sh fetch-previous-stable.sh; do
  cp "scripts/release/$script" "$fixture/scripts/release/"
done
cp .github/scripts/bundle-openapi.sh .github/scripts/compare-openapi.sh "$fixture/.github/scripts/"
cat >"$fixture/scripts/release/run-japicmp.sh" <<'SH'
#!/usr/bin/env bash
[[ -f $1 && -f $2 ]] || exit 1
echo "compared $(basename "$1") with $(basename "$2")"
[[ $(<"$2") != breaking ]] || exit 10
SH
cat >"$fixture_bin/curl" <<'SH'
#!/usr/bin/env bash
while [[ $# -gt 0 ]]; do
  case $1 in
    --output) output=$2; shift 2 ;;
    --header) shift 2 ;;
    --*) shift ;;
    *) url=$1; shift ;;
  esac
done
[[ -f $FIXTURE_CENTRAL/${url#https://} ]] || { echo "HTTP 404 for $url" >&2; exit 22; }
cp "$FIXTURE_CENTRAL/${url#https://}" "$output"
SH
cat >"$fixture_bin/npx" <<'SH'
#!/usr/bin/env bash
[[ "$1 $2 $3 $4 $7" == '--no-install redocly bundle --config --output' ]] || exit 1
cp "$6" "$8"
SH
cat >"$fixture_bin/oasdiff" <<'SH'
#!/usr/bin/env bash
echo "compared $(basename "$4")"
[[ $(<"$5") != breaking ]] || exit 1
SH
chmod +x "$fixture/scripts/release/"* "$fixture_bin/"*
printf '%s\n' cardo-openapi-contracts kept added >"$fixture/release/supported-artifacts.txt"
git -C "$fixture" init --quiet --initial-branch=main
git -C "$fixture" config user.email release-fixture@example.invalid
git -C "$fixture" config user.name 'Release fixture'
git -C "$fixture" config commit.gpgSign false
git -C "$fixture" add .
git -C "$fixture" commit --quiet --message initial
previous_revision=$(git -C "$fixture" rev-parse HEAD)

python3 - "$temporary_directory" "$previous_revision" <<'PY'
import copy
import hashlib
import json
import pathlib
import sys
import zipfile

directory = pathlib.Path(sys.argv[1])
host = directory / "central/repo1.maven.org/maven2"
group = "io/github/lutzseverino/cardo"
root = "META-INF/cardo/openapi"


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def relative(artifact):
    return f"{group}/{artifact}/0.1.0/{artifact}-0.1.0.jar"


documents = {
    "common-errors": f"{root}/common/openapi/errors.yaml",
    "identity": f"{root}/identity/openapi/identity.yaml",
    "invite": f"{root}/invite/openapi/invite.yaml",
}
for artifact in ("cardo-openapi-contracts", "kept"):
    (host / relative(artifact)).parent.mkdir(parents=True)
with zipfile.ZipFile(host / relative("cardo-openapi-contracts"), "w") as archive:
    for name, path in documents.items():
        archive.writestr(path, name)
(host / relative("kept")).write_text("kept")


def entry(artifact):
    data = (host / relative(artifact)).read_bytes()
    return {
        "artifactId": artifact,
        "sha256": sha256(data),
        "url": f"https://repo1.maven.org/maven2/{relative(artifact)}",
    }


contracts = entry("cardo-openapi-contracts")
valid = {
    "schemaVersion": 1,
    "version": "0.1.0",
    "sourceRevision": sys.argv[2],
    "maven": {"artifacts": [contracts, entry("kept")]},
    "openapiContracts": {
        "url": contracts["url"],
        "sha256": contracts["sha256"],
        "documents": [
            {"document": name, "path": path, "sha256": sha256(name.encode())}
            for name, path in documents.items()
        ],
    },
}


def write(name, change=lambda manifest: None):
    manifest = copy.deepcopy(valid)
    change(manifest)
    (directory / f"{name}.json").write_text(json.dumps(manifest))


def gone(manifest):
    manifest["maven"]["artifacts"].append(
        {**valid["maven"]["artifacts"][1], "artifactId": "gone",
         "url": f"https://repo1.maven.org/maven2/{relative('gone')}"}
    )


def moved(manifest):
    # The released archive holds this document where nothing reads it any more.
    manifest["openapiContracts"]["documents"][1]["document"] = "renamed"


write("valid")
write("missing-artifact", gone)
write("changed-artifact", lambda m: m["maven"]["artifacts"][1].update(sha256="0" * 64))
write("missing-contracts", lambda m: m["openapiContracts"].update(
    url=f"https://repo1.maven.org/maven2/{relative('gone')}"))
write("changed-contracts", lambda m: m["openapiContracts"].update(sha256="0" * 64))
write("missing-document", lambda m: m["openapiContracts"]["documents"].append(
    {"document": "billing", "path": f"{root}/billing/openapi/billing.yaml", "sha256": "0" * 64}))
write("changed-document", lambda m: m["openapiContracts"]["documents"][1].update(sha256="0" * 64))
write("moved-document", moved)

(directory / "malformed").mkdir()
write("malformed/schema", lambda m: m.update(schemaVersion=2))
write("malformed/version", lambda m: m.pop("version"))
write("malformed/revision", lambda m: m.update(sourceRevision="main"))
write("malformed/no-maven", lambda m: m.pop("maven"))
write("malformed/no-artifacts", lambda m: m["maven"].update(artifacts=[]))
write("malformed/unnamed-artifact", lambda m: m["maven"]["artifacts"][0].pop("artifactId"))
write("malformed/unsafe-artifact", lambda m: m["maven"]["artifacts"][0].update(artifactId="../a"))
write("malformed/repeated-artifact", lambda m: m["maven"]["artifacts"].append(entry("kept")))
write("malformed/artifact-hash", lambda m: m["maven"]["artifacts"][0].pop("sha256"))
write("malformed/artifact-url", lambda m: m["maven"]["artifacts"][0].update(url="https://example.com/a"))
write("malformed/no-contracts", lambda m: m.pop("openapiContracts"))
write("malformed/no-documents", lambda m: m["openapiContracts"].pop("documents"))
write("malformed/document-path", lambda m: m["openapiContracts"]["documents"][0].update(
    path=f"{root}/../a"))
write("malformed/document-hash", lambda m: m["openapiContracts"]["documents"][0].pop("sha256"))
(directory / "malformed/syntax.json").write_text('{"schemaVersion": 1,')

new = directory / "new" / group
for artifact in ("cardo-openapi-contracts", "kept", "added"):
    path = new / artifact / "0.2.0" / f"{artifact}-0.2.0.jar"
    path.parent.mkdir(parents=True)
    path.write_text("compatible")
current = directory / "current"
current.mkdir()
for name in ("common-errors", "identity", "invite", "billing"):
    (current / f"{name}.yaml").write_text("compatible")

releases = [
    {"draft": draft, "prerelease": prerelease, "tag_name": tag, "assets": [
        {"name": "release-manifest.json", "browser_download_url": f"https://github.com/{tag}"}]}
    for tag, draft, prerelease in (
        ("v0.2.0", False, False),
        ("v0.1.1", True, False),
        ("v0.1.0", False, False),
        ("v0.1.0-rc.5", False, True),
    )
]
api = directory / "central/api.github.com/repos/lutzseverino/cardo"
api.mkdir(parents=True)
(api / "releases?per_page=100").write_text(json.dumps(releases))
(directory / "central/github.com").mkdir()
PY

in_fixture() {
  PATH="$fixture_bin:$PATH" FIXTURE_CENTRAL="$central" GITHUB_TOKEN=fixture \
    "$fixture/scripts/release/$1" "${@:2}"
}
download() {
  rm -rf "$temporary_directory/previous"
  in_fixture download-previous-maven.sh "$temporary_directory/$1.json" "$temporary_directory/previous"
}
compare_java() {
  in_fixture compare-java-api.sh "$temporary_directory/$1.json" "$temporary_directory/previous" \
    "$temporary_directory/new" 0.2.0 "$temporary_directory/java-reports"
}
compare_openapi() {
  (cd "$fixture" && in_fixture compare-released-openapi.sh "$temporary_directory/$1.json" \
    "$temporary_directory/current" oasdiff "$temporary_directory/openapi-reports")
}
fetch_previous() {
  in_fixture fetch-previous-stable.sh "$1" "$temporary_directory/fetched.json"
}
expect_output() {
  local expected=$1 actual
  shift
  actual=$("$@")
  [[ $actual == "$expected" ]] \
    || { printf 'unexpected output of %s:\n%s\n' "$*" "$actual" >&2; exit 1; }
}
expect_failure() {
  local diagnostic=$1
  shift
  if "$@" >"$temporary_directory/failure.log" 2>&1; then
    echo "previous-release fixture unexpectedly passed: $*" >&2
    exit 1
  fi
  grep --fixed-strings -- "$diagnostic" "$temporary_directory/failure.log" >/dev/null || {
    cat "$temporary_directory/failure.log" >&2
    echo "previous-release failure omitted '$diagnostic': $*" >&2
    exit 1
  }
}

# A new artifact and a new contract have nothing to be compared with.
download valid
expect_output 'added is new since 0.1.0; nothing to compare
compared kept-0.1.0.jar with kept-0.2.0.jar' compare_java valid
expect_output 'billing/openapi/billing.yaml does not exist in the comparison base
OpenAPI compatibility report: identity
compared identity.yaml
OpenAPI compatibility report: invite
compared invite.yaml
OpenAPI contract billing is new; nothing to compare' compare_openapi valid

# Whatever the manifest lists must still be there, unchanged.
expect_failure 'cannot download gone:0.1.0' download missing-artifact
expect_failure 'kept:0.1.0 differs from its release manifest' download changed-artifact
expect_failure 'cannot download the released OpenAPI contracts' compare_openapi missing-contracts
expect_failure 'contracts artifact differs from its manifest' compare_openapi changed-contracts
expect_failure 'lack a document of their manifest' compare_openapi missing-document
expect_failure 'document differs from its manifest' compare_openapi changed-document
expect_failure 'document renamed cannot be compared' compare_openapi moved-document
for manifest in "$temporary_directory/malformed/"*.json; do
  name=malformed/$(basename "$manifest" .json)
  for reader in download compare_java compare_openapi; do
    expect_failure 'previous release manifest' "$reader" "$name"
  done
done

# Real breaks, including a dropped artifact, still need an authorizing commit.
download valid
expect_break_policy() {
  expect_failure 'incompatible change requires' compare_java valid
}
echo breaking >"$temporary_directory/new/io/github/lutzseverino/cardo/kept/0.2.0/kept-0.2.0.jar"
expect_break_policy
echo compatible >"$temporary_directory/new/io/github/lutzseverino/cardo/kept/0.2.0/kept-0.2.0.jar"
printf '%s\n' cardo-openapi-contracts added >"$fixture/release/supported-artifacts.txt"
expect_break_policy
git -C "$fixture" commit --quiet --all --message 'feat!: drop kept' \
  --message 'BREAKING CHANGE: kept is gone.' --message 'Java-Migration: #1'
compare_java valid >/dev/null 2>&1 \
  || { echo "an authorized artifact removal was rejected" >&2; exit 1; }
echo breaking >"$temporary_directory/current/invite.yaml"
status=0
compare_openapi valid >/dev/null 2>&1 || status=$?
[[ $status -eq 10 ]] || { echo "breaking contract returned $status instead of 10" >&2; exit 1; }

# The baseline is the latest stable release other than the one being published.
cp "$temporary_directory/valid.json" "$central/github.com/v0.1.0"
expect_output 'selected previous stable Cardo 0.1.0' fetch_previous 0.2.0
cp "$temporary_directory/malformed/no-artifacts.json" "$central/github.com/v0.1.0"
expect_failure 'previous release manifest is malformed' fetch_previous 0.2.0
releases="$central/api.github.com/repos/lutzseverino/cardo/releases?per_page=100"
echo '[{"draft":false,"prerelease":true,"tag_name":"v0.1.0-rc.5","assets":[]}]' >"$releases"
expect_output 'no previous stable release baseline exists' fetch_previous 0.1.0
[[ ! -s $temporary_directory/fetched.json ]] \
  || { echo "a missing baseline left a manifest behind" >&2; exit 1; }
echo '{"message":"Bad credentials"}' >"$releases"
expect_failure 'Cannot index' fetch_previous 0.1.0
echo "previous-release fixtures passed"

mkdir -p "$temporary_directory/old/example" "$temporary_directory/additive/example" "$temporary_directory/breaking/example"

printf '%s\n' 'package example; public class Contract { public String value() { return "old"; } }' \
  >"$temporary_directory/old/example/Contract.java"
printf '%s\n' 'package example; public class Contract { public String value() { return "new"; } public int count() { return 1; } }' \
  >"$temporary_directory/additive/example/Contract.java"
printf '%s\n' 'package example; public class Contract { public long value() { return 1; } }' \
  >"$temporary_directory/breaking/example/Contract.java"

for fixture in old additive breaking; do
  javac -d "$temporary_directory/$fixture/classes" "$temporary_directory/$fixture/example/Contract.java"
  jar --create --file "$temporary_directory/$fixture.jar" -C "$temporary_directory/$fixture/classes" .
done

scripts/release/run-japicmp.sh \
  "$temporary_directory/old.jar" "$temporary_directory/additive.jar" "$temporary_directory/additive-report"

set +e
scripts/release/run-japicmp.sh \
  "$temporary_directory/old.jar" "$temporary_directory/breaking.jar" "$temporary_directory/breaking-report"
status=$?
set -e
[[ $status -eq 10 ]] || { echo "breaking Java fixture returned $status instead of 10" >&2; exit 1; }

echo "Java compatibility fixtures passed"
