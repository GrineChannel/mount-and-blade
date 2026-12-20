extends Node
## Sole authority for campaign state. Simulation advances only on travel/rest.
signal changed
const SAVE_PATH = "user://crown_campaign.json"
const VERSION = 2
const PARTY = preload("res://scripts/party.gd")
const GEAR = {
	"steel": {"name":"Стальной клинок","price":95,"damage":12,"armor":0},
	"mail": {"name":"Кольчуга","price":110,"damage":0,"armor":4}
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
var day: int = 1
var gold: int = 260
var grain: int = 36
var party = PARTY.new()
var troops: int:
	get: return party.members.size()
var hero_xp: int = 0
var gear: Dictionary = {}
var market: Dictionary = {}
var contracts: Dictionary = {}
var deployment: Array[Dictionary] = []
var renown: int = 0
var hp: int = 100
var location: String = "vel"
var defeated: Dictionary = {}
var recruit_stock: Dictionary = {}
var logbook: Array[String] = []
var pending: String = ""

func _ready() -> void:
	reset()

func reset() -> void:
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
	logbook = ["Вы прибыли в Эйрвальд с небольшим отрядом."]
	pending = ""
	changed.emit()

func entry(id: String) -> Dictionary:
	for item in TOWNS + CAMPS:
		if item.id == id:
			return item
	return {}

func point() -> Vector2:
	return entry(location).get("point", Vector2(0.43,0.46))

func note(message: String) -> void:
	logbook.push_front(message)
	if logbook.size() > 25:
		logbook.resize(25)
	changed.emit()

func advance_days(count: int) -> void:
	if pending != "": return
	for i in range(count):
		day += 1
		var required: int = maxi(1, ceili((troops + 1) / 4.0))
		if grain < required:
			party.desert()
			hp = maxi(1, hp - 5)
			note("Не хватает провианта. Отряд ослаблен.")
		grain = maxi(0, grain - required)
		var wage: int = party.wage()
		if gold >= wage:
			gold -= wage
		elif troops > 0:
			gold = 0
			party.desert()
			note("Один боец покинул отряд без жалования.")
		if grain > 0: party.heal_day()
		for town in TOWNS:
			market[town.id] = mini(60, int(market[town.id]) + 3)
		if day % 3 == 0:
			for town in TOWNS:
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
		note("Отряд прибыл: " + target.name)
	return true

func is_town() -> bool:
	return entry(location).has("grain")

func recruit() -> bool:
	if pending != "" or not is_town() or troops >= PARTY.MAX_SIZE:
		return false
	var town := entry(location)
	var stock: int = int(recruit_stock.get(location, 0))
	if stock <= 0 or gold < town.recruit:
		return false
	gold -= int(town.recruit)
	party.add()
	recruit_stock[location] = stock - 1
	note("В отряд принят ополченец.")
	return true

func price_at(id: String) -> int:
	var town := entry(id)
	if not town.has("grain"): return 0
	return maxi(2, int(town.grain) + roundi((30 - int(market[id])) / 10.0))

func trade(buy: bool) -> bool:
	if pending != "" or not is_town(): return false
	var price := price_at(location)
	var stock: int = market[location]
	if buy:
		if stock < 5 or gold < price * 5: return false
		gold -= price * 5
		grain += 5
		market[location] -= 5
	else:
		if grain < 5 or stock > 55: return false
		grain -= 5
		gold += maxi(1, price - 2) * 5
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
	if pending != "" or not is_town() or not GEAR.has(id) or gear.has(id): return false
	if gold < int(GEAR[id].price): return false
	gold -= int(GEAR[id].price)
	gear[id] = true
	note("Снаряжение: " + GEAR[id].name)
	return true

func promote(role: String) -> bool:
	if pending != "" or not is_town() or gold < PARTY.TRAIN_PRICE: return false
	if not party.train(role): return false
	gold -= PARTY.TRAIN_PRICE
	note("Повышен боец: " + PARTY.ROLES[role].name)
	return true

func contract_for(town_id: String) -> Dictionary:
	for contract in CONTRACTS:
		if contract.town == town_id: return contract
	return {}

func take_contract(id: String) -> bool:
	var contract := contract_for(location)
	if pending != "" or contract.is_empty() or contract.id != id or contracts.has(id) or defeated.has(id): return false
	contracts[id] = "active"
	note("Принят договор: " + entry(id).name)
	return true

func claim_contract(id: String) -> bool:
	var contract := contract_for(location)
	if pending != "" or contract.is_empty() or contract.id != id or contracts.get(id) != "active" or not defeated.has(id): return false
	contracts[id] = "paid"
	gold += int(contract.reward)
	renown += 5
	note("Получена награда за договор.")
	return true

func rest() -> bool:
	if pending != "" or not is_town() or gold < 12:
		return false
	gold -= 12
	advance_days(1)
	hp = mini(100, hp + 45)
	note("Отряд отдохнул в поселении.")
	return true

func start_battle() -> Dictionary:
	var camp := entry(location)
	if not camp.has("strength") or defeated.has(location) or pending != "":
		return {}
	pending = location
	deployment = party.deploy()
	return {"id":pending, "allies":deployment.size(), "roster":deployment.duplicate(true), "enemies":int(camp.strength), "hp":hp,
		"hero_damage":36 + 2 * (level() - 1) + gear_bonus("damage"), "hero_armor":gear_bonus("armor")}

func finish_battle(id: String, won: bool, results: Array, health: int) -> bool:
	if pending == "" or pending != id or not party.apply_result(deployment,results,won):
		return false
	var camp := entry(id)
	pending = ""
	deployment = []
	hp = clampi(health, 1, 100)
	if won:
		defeated[id] = true
		gold += 35 + int(camp.strength) * 12
		grain += int(camp.strength) * 2
		renown += int(camp.strength) * 3
		hero_xp = mini(100000, hero_xp + int(camp.strength) * 12)
		note("Победа! Лагерь разгромлен, добыча получена.")
	else:
		gold = maxi(0, gold - 50)
		location = "vel"
		note("Поражение. Остатки отряда вернулись в Веллин.")
	return true

func save_to(path: String = SAVE_PATH) -> bool:
	if pending != "":
		return false
	var data := {"version":VERSION, "day":day,"gold":gold,"grain":grain,"troops":troops,"renown":renown,
		"hp":hp,"location":location,"defeated":defeated,"stock":recruit_stock,"log":logbook,
		"party":party.serialize(),"hero_xp":hero_xp,"gear":gear,"market":market,"contracts":contracts}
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
	if not raw is Dictionary or not [1.0,float(VERSION)].has(raw.get("version")):
		return false
	for key in ["day","gold","grain","troops","renown","hp"]:
		if not (raw.get(key) is float or raw.get(key) is int):
			return false
	if not raw.get("location") is String or entry(raw.location).is_empty():
		return false
	if not raw.get("defeated") is Dictionary or not raw.get("stock") is Dictionary or not raw.get("log") is Array:
		return false
	# Validate all new state into temporaries before replacing the current campaign.
	var restored_party = PARTY.new()
	var restored_gear := {}
	var restored_market := {}
	var restored_contracts := {}
	var restored_xp := 0
	if raw.version == VERSION:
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
		var supply: Variant = raw.market.get(town.id,30) if raw.version == VERSION else 30
		if not (supply is float or supply is int): return false
		restored_market[town.id] = clampi(int(supply),0,60)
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
	changed.emit()
	return true
