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

func realm_trial(c: Node) -> void:
	c.reset()
	check(c.town_owner("vel")=="vale" and c.realm.at_war("north","vale"),"initial realm and border war")
	check(c.realm.pair("north","vale")==c.realm.pair("vale","north") and not c.realm.at_war("north","north"),"symmetric diplomacy")
	var initial_cash: int = c.realm.settlements.vel.treasury
	check(c.trade(true) and c.realm.settlements.vel.treasury==initial_cash+25,"player purchase funds town treasury")
	c.realm.settlements.vel.treasury=0
	check(not c.trade(false),"settlement cannot buy without funds")
	c.reset()
	var original_food: int = c.grain
	check(c.donate_supply() and c.grain==original_food-10 and c.market.vel==40 and c.realm.standing.vale==5 and c.realm.settlements.vel.garrison==14,"supply donation supports garrison and standing")
	check(not c.mediate("north"),"influence required to broker peace")
	check(c.donate_supply() and c.realm.standing.vale==10 and c.mediate("north") and c.gold==160,"player mediation uses resources and influence")
	check(not c.realm.at_war("north","vale") and c.realm.diplomacy["north:vale"].truce==13 and not c.mediate("north"),"bilateral truce and no repeat mediation")
	c.advance_days(10)
	check(not c.realm.at_war("north","vale"),"truce respected across days")
	c.reset()
	c.realm.standing.vale=-40
	check(not c.recruit() and not c.trade(true) and not c.rest() and c.donate_supply() and c.services_available(),"standing affects services, donation restores access")
	c.reset()
	c.advance_days(1)
	var cart: Dictionary = c.realm.caravans.vale
	check(cart.state=="march" and cart.cargo==6 and c.market.vel<30,"caravan loads from actual market")
	check(c.realm.armies.north.state=="march" and c.realm.armies.north.target=="vel","army chooses enemy road")
	var departure: String = cart.at
	var destination: String = cart.target
	var travel_days: int = cart.eta
	c.advance_days(travel_days-1)
	check(cart.eta==1 and cart.state=="march","caravan follows daily road progress")
	# Resolve just the last leg to isolate cargo and money movement from daily consumption.
	c.market[destination]=20
	var before_delivery: int = c.realm.settlements[destination].treasury
	var events: Array[String] = []
	c.realm._caravan_day("vale",c.market,c.FACTIONS,events)
	check(cart.at==destination and cart.cargo==0 and c.market[destination]==26 and c.realm.settlements[destination].treasury==before_delivery-12 and c.market[departure]>=0,"caravan delivers cargo and transfers payment")
	c.reset()
	# Wait naturally in the threatened town, then intervene using the same encounter pipeline as camps.
	for i in range(8):
		if c.realm.threat_at("vel")!="": break
		c.wait_day()
	check(c.realm.threat_at("vel")=="north","NPC siege creates player defense opportunity")
	var before: int = c.gold
	var army_data: Dictionary = c.start_battle()
	check(army_data.get("id")=="army_north" and army_data.get("enemies")==c.realm.armies.north.strength,"defense battle uses live army strength")
	var frozen_day: int = c.day
	c.advance_days(2)
	check(c.day==frozen_day and not c.donate_supply() and not c.wait_day(),"realm frozen during combat")
	check(c.finish_battle("army_north",true,outcomes(army_data,60),85) and c.gold>before and c.realm.threat_at("vel")=="" and c.realm.armies.north.strength==0,"defense victory removes threat and rewards player")
	check(c.realm.standing.vale==12 and c.realm.standing.north==-15 and not c.defeated.has("army_north") and not c.finish_battle("army_north",true,outcomes(army_data),85),"army defense standing and idempotence")
	c.reset()
	c.realm.standing.vale=10
	while c.realm.threat_at("vel")=="" and c.day<10: c.wait_day()
	check(c.mediate("north") and c.realm.threat_at("vel")=="" and c.realm.armies.north.state=="idle","peace withdraws an active assault")
	c.reset()
	# A caravan caught on a now-hostile road loses its freight, with no sale or treasury credit.
	c.realm.caravans.north = {"at":"ard","target":"vel","eta":1,"cargo":6,"state":"march"}
	var shipment_stock: int = c.market.vel
	var shipment_treasury: int = c.realm.settlements.ard.treasury
	var raid_events: Array[String] = []
	c.realm._caravan_day("north",c.market,c.FACTIONS,raid_events)
	check(c.market.vel==shipment_stock and c.realm.settlements.ard.treasury==shipment_treasury and c.realm.caravans.north.cargo==0 and raid_events.size()==1,"hostile caravan arrival loses freight")
	c.reset()
	for i in range(8):
		if c.realm.threat_at("vel")!="": break
		c.wait_day()
	var prior_owner: String = c.town_owner("vel")
	check(c.save_to("user://crown_realm.json"),"save active war, armies and caravans")
	var snapshot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://crown_realm.json"))
	c.wait_day()
	check(c.town_owner("vel")=="north" and c.town_owner("vel")!=prior_owner and c.realm.settlements.vel.prosperity<60,"unopposed assault changes actual town ownership")
	c.advance_days(7)
	var expected: Dictionary = c.realm.serialize().duplicate(true)
	var expected_market: Dictionary = c.market.duplicate()
	c.reset()
	check(c.load_from("user://crown_realm.json") and c.realm.threat_at("vel")=="north" and c.town_owner("vel")=="vale","restore siege and ownership")
	c.advance_days(8)
	check(c.realm.serialize()==expected and c.market==expected_market,"deterministic continuation after save")
	var invalid: Dictionary = snapshot.duplicate(true)
	invalid.realm.armies.north.target="not_a_town"
	write_json("user://crown_smoke_bad.json",invalid)
	var old_world: Dictionary = c.realm.serialize().duplicate(true)
	check(not c.load_from("user://crown_smoke_bad.json") and c.realm.serialize()==old_world,"invalid army route rejected transactionally")
	invalid = snapshot.duplicate(true)
	invalid.realm.settlements.vel.owner="unknown"
	write_json("user://crown_smoke_bad.json",invalid)
	check(not c.load_from("user://crown_smoke_bad.json") and c.realm.serialize()==old_world,"invalid owner rejected transactionally")
	var legacy: Dictionary = snapshot.duplicate(true)
	legacy.version=2
	legacy.erase("realm")
	write_json("user://crown_smoke_legacy.json",legacy)
	check(c.load_from("user://crown_smoke_legacy.json") and c.gold==int(legacy.gold) and c.day==int(legacy.day) and c.realm.standing.vale==0 and c.town_owner("vel")=="vale","v2 migration preserves player, seeds realm")
	c.reset()
	var saw_peace := false
	var saw_new_war := false
	var valid := true
	for i in range(150):
		c.wait_day()
		if not c.realm.at_war("north","vale"): saw_peace=true
		for key in c.realm.diplomacy:
			if key!="north:vale" and c.realm.diplomacy[key].war: saw_new_war=true
		var restore = c.REALM.new()
		restore.reset(c.TOWNS,c.FACTIONS)
		if not restore.deserialize(c.realm.serialize().duplicate(true),c.day):
			valid = false
			print("Invalid realm on day ",c.day)
			break
	check(valid,"all realm states valid over 150 days")
	check(saw_peace and saw_new_war,"autonomous declarations and peace over 150 days")
	var bounded := true
	for id in c.market:
		bounded = bounded and c.market[id]>=0 and c.market[id]<=60 and c.realm.settlements[id].treasury>=0 and c.realm.settlements[id].treasury<=400
	check(bounded,"long economy remains bounded")
	DirAccess.remove_absolute("user://crown_realm.json")
	c.reset()

