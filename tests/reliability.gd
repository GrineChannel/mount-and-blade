extends SceneTree
# Release regression suite: backup safety, real recovery economy, touch UI and long replay.
var failures:=0
var checks:=0
const PATH := "user://crown_reliability.json"
const BAD := "user://crown_reliability_bad.json"
const STORE=preload("res://scripts/save_store.gd")

func _initialize()->void:
	call_deferred("run")

func check(ok: bool, label: String)->void:
	checks+=1
	if ok: print("PASS: ",label)
	else:
		push_error("FAIL: "+label)
		failures+=1

func clear_files(path: String)->void:
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		DirAccess.remove_absolute(path+suffix)

func write_raw(path: String, body: String)->void:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(body)
	file.close()

func _snapshot(c: Node)->String:
	return JSON.stringify(c.snapshot())

func _button(root_node: Node, prefix: String)->Button:
	if root_node is Button and root_node.text.begins_with(prefix): return root_node
	for child in root_node.get_children():
		var found:=_button(child,prefix)
		if is_instance_valid(found): return found
	return null

func save_trials(c: Node)->void:
	clear_files(PATH)
	clear_files(BAD)
	c.reset()
	check(c.save_to(PATH) and not FileAccess.file_exists(PATH+".bak"),"first checkpoint writes primary without fictional backup")
	var first:=STORE.read_text(PATH)
	c.recruit()
	check(c.save_to(PATH) and STORE.read_text(PATH+".bak")==first,"next checkpoint keeps the prior validated save")
	var second:=STORE.read_text(PATH)
	check(c.save_to(PATH) and STORE.read_text(PATH+".bak")==first,"same-state save does not consume backup")
	write_raw(PATH,"{truncated")
	check(not c.load_from(PATH) and _snapshot(c)==second and c.save_summary(PATH).is_empty(),"corrupt primary rejected without replacing live state")
	check(c.save_summary(PATH+".bak").day==1 and c.recover_backup(PATH) and c.troops==5,"explicit backup recovery loads previous checkpoint")
	check(c.save_to(PATH) and STORE.read_text(PATH+".bak")==first and STORE.read_text(PATH)==first,"recover and save preserves good backup when primary corrupt")
	c.travel("camp_a")
	check(c.save_to(PATH),"pre-combat checkpoint")
	var before:=STORE.read_text(PATH)
	var payload: Dictionary=c.start_battle()
	check(not payload.is_empty() and not c.save_to(PATH) and not c.recover_backup(PATH) and STORE.read_text(PATH)==before,"active combat cannot overwrite checkpoint or restore")
	var outcomes:Array=[]
	for member in payload.roster: outcomes.append({"id":member.id,"hp":60})
	check(not c.finish_battle(payload.id,true,outcomes,0) and c.pending!="","zero-health victory rejected")
	check(c.finish_battle(payload.id,true,outcomes,80) and not c.finish_battle(payload.id,true,outcomes,80),"valid result accepted only once")
	check(c.save_to(PATH) and STORE.read_text(PATH+".bak")==before,"combat settlement retains pre-encounter checkpoint")
	var healthy:=_snapshot(c)
	var raw:Dictionary=JSON.parse_string(healthy)
	for field in ["day","gold","grain","renown","hp","troops","hero_xp","work_days","guide"]:
		var corrupt:=raw.duplicate(true)
		corrupt[field]=-0.5
		write_raw(BAD,JSON.stringify(corrupt))
		check(not c.load_from(BAD) and _snapshot(c)==healthy,"invalid scalar "+field+" rejected transactionally")
	for variant_data in [
		{"gear":{"steel":false}},{"defeated":{"unknown":true}},{"stock":{"vel":7}},
		{"market":{"vel":61}},{"contracts":{"camp_b":"paid"}},{"log":[9]},
		{"party":{"next_id":1e20,"members":[]}},{"version":99}
	]:
		var corrupt:=raw.duplicate(true)
		corrupt.merge(variant_data,true)
		write_raw(BAD,JSON.stringify(corrupt))
		check(not c.load_from(BAD) and _snapshot(c)==healthy,"invalid nested or future data rejected: "+str(variant_data.keys()))
	write_raw(BAD,"x".repeat(STORE.MAX_BYTES+1))
	check(not c.load_from(BAD) and _snapshot(c)==healthy,"oversized save rejected")
	write_raw(PATH+".bak.tmp","partial")
	check(c.load_from(PATH) and _snapshot(c)==healthy,"abandoned temp file not treated as checkpoint")
	var prior_backup:=STORE.read_text(PATH+".bak")
	var previous:=STORE.read_text(PATH)
	# Simulate failure to stage the backup (a directory at the temporary file path).
	DirAccess.remove_absolute(PATH+".bak.tmp")
	DirAccess.make_dir_absolute(PATH+".bak.tmp")
	c.gold+=1
	check(not c.save_to(PATH) and STORE.read_text(PATH)==previous and STORE.read_text(PATH+".bak")==prior_backup,"failed backup write leaves both checkpoints unchanged")
	DirAccess.remove_absolute(PATH+".bak.tmp")
	var legacy:=raw.duplicate(true)
	legacy.version=6
	legacy.erase("work_days")
	write_raw(BAD,JSON.stringify(legacy))
	check(c.load_from(BAD) and c.work_days==0 and c.hero_xp==int(raw.hero_xp),"v6 save migrates to v7 with no invented work history")
	clear_files(PATH)
	clear_files(BAD)

