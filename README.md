# 星潮 · Star Tide

[浏览器试玩](https://z2690108.github.io/star-tide/) · Godot 4.7.2 · GDScript · 竖屏回合制弹球

按住场地拖动瞄准，松手向下发射，滑至红线上方松手取消。重力持续向下，弹球撞击左右墙和砖块后反弹，落到底部弧线回收。飞行时轻点切换加速，再点恢复，无需长按。下一轮恢复常速。网页高负载时会降低实际加速倍率，最高三倍。点左上角暂停，可继续游戏、查看帮助或重新开始。确认重开会清除本局进度，保留最高分和声音设置。

网页会在回合结算后保存当前局。意外刷新时，在同一浏览器、同一站点自动恢复最近一次成功保存的回合。飞行中的操作需重打。若出现画面中断提示，点按即可重载。无痕模式、清除网站数据或禁用存储可能导致无法恢复。

## 星月回响 · 声音设置

第一次轻触或点击后开始播放音乐。暂停页上方左侧控制音乐，右侧控制音效，关闭后显示斜线。设置保存在当前浏览器中。

每颗球都有自己的起音，连续弹跳形成旋律。同砖连击会让声音更明亮，镜像与分裂球也会错开音高。多球或三倍速时会合并过密的反馈。

## 休闲模式 · 无限挑战

回收全部球后砖块上升一格，实体触线结束。每点伤害计 10 分。暂停后点“帮助”查看临时道具，用左右箭头切换到永久道具和机关。点“返回暂停”后可继续游戏。下方图标数字为层数或剩余回合。

- 实线环要打碎。加球 +1、强攻 +1、巨化半径 +10%（五层）、反弹板宽度 +10%（五层）、暴击概率 +5%（十层，伤害三倍）。本局持续，下一轮生效。中间反弹板每球限一次。
- 虚线环接触领取，球不会反弹。下一轮生效，重复领取累加时间。狂暴、穿透、镜像和超级弹跳各三回合，分裂、超级巨化、冻结和失重各两回合。
- 镜像加一条对称轨道。分裂的母球首次撞击产生两个子球，子球继承强化但不再分裂。穿透每球前三次命中不反弹。
- 狂暴伤害翻倍，超级巨化半径翻倍，失重降低 70% 重力，超级弹跳把反弹系数从 0.63 提至 0.88。冻结期间不升行也不补行。
- 星爆、横扫、纵击及十字机关立即对周围八格、同行、同列或行列造成一点伤害，可连锁。悬浮道具不会被机关误触或触发失败。

## 难度与奖励（v1.4.0 公开测试版）

开局保留中央加球，普通砖随实际补行从每行 2 块逐渐增加到 5 块。普通砖生命成长指数由 1.27 提高至 1.30，已生成的砖块血量不变。每四次补行提供一次加球、一次随机抽取机会（80% 出现道具或机关）。冻结期间难度和奖励进度暂停。

调整 [balance_config.gd](balance/balance_config.gd)，参阅 [调参指南与对照测试](BALANCE.md)。公开试玩首页默认更新到最新测试版，点左上暂停可查看版本。历史正式版与测试版通过 Git 标签保留。

## Linux 云端初始化

保留原有 Godot 4.7.2 stable 安装步骤，确保命令名为 `godot`。在仓库检出后用开发用户执行以下命令。GoDot游戏 Environment 可将此段追加到安装脚本末尾。

```bash
set -e
cd /workspace/star-tide
bash scripts/setup.sh
git fetch origin --tags
```

其他目录请调整路径。离线时可跳过 Git 同步。脚本要求 Bash、Git、Python 3、curl、unzip 和 GNU Coreutils。字体更新使用 FontTools 与 pyftsubset，浏览器验证使用 Python Playwright 和 Chromium。脚本检查这些可选工具，缺少时提示。核心测试由 Godot 直接运行。

脚本校验 `${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.7.2.stable` 中的单线程 Debug 和 Release 压缩包。两个 SHA-256 均匹配时无需联网。缺失或损坏时下载官方标准版模板包（约 1.28 GB），核对 SHA-512 后只安装这两个文件，会替换同名非官方模板。已有本地包可运行 `GODOT_TPZ=/绝对路径/templates.tpz bash scripts/setup.sh`。脚本不自动导出、提交或发布。

安装后保存云环境供新对话复用。新对话先运行上述命令复核工具和标签，再按下方步骤测试。

## 开发与测试

在 Godot 导入 project.godot 后按 F5。命令行首次运行先导入字体，再运行测试。Web 构建需要对应版本的单线程导出模板。

```sh
godot --headless --editor --import
XDG_DATA_HOME="$(mktemp -d)" godot --headless --script smoke.gd
mkdir -p web
godot --headless --export-release Web web/index.html
python3 serve.py
```

打开 http://localhost:3000/ 。Orbit.otf 为 Noto Sans CJK SC Bold 字体子集，授权见 FONT-LICENSE.txt。新增文字需更新字体子集。

## 项目交接与开发记录

新对话从 [维护约定](AGENTS.md) 和 [项目现状](PROJECT.md) 开始。按 [需求池](BACKLOG.md) 查进度，按 [路线与版本规则](ROADMAP.md) 选择版本。历史发布见 [CHANGELOG.md](CHANGELOG.md)。

设计资料包括 [体验原则](DESIGN.md)、[美术与画面震动](ART.md)、[声音与旋律](AUDIO.md) 和 [数值调参](BALANCE.md)。标为待开发的内容尚未上线。

## 自动测试

源码分支推送后查看 [GitHub Actions](https://github.com/z2690108/star-tide/actions/workflows/check.yml) 的任务摘要及原始日志。运行方式、基线条件与达标口径见 [数值模拟](BALANCE.md)。自动测试不会发布试玩版本。
