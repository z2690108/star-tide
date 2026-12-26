#!/usr/bin/env bash
# 在同一台 Linux 机器上顺序测试两个提交。只读取 Git 中已提交的文件。
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(mktemp -d)
out=${RUNNER_TEMP:-$root}/results
mkdir -p "$out"
echo "报告目录 $out"
trap 'echo "❌ 测试失败，请查看日志及原始结果" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"' ERR
godot --version | grep '^4\.7\.2\.stable\.'
current=$(git rev-parse HEAD)
before=${1:-}
if [[ -n "$before" && ! "$before" =~ ^0+$ && ! "$before" =~ ^[a-f0-9]{40}$ ]]; then before=$(git rev-parse --verify --end-of-options "$before^{commit}"); fi
echo "本次测试 $current，推送前 ${before:-无}" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"

run_suite() (
    local src=$root/$1 dest=$out/$1
    mkdir "$src" "$dest"
    git archive "$2" | tar -x -C "$src"
    cd "$src"
    echo "$2" > "$dest/commit"
    run_godot() {
        local log=$dest/$1
        shift
        echo "运行 $log"
        HOME=$(mktemp -d "$root/home.XXXXXX") XDG_DATA_HOME=$(mktemp -d "$root/save.XXXXXX") \
            timeout 30m godot --headless --resolution 480x840 "$@" > "$log" 2>&1 ||
            { tail -40 "$log"; exit 1; }
        if grep -E 'ERROR:|Assertion failed' "$log"; then exit 1; fi
    }
    run_godot import.log --editor --import
    run_godot smoke.log --script smoke.gd
    grep -qx PASS "$dest/smoke.log"
    run_godot stress.log --script scripts/stress.gd
    # 压测完成后再并行模拟，每个进程独占一个种子与存档目录。
    local jobs=() failed=0
    for offset in {0..7}; do
        run_godot "seed-$offset.log" --script smoke.gd -- --balance --trials=1 --offset="$offset" --turns=300 &
        jobs+=("$!")
    done
    for pid in "${jobs[@]}"; do
        wait "$pid" || failed=1
    done
    if ((failed)); then exit 1; fi
    # 保留各进程原始日志，按种子顺序合并 CSV，报告程序再校验完整性。
    awk '/^policy,seed,/ { if (!header++) print; next }
         /^(high|priority|search|random),/ { print }' "$dest"/seed-*.log > "$dest/balance.log"
)
run_suite current "$current"
args=("$out/current")
# 新分支、首次接入或测试方法改变时建立新基线。可比版本的运行失败必须暴露。
if [[ -n "$before" && ! "$before" =~ ^0+$ ]]; then
    if ! git cat-file -e "$before^{commit}" 2>/dev/null; then
        echo "推送前提交不可用，建立基线"
    elif git diff --quiet "$before" "$current" -- balance/simulator.gd scripts/stress.gd scripts/check.sh; then
        run_suite previous "$before"
        args+=("$out/previous")
    fi
fi
python3 -B scripts/report.py "${args[@]}" | tee "$out/summary.md" -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
