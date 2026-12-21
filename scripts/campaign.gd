extends Node
## Sole authority for campaign state. Simulation advances only on travel/rest.
signal changed
const SAVE_PATH = "user://crown_campaign.json"
const VERSION = 6
# Each lesson is recorded only by a successful campaign action, in any order.
const GUIDE_STEPS = [
	{"bit":1,"title":"Пополнить отряд","hint":"В поселении откройте «Место» и наймите бойца."},
	{"bit":2,"title":"Запасти провиант","hint":"Купите 5 единиц провианта у торговца."},
	{"bit":4,"title":"Принять договор","hint":"В «Заданиях» возьмите договор у местного заказчика до зачистки лагеря."},
	{"bit":8,"title":"Выйти на тракт","hint":"Выберите другое место на карте и отправьтесь туда. Дорога расходует еду и жалование."},
	{"bit":16,"title":"Одержать победу","hint":"Разбейте противника. В бою удерживайте «Щит», двигайтесь и отдавайте приказы."},
	{"bit":32,"title":"Получить награду","hint":"Вернитесь к заказчику выполненного договора и получите плату."}
]
const GUIDE_ALL = 63
const CLAN = preload("res://scripts/clan.gd")
const REALM = preload("res://scripts/realm.gd")
const PARTY = preload("res://scripts/party.gd")
const GEAR = {
	"steel": {"name":"Стальной клинок","price":95,"damage":12,"armor":0},
	"mail": {"name":"Кольчуга","price":110,"damage":0,"armor":4},
	"bow": {"name":"Охотничий лук","price":70,"damage":0,"armor":0,"description":"20 стрел на бой"},
	"horse": {"name":"Верховой конь","price":140,"damage":0,"armor":0,"description":"Конный бой в поле"}
}
const FACTIONS = {
	"north": {"name": "Северный союз", "color": "#6486aa"},
	"vale": {"name": "Долинные княжества", "color": "#b49a5e"},
	"coast": {"name": "Береговой пакт", "color": "#5c9985"},
	"free": {"name": "Вольные земли", "color": "#927d94"}
}
const TOWNS = [
	{"id":"ard", "name":"Ардфелл", "faction":"north", "point":Vector2(0.27,0.22), "grain":7, "recruit":38, "kind":"Крепость"},
	{"id":"holm", "name":"Хольмвик", "faction":"north", "point":Vector2(0.49,0.16), "grain":10, "recruit":42, "kind":"Город"},
	{"id":"vel", "name":"Веллин", "faction":"vale", "point":Vector2(0.43,0.46), "grain":5, "recruit":34, "kind":"Город"},
	{"id":"thorn", "name":"Торнхольд", "faction":"vale", "point":Vector2(0.65,0.37), "grain":8, "recruit":36, "kind":"Крепость"},
	{"id":"mar", "name":"Марен-Бей", "faction":"coast", "point":Vector2(0.26,0.73), "grain":12, "recruit":40, "kind":"Порт"},
	{"id":"reed", "name":"Тростниковый Брод", "faction":"coast", "point":Vector2(0.54,0.78), "grain":6, "recruit":35, "kind":"Деревня"},
	{"id":"forge", "name":"Форгран", "faction":"free", "point":Vector2(0.79,0.63), "grain":9, "recruit":29, "kind":"Поселение"}
]
const CONTRACTS = [
	{"id":"camp_a","town":"vel","reward":65},
	{"id":"camp_b","town":"holm","reward":115},
	{"id":"camp_c","town":"reed","reward":175}
]
const CAMPS = [
	{"id":"camp_a", "name":"Разбойники Тихого Леса", "point":Vector2(0.34,0.36), "strength":7},
	{"id":"camp_b", "name":"Пепельные вольники", "point":Vector2(0.72,0.23), "strength":12},
	{"id":"camp_c", "name":"Налётчики Старого тракта", "point":Vector2(0.66,0.58), "strength":18}
]
var guide_mask: int = 0
var day: int = 1
var gold: int = 260
var grain: int = 36
var party = PARTY.new()
var troops: int:
	get: return party.members.size()
