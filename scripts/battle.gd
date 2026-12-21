extends Node3D
## Small, original 3D battlefield. One authoritative result per encounter.
signal finished(id: String, won: bool, results: Array, health: int)
const PARTY = preload("res://scripts/party.gd")
var config: Dictionary
var actors: Array[Dictionary] = []
# Stable team indexes avoid scanning the opposing side for friendly separation.
var teams: Array = [[],[]]
var physics_tick := 0
var hero: Dictionary
var camera: Camera3D
var hud: CanvasLayer
var info: Label
var orders: Label
var lesson: Label
var lesson_mask := 0
var move_knob: Panel
var sun_light: DirectionalLight3D
var order: String = "В атаку"
var attacking: bool = false
var guarding: bool = false
var ended: bool = false
var battle_paused := false
var combat_ui: Control
var pause_overlay: ColorRect
var pause_button: Button
var resume_button: Button
var retreat_button: Button
var confirm_retreat_button: Button
var cancel_retreat_button: Button
var pause_description: Label
var direction := Vector2.ZERO
var touch_move: int = -1
var touch_guard: int = -1
var touch_origin := Vector2.ZERO
var touch_dirs: Dictionary = {}
var move_panel: Control
var attack_button: Button
var guard_button: Button
var command_button: Button
const ARROW_RANGE := 15.0
const ARROW_SPEED := 24.0
const ORDERS := ["В атаку","Держать строй","Стоять"]
var projectiles: Array[Dictionary] = []
var hero_bow: bool = false
var mounted: bool = false
var charging: bool = false
var rider_meshes: Array[Node3D] = []
var mount_mesh: Node3D
var weapon_button: Button
var mount_button: Button
var hold_anchor := Vector3.ZERO
var terrain_name := "Тихий лес"
var rng := RandomNumberGenerator.new()
var mats: Dictionary = {}
var box_meshes: Dictionary = {}
var shared_meshes: Dictionary = {}
var mount_legs: Array[Node3D] = []

func setup(data: Dictionary) -> void:
	config = data.duplicate(true)

func _ready() -> void:
	rng.seed = 78133 + str(config.get("terrain","forest")).hash()
	_environment()
	hero = _soldier(Vector3(0,0,9),0,true,int(config.get("hp",100)))
	if config.get("horse",false) and config.get("mode","")!="siege":
		_make_mount()
		_toggle_mount()
	var roster: Array = config.get("roster",[])
	for i in range(roster.size()):
		var member: Dictionary = roster[i]
		var stats: Dictionary = PARTY.ROLES[member.role]
		_soldier(Vector3(-5.0+float(i%7)*1.6,0,12+floorf(i/7.0)*1.7),0,false,int(stats.hp),member.role,int(member.id))
	for i in range(int(config.get("enemies",0))):
		var role := "levy"
		if i >= 7: role = "spearman" if i % 2 == 0 else "swordsman"
		if i >= 10 and i % 4 == 2 and config.get("mode","")!="siege": role="archer"
		_soldier(Vector3(-6.0+float(i%8)*1.7,0,-13-floorf(i/8.0)*1.8),1,false,int(PARTY.ROLES[role].hp),role)
	var infantry_count: int=0
	for actor in actors:
		if actor.team==0 and not actor.hero and actor.role!="archer": infantry_count+=1
	var infantry_slot: int=0
	var archer_slot: int=0
	for actor in actors:
		if actor.team!=0 or actor.hero: continue
		var ranged: bool=actor.role=="archer"
		var slot: int=archer_slot if ranged else infantry_slot
		var row: int=slot/7
		var rear: int=ceili(infantry_count/7.0) if ranged else 0
		actor.formation=Vector3((slot%7-3)*1.8,0,3.8+(row+rear)*1.8)
		if ranged: archer_slot+=1
		else: infantry_slot+=1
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
	if not box_meshes.has(dims):
		var mesh := BoxMesh.new()
		mesh.size = dims
		box_meshes[dims]=mesh
	return _mesh(parent,box_meshes[dims],p,c)