func prepare_vassal(c: Node) -> void:
	c.reset()
	c.renown=60
	c.join_service()
	c.realm.standing.vale=5
	c.clan.earn(10)
	c.pledge()

func clan_trial(c: Node) -> void:
	c.reset()
	check(c.clan.rank=="free" and c.clan.faction=="" and c.clan.fiefs.is_empty(),"new independent clan")
	check(not c.join_service() and not c.pledge() and not c.can_siege(),"service requires fame and siege requires oath")
	c.renown=20
	check(c.join_service() and c.clan.rank=="mercenary" and c.clan.faction=="vale" and not c.join_service(),"one mercenary contract at local lord")
	var before: int=c.gold
	c.wait_day()
	check(c.gold==before-c.party.wage()+4,"mercenary stipend funds party from faction treasury")
	check(not c.pledge(),"vassalage gated by fame, favor and influence")
	c.grain=100
	# Service victory and donation award political influence, not merely a display number.
	c.travel("camp_a")
	var data: Dictionary=c.start_battle()
	check(c.finish_battle(data.id,true,outcomes(data,60),90) and c.clan.influence==10,"service victory earns influence")
	c.realm.standing.vale=5
	c.renown=60
	c.location="vel"
	check(c.pledge() and c.clan.rank=="vassal" and c.clan.influence==0,"oath spends influence")
	check(not c.request_land(),"land petition requires influence")
	c.reset()
	prepare_vassal(c)
	check(c.clan.rank=="vassal" and c.realm.at_war("vale","north"),"vassal setup")
	c.clan.earn(45)
	check(c.request_land() and c.owns_land("vel") and c.clan.influence==20 and not c.request_land(),"first fief granted once")
	c.gold=700
	c.grain=100
	var garrison: int=c.realm.settlements.vel.garrison
	check(c.reinforce_garrison() and c.realm.settlements.vel.garrison==garrison+2 and c.gold==664 and c.grain==96,"garrison funded by real resources")
	check(c.improve_land() and c.clan.fiefs.vel.works==1 and c.gold==564 and c.grain==88 and c.clan.fortifications().vel==1,"estate works cost and improve defenses")
	var town_money: int=c.realm.settlements.vel.treasury
	var income_gold: int=c.gold
	c.clan.day_income(c.realm,c.day)
	check(c.clan.fiefs.vel.income>0 and c.realm.settlements.vel.treasury<town_money,"estate income transfers from local treasury")
	var income: int=c.clan.fiefs.vel.income
	check(c.collect_income() and c.gold==income_gold+income and not c.collect_income(),"collect income once")
	check(c.council("north",false) and c.clan.influence==0 and not c.realm.at_war("north","vale"),"council negotiates peace with influence")
	c.clan.earn(40)
	check(not c.council("north",true),"council respects truce")
	check(c.council("coast",true) and c.realm.at_war("coast","vale") and c.clan.influence==20,"council declares bordering war")
	c.location="mar"
	check(c.hostile_town() and not c.recruit() and not c.trade(true) and not c.donate_supply() and not c.claim_contract("camp_a"),"enemy settlement services blocked")
	check(c.can_siege() and c.defense_threat()=="","enemy town attack rather than friendly defense")
	c.location="vel"
	c.clan.day_income(c.realm,c.day)
	check(c.save_to("user://crown_clan.json"),"save sworn clan and fief")
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("user://crown_clan.json"))
	var clan_before: Dictionary=c.clan.serialize().duplicate(true)
	c.reset()
	check(c.load_from("user://crown_clan.json") and c.clan.serialize()==clan_before and c.owns_land("vel"),"restore oath, influence, estate works and income")
	c.advance_days(7)
	var expected_clan: Dictionary=c.clan.serialize().duplicate(true)
	var expected_realm: Dictionary=c.realm.serialize().duplicate(true)
	var expected_gold: int=c.gold
	c.load_from("user://crown_clan.json")
	c.advance_days(7)
	check(c.clan.serialize()==expected_clan and c.realm.serialize()==expected_realm and c.gold==expected_gold,"clan economy continues deterministically after reload")
	c.load_from("user://crown_clan.json")
	var invalid: Dictionary=saved.duplicate(true)
	invalid.clan.fiefs.ard={"works":0,"income":0}
	write_json("user://crown_smoke_bad.json",invalid)
	check(not c.load_from("user://crown_smoke_bad.json") and c.clan.serialize()==clan_before,"foreign fief rejected transactionally")
	invalid=saved.duplicate(true)
	invalid.clan.fiefs.vel.works=4
	write_json("user://crown_smoke_bad.json",invalid)
	check(not c.load_from("user://crown_smoke_bad.json") and c.clan.serialize()==clan_before,"invalid works rejected transactionally")
	var legacy: Dictionary=saved.duplicate(true)
	legacy.version=4
	write_json("user://crown_smoke_legacy.json",legacy)
	check(c.load_from("user://crown_smoke_legacy.json") and c.clan.serialize()==clan_before,"v4 migrates sworn clan and fief")
	legacy.version=3
	legacy.erase("clan")
	write_json("user://crown_smoke_legacy.json",legacy)
	check(c.load_from("user://crown_smoke_legacy.json") and c.clan.rank=="free" and c.realm.at_war("coast","vale"),"v3 migrated with original world retained")
	c.load_from("user://crown_clan.json")
	check(c.leave_service() and c.clan.rank=="free" and c.clan.fiefs.is_empty() and c.realm.owner("vel")=="vale","renouncing releases titles without changing faction map")
	prepare_vassal(c)
	c.clan.earn(25)
	c.request_land()
	c.realm.armies.north={"at":"ard","target":"vel","eta":0,"strength":26,"state":"siege"}
	c.wait_day()
	check(c.town_owner("vel")=="north" and not c.owns_land("vel") and c.clan.fiefs.is_empty(),"NPC capture removes player title")
	prepare_vassal(c)
	c.clan.earn(25)
	c.request_land()
	c.gold=700
	c.grain=100
	c.improve_land()
	c.realm.armies.north={"at":"ard","target":"vel","eta":0,"strength":13,"state":"siege"}
	check(not c.can_manage_land() and not c.improve_land() and not c.reinforce_garrison(),"siege blocks local estate management")
	var defensive_events: Array[String]=[]
	c.realm._army_day("north",c.market,c.FACTIONS,defensive_events,c.clan.fortifications())
	check(c.town_owner("vel")=="vale" and c.owns_land("vel") and c.realm.armies.north.state=="idle","estate fortifications affect autonomous siege result")
	prepare_vassal(c)
	c.location="ard"
	data=c.start_siege()
	check(data.get("mode")=="siege" and data.enemies==c.realm.settlements.ard.garrison and data.gate_hp==130 and c.pending_siege=="ard","fort siege payload matches live garrison")
	var day: int=c.day
	c.wait_day()
	check(c.day==day and not c.save_to("user://crown_clan.json"),"siege freezes world and cannot save partial result")
	check(c.finish_battle(data.id,false,outcomes(data,0),1) and c.town_owner("ard")=="north" and c.pending=="" and c.location=="vel","failed siege leaves ownership and retreats")
	prepare_vassal(c)
	c.location="ard"
	data=c.start_siege()
	check(c.finish_battle(data.id,true,outcomes(data,60),90) and c.town_owner("ard")=="vale" and c.owns_land("ard") and c.clan.influence==15,"siege victory captures land for faction and clan")
	check(not c.finish_battle(data.id,true,outcomes(data),90) and not c.can_siege(),"siege reward and ownership applied once")
	DirAccess.remove_absolute("user://crown_clan.json")
	c.reset()