var hero_xp: int = 0
var gear: Dictionary = {}
var market: Dictionary = {}
var realm = REALM.new()
var clan = CLAN.new()
var contracts: Dictionary = {}
var deployment: Array[Dictionary] = []
var renown: int = 0
var hp: int = 100
var location: String = "vel"
var defeated: Dictionary = {}
var recruit_stock: Dictionary = {}
var logbook: Array[String] = []
var pending: String = ""
var pending_army: String = ""
var pending_strength: int = 0
var pending_siege: String = ""

func _ready() -> void:
	reset()

func reset() -> void:
	guide_mask = 0
	day = 1
	gold = 260
	grain = 36
	party.clear()
	for i in range(5): party.add()
	hero_xp = 0
	gear = {}
	market = {}
	contracts = {}
	deployment = []
	renown = 0
	hp = 100
	location = "vel"
	defeated = {}
	recruit_stock = {}
	for town in TOWNS:
		recruit_stock[town.id] = 5
		market[town.id] = 30
	realm.reset(TOWNS,FACTIONS)
	clan.reset()
	pending_army = ""
	pending_strength = 0
	pending_siege = ""
	logbook = ["Вы прибыли в Эйрвальд с небольшим отрядом."]
	pending = ""
	changed.emit()

func guide_count() -> int:
	var count := 0
	for step in GUIDE_STEPS:
		if guide_mask & int(step.bit): count += 1
	return count

func guide_hint() -> String:
	for step in GUIDE_STEPS:
		if not (guide_mask & int(step.bit)): return step.hint
	return "Основы освоены. Набирайте опыт, поступайте на службу или развивайте торговлю."

func entry(id: String) -> Dictionary:
	for item in TOWNS + CAMPS:
		if item.id == id:
			return item
	return {}

func point() -> Vector2:
	return entry(location).get("point", Vector2(0.43,0.46))

func note(message: String) -> void:
	_record(message)
	changed.emit()

func _record(message: String) -> void:
	logbook.push_front(message)
	if logbook.size() > 25:
		logbook.resize(25)

func advance_days(count: int) -> void:
	if pending != "": return
	for i in range(count):
		day += 1
		var required: int = maxi(1, ceili((troops + 1) / 4.0))
		if grain < required:
			party.desert()
			hp = maxi(1, hp - 5)
			_record("Не хватает провианта. Отряд ослаблен.")
		grain = maxi(0, grain - required)
		var wage: int = party.wage()
		if gold >= wage:
			gold -= wage
		elif troops > 0:
			gold = 0
			party.desert()
			_record("Один боец покинул отряд без жалования.")
		if grain > 0: party.heal_day()
		for event in realm.tick(day,market,FACTIONS,clan.fortifications()):
			_record(event)
		for lost in clan.reconcile(realm):
			_record("Утрачено владение: " + entry(lost).name)
		if clan.rank != "free" and realm.home_of(clan.faction) == "":
			clan.reset()
			_record("Фракция лишилась земель. Договор службы расторгнут.")
		gold += clan.day_income(realm,day)
		if day % 3 == 0:
			for town in TOWNS:
				if realm.threat_at(town.id) == "" and market[town.id] >= 10:
					recruit_stock[town.id] = mini(5, int(recruit_stock.get(town.id, 0)) + 2)
	changed.emit()

func travel(id: String) -> bool:
	var target := entry(id)
	if target.is_empty() or pending != "":
		return false
	if id != location:
		var distance := point().distance_to(target.point)
		advance_days(maxi(1, ceili(distance * 7.0)))
		location = id
		guide_mask |= 8
		note("Отряд прибыл: " + target.name)
	return true

func is_town() -> bool:
	return entry(location).has("grain")

func town_owner(id: String) -> String:
	return realm.owner(id)

func services_available() -> bool:
	return is_town() and int(realm.standing.get(town_owner(location),0)) > -40 and not hostile_town()

func hostile_town() -> bool:
	return is_town() and clan.faction != "" and realm.at_war(clan.faction,town_owner(location))

func can_join_service() -> bool:
	return pending=="" and is_town() and clan.rank=="free" and renown>=CLAN.SERVICE_RENOWN and int(realm.standing[town_owner(location)])>=0

