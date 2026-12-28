#!/usr/bin/env bash
set -euo pipefail
out=$(realpath -m "$1")
mkdir -p "$out"
sample=$2
cap=$3
variant_list=${4:-"0 0.22 0.35 0.42 0.50"}
export out sample cap
for policy in high casual; do
    for delta in $variant_list; do
        printf '%s %s\n' "$policy" "$delta"
    done
done | xargs -n2 -P "${PARALLEL:-2}" bash -ec '
    log="$out/$1-$sample-$2.log"
    XDG_DATA_HOME=$(mktemp -d) godot --headless --quit-after 1 --script scripts/power.gd -- "$1" "$sample" "$2" "$cap" "$out" >"$log" 2>&1 || { tail "$log"; exit 1; }
    tail -3 "$log"
    grep -qx "POWER PASS" "$log" && ! grep -q "ERROR:" "$log"
' _
for policy in high casual; do
    test "$(awk '/^PREFIX /{print $NF}' "$out"/"$policy"-"$sample"-*.log | sort -u | wc -l)" = 1
done