func tactics_trial(c: Node) -> void:
	c.reset()
	c.gold=700
	c.party.members[0].xp=20
	check(c.promote("archer") and c.party.members[0].role=="archer" and c.party.wage()==6,"archer training consumes experience and increases wages")
	check(c.buy_gear("bow") and c.buy_gear("horse") and c.gold==466 and not c.buy_gear("horse"),"bow and horse purchases cost gold only once")
	check(c.save_to("user://crown_tactics.json"),"save tactical gear and archer")
	c.reset()
	check(c.load_from("user://crown_tactics.json") and c.gear.has("bow") and c.gear.has("horse") and c.party.members[0].role=="archer","tactical equipment and roles persist")
	c.location="camp_b"
	var data: Dictionary=c.start_battle()
	check(data.bow and data.horse and data.terrain=="moor","field payload includes gear and terrain")
	var scene: Node=load("res://scripts/battle.gd").new()
	scene.setup(data)
	root.add_child(scene)
	scene.set_physics_process(false)
	check(scene.mounted and scene.mount_mesh.visible and scene.hero.reach==2.65 and scene.terrain_name=="Пепельная пустошь","mount ready with field variant")
	var rider_y: float=scene.hero.blade.position.y
	scene._toggle_mount()
	check(not scene.mounted and not scene.mount_mesh.visible and scene.hero.reach==2.05 and is_equal_approx(scene.hero.blade.position.y,rider_y-1.27),"dismount restores rider and reach")
	scene.direction=Vector2(1,0)
	var pos: Vector3=scene.hero.node.position
	scene._physics_process(.1)
	var foot: float=pos.distance_to(scene.hero.node.position)
	scene._toggle_mount()
	pos=scene.hero.node.position
	scene._physics_process(.1)
	check(pos.distance_to(scene.hero.node.position)>foot*1.3 and scene.charging,"mounted battlefield movement faster than walking")
	scene.direction=Vector2.ZERO
	scene._toggle_mount()
	var enemy: Dictionary=scene._nearest(scene.hero,1)
	var archer: Dictionary=scene.actors[1]
	var infantry: Dictionary=scene.actors[2]
	check(archer.role=="archer" and archer.arrows==16 and archer.formation.z>infantry.formation.z,"archer ammunition and rear formation")
	scene._toggle_order()
	var follow: Vector3=scene._formation_goal(infantry)
	scene.hero.node.position.x+=2
	check(scene.order=="Держать строй" and scene._formation_goal(infantry).is_equal_approx(follow+Vector3(2,0,0)),"follow formation moves with hero")
	scene._toggle_order()
	var hold: Vector3=scene._formation_goal(infantry)
	scene.hero.node.position.x+=2
	check(scene.order=="Стоять" and scene._formation_goal(infantry).is_equal_approx(hold),"hold formation stays at ordered position")
	scene._toggle_order()
	check(scene.order=="В атаку","orders cycle back to attack")
	scene._toggle_weapon()
	scene.hero.cooldown=0
	enemy.node.position=scene.hero.node.position+Vector3(0,0,-17)
	var old_hp: int=enemy.hp
	check(scene.hero_bow and not scene._shoot(scene.hero,enemy) and scene.hero.arrows==20,"bow rejects out-of-range target without spending arrows")
	enemy.node.position=scene.hero.node.position+Vector3(0,0,-10)
	check(scene._shoot(scene.hero,enemy) and scene.hero.arrows==19 and scene.projectiles.size()==1 and enemy.hp==old_hp,"arrow has flight time and costs ammunition")
	scene._advance_arrows(1.0)
	check(enemy.hp<old_hp and scene.projectiles.is_empty(),"arriving arrow applies ranged damage")
	old_hp=enemy.hp
	scene.hero.cooldown=0
	scene._shoot(scene.hero,enemy)
	enemy.node.position.x+=3
	scene._advance_arrows(1.0)
	check(enemy.hp==old_hp,"moving out of arrow impact misses")
	enemy.node.position=scene.hero.node.position+Vector3(0,0,-8)
	scene.hero.arrows=1
	scene.hero.cooldown=0
	check(scene._shoot(scene.hero,enemy) and scene.hero.arrows==0 and not scene.hero_bow and scene.hero.blade.visible,"empty quiver automatically returns to melee")
	scene._advance_arrows(1.0)
	archer.node.position=enemy.node.position+Vector3(0,0,8)
	archer.cooldown=0
	archer.arrows=1
	check(scene._shoot(archer,enemy) and archer.arrows==0 and archer.blade.visible and not archer.bow.visible,"NPC archer switches to melee on last arrow")
	scene.free()
	check(c.finish_battle(data.id,true,outcomes(data,60),90),"tactical battle resolves through campaign authority")
	prepare_vassal(c)
	c.gold=500
	c.buy_gear("bow")
	c.buy_gear("horse")
	c.location="ard"
	data=c.start_siege()
	check(data.bow and not data.horse,"siege keeps bow but leaves horse outside")
	var fort: Node=load("res://siege.tscn").instantiate()
	fort.setup(data)
	root.add_child(fort)
	fort.set_physics_process(false)
	check(not fort.mounted and not fort._clear_shot(Vector3(0,0,0),Vector3(0,0,-10)),"closed gate obstructs arrows")
	fort._damage_gate(200)
	check(fort._clear_shot(Vector3(0,0,0),Vector3(0,0,-10)) and not fort._clear_shot(Vector3(8,0,0),Vector3(8,0,-10)),"opened gate permits arrows only through opening")
	fort.free()
	c.finish_battle(data.id,false,outcomes(data,60),90)
	# Whole mixed field battle using ordinary physics and actual campaign deployment.
	c.reset()
	c.gold=1200
	c.buy_gear("bow")
	c.buy_gear("horse")
	c.buy_gear("steel")
	c.buy_gear("mail")
	for i in range(10):
		c.party.add("archer" if i%2==0 else "swordsman")
	c.location="camp_c"
	data=c.start_battle()
	scene=load("res://scripts/battle.gd").new()
	scene.setup(data)
	root.add_child(scene)
	scene.set_physics_process(false)
	scene._toggle_weapon()
	var ticks: int=0
	var fired: bool=false
	var enemy_archers: int=0
	for actor in scene.actors:
		if actor.team==1 and actor.role=="archer": enemy_archers+=1
	check(data.terrain=="coast" and enemy_archers>0,"coastal field includes ranged enemy troop class")
	while not scene.ended and ticks<2400:
		var target: Dictionary=scene._nearest(scene.hero,1)
		if target.is_empty(): break
		var off: Vector3=target.node.position-scene.hero.node.position
		var distance: float=off.length()
		if scene.hero_bow and distance<3.0: scene._toggle_weapon()
		var desired: float=9.0 if scene.hero_bow else 1.8
		scene.direction=Vector2(off.x,off.z).normalized() if distance>desired else Vector2.ZERO
		scene.guarding=not scene.hero_bow and distance<4.0
		scene.attacking=true
		scene._physics_process(1.0/30.0)
		fired=fired or scene.hero.arrows<20
		ticks+=1
	var results: Array=[]
	var remaining: int=0
	for actor in scene.actors:
		if actor.team==0 and not actor.hero: results.append({"id":actor.id,"hp":actor.hp})
		if actor.team==1 and actor.hp>0: remaining+=1
	check(scene.ended and scene.hero.hp>0 and remaining==0 and fired,"mounted hero and mixed troops win normal field simulation with live arrows")
	check(c.finish_battle(data.id,remaining==0,results,maxi(1,scene.hero.hp)) and c.defeated.has("camp_c"),"mixed battle records real roster results")
	scene.free()
	DirAccess.remove_absolute("user://crown_tactics.json")