func join_service() -> bool:
	if not can_join_service(): return false
	clan.faction = town_owner(location)
	clan.rank = "mercenary"
	note("Договор службы с лордом: " + CLAN.LORDS[clan.faction])
	return true

func can_pledge() -> bool:
	return pending=="" and is_town() and clan.rank=="mercenary" and town_owner(location)==clan.faction and renown>=CLAN.VASSAL_RENOWN and clan.influence>=CLAN.VASSAL_INFLUENCE and int(realm.standing[clan.faction])>=5

func pledge() -> bool:
	if not can_pledge(): return false
	clan.rank = "vassal"
	clan.influence -= CLAN.VASSAL_INFLUENCE
	note("Клятва вассала принесена: " + CLAN.LORDS[clan.faction])
	return true

func leave_service() -> bool:
	if pending!="" or not is_town() or clan.rank=="free" or town_owner(location)!=clan.faction: return false
	realm.adjust_standing(clan.faction,-15 if clan.rank=="vassal" else -5)
	clan.reset()
	note("Служба прекращена. Все пожалованные земли возвращены фракции.")
	return true

func can_request_land() -> bool:
	return pending=="" and is_town() and clan.rank=="vassal" and town_owner(location)==clan.faction and clan.fiefs.is_empty() and clan.influence>=CLAN.LAND_INFLUENCE and realm.threat_at(location)==""

func request_land() -> bool:
	if not can_request_land(): return false
	clan.influence -= CLAN.LAND_INFLUENCE
	clan.grant(location)
	note("Получено владение: " + entry(location).name)
	return true

func can_council(other: String, war: bool) -> bool:
	if pending!="" or not is_town() or clan.rank!="vassal" or town_owner(location)!=clan.faction or clan.influence<CLAN.COUNCIL_INFLUENCE: return false
	return realm.can_declare_war(clan.faction,other,day) if war else realm.at_war(clan.faction,other)

func council(other: String, war: bool) -> bool:
	if not can_council(other,war): return false
	if war: realm.declare_war(clan.faction,other,day)
	else: realm.peace(clan.faction,other,day)
	clan.influence -= CLAN.COUNCIL_INFLUENCE
	note("Совет лордов: %s с %s." % ["объявлена война" if war else "заключён мир",FACTIONS[other].name])
	return true

func owns_land(id: String) -> bool:
	return clan.fiefs.has(id) and realm.owner(id)==clan.faction

func can_manage_land() -> bool:
	return pending=="" and is_town() and owns_land(location) and realm.threat_at(location)==""

func garrison_cost() -> int: return 36

func reinforce_garrison() -> bool:
	if not can_manage_land() or gold<garrison_cost() or grain<4: return false
	var town: Dictionary = realm.settlements[location]
	if town.garrison>REALM.MAX_GARRISON-2: return false
	gold -= garrison_cost()
	grain -= 4
	town.garrison += 2
	note("В гарнизон приняты два бойца.")
	return true

func works_cost() -> int:
	return 100+int(clan.fiefs.get(location,{}).get("works",0))*60

func improve_land() -> bool:
	if not can_manage_land() or gold<works_cost() or grain<8: return false
	var estate: Dictionary = clan.fiefs[location]
	if estate.works>=3: return false
	gold -= works_cost()
	grain -= 8
	estate.works += 1
	note("Укрепления и хозяйство улучшены: " + entry(location).name)
	return true

func collect_income() -> bool:
	if not can_manage_land() or clan.fiefs[location].income<=0: return false
	var estate: Dictionary = clan.fiefs[location]
	gold += int(estate.income)
	estate.income = 0
	note("Собраны доходы владения.")
	return true

func defense_threat() -> String:
	if not is_town() or hostile_town(): return ""
	var threat: String = realm.threat_at(location)
	# A sworn clan cannot defend against its own banner or a neutral faction.
	if threat!="" and clan.faction!="" and not realm.at_war(clan.faction,threat): return ""
	return threat

func can_siege() -> bool:
	return pending=="" and clan.rank=="vassal" and hostile_town() and party.ready_count()>=4