func _environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	var terrain: String = config.get("terrain","forest")
	var ground := Color("#657856")
	var trees := 44
	match terrain:
		"moor":
			terrain_name = "Пепельная пустошь"
			ground = Color("#8b795f")
			trees = 12
		"coast":
			terrain_name = "Старый прибрежный тракт"
			ground = Color("#a49d77")
			trees = 24
	env.background_color = Color("#acadb2") if terrain=="moor" else Color("#93a4ad")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c7c3a9")
	env.ambient_light_energy = 0.78
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-35,0)
	sun.light_energy = 1.15
	sun.shadow_enabled = Preferences.values.shadows
	sun_light = sun
	add_child(sun)
	_box(self,Vector3(88,.2,88),Vector3(0,-.12,0),ground)
	for i in range(trees):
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
	elif role == "archer": cloth = cloth.lerp(Color("#758754"),.6)
	if is_hero: cloth=Color("#b69c58")
	# Reuse curved meshes across all fighters; articulated pivots remain per actor.
	if not shared_meshes.has("body"):
		var body := CapsuleMesh.new()
		body.radius=.34
		body.height=1.15
		body.radial_segments=8
		body.rings=4
		shared_meshes.body=body
		var head := SphereMesh.new()
		head.radius=.22
		head.height=.44
		head.radial_segments=8
		head.rings=4
		shared_meshes.head=head
		var helmet := CylinderMesh.new()
		helmet.top_radius=.15
		helmet.bottom_radius=.25
		helmet.height=.22
		helmet.radial_segments=8
		shared_meshes.helmet=helmet
	_mesh(root,shared_meshes.body,Vector3(0,1.0,0),cloth)
	_mesh(root,shared_meshes.head,Vector3(0,1.76,0),Color("#cba78a"))
	var metal := Color("#858c91") if role!="archer" else Color("#675e4d")
	_mesh(root,shared_meshes.helmet,Vector3(0,1.89,0),metal)
	_box(root,Vector3(.58,.14,.53),Vector3(0,.68,0),Color("#4c3b2b"))
	if is_hero or role=="swordsman":
		_box(root,Vector3(.59,.62,.13),Vector3(0,1.18,-.21),metal)
		_box(root,Vector3(.14,.26,.08),Vector3(0,1.77,-.22),metal)
		if is_hero: _box(root,Vector3(.64,.87,.10),Vector3(0,1.15,.33),Color("#784d37"))
	var legs: Array[Node3D]=[]
	var arms: Array[Node3D]=[]
	for side in [-1,1]:
		var leg := Node3D.new()
		root.add_child(leg)
		leg.position=Vector3(side*.19,.73,0)
		_box(leg,Vector3(.22,.57,.24),Vector3(0,-.28,0),Color("#3a3b36"))
		_box(leg,Vector3(.25,.18,.38),Vector3(0,-.62,-.06),Color("#4d392f"))
		legs.append(leg)
		var arm := Node3D.new()
		root.add_child(arm)
		arm.position=Vector3(side*.39,1.42,0)
		_box(arm,Vector3(.24,.45,.26),Vector3(0,-.16,0),cloth.darkened(.13))
		_box(arm,Vector3(.19,.28,.20),Vector3(0,-.44,-.06),metal if role=="swordsman" or is_hero else Color("#75583e"))
		arms.append(arm)
	var blade := _box(root,Vector3(.10,.99,.10),Vector3(.54,.91,-.17),Color("#c8c9bd"))
	var shield: MeshInstance3D
	blade.rotation_degrees.z=-19
	if role == "spearman":
		blade.scale.y=2.15
		blade.position.y=1.35
		blade.material_override=_material(Color("#947551"))
		_box(blade,Vector3(.14,.16,.13),Vector3(0,.52,0),Color("#c8c9bd"))
	elif role!="archer":
		shield=_box(root,Vector3(.54,.65,.13),Vector3(-.48,1,-.28),Color("#715a42"))
		_box(shield,Vector3(.12,.59,.05),Vector3(0,0,-.09),metal)
		_box(shield,Vector3(.49,.10,.05),Vector3(0,.17,-.09),metal)
		_box(blade,Vector3(.29,.09,.13),Vector3(0,-.39,0),Color("#62503b"))
	var bow := Node3D.new()
	root.add_child(bow)
	bow.position=Vector3(.51,1.05,-.28)
	if role=="archer" or (is_hero and config.get("bow",false)):
		for i in range(5):
			var angle: float = -1.05 + i*.525
			var segment := _box(bow,Vector3(.08,.31,.08),Vector3(0,sin(angle)*.65,-cos(angle)*.32),Color("#9a6946"))
			segment.rotation.x=angle
		_box(bow,Vector3(.025,1.15,.025),Vector3(0,0,-.04),Color("#ddd3b3"))
	bow.visible=role=="archer"
	blade.visible=role!="archer"
	var stats: Dictionary = PARTY.ROLES[role]
	var actor := {"node":root,"team":team,"hero":is_hero,"hp":health,"cooldown":rng.randf_range(.1,.45),"blade":blade,"swing":0.0,
		"id":member_id,"role":role,"pose_slot":actors.size(),"pose_elapsed":0.0,"legs":legs,"arms":arms,"shield":shield,"last_pose":p,"stride":absf(p.x)*.4,"damage":int(config.get("hero_damage",36)) if is_hero else int(stats.damage),
		"armor":int(config.get("hero_armor",0)) if is_hero else int(stats.armor),
		"bow":bow,"arrows":20 if is_hero and config.get("bow",false) else (16 if role=="archer" else 0),
		"slot":actors.size()-1 if team==0 else -1,
		"reach":2.05 if is_hero else float(stats.reach),"speed":float(stats.speed)}
	actors.append(actor)
	teams[team].append(actor)
	return actor