func economy_trials(c: Node)->void:
	c.reset()
	check(not c.can_work(),"well-supplied starting captain cannot farm relief work")
	c.location="forge"
	c.party.clear()
	c.gold=0
	c.grain=0
	c.hp=1
	c.realm.standing.free=-42
	var initial_treasury:int=c.realm.settlements.forge.treasury
	var pay:int=c.work_pay()
	check(c.can_work() and c.work_day() and c.day==2 and c.work_days==1 and c.gold==pay and c.grain==2 and c.hp==26,"relief work produces food, pays actual wages, consumes day, heals")
	check(c.realm.standing.free==-40 and c.realm.settlements.forge.treasury<initial_treasury,"pay comes from local treasury and raises standing")
	check(c.work_day() and c.services_available() and c.work_days==2,"work restores access to services")
	var attempts:=0
	while c.gold<29 and attempts<12 and c.can_work():
		c.work_day()
		attempts+=1
	check(c.gold>=29 and c.recruit() and c.troops==1,"destitute solo captain can recover a recruit without reset")
	check(c.save_to(PATH) and c.load_from(PATH) and c.work_days>=2,"work history persists")
	c.reset()
	c.location="camp_a"
	c.gold=0
	check(not c.work_day(),"work unavailable outside a town")
	c.reset()
	c.gold=0
	c.realm.armies.north={"at":"ard","target":"vel","eta":0,"strength":20,"state":"siege"}
	check(not c.work_day(),"relief work unavailable during siege")
	clear_files(PATH)

