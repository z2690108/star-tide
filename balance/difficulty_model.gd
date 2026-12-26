extends RefCounted
const C = preload("res://balance/balance_config.gd")

# 仅取决于本局实际补行次数，与玩家表现和已拾取强化无关。
static func profile(row: int) -> Vector3:
	var progress = 1.0/(1.0+exp(-C.STEEPNESS*(row-C.MIDPOINT)))
	var density = lerpf(C.MIN_BRICKS,C.MAX_BRICKS,progress)
	var mean = C.BASE_HP+C.HP_SCALE*pow(row-1,C.EXPONENT)
	return Vector3(density,maxf(1,round(mean*(1-C.SPREAD))),round(mean*(1+C.SPREAD)))