func start_siege() -> Dictionary:
	if not can_siege(): return {}
	pending_siege = location
	pending_army = ""
	pending_strength = int(realm.settlements[location].garrison)
	pending = "siege_%s_%d" % [location,day]
	deployment = party.deploy()
	return {"id":pending,"mode":"siege","town":entry(location).name,"banner":FACTIONS[town_owner(location)].color,"architecture":town_owner(location),"gate_hp":130 if entry(location).kind=="Крепость" else 85,"allies":deployment.size(),"roster":deployment.duplicate(true),"enemies":pending_strength,"hp":hp,"hero_damage":36+2*(level()-1)+gear_bonus("damage"),"hero_armor":gear_bonus("armor"),"bow":gear.has("bow"),"horse":false}

func can_donate_supply() -> bool:
	if pending != "" or not is_town() or hostile_town() or grain < 10 or int(market[location]) > 50: return false
	var t: Dictionary = realm.settlements[location]
	return t.prosperity < 100 or t.garrison < REALM.MAX_GARRISON or realm.standing[t.owner] < 100

func donate_supply() -> bool:
	if not can_donate_supply(): return false
	var t: Dictionary = realm.settlements[location]
	grain -= 10
	market[location] += 10
	t.prosperity = mini(100,int(t.prosperity)+3)
	t.garrison = mini(REALM.MAX_GARRISON,int(t.garrison)+2)
	realm.adjust_standing(t.owner,5)
	if clan.faction==t.owner: clan.earn(2)
	note("Провиант передан гарнизону: " + entry(location).name)
	return true

func mediate(other: String) -> bool:
	if pending != "" or not is_town() or hostile_town() or gold < REALM.PEACE_COST: return false
	var f := town_owner(location)
	if int(realm.standing[f]) < 10 or not realm.peace(f,other,day): return false
	gold -= REALM.PEACE_COST
	realm.adjust_standing(f,5)
	realm.adjust_standing(other,5)
	renown += 8
	note("При вашем посредничестве заключён мир: %s и %s." % [FACTIONS[f].name,FACTIONS[other].name])
	return true

func _credit_town(amount: int) -> void:
	var t: Dictionary = realm.settlements[location]
	t.treasury = mini(400,int(t.treasury)+amount)

func recruit() -> bool:
	if pending != "" or not services_available() or troops >= PARTY.MAX_SIZE:
		return false
	var town := entry(location)
	var stock: int = int(recruit_stock.get(location, 0))
	if stock <= 0 or gold < town.recruit:
		return false
	gold -= int(town.recruit)
	_credit_town(int(town.recruit))
	party.add()
	recruit_stock[location] = stock - 1
	guide_mask |= 1
	note("В отряд принят ополченец.")
	return true

func price_at(id: String) -> int:
	var town := entry(id)
	if not town.has("grain"): return 0
	return maxi(2, int(town.grain) + roundi((30 - int(market[id])) / 10.0))

func trade(buy: bool) -> bool:
	if pending != "" or not services_available(): return false
	var price := price_at(location)
	var stock: int = market[location]
	if buy:
		if stock < 5 or gold < price * 5: return false
		gold -= price * 5
		_credit_town(price * 5)
		grain += 5
		market[location] -= 5
		guide_mask |= 2
	else:
		var value := maxi(1,price-2)*5
		if grain < 5 or stock > 55 or int(realm.settlements[location].treasury)<value: return false
		grain -= 5
		gold += value
		realm.settlements[location].treasury -= value
		market[location] += 5
	changed.emit()
	return true

func level() -> int: return 1 + hero_xp / 100

func gear_bonus(stat: String) -> int:
	var total := 0
	for id in gear:
		total += int(GEAR[id].get(stat,0))
	return total

func buy_gear(id: String) -> bool:
	if pending != "" or not services_available() or not GEAR.has(id) or gear.has(id): return false
	if gold < int(GEAR[id].price): return false
	gold -= int(GEAR[id].price)
	_credit_town(int(GEAR[id].price))
	gear[id] = true
	note("Снаряжение: " + GEAR[id].name)
	return true

func promote(role: String) -> bool:
	if pending != "" or not services_available() or gold < PARTY.TRAIN_PRICE: return false
	if not party.train(role): return false
	gold -= PARTY.TRAIN_PRICE
	_credit_town(PARTY.TRAIN_PRICE)
	note("Повышен боец: " + PARTY.ROLES[role].name)
	return true

