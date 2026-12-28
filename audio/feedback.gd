extends Node

var web
var web_mix = Vector3.ZERO
var web_source = 0
var web_target = 0

static func track(name):
	var stream=AudioStreamOggVorbis.load_from_file("res://audio/tide/%s.ogg"%name)
	stream.loop=true
	return stream
const Envelope = preload("res://art/envelope.gd")
const BANKS = ["abyss","stardust","ember","aurora","silence"]
const SETTINGS = "user://sound.cfg"
const TONES = [261.63,293.66,349.23,392.00,440.00,523.25,587.33]
const MAX_HITS = 5
const ROOT_HZ = 293.664768
const LOOP = 96.
const ACTIONS = ["hit","edge","hair","crack","wall","pad","launch","ball","permanent","temporary","chain","menu","speed","loss"]
const GAPS = {"note":48,"crack":95,"wall":130,"pad":84,"reward":75,"chain":120,"ui":60}
var last_note = -1
var enabled = [true,true]
var music = AudioStreamPlayer.new()
var leads = {}
var voices: Array[AudioStreamPlayer2D] = []
var priority = [0,0,0,0,0,0]
var tails = {}
var samples = []
var until = {}
var initialized=false
var launch_deadline=0
var gate
# 短音效是否真正可用，与长轨解码和音乐时钟分离。
var unlocked=false
var playing_loss = false
var duck = 0.
var loss_duck = 0.
var activity = 0.
var master = 1.
var site = [0,0,1.]
var realign = false
var chapter = 0
var clock: Callable = Time.get_ticks_msec
signal decision(action, note, result)

func _ready():
	add_child(music)
	if not OS.has_feature("web"): music.stream = track("bed")
	music.volume_db = -5
	for name in BANKS:
		var bank={}
		for action in ACTIONS:
			bank[action]=load("res://audio/tide/%s/%s.wav"%[name,action])
		samples.append(bank)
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
	master=float(enabled[0])

	if OS.has_feature("web"):
		JavaScriptBridge.eval(FileAccess.get_file_as_string("res://audio/web_music.js"),true)
		gate=JavaScriptBridge.get_interface("StarTideAudio")
		gate.settings(enabled[0],enabled[1])

func unlock():
	if DisplayServer.get_name()=="headless": return
	if gate:
		gate.resume()
		unlocked=gate.status() in ["running","untracked"]
		if not gate.active(): return
	else:
		unlocked=true
	if initialized: return
	initialized=true
	if gate and not gate.fallback():
		web=JavaScriptBridge.get_interface("StarTideMusic")
	chapter=get_parent().art.index
	if enabled[0] and not web: start_music()

func start_music():
	if not web:
		if not music.stream: music.stream=track("bed")
		if not music.playing:
			music.volume_linear=master*db_to_linear(-5.)
			music.play()
	sync_layers(get_parent().art)

func toggle(i):
	enabled[i]=not enabled[i]
	if gate: gate.settings(enabled[0],enabled[1])
	if i==0 and enabled[0] and initialized: start_music()
	if i==1:
		if enabled[1]: ui()
		else:
			launch_deadline=0
			for player in voices: player.stop()
			tails.clear()
			playing_loss=false
	var settings=ConfigFile.new()
	for index in enabled.size(): settings.set_value("enabled",str(index),enabled[index])
	settings.save(SETTINGS)

func position() -> float:
	if web: return web.position()
	return fposmod(music.get_playback_position(),LOOP) if music.playing else 0.

func layer(k):
	if leads.has(k): return leads[k]
	var player=AudioStreamPlayer.new()
	player.stream=track(BANKS[k])
	player.volume_db=-80
	add_child(player)
	# 先加载再读伴奏时钟。保持共用低声部不断播，切章时只短暂多开一个旋律声部。
	player.play(position())
	leads[k]=player
	return player

