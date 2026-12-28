#!/usr/bin/env bash
set -euo pipefail
out=$(mktemp -d)
trial() {
    local log=$out/$1-$2-$3.log
    XDG_DATA_HOME=$(mktemp -d) godot --headless --quit-after 1 --resolution 480x840 --script scripts/endurance.gd -- "$@" |& tee "$log"
    grep -qx 'ENDURANCE PASS' "$log"
    if grep -E 'ERROR:|Assertion failed' "$log"; then exit 1; fi
    grep '^RESULT ' "$log" | tail -1 >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
}
if [[ $1 == casual ]]; then
    for seed in {1000..1007}; do trial casual "$seed" 0 500; done
else
    trial high "$2" "$1" "$3"
fi
