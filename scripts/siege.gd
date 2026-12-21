extends "res://scripts/battle.gd"
## Assault courtyard: every actor must respect the wall and breach the same physical gate.
const WALL_Z = -5.0
const WALL_HALF = .85
const OPENING = 4.1
var gate_hp: int = 0
var gate_max: int = 0
var gate: Node3D
var breached: bool = false

func _environment() -> void:
	# Original low-poly fortification, distinct from the forest encounter.
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#a6a4a0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#ddd0b6")
	env.ambient_light_energy = .83
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46,-32,0)
	sun.light_energy = 1.1
	sun.shadow_enabled = Preferences.values.shadows
	sun_light = sun
	add_child(sun)
	_box(self,Vector3(88,.2,88),Vector3(0,-.12,0),Color("#8b8068"))
	_box(self,Vector3(70,.035,28),Vector3(0,.01,-19.5),Color("#ae9d80"))
	var stone := Color("#777d79")
	match config.get("architecture",""):
		"north": stone=Color("#687b83")
		"vale": stone=Color("#a29477")
		"coast": stone=Color("#75938b")
		"free": stone=Color("#8b7976")
	var banner := Color(config.get("banner","#9a5f4b"))
	for side in [-1,1]:
		_box(self,Vector3(31.3,4.2,1.5),Vector3(side*19.75,2.1,WALL_Z),stone)
		for i in range(13):
			_box(self,Vector3(1.2,.9,1.65),Vector3(side*(5.3+i*2.35),4.6,WALL_Z),Color("#92948a"))
		_box(self,Vector3(3.1,6.1,3.8),Vector3(side*5.7,3.05,WALL_Z),stone.darkened(.1))
		_box(self,Vector3(3.5,.4,4.1),Vector3(side*5.7,6.25,WALL_Z),Color("#797067"))
		# Courtyard banners and low decorative supply piles far from the combat lane.
		_box(self,Vector3(.1,2.4,.15),Vector3(side*6.2,4.2,WALL_Z+1),Color("#826346"))
		_box(self,Vector3(1.2,1.7,.08),Vector3(side*6.2,4,WALL_Z+1.1),banner)
		_box(self,Vector3(.20,1.3,.09),Vector3(side*6.2,4,WALL_Z+1.16),Color("#e6d8ad"))
		_box(self,Vector3(.86,.20,.09),Vector3(side*6.2,4.14,WALL_Z+1.16),Color("#e6d8ad"))
		for y in [1.1,2.4,3.7]:
			_box(self,Vector3(31.3,.075,.075),Vector3(side*19.75,y,WALL_Z+.78),stone.darkened(.18))
		for y in [2.4,4.5]:
			_box(self,Vector3(.26,.65,.08),Vector3(side*5.7,y,WALL_Z+1.92),stone.darkened(.55))
		# Distinct capped towers of Eirvald; decoration lies within existing wall footprint.
		if config.get("architecture","") in ["north","coast"]:
			var roof:=CylinderMesh.new()
			roof.top_radius=.12
			roof.bottom_radius=2.65
			roof.height=1.9
			roof.radial_segments=4
			var cap:=_mesh(self,roof,Vector3(side*5.7,7.15,WALL_Z),banner.darkened(.38))
			cap.rotation.y=PI/4
		else:
			for corner in [-1,1]:
				_box(self,Vector3(.7,.74,.7),Vector3(side*5.7+corner*1.35,6.65,WALL_Z+1.52),stone)
	_box(self,Vector3(8.2,.65,1.5),Vector3(0,4.5,WALL_Z),stone)
	gate = Node3D.new()
	add_child(gate)
	gate.position = Vector3(0,0,WALL_Z)
	for i in range(8):
		_box(gate,Vector3(.96,4.12,.62),Vector3(-3.5+i,2.06,0),Color("#73523b").lightened(float(i%3)*.035))
	for y in [.85,3.1]:
		_box(gate,Vector3(8.15,.22,.74),Vector3(0,y,0),Color("#45484a"))
	gate_max = int(config.get("gate_hp",85))
	gate_hp = gate_max

func _damage_gate(points: int) -> void:
	if breached: return
	gate_hp = maxi(0,gate_hp-maxi(1,points))
	if gate_hp==0:
		Soundscape.cue("gate")
		breached = true
		gate.hide()