func sync_layers(art):
	chapter=art.source if art.weight<.5 else art.index
	if not music.playing and not web: return
	var left=art.source
	var right=art.index
	var w=art.weight
	for k in leads.keys():
		if k!=left and k!=right:
			leads[k].stop()
			leads[k].queue_free()
			leads.erase(k)
	var common=linear_to_db(master)-loss_duck if master>0. else -100.
	music.volume_db=-5.+common-duck*.35
	var level=-4.+common-duck
	if web:
		if master>0. and gate.ctx():
			for id in [-1,left,right]:
				if not web.has(id):
					var name="bed" if id==-1 else BANKS[id]
					var raw=FileAccess.get_file_as_bytes("res://audio/tide/%s.ogg"%name)
					web.prepare(id,Marshalls.raw_to_base64(raw))
		var bass=db_to_linear(music.volume_db) if master>0. else 0.
		var lead=db_to_linear(level) if master>0. else 0.
		w=web.mix(left,right,w,bass,lead)
		web_mix=Vector3(bass,lead*(1.-w),lead*w)
		web_source=left
		web_target=right
		return
	if master==0.:
		music.volume_linear=0.
		for lead in leads.values(): lead.volume_linear=0.
		return
	if left==right:
		layer(right).volume_db=level
	else:
		# 同音高的相关声部用线性振幅，避免等功率叠加使中心突起。
		layer(left).volume_db=level+linear_to_db(maxf(.0001,1.-w))
		layer(right).volume_db=level+linear_to_db(maxf(.0001,w))

func _process(dt):
	if not initialized:
		if gate and gate.active(): unlock()
		if not initialized: return
	if gate: unlocked=gate.status() in ["running","untracked"]
	if launch_deadline>0:
		if clock.call()>launch_deadline: launch_deadline=0
		elif unlocked:
			launch_deadline=0
			emit_at("launch",240,2,-11.)
	if web and (gate.fallback() or web.failed()):
		web.close()
		web=null
		if enabled[0]: start_music()
	if gate and realign:
		gate.resume()
		realign=false
	var game=get_parent()
	var flying=game.state==game.FLIGHT
	activity*=exp(-dt*2.6)
	# 单次普通命中积累 0.29，持续连击才让出旋律空间。低声部仅轻微退后。
	var goal=2.85*smoothstep(.30,1.35,activity) if flying else 0.
	duck=lerpf(duck,goal,1.-exp(-dt*(4. if goal>duck else 1.35)))
	loss_duck=lerpf(loss_duck,7.5 if playing_loss else 0.,1.-exp(-dt*(34. if playing_loss else 4.)))
	master=move_toward(master,float(enabled[0]),dt*6.)
	sync_layers(game.art)
	if realign and music.playing:
		realign=false
		for lead in leads.values():
			if absf(wrapf(lead.get_playback_position()-position(),-48.,48.))>.06:
				lead.seek(position())
	for i in tails.keys():
		var v=voices[i]
		v.volume_db-=dt*780.
		if v.volume_db<=-54 or not v.playing:
			v.stop()
			tails.erase(i)

func bands() -> Vector3:
	if not enabled[0] or (not web and not music.playing): return Vector3.ZERO
	var index=int(position()*Envelope.RATE)%Envelope.DATA[0].size()
	if web:
		if gate.musicStatus()!="running" or position()<=0.: return Vector3.ZERO
		return (read_level(0,index)*web_mix.x+read_level(web_source+1,index)*web_mix.y+read_level(web_target+1,index)*web_mix.z).clamp(Vector3.ZERO,Vector3.ONE)
	var total=read_level(0,index)*db_to_linear(music.volume_db)
	for k in leads:
		total+=read_level(k+1,index)*db_to_linear(leads[k].volume_db)
	return total.clamp(Vector3.ZERO,Vector3.ONE)

func read_level(track,index):
	var packed=Envelope.DATA[track][index]
	return Vector3(packed>>16,(packed>>8)&255,packed&255)/255.