func presentation_trial(c: Node) -> void:
	var prefs: Node=root.get_node("Preferences")
	var sound: Node=root.get_node("Soundscape")
	var path := "user://crown_prefs_test.cfg"
	var save := "user://crown_guide_test.json"
	prefs.values=prefs.DEFAULTS.duplicate()
	prefs.apply()
	check(prefs.set_value("fps",30,path) and Engine.max_fps==30,"frame cap applies immediately")
	check(prefs.set_value("shadows",false,path) and prefs.set_value("music",0,path) and prefs.set_value("effects",25,path) and prefs.set_value("hints",false,path),"device options persist separately")
	check(not prefs.set_value("fps",1000,path) and not prefs.set_value("music",-5,path) and prefs.values.fps==30,"invalid options do not mutate preferences")
	check(not prefs.set_value("fps",60,"user://nonexistent_dir/prefs.cfg") and prefs.values.fps==30,"settings write failure rolls back value")
	prefs.values=prefs.DEFAULTS.duplicate()
	prefs.apply()
	check(prefs.load_from(path) and prefs.values=={"fps":30,"shadows":false,"music":0,"effects":25,"hints":false} and Engine.max_fps==30,"reload settings from disk")
	var config:=ConfigFile.new()
	config.set_value("device","fps","bad")
	config.save(path)
	check(not prefs.load_from(path) and prefs.values.fps==30,"malformed settings rejected without mutation")
	var tune: AudioStreamWAV=sound.make_music(false)
	var march: AudioStreamWAV=sound.make_music(true)
	var hit: AudioStreamWAV=sound.make_cue("strike")
	check(tune.mix_rate==22050 and tune.loop_mode==AudioStreamWAV.LOOP_FORWARD and tune.loop_end==tune.data.size()/2 and tune.data.size()>300000,"offline synthesized looping original melody")
	check(march.data.size()<tune.data.size() and march.data!=tune.data and hit.loop_mode==AudioStreamWAV.LOOP_DISABLED and hit.data.size()>5000,"battle motif and one-shot cues have distinct PCM")
	check(sound.make_music(false).data==tune.data and sound.make_cue("bow").data!=hit.data,"deterministic audio synthesis and distinct effects")
	c.reset()
	check(c.guide_count()==0 and not prefs.values.hints,"new campaign resets tutoring but preserves device settings")
	c.gold=0
	check(not c.recruit() and not c.trade(true) and c.guide_count()==0,"failed actions never advance guide")
	c.gold=260
	check(c.trade(true) and c.recruit() and c.take_contract("camp_a") and c.guide_count()==3,"guide records successful purchases, recruitment and contract")
	check(c.travel("camp_a") and c.guide_count()==4,"guide records travel")
	var battle_data: Dictionary=c.start_battle()
	var scene: Node=load("res://scripts/battle.gd").new()
	scene.setup(battle_data)
	root.add_child(scene)
	scene.set_physics_process(false)
	check(not scene.sun_light.shadow_enabled and not scene.lesson.visible,"settings actually affect field shadows and hint visibility")
	scene.direction=Vector2(1,0)
	scene.guarding=true
	scene._physics_process(.1)
	check(absf(scene.hero.legs[0].rotation.x)>0.01 and is_equal_approx(scene.hero.shield.rotation.x,-.5),"walking and guarding animate articulated limbs")
	scene.free()
	check(c.finish_battle(battle_data.id,false,outcomes(battle_data,60),20) and c.guide_count()==4,"loss does not mark victory milestone")
	c.hp=100
	c.travel("camp_a")
	battle_data=c.start_battle()
	check(c.finish_battle(battle_data.id,true,outcomes(battle_data,60),80) and c.guide_count()==5,"guide records successful victory only")
	check(c.travel("vel") and c.claim_contract("camp_a") and c.guide_count()==6 and c.guide_mask==c.GUIDE_ALL,"guide completes through real contract cycle")
	check(c.save_to(save),"guide progress saved in v7")
	var snapshot: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(save))
	c.reset()
	check(c.load_from(save) and c.guide_count()==6 and not prefs.values.hints,"v7 guide roundtrip independent from preferences")
	var prior_gold: int=c.gold
	snapshot.guide=64
	write_json(save,snapshot)
	check(not c.load_from(save) and c.guide_count()==6 and c.gold==prior_gold,"invalid guide bitmask rejected transactionally")
	snapshot.guide=2.5
	write_json(save,snapshot)
	check(not c.load_from(save) and c.guide_count()==6,"fractional guide value rejected")
	snapshot.version=5
	snapshot.erase("guide")
	write_json(save,snapshot)
	check(c.load_from(save) and bool(c.guide_mask & 32) and bool(c.guide_mask & 16) and not bool(c.guide_mask & 2),"v5 migrates durable lesson evidence without inventing a purchase")
	prefs.values=prefs.DEFAULTS.duplicate()
	prefs.apply()
	c.reset()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(save)