func _can_cross(x: float) -> bool:
	return breached and absf(x)<OPENING-.38

func _movement(actor: Dictionary, v: Vector3, delta: float, speed: float) -> void:
	var before: Vector3 = actor.node.position
	super._movement(actor,v,delta,speed)
	var after: Vector3 = actor.node.position
	# Stop crossing unless both ends of the step are inside the open passage.
	if not (_can_cross(before.x) and _can_cross(after.x)):
		if before.z>=WALL_Z and after.z<WALL_Z+WALL_HALF:
			after.z=WALL_Z+WALL_HALF
		elif before.z<WALL_Z and after.z>WALL_Z-WALL_HALF:
			after.z=WALL_Z-WALL_HALF
	actor.node.position=after

func _strike(actor: Dictionary, target: Dictionary, damage: int) -> void:
	if not target.is_empty():
		var a: Vector3 = actor.node.position
		var b: Vector3 = target.node.position
		if (a.z>=WALL_Z)!=(b.z>=WALL_Z) and not (_can_cross(a.x) and _can_cross(b.x)): return
	super._strike(actor,target,damage)

func _clear_shot(from: Vector3, to: Vector3) -> bool:
	if (from.z>=WALL_Z)==(to.z>=WALL_Z): return true
	var ratio: float=(WALL_Z-from.z)/(to.z-from.z)
	return _can_cross(lerpf(from.x,to.x,ratio))

func _hero_attack() -> void:
	if hero_bow and not breached: return
	var pos: Vector3 = hero.node.position
	if not breached:
		if absf(pos.x)<OPENING+.3 and absf(pos.z-WALL_Z)<2.35 and hero.cooldown<=0:
			_damage_gate(int(hero.damage))
			Soundscape.cue("strike")
			hero.cooldown=.78
			hero.swing=.25
			hero.node.rotation.y=0
		return
	super._hero_attack()

func _special_ai(actor: Dictionary, delta: float) -> bool:
	var pos: Vector3 = actor.node.position
	if not breached:
		# Defenders wait behind the gate; allies approach the gate on attack order.
		if actor.team==1: return true
		if order!="В атаку":
			var follow: Vector3=_formation_goal(actor)-pos
			if follow.length()>.7: _movement(actor,follow.normalized(),delta,actor.speed)
			return true
		var lane: float = clampf(pos.x,-3.3,3.3)
		var goal := Vector3(lane,0,WALL_Z+1.2)
		if pos.distance_to(goal)>.75:
			_movement(actor,(goal-pos).normalized(),delta,actor.speed)
		elif actor.cooldown<=0:
			_damage_gate(int(actor.damage))
			actor.cooldown=1.1
			actor.swing=.25
		return true
	var target := _nearest(actor,1-int(actor.team))
	if target.is_empty(): return false
	var enemy: Vector3 = target.node.position
	if actor.team==0 and order!="В атаку":
		# A hold order crosses only to follow the hero, not to chase an enemy.
		var goal: Vector3=_formation_goal(actor)
		if (pos.z>=WALL_Z)==(goal.z>=WALL_Z): return false
		enemy=goal
	if (pos.z>=WALL_Z)==(enemy.z>=WALL_Z): return false
	if _can_cross(pos.x) and _can_cross(enemy.x) and pos.distance_to(enemy)<=float(actor.reach) and (actor.team==1 or order=="В атаку"): return false
	# Once breached, route troops across the wall through the opening instead of into stone.
	var lane: float = clampf(pos.x,-3.15,3.15)
	var side: float = 1.0 if pos.z>=WALL_Z else -1.0
	var goal := Vector3(lane,0,WALL_Z-side*2.1)
	if absf(pos.x)>OPENING-.65: goal.z=WALL_Z+side*2.0
	_movement(actor,(goal-pos).normalized(),delta,float(actor.speed))
	return true

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not ended and not battle_paused and is_instance_valid(orders):
		orders.text = "%s  ·  %s  ·  %s  ·  %s" % [config.get("town","Осада"),"Ворота %d/%d — разрушьте их мечом!" % [gate_hp,gate_max] if not breached else "Пролом открыт",order, "Лук: %d" % hero.arrows if hero_bow else "Меч"]
