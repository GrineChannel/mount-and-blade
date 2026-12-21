extends RefCounted
## Feudal title belongs to a faction; a clan's fiefs are stewardship rights, not a second map owner.
const NAME = "Дом Пепельного Знака"
const LORDS = {"north":"Ингар Седой","vale":"Леди Эльвена","coast":"Маркел Волнорез","free":"Радан из Форграна"}
const SERVICE_RENOWN = 20
const VASSAL_RENOWN = 50
const VASSAL_INFLUENCE = 10
const LAND_INFLUENCE = 25
const COUNCIL_INFLUENCE = 20
const MAX_INFLUENCE = 100
var faction: String = ""
var rank: String = "free"
var influence: int = 0
var fiefs: Dictionary = {}

func reset() -> void:
	faction = ""
	rank = "free"
	influence = 0
	fiefs.clear()

func earn(amount: int) -> void:
	if rank != "free": influence = clampi(influence+amount,0,MAX_INFLUENCE)

func title() -> String:
	return {"free":"Вольный клан","mercenary":"Наёмный капитан","vassal":"Вассал"}[rank]

func grant(id: String) -> void:
	if not fiefs.has(id): fiefs[id] = {"works":0,"income":0}

func fortifications() -> Dictionary:
	var result := {}
	for id in fiefs: result[id] = int(fiefs[id].works)
	return result

func reconcile(realm: RefCounted) -> Array[String]:
	var lost: Array[String] = []
	for id in fiefs.keys():
		if realm.owner(id) != faction:
			fiefs.erase(id)
			lost.append(id)
	return lost

func day_income(realm: RefCounted, day: int) -> int:
	# Titles only collect from real settlement treasury, not newly minted currency.
	var stipend := 0
	if rank == "mercenary":
		var home: String = realm.home_of(faction)
		if home != "":
			var treasury: Dictionary = realm.settlements[home]
			stipend = mini(4,int(treasury.treasury))
			treasury.treasury -= stipend
	for id in fiefs:
		var city: Dictionary = realm.settlements[id]
		var estate: Dictionary = fiefs[id]
		if realm.threat_at(id) != "": continue
		var amount := mini(200-int(estate.income),mini(int(city.treasury),2+int(city.prosperity)/25+int(estate.works)))
		estate.income += amount
		city.treasury -= amount
		if day%3==0: city.prosperity = mini(100,int(city.prosperity)+int(estate.works))
	return stipend

func serialize() -> Dictionary:
	return {"rank":rank,"faction":faction,"influence":influence,"fiefs":fiefs}

func _integer(value: Variant, lower: int, upper: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)) and value>=lower and value<=upper

func deserialize(raw: Variant, realm: RefCounted) -> bool:
	if not raw is Dictionary or not raw.get("rank") in ["free","mercenary","vassal"]: return false
	if not raw.get("faction") is String or not _integer(raw.get("influence"),0,MAX_INFLUENCE) or not raw.get("fiefs") is Dictionary: return false
	if raw.rank == "free":
		if raw.faction != "" or raw.influence != 0: return false
	elif not LORDS.has(raw.faction) or realm.home_of(raw.faction)=="": return false
	if raw.rank != "vassal" and not raw.fiefs.is_empty(): return false
	var lands := {}
	for id in raw.fiefs:
		var estate: Variant = raw.fiefs[id]
		if not id is String or not realm.settlements.has(id) or realm.owner(id) != raw.faction or not estate is Dictionary: return false
		if not _integer(estate.get("works"),0,3) or not _integer(estate.get("income"),0,200): return false
		lands[id] = {"works":int(estate.works),"income":int(estate.income)}
	faction = raw.faction
	rank = raw.rank
	influence = int(raw.influence)
	fiefs = lands
	return true
