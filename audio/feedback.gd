extends Node

const MUSIC = preload("res://audio/moon.ogg")
const LAUNCH = preload("res://audio/launch.wav")
const WOOD = preload("res://audio/wood.wav")
const SHATTER = preload("res://audio/break.wav")
const STEPS = [0,2,4,7,9,12]
const SETTINGS = "user://sound.cfg"
var enabled = [true,true,true]
var can_vibrate = false
var haptics
var music = AudioStreamPlayer.new()
var voices: Array[AudioStreamPlayer2D] = []
var rng = RandomNumberGenerator.new()
var unlocked = false
var next_hit = 0
var next_break = 0
var next_wall = 0
var next_buzz = 0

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
	if OS.has_feature("web"):
		haptics = JavaScriptBridge.get_interface("starTideHaptics")
		can_vibrate = haptics != null and haptics.supported
	else:
		can_vibrate = OS.has_feature("mobile")
	var settings = ConfigFile.new()
	if settings.load(SETTINGS) == OK:
		for i in 3: enabled[i] = settings.get_value("enabled",str(i),true) == true

func unlock():
	if unlocked or DisplayServer.get_name() == "headless": return
	unlocked = true
	if enabled[0]: music.play()

func toggle(i):
	if i == 2 and not can_vibrate: return
	enabled[i] = not enabled[i]
	if i == 0:
		if enabled[0]: music.play()
		else: music.stop()
	elif i == 1:
		if enabled[1]: sound(WOOD,240,1.0,-3)
		else:
			for player in voices: player.stop()
	elif enabled[2]:
		pulse(2)
	var settings = ConfigFile.new()
	for index in 3: settings.set_value("enabled",str(index),enabled[index])
	settings.save(SETTINGS)

func sound(clip,x,pitch,db):
	if not unlocked or not enabled[1]: return
	# 声部有上限，满载时跳过，不截断旧音尾。独立随机源不消耗关卡随机数。
	for player in voices:
		if player.playing: continue
		player.stream = clip
		player.position = Vector2(x+rng.randf_range(-12,12),400)
		player.pitch_scale = pitch*rng.randf_range(0.988,1.012)
		player.volume_db = db+rng.randf_range(-0.65,0.65)
		player.play()
		return

func pulse(step,broken=false):
	if not can_vibrate or not enabled[2]: return
	var now = Time.get_ticks_msec()
	if now < next_buzz: return
	next_buzz = now+120
	# 浏览器只支持脉冲时长，原生设备另请求振幅。平台可能忽略请求。
	if haptics != null:
		haptics.pulse(8+step*4,broken)
	else:
		Input.vibrate_handheld(8+step*4,0.2+step*0.14)

func launch():
	sound(LAUNCH,240,1.0,-2)
	pulse(0)

func wall(x):
	var now = Time.get_ticks_msec()
	if now < next_wall: return
	next_wall = now+130
	sound(WOOD,x,0.65,-11)

func impact(block,x,direct):
	var step = clampi(block.get("hits",0),0,STEPS.size()-1)
	if direct: block.hits = mini(step+1,STEPS.size()-1)
	if not unlocked: return
	var now = Time.get_ticks_msec()
	if direct and now >= next_hit:
		next_hit = now+48
		sound(WOOD,x,pow(2.0,(STEPS[step]-3)/12.0),-3+step*0.25)
	if block.hp <= 0 and now >= next_break:
		next_break = now+95
		sound(SHATTER,x,1.0,-3)
		pulse(step,true)
	elif direct:
		pulse(step)