func run() -> void:
	root.size=Vector2i(1280,720)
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
	check(c.travel("camp_a") and c.day>1 and c.market.vel!=30,"travel advances day and simulates stocks")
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
	check(c.load_from("user://crown_smoke.json") and c.gold==reward and c.troops==6 and c.party.ready_count()==5 and c.gear.has("steel") and c.contracts.camp_a=="active","version 7 save roundtrip")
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
	realm_trial(c)
	clan_trial(c)
	tactics_trial(c)
	presentation_trial(c)
	c.reset()
	var main: Control=load("res://main.tscn").instantiate()
	main.autosave_path = "user://crown_smoke_autosave.json"
	root.add_child(main)
	await process_frame
	main.show_campaign()
	await process_frame
	check(is_instance_valid(main.map) and main.status.text.contains("День"),"campaign interface instantiated")
	check(main.map.size.x>=650 and main.tip.get_global_rect().end.y<=720 and main.status.get_global_rect().end.x<=1280,"landscape 1280x720 layout preserves map and footer")
	var menu_button: Button
	for control in main.status.get_parent().get_children():
		if control is Button and control.text=="Меню": menu_button=control
	check(is_instance_valid(menu_button) and menu_button.get_global_rect().end.x<=1280,"campaign menu button stays within viewport")
	if is_instance_valid(menu_button): menu_button.pressed.emit()
	await process_frame
	check(FileAccess.file_exists(main.autosave_path) and not is_instance_valid(main.status),"leaving campaign autosaves to the active path")
	main.show_campaign()
	await process_frame
	main.page="party"
	main.refresh()
	check(main.heading.text=="Ваш отряд" and main.actions.get_child_count()>=7,"party menu implemented")
	main.page="tasks"
	main.refresh()
	var contract_buttons:=0
	var guide_visible:=false
	for control in main.actions.get_children():
		if control is Button and control.text=="Принять договор": contract_buttons+=1
		if control is Label and control.text.begins_with("Путь капитана"): guide_visible=true
	check(main.heading.text=="Договоры" and contract_buttons==3 and guide_visible and main.tip.text.contains("Обучение"),"contract buttons and captain guide available")
	main._campaign_settings()
	await process_frame
	var settings_column: VBoxContainer=main.screen.get_child(1).get_child(0)
	var toggles: Array[CheckButton]=[]
	var back: Button
	for control in settings_column.get_children():
		if control is CheckButton: toggles.append(control)
		if control is Button and control.text=="Назад": back=control
	check(toggles.size()==2 and is_instance_valid(back),"touch settings have options and return button")
	check(settings_column.get_global_rect().end.y<=720 and settings_column.get_global_rect().end.x<=1280 and back.size.y>=44,"settings controls fit landscape viewport with touch target")
	if toggles.size()==2:
		toggles[1].button_pressed=false
		check(not root.get_node("Preferences").values.hints,"touch toggle actually saves hint preference")
	if is_instance_valid(back): back.pressed.emit()
	await process_frame
	check(main.page=="tasks" and main.selected_id=="vel" and main.actions.get_child_count()==6 and not main.tip.text.contains("Обучение"),"settings return to same campaign selection with disabled hints")
	root.get_node("Preferences").set_value("hints",true)
	main.refresh()
	main.page="realm"
	main.refresh()
	check(main.heading.text=="Хроника Эйрвальда" and main.actions.get_child_count()>=19,"realm tab displays diplomacy and mobile units")
	main.page="town"
	main.refresh()
	check(main.details.text.contains("Гарнизон") and main.details.text.contains("Казна"),"town panel displays dynamic economy")
	main.page="clan"
	main.refresh()
	check(main.heading.text==c.CLAN.NAME and main.details.text.contains("Влияние"),"clan UI shows rank and influence")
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
	check(b.lesson.visible and b.sun_light.shadow_enabled,"battle help and enabled shadows use settings")
	var press:=InputEventScreenTouch.new()
	press.index=1
	press.pressed=true
	press.position=b.move_panel.get_global_rect().get_center()+Vector2(48,0)
	b._input(press)
	var guard:=InputEventScreenTouch.new()
	guard.index=2
	guard.pressed=true
	guard.position=b.guard_button.get_global_rect().get_center()
	b._input(guard)
	b._physics_process(.05)
	check(b.touch_move==1 and b.touch_guard==2 and b.direction.x>.5 and b.lesson_mask&3==3 and b.move_knob.position.x>66,"multi-touch movement and shield update visual joystick and lessons")
	var release:=InputEventScreenTouch.new()
	release.index=2
	release.pressed=false
	b._input(release)
	release.index=1
	b._input(release)
	check(b.direction==Vector2.ZERO and not b.guarding,"touch release clears held controls")
	b._update_lesson(Vector2.ZERO,false,true)
	b._toggle_order()
	b._update_lesson(Vector2.ZERO,false,false)
	check(not b.lesson.visible and b.lesson_mask==15,"battle help completes without blocking controls")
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
	# A live world threat is selectable through the campaign UI and resolves a full 3D battle.
	c.reset()
	c.gold=1500
	c.grain=120
	for i in range(25): c.party.add("swordsman")
	c.buy_gear("steel")
	c.buy_gear("mail")
	main.show_campaign()
	while c.realm.threat_at("vel")=="" and c.day<10: c.wait_day()
	await process_frame
	var defense_button: Button
	for control in main.actions.get_children():
		if control is Button and control.text.begins_with("Защитить поселение"):
			defense_button=control
			break
	check(is_instance_valid(defense_button) and not defense_button.disabled and main.details.text.contains("У стен"),"threat visible and defense touch button enabled")
	var enemies: int = c.realm.armies.north.strength
	if is_instance_valid(defense_button):
		defense_button.pressed.emit()
		await process_frame
		var field: Node=main.battle
		check(is_instance_valid(field) and field.actors.size()==1+c.party.ready_count()+enemies and c.pending=="army_north","defense button opens actual battlefield")
		field.set_physics_process(false)
		frames=0
		while not field.ended and frames<2400:
			var target: Dictionary=field._nearest(field.hero,1)
			if not target.is_empty():
				var offset: Vector3=target.node.position-field.hero.node.position
				field.direction=Vector2(offset.x,offset.z).normalized() if offset.length()>1.4 else Vector2.ZERO
			field.guarding=true
			field.attacking=true
			field._physics_process(1.0/30.0)
			frames+=1
		print("Defense trial frames=",frames," hero health=",field.hero.hp," allies=",c.troops)
		check(field.ended and c.pending=="" and c.realm.armies.north.strength==0 and c.realm.standing.vale==12,"live army defeated by normal battlefield AI and combat")
		await process_frame
		check(c.load_from(main.autosave_path) and c.realm.armies.north.strength==0 and c.realm.standing.vale==12,"defense battle autosave persists changed world")
	# Full offensive siege via the town touch button; no scripted enemy deaths.
	prepare_vassal(c)
	c.gold=1500
	c.grain=120
	for i in range(25): c.party.add("swordsman")
	c.buy_gear("steel")
	c.buy_gear("mail")
	c.location="ard"
	main.show_campaign()
	await process_frame
	var siege_button: Button
	for control in main.actions.get_children():
		if control is Button and control.text.begins_with("Осада"):
			siege_button=control
			break
	check(is_instance_valid(siege_button) and not siege_button.disabled,"hostile settlement offers siege via touch UI")
	if is_instance_valid(siege_button):
		siege_button.pressed.emit()
		await process_frame
		var fort: Node=main.battle
		fort.set_physics_process(false)
		check(fort.scene_file_path=="res://siege.tscn" and fort.gate_hp==130 and not fort.breached,"distinct siege scene and closed gate")
		check(fort.config.architecture=="north" and fort.config.banner==c.FACTIONS.north.color and fort.sun_light.shadow_enabled,"siege visual style follows defending faction and settings")
		var hero_start: Vector3=fort.hero.node.position
		fort.hero.node.position=Vector3(0,0,-3.9)
		fort._movement(fort.hero,Vector3(0,0,-1),1.0,6.0)
		check(fort.hero.node.position.z>=-4.151,"closed gate physically blocks hero")
		fort.hero.node.position=hero_start
		frames=0
		var wall_checked:=false
		while not fort.ended and frames<3000:
			var goal:=Vector3(0,0,-3.8)
			var pos3: Vector3=fort.hero.node.position
			if fort.breached:
				if not wall_checked:
					fort.hero.node.position=Vector3(10,0,-3.9)
					fort._movement(fort.hero,Vector3(0,0,-1),1.0,6.0)
					check(fort.hero.node.position.z>=-4.151,"breach does not remove stone wall collision")
					fort.hero.node.position=Vector3(0,0,-3.9)
					fort._movement(fort.hero,Vector3(0,0,-1),.5,6.0)
					check(fort.hero.node.position.z<-5.0,"opened gate permits movement")
					fort.hero.node.position=pos3
					wall_checked=true
				var target: Dictionary=fort._nearest(fort.hero,1)
				if not target.is_empty():
					goal=target.node.position
					if pos3.z>=-5.0 and goal.z<-5.0: goal=Vector3(0,0,-7.0)
			var off: Vector3=goal-pos3
			fort.direction=Vector2(off.x,off.z).normalized() if off.length()>(1.4 if fort.breached else .3) else Vector2.ZERO
			fort.attacking=true
			fort.guarding=true
			fort._physics_process(1.0/30.0)
			frames+=1
		print("Siege trial frames=",frames," hp=",fort.hero.hp," gate=",fort.gate_hp)
		check(fort.ended and fort.breached and c.pending=="" and c.owns_land("ard") and c.town_owner("ard")=="vale","complete wall breach and courtyard combat wins fief")
		await process_frame
		check(c.load_from(main.autosave_path) and c.owns_land("ard") and c.clan.fiefs.ard.works==0,"siege autosave persists annexation")
		main.selected_id="ard"
		main.page="town"
		main.refresh()
		check(main.details.text.contains("Ваше владение"),"town page displays the new fief")
	main.queue_free()
	await process_frame
	for path in ["user://crown_smoke.json","user://crown_smoke_bad.json","user://crown_smoke_autosave.json","user://crown_smoke_legacy.json"]:
		DirAccess.remove_absolute(path)
	print("Smoke tests: ",failures," failures")
	quit(1 if failures>0 else 0)