func _make_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var ui := Control.new()
	combat_ui=ui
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
	lesson = Label.new()
	lesson.position=Vector2(24,86)
	lesson.add_theme_font_size_override("font_size",18)
	lesson.add_theme_constant_override("outline_size",6)
	lesson.add_theme_color_override("font_color",Color("#f8dda0"))
	lesson.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.add_child(lesson)
	lesson.visible=Preferences.values.hints
	_update_lesson(Vector2.ZERO,false,false)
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
	move_knob=Panel.new()
	move_panel.add_child(move_knob)
	move_knob.size=Vector2(44,44)
	move_knob.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var knob_style:=StyleBoxFlat.new()
	knob_style.bg_color=Color("#bfa574b3")
	knob_style.border_color=Color("#e6d5aa")
	knob_style.set_border_width_all(2)
	knob_style.set_corner_radius_all(22)
	move_knob.add_theme_stylebox_override("panel",knob_style)
	move_knob.position=Vector2(66,54)
	attack_button=_hud_button(ui,"УДАР",Vector2(-158,-100),Vector2(-24,-24))
	guard_button=_hud_button(ui,"ЩИТ",Vector2(-302,-100),Vector2(-170,-24))
	command_button=_hud_button(ui,"ПРИКАЗ",Vector2(-214,-176),Vector2(-24,-110))
	attack_button.button_down.connect(func(): attacking=true)
	attack_button.button_up.connect(func(): attacking=false)
	guard_button.button_down.connect(func(): guarding=true)
	guard_button.button_up.connect(func(): guarding=false)
	command_button.pressed.connect(_toggle_order)
	if config.get("bow",false):
		weapon_button=_hud_button(ui,"ЛУК",Vector2(-302,-176),Vector2(-226,-110))
		weapon_button.pressed.connect(_toggle_weapon)
	if is_instance_valid(mount_mesh):
		mount_button=_hud_button(ui,"СПЕШИТЬСЯ",Vector2(-214,-250),Vector2(-24,-184))
		mount_button.pressed.connect(_toggle_mount)
	pause_button=Button.new()
	pause_button.text="ПАУЗА"
	ui.add_child(pause_button)
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_left=-160
	pause_button.offset_right=-24
	pause_button.offset_top=18
	pause_button.offset_bottom=76
	pause_button.add_theme_font_size_override("font_size",22)
	pause_button.focus_mode=Control.FOCUS_NONE
	pause_button.pressed.connect(func(): set_battle_paused(true))
	_make_pause_overlay()

