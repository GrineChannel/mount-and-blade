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

func run() -> void:
	check(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc",false), "Android texture import enabled")
	var c: Node = root.get_node("Campaign")
	c.reset()
	check(c.gold==260 and c.troops==5,"new campaign")
	check(not c.travel("invalid"),"invalid destination rejected")
	check(c.recruit() and c.troops==6 and c.gold==226,"recruitment reduces treasury")
	check(c.trade(true) and c.grain==41,"buy supplies")
	check(c.trade(false) and c.grain==36,"sell supplies")
	check(c.travel("camp_a") and c.day>1,"travel advances day")
	var data: Dictionary=c.start_battle()
	check(data.id=="camp_a" and data.enemies==7,"battle payload")
	check(c.start_battle().is_empty(),"duplicate battle rejected")
	check(not c.save_to("user://crown_smoke.json"),"cannot save unfinished encounter")
	check(c.finish_battle("camp_a",true,4,70),"battle resolution")
	var reward: int=c.gold
	check(not c.finish_battle("camp_a",true,4,70) and reward==c.gold,"reward cannot be repeated")
	check(c.defeated.has("camp_a") and c.start_battle().is_empty(),"cleared camp")
	check(c.save_to("user://crown_smoke.json"),"save")
	c.reset()
	check(c.load_from("user://crown_smoke.json") and c.gold==reward and c.troops==4,"save roundtrip")
	check(c.save_to("user://crown_smoke.json"),"replace save")
	var corrupt := FileAccess.open("user://crown_smoke_bad.json",FileAccess.WRITE)
	corrupt.store_string("{invalid")
	corrupt.close()
	check(not c.load_from("user://crown_smoke_bad.json") and c.gold==reward,"invalid save preserves state")
	c.reset()
	var main: Control=load("res://main.tscn").instantiate()
	main.autosave_path = "user://crown_smoke_autosave.json"
	root.add_child(main)
	await process_frame
	main.show_campaign()
	await process_frame
	check(is_instance_valid(main.map) and main.status.text.contains("День"),"campaign interface instantiated")
	c.travel("camp_a")
	main.start_battle()
	await process_frame
	check(is_instance_valid(main.battle) and main.battle.actors.size()==13,"3D battle spawned")
	for i in range(10):
		await physics_frame
	var b: Node=main.battle
	check(b.hero.hp==100 and is_instance_valid(b.camera),"battle ticks and camera")
	for actor in b.actors:
		if actor.team==1:
			actor.hp=0
	await physics_frame
	await process_frame
	check(c.defeated.has("camp_a") and is_instance_valid(main.map),"battle returns to campaign")
	main.queue_free()
	await process_frame
	for path in ["user://crown_smoke.json","user://crown_smoke_bad.json","user://crown_smoke_autosave.json"]:
		DirAccess.remove_absolute(path)
	print("Smoke tests: ",failures," failures")
	quit(1 if failures>0 else 0)
