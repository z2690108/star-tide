extends RefCounted
# 统一调色表：环境色、潮汐、浪尖、矿物、奖励。
const THEMES = [
	["ABYSS","02080e","138699","87fbe0","4db7bb","ffda91"],
	["STARDUST","080710","645789","d3dfff","9e9fcd","f3ebff"],
	["EMBER","0e0505","a63218","ffd292","df7744","ffe6ac"],
	["AURORA","020c0c","158466","b2fcff","65cda9","c6eaff"],
	["SILENCE","07080a","545462","eedec2","b6b1a6","ffdfa0"]
]
const WAVES = 10
const TRANSITION = 3.6
const POINTS = [2304,5760,10368]
const SAMPLES = [6,12,18]
const BURSTS = [5,10,16]
const SHARDS = [3,6,9]
const FLASH = 0.03
const CRACK = 0.08
const DUST = 0.8
const COMBO = 0.78
const GLOW = 0.54
const DRIFT = 0.45
