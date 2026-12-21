extends Node3D
## Small, original 3D battlefield. One authoritative result per encounter.
signal finished(id: String, won: bool, results: Array, health: int)
const PARTY = preload("res://scripts/party.gd")
var config: Dictionary
var actors: Array[Dictionary] = []
var hero: Dictionary
var camera: Camera3D
var hud: CanvasLayer
var info: Label
var orders: Label
var order: String = "В атаку"
var attacking: bool = false
var guarding: bool = false
var ended: bool = false
var direction := Vector2.ZERO
var touch_move: int = -1
var touch_guard: int = -1
var touch_origin := Vector2.ZERO
var touch_dirs: Dictionary = {}
var move_panel: Control
var attack_button: Button
var guard_button: Button
var command_button: Button
var aim := Vector3(0,0,-1)
var rng := RandomNumberGenerator.new()
var mats: Dictionary = {}

func setup(data: Dictionary) -> void:
	config = data.duplicate(true)

func _ready() -> void:
	rng.seed = 78133
	_environment()
	hero = _soldier(Vector3(0,0,9),0,true,int(config.get("hp",100)))
	var roster: Array = config.get("roster",[])
	for i in range(roster.size()):
		var member: Dictionary = roster[i]
		var stats: Dictionary = PARTY.ROLES[member.role]
		_soldier(Vector3(-5.0+float(i%7)*1.6,0,12+floorf(i/7.0)*1.7),0,false,int(stats.hp),member.role,int(member.id))
	for i in range(int(config.get("enemies",0))):
		var role := "levy"
		if i >= 7: role = "spearman" if i % 2 == 0 else "swordsman"
		_soldier(Vector3(-6.0+float(i%8)*1.7,0,-13-floorf(i/8.0)*1.8),1,false,int(PARTY.ROLES[role].hp),role)
	camera = Camera3D.new()
	add_child(camera)
	camera.position = hero.node.position+Vector3(0,11,15)
	camera.look_at(hero.node.position+Vector3(0,0,-5))
	camera.fov = 52
	camera.current = true
	_make_hud()

