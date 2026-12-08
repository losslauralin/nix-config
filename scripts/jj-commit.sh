#!/usr/bin/env bash
# Commit the current jj working copy with a multiline message from stdin.
# Automatically appends `Assisted-by: <provider/model>` from Paseo when
# PASEO_AGENT_ID is set and the message does not already carry that trailer.
set -euo pipefail

msg=$(cat)
if [[ -z ${msg//[[:space:]]/} ]]; then
	echo "error: empty commit message on stdin" >&2
	exit 2
fi

if [[ -n ${PASEO_AGENT_ID:-} ]] && ! grep -qi '^Assisted-by:' <<<"$msg"; then
	if command -v paseo >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
		model=$(
			paseo ls --json 2>/dev/null |
				jq -r --arg id "$PASEO_AGENT_ID" '.[] | select(.id == $id) | .provider // empty' |
				head -n 1 ||
				true
		)
		if [[ -n $model ]]; then
			msg="${msg%$'\n'}"$'\n'"Assisted-by: ${model}"
		fi
	fi
fi

exec jj --no-pager commit -m "$msg" "$@"
