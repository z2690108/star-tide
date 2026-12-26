# 星潮 v1.3.0-rc2 · 无限休闲模式调参指南

先改 [balance_config.gd](balance/balance_config.gd)，重启游戏。发布前重新导出 Web。游戏只按成功补行数 n 计算难度，冻结不推进，已生成的砖不会追加血量。没有按玩家表现实时调难度。开局 OPENING 为 [列, 行, HP]，另加 (3,5) 的首发加球。

## 先确定要改变的体验

| 反馈 | 每轮实验只改一项 | 预期变化 |
|---|---|---|
| 前期拥挤太快 | MIDPOINT 从 15 改成 18 | 密度过渡推迟三行 |
| 砖量变化太急 | STEEPNESS 从 0.19 改成 0.15 | 中段变化放缓，前段略密，后段略疏 |
| 后期难以清砖 | EXPONENT 从 1.27 改成 1.22 | 第 40 行平均 HP 约从 29 降到 24 |
| 同行血量差距太大 | SPREAD 从 0.30 改成 0.20 | 缩窄随机范围 |
| 道具太多 | BUDGET 从 1.8 改成 1.575 | 随机槽出现率从 80% 降至 70%，不影响固定加球 |
| 加球太快 | REWARDS 改为 [0,1,0,2,0] | 加球和随机槽一起变为每五行一次 |

## 血量与密度

[difficulty_model.gd](balance/difficulty_model.gd) 中的幂函数给出单块名义平均 HP，Logistic 函数给出平均普通砖数。

- H = BASE_HP + HP_SCALE × (n − 1)^EXPONENT，默认 1.5 + 0.26 × (n − 1)^1.27。
- HP 在 H × (1 ± SPREAD) 四舍五入后的整数区间均匀抽取，最低 1。单次固定伤害为 d 时，直接击碎需要向上取整 HP/d 次命中。暴击和机关会改变实际次数。
- D = MIN_BRICKS + (MAX_BRICKS − MIN_BRICKS) / (1 + exp(−STEEPNESS × (n − MIDPOINT)))。取整时小数部分是向上取整的概率，例 3.5 对应三、四块各半。
- 保持 1 ≤ MIN_BRICKS ≤ MAX_BRICKS ≤ 5，斜率、指数取正，MIDPOINT 为正整数，0 ≤ SPREAD < 1。七列另放至多一个特殊格，至少留一个空位。

| 补行 n | 平均普通砖 | HP 区间 |
|---:|---:|---:|
| 1 | 2.20 | 1–2 |
| 10 | 2.84 | 4–7 |
| 15 | 3.50 | 6–12 |
| 20 | 4.16 | 9–16 |
| 40 | 4.97 | 20–37 |
| 80 | 约 5 | 48–89 |

## 供给与期望

[reward_model.gd](balance/reward_model.gd) 用 REWARDS = [0,1,0,2] 循环。0 无奖励，1 固定加球，2 随机槽。加球只保证生成，仍要击碎。

| 随机组 | WEIGHTS | VALUES | 组内等概率抽取 |
|---|---:|---:|---|
| 机关 | 35 | 1 | 星爆、横扫、纵击、十字 |
| 基础 | 40 | 2 | 巨化、反弹板、狂暴、超级弹跳、冻结 |
| 进阶 | 20 | 4 | 穿透、分裂、暴击、强攻 |
| 稀有 | 5 | 6 | 镜像、失重、超级巨化 |

VALUES 是相对价值假设，尚未用真人收益校准。条件期望 E = Σ(权重 × 价值) / Σ权重 = 2.25。随机槽出现率 = min(1, BUDGET / E)，默认 80%。每 20 次补行有 5 个加球，期望 4 个随机奖励。稀有组平均每次补行出现概率为 1%。提高昂贵组权重也会降低随机槽总出现率。权重为非负整数且总和大于零，价值为正数，预算非负。

组内排除已满层项目。实体特殊格 HP = min(REWARD_HP_CAP, 1 + floor(n / REWARD_HP_STEP))，默认上限 6、步长 8。限时道具仍接触领取。

## 复测与压力分析

在仓库根目录运行。常规测试验证前 1000 行趋势、200 行生成、2 万次奖励抽样及原有玩法。模拟工具排除在发布包外。

```bash
bash scripts/setup.sh
godot --headless --editor --import
XDG_DATA_HOME="$(mktemp -d)" godot --headless --script smoke.gd
XDG_DATA_HOME="$(mktemp -d)" godot --headless --script smoke.gd -- --balance --trials=8 --turns=50 > /tmp/tide.log
python3 scripts/pressure.py < /tmp/tide.log
```

[模拟器](balance/simulator.gd) 每种策略从种子 1000 开始，首发居中，随机瞄准另用独立随机源。输出策略、种子、回合、持球、新增普通砖 HP、实际消除普通砖 HP、剩余普通砖 HP、失败标志。比较时固定 Godot 版本、视口、种子范围与截止轮。生成算法改变会影响后续随机序列。提高 trials 扩大样本，提高 turns 测试长局。

[压力报告](scripts/pressure.py) 分阶段计算 Σ新增普通砖 HP / Σ实际消除普通砖 HP。大于 1 表示积压增加，冻结轮新增为零。分母是实际消除量，受可打目标数量限制，不能直接套用理论输出能力的负载率阈值。后期窗口只统计仍在场的回合。结合顶部警戒线失败情况一起看，单块漏砖也能致败。

### 对照结果

同一模拟器分别运行在 bab19e1 的上一候选规则及 rc2 上，每种策略各 8 局，最多 50 轮。终止时包含提前失败及达到轮数上限的样本。

| 策略 | 上版→本版失败局数 | 终止时平均普通砖 HP | 第 26–50 轮压力比 |
|---|---:|---:|---:|
| 随机瞄准 | 8→8 | 26.6→29.2 | 上版无样本，本版仅 4 轮 |
| 高位优先，兼顾加球 | 0→1 | 247.8→439.2 | 1.078→1.111 |
| 兼顾高位、强化与机关 | 0→1 | 246.5→452.5 | 1.086→1.102 |

随机瞄准两版终止轮中位数均为 9。另两种策略下积压上升。样本不代表真人胜率。下一轮记录真人第 15、30、50 轮的积压、缺球情况和单局时长，再逐项调参。

方法参考 Ian Schreiber 的 [成长与节奏](https://gamebalanceconcepts.wordpress.com/2010/08/18/level-7-advancement-progression-and-pacing/)、[概率](https://gamebalanceconcepts.wordpress.com/2010/07/28/level-4-probability-and-randomness/)和[统计验证](https://gamebalanceconcepts.wordpress.com/2010/08/25/level-8-metrics-and-statistics/)。系数和估值均为本项目试调参数。
