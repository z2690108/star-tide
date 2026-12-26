extends Node2D

const MINT := Color("69ffe2")
const GOLD := Color("ffda79")
const CORAL := Color("ff5e80")
const SKY := Color("0b1029")
const Y := 680.0
var ship := 240.0
var target := ship
var running := false
var score := 0
var finished := false
var elapsed := 0.0
var spawn_in := 0.0
var drops: Array[Vector3] = [] # x, y, kind (1 = star, -1 = hazard)

func start():
	ship = 240.0
	target = ship
	score = 0
	spawn_in = 0.0
	drops.clear()
	running = true
	finished = false

func _input(event):
	if event.is_action_pressed("ui_accept"):
		if not running:
			start()
	elif event is InputEventMouseButton and event.pressed:
		if not running:
			start()
		target = event.position.x
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		target = event.position.x
	elif event is InputEventScreenDrag:
		target = event.position.x
	elif event is InputEventScreenTouch and event.pressed:
		if not running:
			start()
		target = event.position.x

func _process(dt):
	elapsed += dt
	queue_redraw()
	if not running:
		return
	var axis := Input.get_axis("ui_left", "ui_right")
	if axis != 0:
		target = ship + axis * 410 * dt
	ship = move_toward(ship, clampf(target, 26, 454), 750 * dt)
	spawn_in -= dt
	if spawn_in <= 0:
		spawn_in = maxf(0.38, 0.78 - score * 0.02)
		drops.append(Vector3(randf_range(30,450), -25, 1 if randf() < 0.6 else -1))
	for i in range(drops.size()-1, -1, -1):
		var item := drops[i]
		item.y += minf(440, 220 + score * 12) * dt
		drops[i] = item
		if Vector2(item.x - ship, item.y - Y).length() < 30:
			drops.remove_at(i)
			if item.z < 0:
				running = false
				finished = true
				return
			score += 1
		elif item.y > 870:
			drops.remove_at(i)

func label_at(s: String, y: int, size: int, ink: Color):
	draw_string(ThemeDB.fallback_font, Vector2(0,y), s, HORIZONTAL_ALIGNMENT_CENTER, 480, size, ink)

func gem(p: Vector2, good: bool):
	var ink := GOLD if good else CORAL
	draw_circle(p, 23, Color(ink, 0.12))
	var points := PackedVector2Array()
	for i in 8:
		var radius := 17 if i % 2 == 0 else (6 if good else 13)
		points.append(p + Vector2.UP.rotated(i * PI / 4) * radius)
	draw_colored_polygon(points, ink)
	if not good:
		for sign_x in [-1,1]:
			var v := Vector2(6 * sign_x, 6)
			draw_line(p-v,p+v,SKY,4,true)

func _draw():
	draw_rect(Rect2(0,0,480,840), SKY)
	for i in 95:
		var p := Vector2((i*173)%480, fmod(i*97 + elapsed*(10+i%31), 840))
		draw_circle(p, 0.7+i%3*0.42, Color(MINT,0.2+i%5*0.12))
	for i in 5:
		draw_arc(Vector2(240,1190), 432+i*12, PI, TAU, 128, Color(MINT,0.45-i*0.08),2,true)
	for item in drops:
		gem(Vector2(item.x,item.y),item.z>0)
	var pos := Vector2(ship,Y)
	draw_circle(pos, 35, Color(MINT,0.09))
	draw_line(pos,pos+Vector2(0,34+5*sin(20*elapsed)),CORAL,7,true)
	draw_colored_polygon(PackedVector2Array([pos+Vector2(0,-27),pos+Vector2(23,16),pos,pos+Vector2(-23,16)]), MINT)
	if running:
		label_at("%03d" % score,85,42,Color.WHITE)
		return
	draw_rect(Rect2(0,170,480,362),Color(SKY,0.93))
	label_at("S T A R   T I D E",228,19,MINT)
	label_at("SCORE  %03d" % score if finished else "Star Tide",310,54,Color.WHITE)
	gem(Vector2(140,364),true)
	gem(Vector2(340,364),false)
	label_at("Collect                        Avoid",411,17,Color.WHITE)
	draw_rect(Rect2(95,447,290,58),MINT)
	label_at("TRY AGAIN" if finished else "TAP TO PLAY",484,22,SKY)
	label_at("Drag to steer   /   Arrow keys",566,16,MINT)
