#!/usr/bin/env bash

# Uploads the signed bundle once and writes Central's answer: the deployment id,
# or "refused" when Central certainly created none. No answer file means that
# nobody knows whether Central received the bundle.

set -Eeuo pipefail

if [[ $# -ne 3 ]]; then
  echo "usage: $0 <version> <central-bundle.zip> <answer-output>" >&2
  exit 2
fi

version=$1
bundle=$2
answer=$3
: "${CENTRAL_TOKEN_USERNAME:?CENTRAL_TOKEN_USERNAME is required}"
: "${CENTRAL_TOKEN_PASSWORD:?CENTRAL_TOKEN_PASSWORD is required}"
[[ -f $bundle ]] || { echo "Central bundle not found: $bundle" >&2; exit 1; }

response=$(mktemp "${TMPDIR:-/tmp}/cardo-central-upload.XXXXXX")
trap 'rm -f "$response"' EXIT
authorization=$(printf '%s:%s' "$CENTRAL_TOKEN_USERNAME" "$CENTRAL_TOKEN_PASSWORD" | base64 | tr -d '\n')
curl_status=0
status=$(curl --location --silent --show-error --max-time 1800 \
  --output "$response" --write-out '%{http_code}' \
  --header "Authorization: Bearer $authorization" \
  --form "bundle=@$bundle;type=application/octet-stream" \
  "https://central.sonatype.com/api/v1/publisher/upload?name=cardo-$version&publishingType=AUTOMATIC") || curl_status=$?
case $curl_status in
  0) ;;
  6|7)
    printf 'refused\n' >"$answer"
    echo "could not connect to Central" >&2
    exit 1
    ;;
  *)
    echo "the upload broke off; Central may have received the bundle" >&2
    exit 1
    ;;
esac
case $status in
  2??) ;;
  408|5??)
    echo "Central answered the upload with HTTP $status; it may have received the bundle" >&2
    exit 1
    ;;
  *)
    printf 'refused\n' >"$answer"
    cat "$response" >&2
    echo "Central refused the upload with HTTP $status" >&2
    exit 1
    ;;
esac
deployment_id=$(<"$response")
[[ $deployment_id =~ ^[0-9a-f-]{36}$ ]] \
  || { echo "Central returned an invalid deployment id" >&2; exit 1; }
printf '%s\n' "$deployment_id" >"$answer"
echo "Central accepted deployment $deployment_id for automatic publication"
