# 无限休闲模式。详细口径、示例和测试见 BALANCE.md。
extends RefCounted

# 平均 HP = 初值 + 系数 × (补行序号 - 1)^指数
const BASE_HP = 1.5
const HP_SCALE = 0.26
const EXPONENT = 1.30
const SPREAD = 0.30
# Logistic 密度，最多五块，给一个特殊格和一个空位留空间。
const MIN_BRICKS = 2.0
const MAX_BRICKS = 5.0
const MIDPOINT = 15.0
const STEEPNESS = 0.19
# 每轮循环每行最多一个特殊格。无奖励、加球、随机池分别为 0、1、2。
const REWARDS = [0, 1, 0, 2]
# 机关、基础强化、进阶强化、稀有强化的相对权重。
const WEIGHTS = [35, 40, 20, 5]
# 组内相对价值（设计估值），控制随机槽的期望供给，加球独立保底。
const VALUES = [1.0, 2.0, 4.0, 6.0]
const BUDGET = 1.8
const REWARD_HP_STEP = 8
const REWARD_HP_CAP = 6
# 开局普通砖 [列, 行, HP]。首发加球固定在 (3,5)。
const OPENING = [
	[1,6,1], [5,6,1],
	[0,7,2], [3,7,1], [6,7,2],
	[1,8,2], [3,8,2], [5,8,2],
]
