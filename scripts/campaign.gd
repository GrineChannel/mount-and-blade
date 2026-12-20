extends Node
## Sole authority for campaign state. Simulation advances only on travel/rest.
signal changed
const SAVE_PATH = "user://crown_campaign.json"
const VERSION = 1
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
const CAMPS = [
	{"id":"camp_a", "name":"Разбойники Тихого Леса", "point":Vector2(0.34,0.36), "strength":7},
	{"id":"camp_b", "name":"Пепельные вольники", "point":Vector2(0.72,0.23), "strength":12},
	{"id":"camp_c", "name":"Налётчики Старого тракта", "point":Vector2(0.66,0.58), "strength":18}
]
var day: int = 1
var gold: int = 260
var grain: int = 36
var troops: int = 5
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
	troops = 5
	renown = 0
	hp = 100
	location = "vel"
	defeated = {}
	recruit_stock = {}
	for town in TOWNS:
		recruit_stock[town.id] = 5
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
	for i in range(count):
		day += 1
		var required: int = maxi(1, ceili((troops + 1) / 4.0))
		if grain < required:
			troops = maxi(0, troops - 1)
			hp = maxi(20, hp - 5)
			note("Не хватает провианта. Отряд ослаблен.")
		grain = maxi(0, grain - required)
		if gold >= troops:
			gold -= troops
		elif troops > 0:
			troops -= 1
			note("Один боец покинул отряд без жалования.")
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
	if not is_town() or troops >= 40:
		return false
	var town := entry(location)
	var stock: int = int(recruit_stock.get(location, 0))
	if stock <= 0 or gold < town.recruit:
		return false
	gold -= int(town.recruit)
	troops += 1
	recruit_stock[location] = stock - 1
	note("В отряд принят ополченец.")
	return true

func trade(buy: bool) -> bool:
	if not is_town():
		return false
	var price: int = entry(location).grain
	if buy:
		if gold < price * 5:
			return false
		gold -= price * 5
		grain += 5
	else:
		if grain < 5:
			return false
		grain -= 5
		gold += maxi(1, price - 2) * 5
	changed.emit()
	return true

func rest() -> bool:
	if not is_town() or gold < 12:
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
	return {"id":pending, "allies":troops, "enemies":int(camp.strength), "hp":hp}

func finish_battle(id: String, won: bool, survivors: int, health: int) -> bool:
	if pending == "" or pending != id:
		return false
	var camp := entry(id)
	pending = ""
	troops = clampi(survivors, 0, troops)
	hp = clampi(health, 1, 100)
	if won:
		defeated[id] = true
		gold += 35 + int(camp.strength) * 12
		grain += int(camp.strength) * 2
		renown += int(camp.strength) * 3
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
		"hp":hp,"location":location,"defeated":defeated,"stock":recruit_stock,"log":logbook}
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

func load_from(path: String = SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return false
	var raw: Variant = parser.data
	if not raw is Dictionary or raw.get("version") != VERSION:
		return false
	for key in ["day","gold","grain","troops","renown","hp"]:
		if not (raw.get(key) is float or raw.get(key) is int):
			return false
	if not raw.get("location") is String or entry(raw.location).is_empty():
		return false
	if not raw.get("defeated") is Dictionary or not raw.get("stock") is Dictionary or not raw.get("log") is Array:
		return false
	day = maxi(1, int(raw.day))
	gold = maxi(0, int(raw.gold))
	grain = maxi(0, int(raw.grain))
	troops = clampi(int(raw.troops), 0, 40)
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
