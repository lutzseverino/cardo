#!/usr/bin/env bash

# plan: decides how this attempt reaches publication and prints
#   action=published | wait (with deployment_id=...) | upload
# wait: follows one deployment until Central serves exactly the signed files.
#
# <records-directory> holds what earlier attempts of the same run recorded:
# started-<attempt> before an upload and answer-<attempt> after it.

set -Eeuo pipefail

root_directory=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root_directory"

if [[ $# -ne 4 || ( $1 != plan && $1 != wait ) ]]; then
  echo "usage: $0 plan <version> <signed-maven-repository> <records-directory>" >&2
  echo "       $0 wait <version> <signed-maven-repository> <deployment-id>" >&2
  exit 2
fi

command=$1
version=$2
repository=$3
poll_seconds=${CENTRAL_POLL_SECONDS:-60}
wait_seconds=${CENTRAL_WAIT_SECONDS:-10800}
unanswered_wait_seconds=${CENTRAL_UNANSWERED_WAIT_SECONDS:-3600}
: "${CENTRAL_TOKEN_USERNAME:?CENTRAL_TOKEN_USERNAME is required}"
: "${CENTRAL_TOKEN_PASSWORD:?CENTRAL_TOKEN_PASSWORD is required}"
authorization=$(printf '%s:%s' "$CENTRAL_TOKEN_USERNAME" "$CENTRAL_TOKEN_PASSWORD" | base64 | tr -d '\n')
response=$(mktemp "${TMPDIR:-/tmp}/cardo-central-status.XXXXXX")
trap 'rm -f "$response"' EXIT

# Prints published, absent, partial or unavailable. Different bytes end the run.
public_state() {
  local status=0 state
  state=$(scripts/release/check-central-state.sh "$version" "$repository") || status=$?
  if [[ $status -eq 75 ]]; then
    echo unavailable
  elif [[ $status -ne 0 ]]; then
    return "$status"
  else
    echo "$state"
  fi
}

wait_until_public() {
  local deadline=$1 state
  while true; do
    state=$(public_state) || return 1
    [[ $state != published ]] || return 0
    [[ $SECONDS -lt $deadline ]] || return 10
    sleep "$poll_seconds"
  done
}

# Prints the deployment state, or unavailable when Central could not say.
deployment_state() {
  local status
  status=$(curl --silent --show-error --max-time 60 --request POST \
    --output "$response" --write-out '%{http_code}' \
    --header "Authorization: Bearer $authorization" \
    "https://central.sonatype.com/api/v1/publisher/status?id=$1") || status=000
  case $status in
    200) jq --exit-status --raw-output '.deploymentState | strings' "$response" ;;
    401|403)
      echo "Central refused the publishing token with HTTP $status" >&2
      return 1
      ;;
    *)
      echo "Central could not report deployment $1 (HTTP $status)" >&2
      echo unavailable
      ;;
  esac
}

plan_upload() {
  local state
  state=$(public_state)
  [[ $state == absent ]] || {
    echo "Central is $state for $version although no deployment is publishing it; refusing to upload" >&2
    exit 1
  }
  echo action=upload
}

if [[ $command == plan ]]; then
  records=$4
  state=$(public_state)
  if [[ $state == published ]]; then
    echo action=published
    exit 0
  fi
  attempt=
  # The first attempt has no records, and then not even their directory.
  if [[ -d $records ]]; then
    attempt=$(find "$records" -name 'started-*' | sed 's/.*started-//' | sort -n | tail -n 1)
  fi
  answer=
  if [[ -n $attempt && -f $records/answer-$attempt ]]; then
    answer=$(<"$records/answer-$attempt")
  fi
  if [[ -z $attempt || $answer == refused ]]; then
    plan_upload
  elif [[ -n $answer ]]; then
    state=$(deployment_state "$answer")
    if [[ $state == FAILED ]]; then
      # A failed deployment published nothing, so the same bundle may be sent again.
      echo "deployment $answer failed earlier; sending the same signed bundle again" >&2
      plan_upload
    else
      printf 'action=wait\ndeployment_id=%s\n' "$answer"
    fi
  else
    # Central may be publishing the bundle under an id that was lost. Give it
    # time to appear. After that a second upload of the same signed bytes is
    # safe: Central publishes one of them and rejects the other.
    echo "attempt $attempt started an upload without recording Central's answer" >&2
    status=0
    wait_until_public "$((SECONDS + unanswered_wait_seconds))" || status=$?
    case $status in
      0) echo action=published ;;
      10) plan_upload ;;
      *) exit "$status" ;;
    esac
  fi
  exit 0
fi

deployment_id=$4
[[ $deployment_id =~ ^[0-9a-f-]{36}$ ]] \
  || { echo "invalid Central deployment id: $deployment_id" >&2; exit 1; }
deadline=$((SECONDS + wait_seconds))
previous=
while true; do
  state=$(deployment_state "$deployment_id")
  if [[ $state != "$previous" ]]; then
    echo "Central deployment $deployment_id is $state"
    previous=$state
  fi
  case $state in
    PUBLISHED) break ;;
    FAILED)
      jq '.errors // {}' "$response" >&2
      echo "Central rejected deployment $deployment_id" >&2
      exit 1
      ;;
    PENDING|VALIDATING|VALIDATED|PUBLISHING|unavailable) ;;
    *) echo "Central reported an unknown deployment state: $state" >&2; exit 1 ;;
  esac
  [[ $SECONDS -lt $deadline ]] || {
    echo "Central deployment $deployment_id is still $state; re-run the failed jobs to keep waiting" >&2
    exit 1
  }
  sleep "$poll_seconds"
done

status=0
wait_until_public "$deadline" || status=$?
if [[ $status -eq 10 ]]; then
  echo "Central published $deployment_id but does not serve every file yet; re-run the failed jobs to keep waiting" >&2
  exit 1
elif [[ $status -ne 0 ]]; then
  exit "$status"
fi
echo "Central serves exactly the signed files of Cardo $version"
