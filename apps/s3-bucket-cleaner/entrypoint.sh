#!/usr/bin/env bash
# Deletes the objects under a prefix that were last modified before a given day, but never the newest ones.
set -euo pipefail

: "${BUCKET:?is not set}" "${OLDER_THAN:?is not set}"
# May be empty, which means the whole bucket, but only on purpose.
: "${S3_PREFIX?is not set}"
# date reads blanks as today, which would select nearly everything.
[[ "$OLDER_THAN" =~ [^[:space:]] ]] || { echo "OLDER_THAN is blank" >&2; exit 1; }
keep="${KEEP_NEWEST:-24}"
[[ "$keep" =~ ^[0-9]{1,9}$ ]] || { echo "KEEP_NEWEST is not a number of at most 9 digits: $keep" >&2; exit 1; }
cutoff="$(date -d "$OLDER_THAN" '+%Y-%m-%d')"

# With an explicit --encoding-type the CLI leaves the keys encoded, so they are decoded once, here. Without it the CLI
# decodes them only if the server says that it encoded them, and not every S3 server does.
objects="$(aws s3api list-objects-v2 --bucket "$BUCKET" --prefix "$S3_PREFIX" --encoding-type url --output json)"

# One JSON request per line: no key can be split, unquoted or read as an option. The CLI prints nothing for an empty list.
requests="$(jq -sc --arg bucket "$BUCKET" --arg cutoff "$cutoff" --argjson keep "$((10#$keep))" '
  include "urldecode" {search: "/var/lib/jq"};
  map(.Contents // []) | add // []
  | sort_by(.LastModified) | reverse | .[$keep:][]
  | select(.LastModified < $cutoff)
  | {Bucket: $bucket, Key: (.Key | urldecode)}' <<<"$objects")"

deleted=0 failed=0
while IFS= read -r request; do
  [ -n "$request" ] || continue
  if aws s3api delete-object --cli-input-json "$request" >/dev/null </dev/null; then
    deleted=$((deleted + 1))
  else
    failed=$((failed + 1))
    echo "not deleted: $request" >&2
  fi
done <<<"$requests"

total="$(jq -s 'map(.Contents // []) | add // [] | length' <<<"$objects")"
echo "$total objects found, $deleted from before $cutoff deleted, $failed failed (the newest $keep are always kept)"
[ "$failed" -eq 0 ]