func _make_pause_overlay() -> void:
	pause_overlay=ColorRect.new()
	pause_overlay.color=Color(0.055,0.085,0.10,.94)
	hud.add_child(pause_overlay)
	pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new()
	pause_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column:=VBoxContainer.new()
	column.custom_minimum_size.x=530
	column.add_theme_constant_override("separation",16)
	center.add_child(column)
	var title:=Label.new()
	title.text="СРАЖЕНИЕ ПРИОСТАНОВЛЕНО"
	title.add_theme_font_size_override("font_size",30)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	pause_description=Label.new()
	pause_description.text="Время боя остановлено."
	pause_description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	pause_description.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	pause_description.add_theme_font_size_override("font_size",20)
	column.add_child(pause_description)
	resume_button=_pause_action(column,"Продолжить бой",func(): set_battle_paused(false))
	retreat_button=_pause_action(column,"Отступить",func(): _retreat_prompt(true))
	confirm_retreat_button=_pause_action(column,"Подтвердить отступление",_confirm_retreat)
	cancel_retreat_button=_pause_action(column,"Остаться в бою",func(): _retreat_prompt(false))
	_retreat_prompt(false)
	pause_overlay.hide()

func _pause_action(parent: Control, title: String, callback: Callable) -> Button:
	var btn:=Button.new()
	btn.text=title
	btn.custom_minimum_size.y=58
	btn.add_theme_font_size_override("font_size",24)
	parent.add_child(btn)
	btn.pressed.connect(callback)
	return btn

func _retreat_prompt(confirm: bool) -> void:
	pause_description.text="Отступление считается поражением: потеря до 50 золота и павших бойцов. Выжившие вернутся в кампанию." if confirm else "Время боя остановлено."
	resume_button.visible=not confirm
	retreat_button.visible=not confirm
	confirm_retreat_button.visible=confirm
	cancel_retreat_button.visible=confirm

func _clear_held_controls() -> void:
	touch_move=-1
	touch_guard=-1
	touch_dirs.clear()
	direction=Vector2.ZERO
	attacking=false
	guarding=false
	charging=false
	if is_instance_valid(move_knob): move_knob.position=move_panel.size*.5-move_knob.size*.5

func set_battle_paused(active: bool) -> void:
	if ended or not is_instance_valid(pause_overlay): return
	_clear_held_controls()
	battle_paused=active
	combat_ui.visible=not active
	pause_overlay.visible=active
	_retreat_prompt(false)
	Soundscape.set_combat_paused(active)

func _confirm_retreat() -> void:
	if ended or not battle_paused or not confirm_retreat_button.visible: return
	_complete_battle(false)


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
	order=ORDERS[(ORDERS.find(order)+1)%ORDERS.size()]
	hold_anchor=hero.node.position
	lesson_mask |= 8
	Soundscape.cue("order")

func _toggle_weapon() -> void:
	if not config.get("bow",false): return
	hero_bow=not hero_bow and hero.arrows>0
	hero.bow.visible=hero_bow
	hero.blade.visible=not hero_bow
	if is_instance_valid(weapon_button): weapon_button.text="МЕЧ" if hero_bow else "ЛУК"
	if is_instance_valid(attack_button): attack_button.text="ВЫСТРЕЛ" if hero_bow else "УДАР"

func _make_mount() -> void:
	for child in hero.node.get_children():
		if child is Node3D: rider_meshes.append(child)
	mount_mesh=Node3D.new()
	hero.node.add_child(mount_mesh)
	var hide_color := Color("#72513e")
	_box(mount_mesh,Vector3(.75,.95,1.8),Vector3(0,1.12,0),hide_color)
	_box(mount_mesh,Vector3(.48,.98,.46),Vector3(0,1.65,-.75),hide_color)
	_box(mount_mesh,Vector3(.46,.44,.7),Vector3(0,2.13,-1),hide_color)
	_box(mount_mesh,Vector3(.83,.20,.75),Vector3(0,1.60,.14),Color("#3d342d"))
	for x in [-.27,.27]:
		for z in [-.64,.64]:
			var leg := Node3D.new()
			mount_mesh.add_child(leg)
			leg.position=Vector3(x,1.1,z)
			_box(leg,Vector3(.21,.98,.23),Vector3(0,-.49,0),hide_color.darkened(.13))
			_box(leg,Vector3(.23,.18,.25),Vector3(0,-1.0,0),Color("#302c29"))
			mount_legs.append(leg)
		_box(mount_mesh,Vector3(.12,.25,.12),Vector3(x*.6,2.42,-.8),hide_color)
	_box(mount_mesh,Vector3(.16,.88,.17),Vector3(0,.96,1.02),Color("#302c29"))
	_box(mount_mesh,Vector3(.15,1.0,.38),Vector3(0,1.78,-.49),Color("#302c29"))
	_box(mount_mesh,Vector3(.48,.16,.13),Vector3(0,2.1,-1.36),Color("#302c29"))
	mount_mesh.hide()