func emit_at(action,x,rank,db,group="",note=-1,bank=-1) -> bool:
	if not unlocked or not enabled[1]: return false
	var now=clock.call()
	if group!="" and now<until.get(group,-1):
		decision.emit(action,note,"gate")
		return false
	var slot=-1
	var weakest=rank
	for i in voices.size():
		# 第六声部留给破碎、奖励和失守。只打断低优先级声音。
		if i==5 and rank<3: break
		if not voices[i].playing:
			slot=i
			break
		if priority[i]<weakest or tails.has(i):
			slot=i
			weakest=priority[i]
	if slot==-1:
		decision.emit(action,note,"busy")
		return false
	var v=voices[slot]
	tails.erase(slot)
	v.stop()
	v.stream=samples[chapter if bank<0 else bank][action]
	v.position=Vector2(x,400)
	v.pitch_scale=TONES[note]/ROOT_HZ if note>=0 else 1.
	v.volume_db=db
	v.play()
	if not v.playing:
		decision.emit(action,note,"failed")
		return false
	priority[slot]=rank
	if group!="": until[group]=now+GAPS[group]
	decision.emit(action,note,"played")
	return true

func launch():
	last_note=-1
	# 松手与浏览器实际恢复可能相隔一次事件循环。只补当前发射，绝不等音乐解码。
	if gate: unlocked=gate.status() in ["running","untracked"]
	if gate and enabled[1] and not unlocked:
		launch_deadline=clock.call()+180
		return
	emit_at("launch",240,2,-11.)

func wall(x):
	emit_at("wall",x,1,-18.,"wall")

func pad(x):
	emit_at("pad",x,2,-12.,"pad")

func ui(speed=false):
	emit_at("speed" if speed else "menu",240,1,-18.,"ui")

func pickup(kind,x):
	if emit_at(kind,x,4,-7.,"reward"): activity=maxf(1.,activity)

func chain(x):
	emit_at("chain",x,3,-10.,"chain")

func note_for(tone,contacts,step):
	var phase=(tone+contacts)%8
	var note=mini(phase,8-phase)+mini(2,(step+1)/2)
	if note==last_note: note+=1 if note<TONES.size()-1 else -1
	return note

func impact(block,x,direct,tone=0,contacts=0):
	var step=clampi(block.get("hits",0),0,MAX_HITS)
	if direct: block.hits=mini(step+1,MAX_HITS)
	if not unlocked or not enabled[1]: return
	var broken=block.hp<=0
	if direct: activity=minf(1.5,activity+.29)
	if broken: activity=minf(1.5,activity+.24)
	if direct:
		var wear=1.-float(maxi(0,block.hp))/maxi(1,block.get("initial_hp",block.hp))
		var key="hair" if wear>=.8 else ("edge" if wear>=.38 else "hit")
		var note=note_for(tone,contacts,step)
		if emit_at(key,x,2,-9.+step*.32-(3. if broken else 0.),"note",note):
			last_note=note
	if broken:
		emit_at("crack",x,3,-9.,"crack")

func lost(art,x):
	site=[art.source,art.index,art.weight]
	if not unlocked or not enabled[1]: return
	for i in voices.size():
		if voices[i].playing: tails[i]=true
	# 两个端点共享同一短句和采样长度，按画面权重合成。
	var weights={art.index:1.}
	if art.source!=art.index:
		weights[art.source]=1.-art.weight
		weights[art.index]=art.weight
	for k in weights:
		if weights[k]>.001 and emit_at("loss",x,5,-5.+linear_to_db(weights[k]),"",-1,k):
			playing_loss=true

func restart():
	launch_deadline=0
	if playing_loss:
		for i in voices.size():
			if priority[i]==5: tails[i]=true
	playing_loss=false
	activity=0.
	until.clear()
	last_note=-1
	chapter=0