func _material(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		mat.roughness = 0.9
		mats[key]=mat
	return mats[key]

func _mesh(parent: Node3D, shape: Mesh, point: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = _material(color)
	node.position = point
	parent.add_child(node)
	return node

func _box(parent: Node3D, dims: Vector3, p: Vector3, c: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dims
	return _mesh(parent,mesh,p,c)

func _environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#93a4ad")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c7c3a9")
	env.ambient_light_energy = 0.78
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	_box(self,Vector3(88,.2,88),Vector3(0,-.12,0),Color("#657856"))
	for i in range(44):
		var p := Vector3(rng.randf_range(-42,42),0,rng.randf_range(-42,42))
		if absf(p.x) < 19 and absf(p.z) < 25:
			continue
		_box(self,Vector3(.34,2.4,.34),p+Vector3(0,1.2,0),Color("#5a4839"))
		var tree := CylinderMesh.new()
		tree.top_radius = 0
		tree.bottom_radius = rng.randf_range(1.0,1.8)
		tree.height=3.0
		tree.radial_segments=7
		_mesh(self,tree,p+Vector3(0,3.0,0),Color("#384f40"))
	for i in range(24):
		var p := Vector3(rng.randf_range(-32,32),.0,rng.randf_range(-32,32))
		if absf(p.x)<16 and absf(p.z)<24:
			continue
		_box(self,Vector3(rng.randf_range(.8,2.0),.6,1.4),p+Vector3(0,.3,0),Color("#8b8b7c"))

func _soldier(p: Vector3, team: int, is_hero: bool, health: int = 65, role: String = "levy", member_id: int = -1) -> Dictionary:
	var root := Node3D.new()
	root.position = p
	add_child(root)
	var cloth := Color("#476e9a") if team == 0 else Color("#a75443")
	if not is_hero and role == "spearman": cloth = cloth.lightened(.23)
	elif not is_hero and role == "swordsman": cloth = cloth.darkened(.22)
	if is_hero: cloth=Color("#b69c58")
	var body := CapsuleMesh.new()
	body.radius=.34
	body.height=1.15
	_mesh(root,body,Vector3(0,1.0,0),cloth)
	var head := SphereMesh.new()
	head.radius=.22
	head.height=.44
	head.radial_segments=8
	head.rings=4
	_mesh(root,head,Vector3(0,1.76,0),Color("#cba78a"))
	var helmet := CylinderMesh.new()
	helmet.top_radius=.15
	helmet.bottom_radius=.25
	helmet.height=.22
	helmet.radial_segments=8
	_mesh(root,helmet,Vector3(0,1.89,0),Color("#858c91"))
	for side in [-1,1]:
		_box(root,Vector3(.23,.64,.26),Vector3(side*.19,.39,0),Color("#3a3b36"))
	var blade := _box(root,Vector3(.10,.99,.10),Vector3(.54,.91,-.17),Color("#c8c9bd"))
	blade.rotation_degrees.z=-19
	if role == "spearman":
		blade.scale.y=2.15
		blade.position.y=1.35
		blade.material_override=_material(Color("#947551"))
		_box(blade,Vector3(.14,.16,.13),Vector3(0,.52,0),Color("#c8c9bd"))
	else:
		_box(root,Vector3(.54,.65,.13),Vector3(-.48,1,-.28),Color("#715a42"))
	var stats: Dictionary = PARTY.ROLES[role]
	var actor := {"node":root,"team":team,"hero":is_hero,"hp":health,"cooldown":rng.randf_range(.1,.45),"blade":blade,"swing":0.0,
		"id":member_id,"role":role,"damage":int(config.get("hero_damage",36)) if is_hero else int(stats.damage),
		"armor":int(config.get("hero_armor",0)) if is_hero else int(stats.armor),
		"reach":2.05 if is_hero else float(stats.reach),"speed":float(stats.speed)}
	actors.append(actor)
	return actor

func _make_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var ui := Control.new()
	hud.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
	info = Label.new()
	info.position=Vector2(24,18)
	info.add_theme_font_size_override("font_size",25)
	info.add_theme_color_override("font_outline_color",Color("#101820"))
	info.add_theme_constant_override("outline_size",7)
	ui.add_child(info)
	orders = Label.new()
	orders.position=Vector2(24,55)
	orders.add_theme_font_size_override("font_size",19)
	orders.add_theme_constant_override("outline_size",6)
	ui.add_child(orders)
	move_panel = Panel.new()
	ui.add_child(move_panel)
	move_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	move_panel.offset_left=24
	move_panel.offset_top=-176
	move_panel.offset_right=200
	move_panel.offset_bottom=-24
	move_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color=Color(0.06,.1,.13,.60)
	style.border_color=Color(1,1,1,.48)
	style.set_border_width_all(2)
	style.set_corner_radius_all(20)
	move_panel.add_theme_stylebox_override("panel",style)
	var mark := Label.new()
	mark.text="↑\n←   +   →\n↓"
	mark.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	mark.add_theme_font_size_override("font_size",28)
	move_panel.add_child(mark)
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.mouse_filter=Control.MOUSE_FILTER_IGNORE
	attack_button=_hud_button(ui,"УДАР",Vector2(-158,-100),Vector2(-24,-24))
	guard_button=_hud_button(ui,"ЩИТ",Vector2(-302,-100),Vector2(-170,-24))
	command_button=_hud_button(ui,"ПРИКАЗ",Vector2(-214,-176),Vector2(-24,-110))
	attack_button.button_down.connect(func(): attacking=true)
	attack_button.button_up.connect(func(): attacking=false)
	guard_button.button_down.connect(func(): guarding=true)
	guard_button.button_up.connect(func(): guarding=false)
	command_button.pressed.connect(_toggle_order)

func _hud_button(parent: Control, title: String, start: Vector2, end: Vector2) -> Button:
	var btn := Button.new()
	btn.text=title
	parent.add_child(btn)
	btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	btn.offset_left=start.x
	btn.offset_top=start.y
	btn.offset_right=end.x
	btn.offset_bottom=end.y
	btn.add_theme_font_size_override("font_size",22)
	btn.focus_mode=Control.FOCUS_NONE
	return btn

func _toggle_order() -> void:
	order="Держать строй" if order=="В атаку" else "В атаку"

func _input(event: InputEvent) -> void:
	if ended or not is_instance_valid(move_panel):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F:
		_toggle_order()
	if event is InputEventScreenTouch:
		var pos: Vector2=event.position
		if event.pressed:
			if move_panel.get_global_rect().has_point(pos) and touch_move == -1:
				touch_move=event.index
				touch_origin=move_panel.get_global_rect().get_center()
				direction=(pos-touch_origin).limit_length(55)/55
			elif attack_button.get_global_rect().has_point(pos):
				touch_dirs[event.index]="attack"
				attacking=true
			elif guard_button.get_global_rect().has_point(pos):
				touch_guard=event.index
				guarding=true
			elif command_button.get_global_rect().has_point(pos):
				_toggle_order()
			else:
				return
		else:
			if touch_move==event.index:
				touch_move=-1
				direction=Vector2.ZERO
			if touch_guard==event.index:
				touch_guard=-1
				guarding=false
			if touch_dirs.has(event.index):
				touch_dirs.erase(event.index)
				attacking=not touch_dirs.is_empty()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index==touch_move:
		direction=(event.position-touch_origin).limit_length(55)/55
		get_viewport().set_input_as_handled()

func _nearest(actor: Dictionary, team: int) -> Dictionary:
	var nearest: Dictionary={}
	var distance: float=INF
	for candidate in actors:
		if candidate.team!=team or candidate.hp<=0:
			continue
		var d: float=actor.node.position.distance_squared_to(candidate.node.position)
		if d<distance:
			distance=d
			nearest=candidate
	return nearest

func _movement(actor: Dictionary, v: Vector3, delta: float, speed: float) -> void:
	if v.length_squared()<.001:
		return
	actor.node.position += v.limit_length(1)*speed*delta
	actor.node.position.x=clampf(actor.node.position.x,-35,35)
	actor.node.position.z=clampf(actor.node.position.z,-35,35)
	actor.node.rotation.y=atan2(-v.x,-v.z)

func _strike(actor: Dictionary, target: Dictionary, damage: int) -> void:
	if actor.cooldown>0 or target.is_empty() or target.hp<=0:
		return
	var distance: float=actor.node.position.distance_to(target.node.position)
	if actor.hp<=0 or distance>float(actor.reach):
		return
	damage = maxi(1, damage - int(target.armor))
	if target.hero and (guarding or Input.is_physical_key_pressed(KEY_SHIFT)):
		damage=maxi(1,damage/4)
	target.hp=maxi(0,int(target.hp)-damage)
	actor.cooldown=.78 if actor.hero else 1.1
	actor.swing=.25
	if target.hp==0:
		target.node.visible=false

func _hero_attack() -> void:
	var target := _nearest(hero,1)
	if not target.is_empty():
		var d: Vector3=target.node.position-hero.node.position
		if d.length()<2.1: hero.node.rotation.y=atan2(-d.x,-d.z)
		_strike(hero,target,hero.damage)

# Scene-specific pathing (e.g. siege obstacle) may consume the soldier's turn.
func _special_ai(_actor: Dictionary, _delta: float) -> bool:
	return false

func _physics_process(delta: float) -> void:
	if ended or hero.is_empty():
		return
	var keys := Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	var input_dir: Vector2=(direction+keys).limit_length(1)
	var block: bool=guarding or Input.is_physical_key_pressed(KEY_SHIFT)
	_movement(hero,Vector3(input_dir.x,0,input_dir.y),delta,2.0 if block else 6.0)
	if attacking or Input.is_physical_key_pressed(KEY_SPACE):
		_hero_attack()
	for actor in actors:
		if actor.hp<=0: continue
		actor.cooldown=maxf(0,actor.cooldown-delta)
		actor.swing=maxf(0,actor.swing-delta)
		actor.blade.rotation.x=-actor.swing*5.0
		if actor.hero: continue
		if _special_ai(actor,delta): continue
		var target := _nearest(actor,1-int(actor.team))
		if target.is_empty(): continue
		var v: Vector3=target.node.position-actor.node.position
		var separation:=Vector3.ZERO
		for other in actors:
			if other.node==actor.node or other.hp<=0 or other.team!=actor.team: continue
			var offset: Vector3=actor.node.position-other.node.position
			if offset.length_squared()<1.25 and offset.length_squared()>.001:
				separation+=offset.normalized()*.65
		if actor.team==0 and order=="Держать строй" and v.length()>float(actor.reach):
			var follow: Vector3=hero.node.position-actor.node.position
			_movement(actor,follow.normalized()+separation if follow.length()>3.8 else separation,delta,3.2)
		elif v.length()>float(actor.reach) - .18:
			_movement(actor,v.normalized()+separation,delta,float(actor.speed) if actor.team==0 else float(actor.speed)*.91)
		else:
			actor.node.rotation.y=atan2(-v.x,-v.z)
			_strike(actor,target,int(actor.damage) if actor.team==0 else maxi(1,int(actor.damage)-2))
	var enemies: int=0
	var allies: int=0
	for actor in actors:
		if actor.hp<=0: continue
		if actor.team==1: enemies+=1
		elif not actor.hero: allies+=1
	info.text="Здоровье %d    Союзники %d    Противники %d" % [hero.hp,allies,enemies]
	orders.text="Приказ: %s    •    F — сменить, WASD — идти, пробел — удар, Shift — щит" % order
	var desired: Vector3=hero.node.position+Vector3(0,11,15)
	camera.position=camera.position.lerp(desired,minf(1,delta*6))
	camera.look_at(hero.node.position+Vector3(0,0,-4))
	if hero.hp<=0 or enemies==0:
		ended=true
		var results: Array[Dictionary] = []
		for actor in actors:
			if actor.team == 0 and not actor.hero: results.append({"id":actor.id,"hp":actor.hp})
		finished.emit(config.id,hero.hp>0 and enemies==0,results,maxi(1,hero.hp))
