#!/usr/bin/env bash
# 仅在临时归档中切换入口并隔离全部 user:// 键，不覆盖正式项目。
set -euo pipefail
out=$(realpath -m "$1")
test ! -e "$out"
mkdir "$out"
git archive HEAD | tar -xC "$out"
cd "$out"
sed -i 's|res://main.gd|res://tests/preview.gd|' main.tscn
sed -i 's|user://|user://lab19-|g' main.gd audio/feedback.gd
sed -i 's|include_filter="|include_filter="tests/fixtures/*.dat,|' export_presets.cfg
mkdir web
godot --headless --editor --import >import.log 2>&1
godot --headless --export-release Web web/index.html >build.log 2>&1
if grep 'ERROR:' import.log build.log; then exit 1; fi
grep 'fixtures/400.dat' build.log
cp FONT-LICENSE.txt fonts/*.txt web/
sha256sum web/index.pck
