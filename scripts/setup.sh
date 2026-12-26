#!/usr/bin/env bash
# Linux 开发环境。仅安装单线程 Web 模板，不导出或发布。
set -euo pipefail
cd "$(dirname "$0")/.."
for tool in godot python3 git curl unzip sha256sum sha512sum; do
    command -v "$tool" >/dev/null || { echo "缺少工具 $tool" >&2; exit 1; }
done
version=$(godot --version)
echo "Godot $version"
[[ $version == 4.7.2.stable.* ]] || { echo "需要 Godot 4.7.2 stable" >&2; exit 1; }
test -s smoke.gd && test -s export_presets.cfg && test -s Orbit.otf || {
    echo "请从完整的星潮仓库运行" >&2
    exit 1
}
python3 -c 'import gzip, http.server, zipfile'
if command -v pyftsubset >/dev/null && python3 -c 'from fontTools.ttLib import TTFont; TTFont("Orbit.otf").getBestCmap()'; then
    echo "FontTools 与 Orbit.otf 检查通过"
else
    echo "警告：请检查 Orbit.otf 或安装 fonttools 后再更新字体" >&2
fi
if ! command -v chromium >/dev/null || ! python3 -c 'import playwright.sync_api'; then
    echo "提示：可选的浏览器验证需要 Chromium 与 Python Playwright" >&2
fi

dest="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.7.2.stable"
mkdir -p "$dest"
debug=08962aefef811b603541d7951ac67ef00413aad2d978855183c28adee98f626a
release=d3ee2f08cef0cf3cf6678a6355a92a8db48ccdd35cbd2e8bfd5f0e8a0b4032a0
valid_templates() {
    [[ -f "$1/web_nothreads_debug.zip" && -f "$1/web_nothreads_release.zip" ]] || return 1
    (cd "$1" && printf '%s  %s\n' "$debug" web_nothreads_debug.zip "$release" web_nothreads_release.zip | sha256sum --check --status)
}
if valid_templates "$dest"; then
    echo "Web 模板已验证，跳过下载 $dest"
    exit 0
fi

# 同一文件系统内暂存，完整校验后再替换，避免中断留下半个模板。
stage=$(mktemp -d "$dest/.install.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
archive=${GODOT_TPZ:-$stage/templates.tpz}
if [[ -z ${GODOT_TPZ:-} ]]; then
    echo "下载 Godot 4.7.2 官方导出模板包（约 1.28 GB）"
    curl -fsSL --retry 3 --connect-timeout 30 -o "$archive" \
        https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz
fi
# 固定自该版本官方 SHA512-SUMS.txt。
digest=ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
printf '%s  %s\n' "$digest" "$archive" | sha512sum --check
unzip -jq "$archive" templates/web_nothreads_debug.zip templates/web_nothreads_release.zip -d "$stage"
valid_templates "$stage"
mv -f "$stage"/web_nothreads_*.zip "$dest/"
valid_templates "$dest"
echo "已安装并验证 Web 模板 $dest"