func contract_for(town_id: String) -> Dictionary:
	for contract in CONTRACTS:
		if contract.town == town_id: return contract
	return {}

func take_contract(id: String) -> bool:
	var contract := contract_for(location)
	if pending != "" or hostile_town() or contract.is_empty() or contract.id != id or contracts.has(id) or defeated.has(id): return false
	contracts[id] = "active"
	guide_mask |= 4
	note("Принят договор: " + entry(id).name)
	return true

func claim_contract(id: String) -> bool:
	var contract := contract_for(location)
	if pending != "" or hostile_town() or contract.is_empty() or contract.id != id or contracts.get(id) != "active" or not defeated.has(id): return false
	contracts[id] = "paid"
	guide_mask |= 32
	gold += int(contract.reward)
	renown += 5
	note("Получена награда за договор.")
	return true

func wait_day() -> bool:
	if pending != "": return false
	advance_days(1)
	return true

func rest() -> bool:
	if pending != "" or not services_available() or gold < 12:
		return false
	gold -= 12
	_credit_town(12)
	advance_days(1)
	hp = mini(100, hp + 45)
	note("Отряд отдохнул в поселении.")
	return true

func start_battle() -> Dictionary:
	if pending != "": return {}
	var camp := entry(location)
	var f: String = defense_threat()
	if f != "":
		pending_army = f
		pending_strength = int(realm.armies[f].strength)
		pending = "army_" + f
	elif camp.has("strength") and not defeated.has(location):
		pending_army = ""
		pending_strength = int(camp.strength)
		pending = location
	else:
		return {}
	deployment = party.deploy()
	return {"id":pending, "allies":deployment.size(), "roster":deployment.duplicate(true), "enemies":pending_strength, "hp":hp,
		"hero_damage":36 + 2 * (level() - 1) + gear_bonus("damage"), "hero_armor":gear_bonus("armor"),"bow":gear.has("bow"),"horse":gear.has("horse"),
		"terrain":"moor" if location=="camp_b" else ("coast" if location=="camp_c" or location in ["mar","reed"] else "forest")}

func finish_battle(id: String, won: bool, results: Array, health: int) -> bool:
	if pending == "" or pending != id or not party.apply_result(deployment,results,won):
		return false
	var army := pending_army
	var siege := pending_siege
	var strength := pending_strength
	pending = ""
	pending_army = ""
	pending_strength = 0
	pending_siege = ""
	deployment = []
	hp = clampi(health, 1, 100)
	if won:
		guide_mask |= 16
		hero_xp = mini(100000, hero_xp + strength * 12)
		if siege != "":
			var former: String = realm.owner(siege)
			realm.player_conquer(siege,clan.faction,market)
			clan.grant(siege)
			clan.earn(15)
			realm.adjust_standing(former,-20)
			realm.adjust_standing(clan.faction,10)
			renown += strength*3
			gold += 35+strength*3
			note("Ворота взяты! Получено владение: " + entry(siege).name)
		elif army != "":
			realm.repel(army,location)
			gold += 25 + strength * 5
			grain += strength
			renown += strength * 2
			if clan.faction==town_owner(location): clan.earn(10)
			note("Победа! Вражеское войско отброшено, гарнизон спасён.")
		else:
			defeated[id] = true
			gold += 35 + strength * 12
			grain += strength * 2
			renown += strength * 3
			clan.earn(10)
			note("Победа! Лагерь разгромлен, добыча получена.")
	else:
		gold = maxi(0, gold - 50)
		location = realm.home_of(clan.faction) if siege!="" else "vel"
		if location=="": location="vel"
		note("Поражение. Остатки отряда отступили в "+entry(location).name+".")
	return true

func save_to(path: String = SAVE_PATH) -> bool:
	if pending != "":
		return false
	var data := {"version":VERSION, "guide":guide_mask, "day":day,"gold":gold,"grain":grain,"troops":troops,"renown":renown,
		"hp":hp,"location":location,"defeated":defeated,"stock":recruit_stock,"log":logbook,
		"party":party.serialize(),"hero_xp":hero_xp,"gear":gear,"market":market,"contracts":contracts,"realm":realm.serialize(),"clan":clan.serialize()}
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

