#!/usr/bin/env bash
# Commit the current jj working copy with a multiline English message from stdin.
set -euo pipefail

msg=$(cat)
if [[ -z ${msg//[[:space:]]/} ]]; then
	echo "error: empty commit message on stdin" >&2
	exit 2
fi

if grep -qiE '^[[:space:]]*Verified:[[:space:]]*(pending|todo|tbd|wip|unverified|none|n/a)[[:space:]]*$' <<<"$msg"; then
	echo "error: do not use commit descriptions as state machines (e.g. 'Verified: pending'); verify first, then commit" >&2
	exit 2
fi

exec jj --no-pager commit -m "$msg" "$@"
