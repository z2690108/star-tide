# 星潮开发交接 · v1.3.0-rc6 公开测试版

《星潮》是 Godot 4.7.2 开发的单手竖屏宇宙弹球，当前只有无限休闲模式。主要设备为 iPhone，重点复测 Chrome 和 Safari，同时支持 Windows 鼠标。[公开试玩](https://z2690108.github.io/star-tide/) · [源码仓库](https://github.com/z2690108/star-tide) · [维护约定](AGENTS.md) · [需求池](BACKLOG.md)

## 新对话先看这里

ST-006 已验收。ST-003 在 st-003-ci 分支完成，核心提交 `a7bd08c` 已通过 [首次 GitHub 检查](https://github.com/z2690108/star-tide/actions/runs/51956285733)，[PR #1](https://github.com/z2690108/star-tide/pull/1) 已扩展至 300 轮，[300 轮验证通过](https://github.com/z2690108/star-tide/actions/runs/51957189492)。ST-007 提高血量成长指数至 1.30，high 第 100 轮从 4/8 降至 2/8，另测 7/24。rc7 待核对线上版本和真机反馈。交接文档更新后 main 会领先游戏标签。新对话以最新仓库状态为准，先读维护约定与需求池。只要求接手时先汇报，收到开发指令后按编号执行。

| 核对项 | 本次交接基线 |
|---|---|
| 公开测试版 | [v1.3.0-rc6](https://github.com/z2690108/star-tide/tree/v1.3.0-rc6) 源码 `e587a2d`，暂停页显示完整版本 |
| 网页构建 | [web-v1.3.0-rc6](https://github.com/z2690108/star-tide/tree/web-v1.3.0-rc6) 对应 gh-pages `65d83d5` |
| 已核对的线上 index.pck SHA-256 | `f9b98789ce42715b6f4facbcb792030e39f02a0e93612d5f675ac6cd66bff6af` |
| 上一正式版 | v1.2.0。rc1 仅作过临时预览，公开测试从 rc2 开始 |
| 最近完成 | ST-002 版本规范已落实。ST-006 已验收，已移除设备马达振动和第三个开关，保留音乐与音效 |

## 下一项建议与验收边界

以下是建议顺序，用户可随时调整。状态与完整验收条件统一维护在 [BACKLOG.md](BACKLOG.md)。

1. **ST-003 · GitHub Actions 已验证**。已接入 [回归测试](smoke.gd)、[压力测试](scripts/stress.gd)、[策略模拟](balance/simulator.gd) 和 [压力报告](scripts/pressure.py)。主表保留 high、priority，新增预算内搜索择优，random 另作基线。无限模式保留第 40 轮对照，按 50、100、200、300 轮统计结算后存活率，自动模拟上限为 300 轮。旧版 50 轮数据仅供历史参考。注意区分程序正常执行与玩家达标。纯 CI 不发游戏版。
2. **ST-001 · 碰撞旋律**。当前按砖升调，不同球首击不同砖仍容易同音。按 [声音设计](AUDIO.md) 让每次齐射形成可辨认的旋律。保留 C 版《星月回响》和声部限流。
3. **ST-004 · 画面震动**。只做球场画面反馈，保持 HUD、触控和物理稳定。不要恢复设备振动。ST-006 不代表这项已完成。
4. **ST-005 · 美术升级**。先对比静帧和密集连击动效。网页版 Tetris 是质感与节奏参考，保留星潮原创设计。见 [体验原则](DESIGN.md) 和 [视觉动效](ART.md)。

## 环境与验证

在仓库根目录运行。先检查工作区，保留已有改动。云机可能只配置了 main 的拉取规则，下列命令会同时核对公开分支。不要合并 main 与 gh-pages。

```bash
git status -sb
git remote -v
bash scripts/setup.sh
git fetch origin --tags main:refs/remotes/origin/main gh-pages:refs/remotes/origin/gh-pages
git log -1 --oneline --decorate origin/main
git log -1 --oneline --decorate origin/gh-pages
git tag --list 'v*' --sort=-version:refname
```

脚本要求预装 Godot 4.7.2 stable，校验并复用单线程 Web 模板。工具依赖、字体和构建步骤见 [README.md](README.md)。在干净副本中导入，测试使用隔离存档，避免覆盖最高分和回合记录。

```bash
godot --headless --editor --import
XDG_DATA_HOME="$(mktemp -d)" godot --headless --script smoke.gd
XDG_DATA_HOME="$(mktemp -d)" godot --headless --script scripts/stress.gd
```

**历史复核** 在 rc6 标签的独立副本上，模板校验通过，smoke 输出 PASS。6 组压力测试峰值 170 球，802 次物理更新，单次更新 P95 为 5.159 ms，总耗时 1600 ms。种子 1000、1001、1002 均成功恢复第 40 轮的球场、强化、轮次、分数和球数。该次云机耗时仅供参考，不作为 CI 硬阈值。

**仍需真机确认** iPhone Chrome 曾在约第 40 轮频繁加速时卡顿或重载。已有性能优化和回合恢复，尚未确认根因。重点记录第 15、30、50 轮的砖块积压、单局时长、切后台恢复和声音表现。桌面模拟无法替代真机，模拟策略达标率也不代表真人胜率。

## 现有设计

- Godot 4.7.2，主场景 main.tscn。main.gd 管理绘制、输入和物理，smoke.gd 覆盖核心规则。宽 480，最小高 840，七列。长屏扩展纵向空间，网格从底边向上定位，顶部允许负行号。
- 开局一球，中间首块保证加球。普通块的形状、角度和色调在生成时决定，升行后保持。实线永久与机关、虚线临时。earned 暂存本轮拾取，settle 先扣旧回合再叠加，level 保存层数和剩余回合。冻结期间暂停升行。
- 瞄准、飞行、升行、失败四个状态。向下重力 820 像素/秒²，发射速度 520 像素/秒，反弹保留 63% 法向速度。预览与实弹共用 move_ball，每秒 240 子步。所有球落到底部弧线才升行，取消了十秒超时。升行后越过顶部警戒线判负。
- 参考方向为深色宇宙、斜边、低干扰计时栏、明黄色几何块。后续根据 iPhone 实测调整弹性、单局节奏和难度。浏览器模拟不能替代真机。
- 公开仓库 z2690108/star-tide。main 保存源码，gh-pages 保存独立构建。不要合并这两条历史。源码标签 vX.Y.Z 和网页标签 web-vX.Y.Z 成对对应。用 git log --oneline --decorate 查看版本，回退建议从旧标签新建分支验证后以新提交发布，保留全部历史。

## 道具和模式

当前仅无限休闲模式。未来冒险模式尚未实现。图标与说明由 main.gd 的 icon 和 INFO 统一管理。开局 8 块普通砖与中央加球。rows_spawned 从 0 开始，冻结不推进。balance/balance_config.gd 集中管理参数。幂函数血量 1.5 + 0.26 × (n−1)^1.30，浮动 ±30%。Logistic 密度 2–5，拐点 15，斜率 0.19。每四行一次加球和一次随机槽，预算 1.8，默认随机槽出现率 80%。压力统计仅用于离线评估。调参和复测详见 [BALANCE.md](BALANCE.md)。

## 发布与后续交接

- 按 [路线与版本规则](ROADMAP.md) 和 [维护约定](AGENTS.md) 执行。每项独立提交，用中文记录需求、取舍、测试和未验证项。新功能递增小版本，当前功能小优化或修复才使用 RC。纯文档和工具变更不改变游戏版本。
- 完成的游戏测试版默认直接更新公开试玩首页。用干净源码构建，创建源码与网页配对附注标签。核对线上包、暂停页版本和触屏操作。已发布与用户已验收分开记录。
- 交接前同步本页基线、[需求状态](BACKLOG.md) 与 [版本记录](CHANGELOG.md)。如有中断，写清当前分支、未提交文件、阻塞原因和恢复步骤。

## 长局稳定性与恢复

- 第 40 轮附近连续加速是重点复测场景。Web 加速每次物理更新最多做三次模拟，已用 8 ms 时跳过剩余倍速，单渲染帧最多追赶两次物理更新。碰撞子步、伤害、道具和难度规则保留。超过 24 球精简尾迹与光晕，超过 64 球只画球体。预览在瞄准、换行、重开、恢复和布局变化时更新。碰撞粗筛依赖最大砖半径 31。
- Web 结算后将当前局写入 user://star-round-v1.dat，重载从上一次成功持久化的回合边界恢复，失败删除。文件只存本浏览器，结构不兼容时需升级文件名或迁移。画面中断按钮由 export_presets.cfg 的 WebGL 上下文丢失事件触发。
- 在导入项目后用 `XDG_DATA_HOME="$(mktemp -d)" godot --headless --script scripts/stress.gd` 测 6 组多球压力和 3 局持续加速。测试使用独立存档目录。另需真机复测 iPhone Chrome 第 40 轮前后、切后台及恢复。不要将桌面物理计时当作手机帧率或认定重载原因。

## C 方案 · 星月回响

- 原创素材来自 Sound 的 C 版试听原轨。audio/moon.ogg 由约 20.83 秒乐段交叉淡化接环，导入设置 loop=true。launch、wood、break 为单独剪辑的发射、木质撞击和碎裂采样。第一次触摸或点击后请求播放。
- audio/feedback.gd 管理音乐与 6 个复用音效声部。每块砖的 hits 随砖升行并写进原回合存档。旧档默认 0。直接命中相对首音升 0、2、4、7、9、12 半音，之后封顶。机关间接伤害不叠加。音高 ±1.2%、增益 ±0.65 dB、横向位置 ±12 像素使用独立随机源。音效按真实时间限频，避免三倍速时堆积。
- 暂停页左侧音乐、右侧音效。保留 user://sound.cfg 原有前两项设置，忽略旧振动项，下一次更改设置时只写两项。ST-004 仅涉及画面反馈。
- 发布前验证首次触摸、切换开关、循环点与加速，确认不触发设备振动。真机扬声器混音、来电或后台返回仍需实测。