func load_from(path: String = SAVE_PATH) -> bool:
	if pending != "": return false
	if not FileAccess.file_exists(path):
		return false
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return false
	var raw: Variant = parser.data
	if not raw is Dictionary or not [1.0,2.0,3.0,4.0,5.0,float(VERSION)].has(raw.get("version")):
		return false
	for key in ["day","gold","grain","troops","renown","hp"]:
		if not (raw.get(key) is float or raw.get(key) is int):
			return false
	if not raw.get("location") is String or entry(raw.location).is_empty():
		return false
	if not raw.get("defeated") is Dictionary or not raw.get("stock") is Dictionary or not raw.get("log") is Array:
		return false
	# Validate all new state into temporaries before replacing the current campaign.
	var restored_guide := 0
	if raw.version >= 6:
		var mask: Variant = raw.get("guide")
		if not (mask is float or mask is int) or not is_finite(float(mask)) or float(mask)<0 or float(mask)>GUIDE_ALL or float(mask)!=floorf(float(mask)): return false
		restored_guide=int(mask)
	var restored_party = PARTY.new()
	var restored_gear := {}
	var restored_market := {}
	var restored_contracts := {}
	var restored_xp := 0
	if raw.version >= 2:
		if not restored_party.deserialize(raw.get("party")): return false
		if restored_party.members.size() != int(raw.troops): return false
		if not (raw.get("hero_xp") is float or raw.get("hero_xp") is int): return false
		restored_xp = clampi(int(raw.hero_xp),0,100000)
		for key in ["gear","market","contracts"]:
			if not raw.get(key) is Dictionary: return false
		for id in GEAR:
			if raw.gear.get(id) == true: restored_gear[id] = true
		for contract in CONTRACTS:
			var state: Variant = raw.contracts.get(contract.id)
			if state == "active" or (state == "paid" and raw.defeated.get(contract.id) == true):
				restored_contracts[contract.id] = state
	else:
		for i in range(clampi(int(raw.troops),0,PARTY.MAX_SIZE)): restored_party.add()
	for town in TOWNS:
		var supply: Variant = raw.market.get(town.id,30) if raw.version >= 2 else 30
		if not (supply is float or supply is int): return false
		restored_market[town.id] = clampi(int(supply),0,60)
	var restored_realm = REALM.new()
	restored_realm.reset(TOWNS,FACTIONS)
	if raw.version >= 3 and not restored_realm.deserialize(raw.get("realm"),maxi(1,int(raw.day))): return false
	var restored_clan = CLAN.new()
	if raw.version >= 4 and not restored_clan.deserialize(raw.get("clan"),restored_realm): return false
	# Old formats lacked action history; only infer milestones with durable evidence.
	if raw.version < 6:
		if restored_party.next_id>6: restored_guide |= 1
		if not restored_contracts.is_empty(): restored_guide |= 4
		if raw.location!="vel": restored_guide |= 8
		if restored_xp>0 or not raw.defeated.is_empty(): restored_guide |= 16
		if "paid" in restored_contracts.values(): restored_guide |= 32
	guide_mask=restored_guide
	realm = restored_realm
	clan = restored_clan
	party = restored_party
	gear = restored_gear
	market = restored_market
	contracts = restored_contracts
	hero_xp = restored_xp
	deployment = []
	day = maxi(1, int(raw.day))
	gold = maxi(0, int(raw.gold))
	grain = maxi(0, int(raw.grain))
	renown = maxi(0, int(raw.renown))
	hp = clampi(int(raw.hp), 1, 100)
	location = raw.location
	defeated = {}
	for camp in CAMPS:
		if raw.defeated.get(camp.id) == true:
			defeated[camp.id] = true
	recruit_stock = {}
	for town in TOWNS:
		var value: Variant = raw.stock.get(town.id, 5)
		recruit_stock[town.id] = clampi(int(value),0,5) if value is float or value is int else 5
	logbook = []
	for line in raw.log.slice(0,25):
		if line is String:
			logbook.append(line)
	pending = ""
	pending_army = ""
	pending_strength = 0
	pending_siege = ""
	changed.emit()
	return true
