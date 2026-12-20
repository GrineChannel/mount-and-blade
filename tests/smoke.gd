extends SceneTree
var failures: int = 0

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: ",label)
	else:
		push_error("FAIL: "+label)
		failures+=1

func _initialize() -> void:
	call_deferred("run")

func outcomes(data: Dictionary, first_hp: int = 0) -> Array:
	var result := []
	for soldier in data.roster:
		result.append({"id":soldier.id,"hp":first_hp if result.is_empty() else 60})
	return result

func write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func run() -> void:
	check(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc",false), "Android texture import enabled")
	var c: Node = root.get_node("Campaign")
	c.reset()
	check(c.gold==260 and c.troops==5 and c.party.ready_count()==5,"new campaign")
	check(not c.travel("invalid"),"invalid destination rejected")
	check(not c.promote("spearman"),"training requires experience")
	check(c.recruit() and c.troops==6 and c.gold==226,"recruitment reduces treasury")
	check(c.trade(true) and c.grain==41 and c.market.vel==25,"buy reduces market stock")
	check(c.trade(false) and c.grain==36 and c.market.vel==30,"sell replenishes market")
	c.market.vel=0
	check(not c.trade(true),"sold out market")
	c.market.vel=30
	check(c.take_contract("camp_a") and not c.take_contract("camp_a"),"contract accepted once")
	check(not c.claim_contract("camp_a"),"no reward before victory")
	check(c.buy_gear("steel") and c.gear_bonus("damage")==12 and not c.buy_gear("steel"),"equipment purchase applied once")
	check(c.travel("camp_a") and c.day>1 and c.market.vel>30,"travel advances day and stocks")
	var data: Dictionary=c.start_battle()
	check(data.id=="camp_a" and data.enemies==7 and data.roster.size()==6 and data.hero_damage==48,"battle payload includes roster and equipment")
	check(c.start_battle().is_empty(),"duplicate battle rejected")
	check(not c.save_to("user://crown_smoke.json"),"cannot save unfinished encounter")
	check(not c.finish_battle("camp_a",true,[],70) and c.pending=="camp_a","incomplete battle result rejected")
	var duplicate:=outcomes(data)
	duplicate[1].id=duplicate[0].id
	check(not c.finish_battle("camp_a",true,duplicate,70),"duplicate soldier result rejected")
	var result:=outcomes(data)
	check(c.finish_battle("camp_a",true,result,70),"battle resolution")
	var reward: int=c.gold
	check(not c.finish_battle("camp_a",true,result,70) and reward==c.gold,"reward cannot be repeated")
	check(c.defeated.has("camp_a") and c.start_battle().is_empty(),"cleared camp")
	check(c.party.ready_count()==5 and c.troops==6 and c.party.members[0].wounds==3,"incapacitated ally recovered wounded")
	check(c.party.members[1].xp==20 and c.hero_xp==84,"soldier and hero experience")
	check(c.save_to("user://crown_smoke.json"),"save")
	c.reset()
	check(c.load_from("user://crown_smoke.json") and c.gold==reward and c.troops==6 and c.party.ready_count()==5 and c.gear.has("steel") and c.contracts.camp_a=="active","version 2 save roundtrip")
	check(c.save_to("user://crown_smoke.json"),"replace save")
	var corrupt := FileAccess.open("user://crown_smoke_bad.json",FileAccess.WRITE)
	corrupt.store_string("{invalid")
	corrupt.close()
	check(not c.load_from("user://crown_smoke_bad.json") and c.gold==reward,"invalid save preserves state")
	var altered: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("user://crown_smoke.json"))
	altered.party.members[1].id=altered.party.members[0].id
	write_json("user://crown_smoke_bad.json",altered)
	check(not c.load_from("user://crown_smoke_bad.json") and c.gold==reward and c.troops==6,"invalid roster rejected without state mutation")
	check(not c.claim_contract("camp_a"),"reward requires return to issuer")
	check(c.travel("vel"),"return to town")
	var before: int=c.gold
	check(c.claim_contract("camp_a") and c.gold==before+65 and not c.claim_contract("camp_a"),"contract payout exactly once")
	check(c.promote("spearman") and c.party.wage()==7,"experienced recruit promoted")
	check(c.promote("swordsman") and c.party.wage()==8,"second role promoted")
	check(c.rest() and c.hp==100 and c.party.ready_count()==5,"rest heals hero and advances injury recovery")
	check(c.rest() and c.party.ready_count()==6,"wounded soldiers return after recovery")
	check(c.save_to("user://crown_smoke.json"),"save promotions")
	c.reset()
	check(c.load_from("user://crown_smoke.json") and c.party.wage()==8 and c.contracts.camp_a=="paid","roles and completed tasks persist")
	var legacy := {"version":1,"day":3,"gold":123,"grain":20,"troops":3,"renown":10,"hp":88,"location":"vel","defeated":{},"stock":{},"log":[]}
	write_json("user://crown_smoke_legacy.json",legacy)
	check(c.load_from("user://crown_smoke_legacy.json") and c.troops==3 and c.gold==123 and c.market.vel==30 and c.party.members[2].id==3,"version 1 migrated")
	c.reset()
	c.travel("camp_a")
	data=c.start_battle()
	check(c.finish_battle("camp_a",false,outcomes(data),1) and c.troops==4 and c.location=="vel" and c.hero_xp==0,"defeat loses fallen soldier, returns to town")
	c.reset()
	var main: Control=load("res://main.tscn").instantiate()
	main.autosave_path = "user://crown_smoke_autosave.json"
	root.add_child(main)
	await process_frame
	main.show_campaign()
	await process_frame
	check(is_instance_valid(main.map) and main.status.text.contains("День"),"campaign interface instantiated")
	main.page="party"
	main.refresh()
	check(main.heading.text=="Ваш отряд" and main.actions.get_child_count()>=7,"party menu implemented")
	main.page="tasks"
	main.refresh()
	check(main.heading.text=="Договоры" and main.actions.get_child_count()==6,"contracts menu implemented")
	c.party.members[0].role="spearman"
	c.party.members[1].role="swordsman"
	c.party.members[2].wounds=3
	c.buy_gear("mail")
	c.travel("camp_a")
	main.start_battle()
	await process_frame
	check(is_instance_valid(main.battle) and main.battle.actors.size()==12 and not main.screen.visible,"3D battle spawned without map covering it")
	var b: Node=main.battle
	check(b.actors[1].role=="spearman" and b.actors[1].reach>2.0 and b.actors[2].armor==3 and b.hero.armor==4,"classes and armor used by combat")
	for i in range(10): await physics_frame
	check(b.hero.hp==100 and is_instance_valid(b.camera),"battle ticks and camera")
	# Check actual damage, armor and reach with a deterministic close-range encounter.
	var spear: Dictionary=b.actors[1]
	var enemy: Dictionary=b.actors[5]
	spear.node.position=enemy.node.position+Vector3(2.4,0,0)
	spear.cooldown=0.0
	var old_hp: int=enemy.hp
	b._strike(spear,enemy,spear.damage)
	check(enemy.hp<old_hp and spear.cooldown>0,"spearman strikes beyond sword reach")
	for actor in b.actors:
		if actor.team==1: actor.hp=0
	await physics_frame
	await process_frame
	check(c.defeated.has("camp_a") and is_instance_valid(main.map) and FileAccess.file_exists(main.autosave_path),"battle returns to campaign and autosaves")
	# Run a whole battle with normal movement, AI targeting and damage. No scripted instant deaths.
	c.reset()
	for i in range(5): c.party.add("swordsman")
	c.buy_gear("steel")
	c.buy_gear("mail")
	c.travel("camp_a")
	main.start_battle()
	await process_frame
	var active: Node=main.battle
	active.set_physics_process(false)
	var frames := 0
	while not active.ended and frames < 1800:
		var target: Dictionary=active._nearest(active.hero,1)
		if not target.is_empty():
			var offset: Vector3=target.node.position-active.hero.node.position
			active.direction=Vector2(offset.x,offset.z).normalized() if offset.length()>1.4 else Vector2.ZERO
		active.guarding=true
		active.attacking=true
		active._physics_process(1.0/30.0)
		frames+=1
	print("Combat trial frames=",frames," hero health=",active.hero.hp," allies=",c.troops," defeated=",c.defeated)
	check(active.ended and c.defeated.has("camp_a") and c.pending=="","normal combat simulation can win")
	await process_frame
	main.queue_free()
	await process_frame
	for path in ["user://crown_smoke.json","user://crown_smoke_bad.json","user://crown_smoke_autosave.json","user://crown_smoke_legacy.json"]:
		DirAccess.remove_absolute(path)
	print("Smoke tests: ",failures," failures")
	quit(1 if failures>0 else 0)
