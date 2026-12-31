#!/usr/bin/env bash

set -Eeuo pipefail

if [[ ${0##*/} == curl ]]; then
  output=
  url=
  bundle=
  while [[ $# -gt 0 ]]; do
    case $1 in
      --output)
        output=$2
        shift 2
        ;;
      --write-out|--max-time|--request|--header)
        shift 2
        ;;
      --form)
        bundle=$2
        shift 2
        ;;
      --location|--silent|--show-error)
        shift
        ;;
      *)
        url=$1
        shift
        ;;
    esac
  done
  case $url in
    https://central.sonatype.com/api/v1/publisher/upload*)
      [[ $url == *'name=cardo-1.2.3&publishingType=AUTOMATIC' && $bundle == bundle=@* ]] \
        || { echo "fixture received a malformed Central upload" >&2; exit 1; }
      echo upload >>"$MOCK_PORTAL/events"
      if [[ -n ${MOCK_UPLOAD_CURL_STATUS:-} ]]; then
        exit "$MOCK_UPLOAD_CURL_STATUS"
      fi
      printf '%s' "${MOCK_DEPLOYMENT_ID:-}" >"$output"
      printf '%s' "${MOCK_UPLOAD_STATUS:-201}"
      exit
      ;;
    https://central.sonatype.com/api/v1/publisher/status?id=*)
      # Every request takes the next prepared state; the last one stays.
      state=$(head -n 1 "$MOCK_PORTAL/states")
      if [[ $(wc -l <"$MOCK_PORTAL/states") -gt 1 ]]; then
        sed -i 1d "$MOCK_PORTAL/states"
      fi
      echo "status:${url##*=}:$state" >>"$MOCK_PORTAL/events"
      if [[ $state =~ ^[0-9]{3}$ ]]; then
        printf '{}' >"$output"
        printf '%s' "$state"
        exit
      fi
      if [[ $state == PUBLISHED && -n ${MOCK_PUBLISHES:-} ]]; then
        cp -R "$MOCK_PUBLISHES/." "$MOCK_CENTRAL_DIRECTORY/"
      fi
      printf '{"deploymentState":"%s","errors":{"common":["fixture reason"]}}' "$state" >"$output"
      printf 200
      exit
      ;;
  esac
  if [[ -n ${MOCK_CENTRAL_HTTP_STATUS:-} ]]; then
    : >"$output"
    printf '%s' "$MOCK_CENTRAL_HTTP_STATUS"
    exit
  fi
  relative=${url#https://repo1.maven.org/maven2/io/github/lutzseverino/cardo/}
  source_file="$MOCK_CENTRAL_DIRECTORY/$relative"
  if [[ -f $source_file ]]; then
    cp "$source_file" "$output"
    printf 200
  else
    : >"$output"
    printf 404
  fi
  exit
fi

root_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root_directory"
temporary_directory=$(mktemp -d "${TMPDIR:-/tmp}/cardo-central-state-test.XXXXXX")
trap 'rm -rf "$temporary_directory"' EXIT

repository="$temporary_directory/maven-repository"
release_root="$repository/io/github/lutzseverino/cardo"
central="$temporary_directory/central"
mock_bin="$temporary_directory/bin"
version=1.2.3
mkdir -p "$release_root/cardo/$version" "$release_root/example/$version" "$central" "$mock_bin"
printf 'root-pom\n' >"$release_root/cardo/$version/cardo-$version.pom"
printf 'binary\n' >"$release_root/example/$version/example-$version.jar"
printf 'sources\n' >"$release_root/example/$version/example-$version-sources.jar"
printf 'javadoc\n' >"$release_root/example/$version/example-$version-javadoc.jar"
printf 'inventory\n' >"$release_root/example/$version/example-$version-cyclonedx.json"
printf 'signature\n' >"$release_root/example/$version/example-$version.jar.asc"
printf 'ignored checksum\n' >"$release_root/example/$version/example-$version.jar.sha256"

ln -s "$root_directory/scripts/release/test-central-state.sh" "$mock_bin/curl"

check_state() {
  local expected=$1
  local remote_directory=$2
  local actual
  actual=$(PATH="$mock_bin:$PATH" MOCK_CENTRAL_DIRECTORY="$remote_directory" \
    scripts/release/check-central-state.sh "$version" "$repository")
  [[ $actual == "$expected" ]] \
    || { echo "expected Central state $expected, got $actual" >&2; exit 1; }
}

expect_failure() {
  local label=$1
  local remote_directory=$2
  if PATH="$mock_bin:$PATH" MOCK_CENTRAL_DIRECTORY="$remote_directory" \
    scripts/release/check-central-state.sh "$version" "$repository" >/dev/null 2>&1; then
    echo "Central state fixture unexpectedly accepted $label" >&2
    exit 1
  fi
}

expect_http_failure() {
  local label=$1
  local status=$2
  local output result=0
  output=$(PATH="$mock_bin:$PATH" MOCK_CENTRAL_DIRECTORY="$absent" \
    MOCK_CENTRAL_HTTP_STATUS="$status" \
    scripts/release/check-central-state.sh "$version" "$repository" 2>&1) || result=$?
  [[ $result -eq 75 ]] \
    || { echo "Central state fixture returned $result instead of 75 for $label" >&2; exit 1; }
  [[ $output == *"HTTP $status"* ]] \
    || { echo "Central state fixture did not report HTTP $status for $label" >&2; exit 1; }
}

absent="$central/absent"
identical="$central/identical"
lone_secondary="$central/lone-secondary"
lone_javadoc="$central/lone-javadoc"
lone_cyclonedx="$central/lone-cyclonedx"
lone_signature="$central/lone-signature"
mixed="$central/mixed"
mismatch="$central/mismatch"
mkdir -p \
  "$absent" \
  "$identical" \
  "$lone_secondary" \
  "$lone_javadoc" \
  "$lone_cyclonedx" \
  "$lone_signature" \
  "$mixed" \
  "$mismatch"
cp -R "$release_root/." "$identical/"
printf 'different ignored checksum\n' \
  >"$identical/example/$version/example-$version.jar.sha256"
mkdir -p \
  "$lone_secondary/example/$version" \
  "$lone_javadoc/example/$version" \
  "$lone_cyclonedx/example/$version" \
  "$lone_signature/example/$version"
cp "$release_root/example/$version/example-$version-sources.jar" \
  "$lone_secondary/example/$version/"
cp "$release_root/example/$version/example-$version-javadoc.jar" \
  "$lone_javadoc/example/$version/"
cp "$release_root/example/$version/example-$version-cyclonedx.json" \
  "$lone_cyclonedx/example/$version/"
cp "$release_root/example/$version/example-$version.jar.asc" \
  "$lone_signature/example/$version/"
mkdir -p "$mixed/cardo/$version"
cp "$release_root/cardo/$version/cardo-$version.pom" "$mixed/cardo/$version/"
cp -R "$release_root/." "$mismatch/"
printf 'different binary\n' >"$mismatch/example/$version/example-$version.jar"

check_state absent "$absent"
check_state published "$identical"
check_state partial "$lone_secondary"
check_state partial "$lone_javadoc"
check_state partial "$lone_cyclonedx"
check_state partial "$lone_signature"
check_state partial "$mixed"
expect_failure mismatch "$mismatch"
expect_http_failure forbidden 403
expect_http_failure rate-limited 429
expect_http_failure service-unavailable 503

first_id=11111111-1111-1111-1111-111111111111
second_id=22222222-2222-2222-2222-222222222222
portal="$temporary_directory/portal"
records="$temporary_directory/records"
served="$temporary_directory/served"

# Starts a scenario from what Central serves, followed by its deployment states.
scenario() {
  rm -rf "$portal" "$records" "$served"
  mkdir -p "$portal" "$records" "$served"
  cp -R "$1/." "$served/"
  shift
  : >"$portal/events"
  printf '%s\n' "$@" >"$portal/states"
}

deployment() {
  PATH="$mock_bin:$PATH" MOCK_CENTRAL_DIRECTORY="$served" MOCK_PORTAL="$portal" \
    CENTRAL_TOKEN_USERNAME=fixture CENTRAL_TOKEN_PASSWORD=fixture \
    CENTRAL_POLL_SECONDS=0 CENTRAL_WAIT_SECONDS="${wait_limit:-30}" \
    CENTRAL_UNANSWERED_WAIT_SECONDS=0 \
    scripts/release/central-deployment.sh "$@"
}

expect_plan() {
  local label=$1 expected=$2 actual
  actual=$(deployment plan "$version" "$repository" "$records" 2>"$temporary_directory/plan.log") || {
    cat "$temporary_directory/plan.log" >&2
    echo "Central plan failed for $label" >&2
    exit 1
  }
  [[ $actual == "$expected" ]] \
    || { echo "Central plan for $label is $actual instead of $expected" >&2; exit 1; }
}

expect_deployment_failure() {
  local label=$1 diagnostic=$2
  shift 2
  if deployment "$@" >"$temporary_directory/failure.log" 2>&1; then
    echo "Central deployment fixture unexpectedly accepted $label" >&2
    exit 1
  fi
  grep --fixed-strings -- "$diagnostic" "$temporary_directory/failure.log" >/dev/null || {
    cat "$temporary_directory/failure.log" >&2
    echo "Central deployment failure for $label omitted its diagnostic" >&2
    exit 1
  }
}

scenario "$absent" PENDING
expect_plan no-upload-recorded action=upload
# Downloading no artifacts does not create their directory.
rmdir "$records"
expect_plan first-attempt action=upload
scenario "$identical" PENDING
touch "$records/started-1"
expect_plan already-published action=published
scenario "$absent" PUBLISHING
touch "$records/started-1"
echo "$first_id" >"$records/answer-1"
expect_plan running-deployment "action=wait
deployment_id=$first_id"
scenario "$mixed" PUBLISHED
touch "$records/started-1"
echo "$first_id" >"$records/answer-1"
expect_plan partly-visible-deployment "action=wait
deployment_id=$first_id"
scenario "$absent" 503
touch "$records/started-1"
echo "$first_id" >"$records/answer-1"
expect_plan unreachable-portal "action=wait
deployment_id=$first_id"
scenario "$absent" FAILED
touch "$records/started-1"
echo "$first_id" >"$records/answer-1"
expect_plan failed-deployment action=upload
scenario "$absent" PENDING
touch "$records/started-1"
echo refused >"$records/answer-1"
expect_plan refused-upload action=upload
scenario "$absent" PENDING
touch "$records/started-2"
expect_plan unanswered-upload action=upload
grep --fixed-strings "attempt 2 started an upload" "$temporary_directory/plan.log" >/dev/null \
  || { echo "an unanswered upload was not reported" >&2; exit 1; }
# Attempt 10 is newer than attempt 9.
scenario "$absent" PUBLISHING
touch "$records/started-9" "$records/started-10"
echo "$first_id" >"$records/answer-9"
echo "$second_id" >"$records/answer-10"
expect_plan newest-attempt "action=wait
deployment_id=$second_id"
scenario "$mixed" PENDING
expect_deployment_failure unexplained-partial 'refusing to upload' \
  plan "$version" "$repository" "$records"
scenario "$mismatch" PENDING
expect_deployment_failure plan-mismatch 'different bytes' \
  plan "$version" "$repository" "$records"
scenario "$mismatch" PENDING
touch "$records/started-1"
expect_deployment_failure unanswered-mismatch 'different bytes' \
  plan "$version" "$repository" "$records"
scenario "$absent" PENDING
MOCK_CENTRAL_HTTP_STATUS=503 expect_deployment_failure unproven-absence 'refusing to upload' \
  plan "$version" "$repository" "$records"

scenario "$absent" PENDING VALIDATING 503 VALIDATED PUBLISHING PUBLISHED
MOCK_PUBLISHES="$release_root" deployment wait "$version" "$repository" "$first_id" \
  >"$temporary_directory/wait.log" 2>&1 \
  || { cat "$temporary_directory/wait.log" >&2; exit 1; }
[[ $(wc -l <"$portal/events") -eq 6 ]] \
  || { echo "waiting did not follow every deployment state" >&2; exit 1; }
scenario "$absent" VALIDATING FAILED
expect_deployment_failure failed 'fixture reason' wait "$version" "$repository" "$first_id"
scenario "$absent" NONSENSE
expect_deployment_failure unknown-state 'unknown deployment state' \
  wait "$version" "$repository" "$first_id"
scenario "$absent" 401
expect_deployment_failure bad-token 'refused the publishing token' \
  wait "$version" "$repository" "$first_id"
scenario "$mismatch" PUBLISHED
expect_deployment_failure published-mismatch 'different bytes' \
  wait "$version" "$repository" "$first_id"
if grep --fixed-strings 'keep waiting' "$temporary_directory/failure.log" >/dev/null; then
  echo "different bytes on Central did not end the wait at once" >&2
  exit 1
fi
wait_limit=0
scenario "$absent" PUBLISHING
expect_deployment_failure endless-publication 'keep waiting' \
  wait "$version" "$repository" "$first_id"
scenario "$mixed" PUBLISHED
expect_deployment_failure endless-propagation 'does not serve every file' \
  wait "$version" "$repository" "$first_id"

upload() {
  rm -f "$temporary_directory/answer"
  PATH="$mock_bin:$PATH" MOCK_PORTAL="$portal" \
    CENTRAL_TOKEN_USERNAME=fixture CENTRAL_TOKEN_PASSWORD=fixture \
    scripts/release/upload-central.sh "$version" "$temporary_directory/bundle.zip" \
    "$temporary_directory/answer" >/dev/null 2>&1
}

expect_refusal() {
  if upload; then
    echo "$1 Central upload unexpectedly passed" >&2
    exit 1
  fi
  [[ $(cat "$temporary_directory/answer" 2>/dev/null) == "$2" ]] \
    || { echo "$1 Central upload recorded the wrong answer" >&2; exit 1; }
}

echo bundle >"$temporary_directory/bundle.zip"
MOCK_DEPLOYMENT_ID=$first_id upload
[[ $(<"$temporary_directory/answer") == "$first_id" ]] \
  || { echo "accepted Central upload did not record its deployment" >&2; exit 1; }
MOCK_UPLOAD_STATUS=401 expect_refusal unauthorized refused
MOCK_UPLOAD_CURL_STATUS=7 expect_refusal unconnected refused
MOCK_UPLOAD_STATUS=502 expect_refusal unclear ''
MOCK_UPLOAD_CURL_STATUS=52 expect_refusal interrupted ''
MOCK_DEPLOYMENT_ID=nonsense expect_refusal unreadable ''

echo "Central state fixtures passed"
