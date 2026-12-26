# 无限休闲模式。详细口径、示例和测试见 BALANCE.md。
extends RefCounted

# [累计补行数, 平均普通砖数, 最低 HP, 最高 HP]，节点间线性插值。
const CURVE = [
	[1, 2.0, 1, 2],
	[10, 3.0, 3, 6],
	[20, 4.0, 6, 12],
	[40, 5.0, 14, 26],
	[80, 5.0, 30, 54],
]
# 末节点后每补一行增加的 HP。
const TAIL_MIN = 0.4
const TAIL_MAX = 0.7
# 每轮循环每行最多一个特殊格。无奖励、加球、随机池分别为 0、1、2。
const REWARDS = [0, 1, 0, 2]
# 机关、基础强化、进阶强化、稀有强化的相对权重。
const WEIGHTS = [35, 40, 20, 5]
const REWARD_HP_STEP = 8
const REWARD_HP_CAP = 6
# 开局普通砖 [列, 行, HP]。首发加球固定在 (3,5)。
const OPENING = [
	[1,6,1], [5,6,1],
	[0,7,2], [3,7,1], [6,7,2],
	[1,8,2], [3,8,2], [5,8,2],
]

static func profile(row: int) -> Vector3:
	for i in range(1, CURVE.size()):
		var a = CURVE[i-1]
		var b = CURVE[i]
		if row <= b[0]:
			var t = inverse_lerp(float(a[0]), float(b[0]), float(row))
			return Vector3(a[1],a[2],a[3]).lerp(Vector3(b[1],b[2],b[3]), t)
	var last = CURVE.back()
	var extra = row - last[0]
	return Vector3(last[1], last[2]+TAIL_MIN*extra, last[3]+TAIL_MAX*extra)
