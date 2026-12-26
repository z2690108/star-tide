extends RefCounted
const C = preload("res://balance/balance_config.gd")

static func slot(row: int) -> int:
	return C.REWARDS[(row-1)%C.REWARDS.size()]

static func expected() -> float:
	var total = 0.0
	var value = 0.0
	for i in C.WEIGHTS.size():
		total += C.WEIGHTS[i]
		value += C.WEIGHTS[i]*C.VALUES[i]
	return value/total

# 随机槽期望 = 出现概率 × 条件期望。空抽不会挤占加球保底。
static func draw() -> int:
	if randf() >= minf(1.0,C.BUDGET/expected()): return -1
	var total = 0
	for weight in C.WEIGHTS: total += weight
	var roll = randi_range(0,total-1)
	for i in C.WEIGHTS.size():
		roll -= C.WEIGHTS[i]
		if roll < 0: return i
	return -1