func _toggle_mount() -> void:
	if not is_instance_valid(mount_mesh): return
	mounted=not mounted
	mount_mesh.visible=mounted
	for mesh in rider_meshes: mesh.position.y += 1.27 if mounted else -1.27
	hero.reach=2.65 if mounted else 2.05
	if is_instance_valid(mount_button): mount_button.text="СПЕШИТЬСЯ" if mounted else "В СЕДЛО"

func _formation_goal(actor: Dictionary) -> Vector3:
	var origin: Vector3=hold_anchor if order=="Стоять" else hero.node.position
	var offset: Vector3=actor.formation
	var goal: Vector3=origin+offset
	return Vector3(clampf(goal.x,-34,34),0,clampf(goal.z,-34,34))

func _input(event: InputEvent) -> void:
	if ended or not is_instance_valid(move_panel):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		set_battle_paused(not battle_paused)
		get_viewport().set_input_as_handled()
		return
	# Modal controls receive regular GUI input while combat actions are blocked.
	if battle_paused: return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F: _toggle_order()
			KEY_Q: _toggle_weapon()
			KEY_H: _toggle_mount()
	if event is InputEventScreenTouch:
		var pos: Vector2=event.position
		if event.pressed:
			if pause_button.get_global_rect().has_point(pos):
				set_battle_paused(true)
			elif move_panel.get_global_rect().has_point(pos) and touch_move == -1:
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
			elif is_instance_valid(weapon_button) and weapon_button.get_global_rect().has_point(pos):
				_toggle_weapon()
			elif is_instance_valid(mount_button) and mount_button.get_global_rect().has_point(pos):
				_toggle_mount()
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

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		_clear_held_controls()
		set_battle_paused(true)

func _exit_tree() -> void:
	if battle_paused and is_instance_valid(Soundscape): Soundscape.set_combat_paused(false)

func _nearest(actor: Dictionary, team: int) -> Dictionary:
	var nearest: Dictionary={}
	var distance: float=INF
	var origin: Vector3=actor.node.position
	for candidate in teams[team]:
		if candidate.hp<=0:
			continue
		var d: float=origin.distance_squared_to(candidate.node.position)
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
	if actor.hero: Soundscape.cue("strike")
	_hurt(target,damage)
	actor.cooldown=.78 if actor.hero else 1.1
	actor.swing=.25

func _hurt(target: Dictionary, damage: int) -> void:
	damage=maxi(1,damage-int(target.armor))
	if target.hero and (guarding or Input.is_physical_key_pressed(KEY_SHIFT)):
		damage=maxi(1,damage/4)
		Soundscape.cue("guard")
	target.hp=maxi(0,int(target.hp)-damage)
	if target.hp==0: target.node.hide()

func _clear_shot(_from: Vector3, _to: Vector3) -> bool:
	return true

func _shoot(actor: Dictionary, target: Dictionary) -> bool:
	if actor.hp<=0 or actor.cooldown>0 or actor.arrows<=0 or target.is_empty() or target.hp<=0: return false
	var start: Vector3=actor.node.position
	var end: Vector3=target.node.position
	var distance: float=start.distance_to(end)
	if distance>ARROW_RANGE or not _clear_shot(start,end): return false
	actor.node.rotation.y=atan2(start.x-end.x,start.z-end.z)
	actor.arrows-=1
	if actor.hero: Soundscape.cue("bow")
	actor.cooldown=1.05 if actor.hero else 1.45
	actor.swing=.18
	var shaft := _box(self,Vector3(.055,.055,.65),start+Vector3(0,1.4+(1.27 if actor.hero and mounted else 0.0),0),Color("#f0d7a4"))
	var launch: Vector3=shaft.position
	var destination: Vector3=end+Vector3(0,1.25,0)
	projectiles.append({"node":shaft,"from":launch,"to":destination,"target":target,
		"duration":maxf(.08,distance/ARROW_SPEED),"elapsed":0.0,"damage":26 if actor.hero else 17,
		"origin":start,"end":end})
	if actor.arrows==0:
		if actor.hero: _toggle_weapon()
		else:
			actor.bow.hide()
			actor.blade.show()
	return true