func ui_trials(c: Node)->void:
	c.reset()
	var main:Control=load("res://main.tscn").instantiate()
	main.autosave_path=PATH
	root.add_child(main)
	await process_frame
	var create:=_button(main.screen,"Новая кампания")
	check(is_instance_valid(create),"new-campaign touch control")
	create.pressed.emit()
	await process_frame
	check(FileAccess.file_exists(PATH) and is_instance_valid(main.status),"new campaign creates checkpoint immediately")
	c.gold=0
	c.grain=0
	c.party.clear()
	c.location="forge"
	main.selected_id="forge"
	main.refresh()
	await process_frame
	var work:=_button(main.actions,"Подённая работа")
	check(is_instance_valid(work) and work.size.y>=44,"relief job touch action appears for impoverished party")
	work.pressed.emit()
	await process_frame
	var state:Dictionary=JSON.parse_string(STORE.read_text(PATH))
	check(int(state.work_days)==1 and int(state.day)==2 and state.location=="forge","completed job autosaves final state")
	c.travel("reed")
	state=JSON.parse_string(STORE.read_text(PATH))
	check(state.location=="reed" and int(state.day)==c.day,"travel checkpoint uses final location, not intermediate tick")
	main.show_menu()
	await process_frame
	check(is_instance_valid(_button(main.screen,"Резервная копия")),"backup entry shown with validated checkpoint")
	var new_game:=_button(main.screen,"Новая кампания")
	new_game.pressed.emit()
	await process_frame
	var cancel:=_button(main.screen,"Отмена")
	check(is_instance_valid(cancel) and c.location=="reed","existing campaign requires confirmation before restart")
	cancel.pressed.emit()
	await process_frame
	write_raw(PATH,"{broken")
	main.show_menu()
	await process_frame
	var cont:=_button(main.screen,"Продолжить")
	check(is_instance_valid(cont) and cont.disabled,"corrupt primary disables Continue")
	_button(main.screen,"Резервная копия").pressed.emit()
	await process_frame
	var restore:=_button(main.screen,"Восстановить")
	check(is_instance_valid(restore),"backup recovery asks for confirmation")
	restore.pressed.emit()
	await process_frame
	check(is_instance_valid(main.status) and c.location=="forge" and c.work_days==1 and not c.save_summary(PATH).is_empty(),"confirmed backup repair restores playable campaign")
	var notices: String=main.license_text()
	check(notices.contains("GODOT ENGINE") and notices.contains("Permission is hereby granted") and notices.contains("PROJECT ZERO") and notices.length()>1000,"bundled engine and third-party notices populated offline")
	main.show_licenses(main.show_menu)
	await process_frame
	check(is_instance_valid(_button(main.screen,"Назад")),"licenses screen includes touch return action")
	main.queue_free()
	await process_frame
	clear_files(PATH)

func soak(c: Node)->void:
	c.reset()
	var rng:=RandomNumberGenerator.new()
	rng.seed=426001
	var success:=0
	var saves:=0
	var battles:=0
	var errors:=0
	for i in range(1200):
		var action:=rng.randi_range(0,12)
		var ok:=false
		match action:
			0,1,2:
				var all:Array=c.TOWNS+c.CAMPS
				ok=c.travel(all[rng.randi_range(0,all.size()-1)].id)
			3: ok=c.wait_day()
			4: ok=c.recruit()
			5: ok=c.trade(true)
			6: ok=c.trade(false)
			7: ok=c.rest()
			8: ok=c.donate_supply()
			9:
				var ids:Array=c.GEAR.keys()
				ok=c.buy_gear(ids[rng.randi_range(0,ids.size()-1)])
			10:
				var contract:Dictionary=c.contract_for(c.location)
				if not contract.is_empty(): ok=c.take_contract(contract.id) or c.claim_contract(contract.id)
			11:
				var data:Dictionary=c.start_battle()
				if not data.is_empty():
					var roster:Array=[]
					for member in data.roster: roster.append({"id":member.id,"hp":rng.randi_range(0,60)})
					var victory:bool=rng.randf()<.4 and roster.size()>0
					ok=c.finish_battle(data.id,victory,roster,80 if victory else 10)
					battles+=1
			12: ok=c.work_day()
		if ok: success+=1
		if i%6==0:
			var body:=_snapshot(c)
			if not c.save_to(PATH) or not c.load_from(PATH) or _snapshot(c)!=body: errors+=1
			saves+=1
		if c.gold<0 or c.grain<0 or c.party.ready_count()>c.troops or c.work_days>=c.day: errors+=1
	print("Soak: actions=1200 successful=",success," days=",c.day," save_loads=",saves," simulated_battle_results=",battles," errors=",errors)
	check(errors==0 and saves==200 and c.day>500,"deterministic long campaign save and simulation invariants")
	clear_files(PATH)

func run()->void:
	root.size=Vector2i(1280,720)
	var c:Node=root.get_node("Campaign")
	save_trials(c)
	economy_trials(c)
	await ui_trials(c)
	soak(c)
	print("Reliability checks: ",checks,"; failures: ",failures)
	print("Reliability tests: ",failures," failures")
	quit(1 if failures>0 else 0)
