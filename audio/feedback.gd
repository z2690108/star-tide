extends Node

const MUSIC = preload("res://audio/moon.ogg")
const LAUNCH = preload("res://audio/launch.wav")
const WOOD = preload("res://audio/wood.wav")
const SHATTER = preload("res://audio/break.wav")
# 木击采样的主要共振约 289 Hz。用五声音阶限定音域，保留轻微音色偏移。
const TONES = [261.63,293.66,349.23,392.00,440.00,523.25,587.33]
const MAX_HITS = 5
var last_note = -1
const SETTINGS = "user://sound.cfg"
var enabled = [true,true]
var music = AudioStreamPlayer.new()
var voices: Array[AudioStreamPlayer2D] = []
var rng = RandomNumberGenerator.new()
var unlocked = false
var next_hit = 0
var next_break = 0
var next_wall = 0

func _ready():
	add_child(music)
	music.stream = MUSIC
	music.volume_db = -5
	for i in 6:
		var player = AudioStreamPlayer2D.new()
		player.attenuation = 0
		player.max_distance = 4096
		player.panning_strength = 0.4
		add_child(player)
		voices.append(player)
	var settings = ConfigFile.new()
	if settings.load(SETTINGS) == OK:
		for i in enabled.size(): enabled[i] = settings.get_value("enabled",str(i),true) == true

func unlock():
	if unlocked or DisplayServer.get_name() == "headless": return
	unlocked = true
	if enabled[0]: music.play()

func toggle(i):
	enabled[i] = not enabled[i]
	if i == 0:
		if enabled[0]: music.play()
		else: music.stop()
	elif i == 1:
		if enabled[1]: sound(WOOD,240,1.0,-3)
		else:
			for player in voices: player.stop()
	var settings = ConfigFile.new()
	for index in enabled.size(): settings.set_value("enabled",str(index),enabled[index])
	settings.save(SETTINGS)

func sound(clip,x,pitch,db) -> bool:
	if not unlocked or not enabled[1]: return false
	# 声部有上限，满载时跳过，不截断旧音尾。独立随机源不消耗关卡随机数。
	# 最后一个声部只给碎裂声，避免连击占满所有通道。
	for i in voices.size():
		if i == voices.size()-1 and clip != SHATTER: break
		var player = voices[i]
		if player.playing: continue
		player.stream = clip
		player.position = Vector2(x+rng.randf_range(-12,12),400)
		player.pitch_scale = pitch*rng.randf_range(0.988,1.012)
		player.volume_db = db+rng.randf_range(-0.65,0.65)
		player.play()
		return true
	return false

func launch():
	last_note = -1
	sound(LAUNCH,240,1.0,-2)

func wall(x):
	var now = Time.get_ticks_msec()
	if now < next_wall: return
	next_wall = now+130
	sound(WOOD,x,0.65,-11)

func note_for(tone,contacts,step):
	# 同球跨砖上下往返，同砖连击最多再抬两级。仅避开实际播出的上一音。
	var phase = (tone+contacts)%8
	var note = mini(phase,8-phase)+mini(2,(step+1)/2)
	if note == last_note:
		note += 1 if note < TONES.size()-1 else -1
	return note

func impact(block,x,direct,tone=0,contacts=0):
	var step = clampi(block.get("hits",0),0,MAX_HITS)
	if direct: block.hits = mini(step+1,MAX_HITS)
	if not unlocked or not enabled[1]: return
	var now = Time.get_ticks_msec()
	if direct and now >= next_hit:
		var note = note_for(tone,contacts,step)
		if sound(WOOD,x,TONES[note]/289.0,-4+step*0.32):
			last_note = note
			next_hit = now+48
	if block.hp <= 0 and now >= next_break:
		if sound(SHATTER,x,1.0,-3): next_break = now+95