func _advance_arrows(delta: float) -> void:
	for i in range(projectiles.size()-1,-1,-1):
		var shot: Dictionary=projectiles[i]
		shot.elapsed+=delta
		var t: float=clampf(shot.elapsed/shot.duration,0,1)
		var point: Vector3=shot.from.lerp(shot.to,t)+Vector3(0,sin(t*PI)*.65,0)
		var motion: Vector3=point-shot.node.position
		shot.node.position=point
		if motion.length_squared()>.0001:
			var up: Vector3=Vector3.RIGHT if absf(motion.normalized().dot(Vector3.UP))>.99 else Vector3.UP
			shot.node.look_at(point+motion,up)
		if t>=1:
			var target: Dictionary=shot.target
			if target.hp>0 and target.node.position.distance_to(shot.end)<=1.4 and _clear_shot(shot.origin,target.node.position):
				_hurt(target,shot.damage)
			shot.node.queue_free()
			projectiles.remove_at(i)

func _hero_attack() -> void:
	var target := _nearest(hero,1)
	if target.is_empty(): return
	if hero_bow:
		if not guarding and not Input.is_physical_key_pressed(KEY_SHIFT): _shoot(hero,target)
		return
	var d: Vector3=target.node.position-hero.node.position
	if d.length()<=hero.reach: hero.node.rotation.y=atan2(-d.x,-d.z)
	var charge: int=12 if charging else 0
	_strike(hero,target,hero.damage+charge)

# Scene-specific pathing (e.g. siege obstacle) may consume the soldier's turn.
func _special_ai(_actor: Dictionary, _delta: float) -> bool:
	return false

func _update_lesson(input_dir: Vector2, block: bool, attack: bool) -> void:
	if input_dir.length()>.15: lesson_mask |= 1
	if block: lesson_mask |= 2
	if attack: lesson_mask |= 4
	if not is_instance_valid(lesson) or not lesson.visible: return
	if not (lesson_mask & 1): lesson.text="Движение: удерживайте и смещайте палец на левом джойстике."
	elif not (lesson_mask & 2): lesson.text="Щит: удерживайте для защиты, можно двигаться одновременно."
	elif not (lesson_mask & 4): lesson.text="Удар: приблизьтесь к противнику и удерживайте кнопку."
	elif not (lesson_mask & 8): lesson.text="Приказ: коснитесь кнопки, чтобы сменить построение."
	else: lesson.hide()

func _pose(actor: Dictionary, delta: float, block: bool) -> void:
	var position: Vector3=actor.node.position
	actor.pose_elapsed+=delta
	# Distant soldiers animate at 1/3 cadence, staggered across physics frames.
	# Movement, health, cooldowns and AI remain full-rate.
	if not actor.hero and position.distance_squared_to(hero.node.position)>484 and (physics_tick+int(actor.pose_slot))%3!=0:
		return
	delta=actor.pose_elapsed
	actor.pose_elapsed=0.0
	var moved: float=position.distance_to(actor.last_pose)
	actor.last_pose=position
	actor.stride=fmod(float(actor.stride)+moved*4.5,TAU)
	var gait: float=sin(actor.stride)*.65 if moved>.001 else 0.0
	var riding: bool=actor.hero and mounted
	for index in range(2):
		var leg: Node3D=actor.legs[index]
		leg.rotation.x=lerpf(leg.rotation.x,-.55 if riding else gait*(-1 if index==0 else 1),minf(1,delta*15))
		var arm: Node3D=actor.arms[index]
		var target: float=-1.05 if index==0 and block else (-float(actor.swing)*4.0 if index==1 and actor.swing>0 else -gait*.55*(-1 if index==0 else 1))
		arm.rotation.x=lerpf(arm.rotation.x,target,minf(1,delta*18))
	actor.blade.rotation.x=-actor.swing*5.0
	if is_instance_valid(actor.shield):
		actor.shield.rotation.x=-.5 if block else 0.0
		actor.shield.rotation.z=.25 if block else 0.0
	if riding:
		for index in range(mount_legs.size()):
			var leg: Node3D=mount_legs[index]
			leg.rotation.x=lerpf(leg.rotation.x,gait*(-1 if index in [0,3] else 1),minf(1,delta*15))

func _physics_process(delta: float) -> void:
	if ended or battle_paused or hero.is_empty():
		return
	physics_tick+=1
	var keys := Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	var input_dir: Vector2=(direction+keys).limit_length(1)
	var block: bool=guarding or Input.is_physical_key_pressed(KEY_SHIFT)
	_update_lesson(input_dir,block,attacking or Input.is_physical_key_pressed(KEY_SPACE))
	move_knob.position=move_panel.size*.5-move_knob.size*.5+input_dir*48
	var speed: float=8.6 if mounted else 6.0
	if block: speed*=.38
	charging=mounted and not block and input_dir.length()>.65
	_movement(hero,Vector3(input_dir.x,0,input_dir.y),delta,speed)
	_advance_arrows(delta)
	if attacking or Input.is_physical_key_pressed(KEY_SPACE):
		_hero_attack()
	for actor in actors:
		if actor.hp<=0: continue
		actor.cooldown=maxf(0,actor.cooldown-delta)
		actor.swing=maxf(0,actor.swing-delta)
		if actor.hero: continue
		if _special_ai(actor,delta): continue
		var target := _nearest(actor,1-int(actor.team))
		if target.is_empty(): continue
		var origin: Vector3=actor.node.position
		var v: Vector3=target.node.position-origin
		var distance: float=v.length()
		var separation:=Vector3.ZERO
		for other in teams[actor.team]:
			if other.node==actor.node or other.hp<=0: continue
			var offset: Vector3=origin-other.node.position
			var squared: float=offset.length_squared()
			if squared<1.25 and squared>.001:
				separation+=offset.normalized()*.65
		var ranged: bool=actor.role=="archer" and actor.arrows>0
		if ranged and distance<=ARROW_RANGE and _clear_shot(actor.node.position,target.node.position):
			if distance<2.6 and (actor.team==1 or order=="В атаку"):
				_movement(actor,-v.normalized()+separation,delta,float(actor.speed))
			_shoot(actor,target)
			continue
		if actor.team==0 and order!="В атаку" and distance>float(actor.reach):
			var follow: Vector3=_formation_goal(actor)-actor.node.position
			_movement(actor,follow.normalized()+separation if follow.length()>.7 else separation,delta,3.2)
		elif distance>float(actor.reach) - .18:
			_movement(actor,v.normalized()+separation,delta,float(actor.speed) if actor.team==0 else float(actor.speed)*.91)
		else:
			actor.node.rotation.y=atan2(-v.x,-v.z)
			_strike(actor,target,int(actor.damage) if actor.team==0 else maxi(1,int(actor.damage)-2))
	var enemies: int=0
	var allies: int=0
	for actor in actors:
		if actor.hp<=0: continue
		_pose(actor,delta,actor.hero and block)
		if actor.team==1: enemies+=1
		elif not actor.hero: allies+=1
	var counters: String="Здоровье %d    Союзники %d    Противники %d" % [hero.hp,allies,enemies]
	if info.text!=counters: info.text=counters
	var status: String="Лук: %d стрел" % hero.arrows if hero_bow else ("Меч · %d стрел" % hero.arrows if config.get("bow",false) else "Меч")
	var order_text: String="%s  ·  %s  ·  %s%s" % [terrain_name,order,status,"  ·  Верхом" if mounted else ""]
	if orders.text!=order_text: orders.text=order_text
	var desired: Vector3=hero.node.position+Vector3(0,11,15)
	camera.position=camera.position.lerp(desired,minf(1,delta*6))
	camera.look_at(hero.node.position+Vector3(0,0,-4))
	if hero.hp<=0 or enemies==0:
		_complete_battle(hero.hp>0 and enemies==0)

func _complete_battle(won: bool) -> void:
	if ended: return
	ended=true
	_clear_held_controls()
	Soundscape.set_combat_paused(false)
	var results: Array[Dictionary] = []
	for actor in actors:
		if actor.team==0 and not actor.hero: results.append({"id":actor.id,"hp":actor.hp})
	finished.emit(config.id,won,results,maxi(1,hero.hp))
