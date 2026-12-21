extends RefCounted
## Offline, deterministic daily simulation. No frame timers or random state to restore.
const ROADS = [["ard","holm"],["ard","vel"],["holm","thorn"],["vel","thorn"],["vel","mar"],["vel","reed"],["thorn","forge"],["reed","forge"],["mar","reed"]]
const MAX_GARRISON = 28
const MAX_ARMY = 26
const PEACE_COST = 100
var settlements: Dictionary = {}
var diplomacy: Dictionary = {}
var armies: Dictionary = {}
var caravans: Dictionary = {}
var standing: Dictionary = {}
var _towns: Dictionary = {}
var _factions: Array = []

func reset(towns: Array, factions: Dictionary) -> void:
	_towns.clear()
	_factions = factions.keys()
	settlements.clear()
	diplomacy.clear()
	armies.clear()
	caravans.clear()
	standing.clear()
	for town in towns:
		_towns[town.id] = town
		settlements[town.id] = {"owner":town.faction,"prosperity":55,"treasury":90,"garrison":18 if town.kind == "Крепость" else 12}
	for i in range(_factions.size()):
		var f: String = _factions[i]
		standing[f] = 0
		var home := home_of(f)
		armies[f] = {"at":home,"target":"","eta":0,"strength":20,"state":"idle"}
		caravans[f] = {"at":home,"target":"","eta":0,"cargo":0,"state":"idle"}
		for j in range(i+1,_factions.size()):
			var other: String = _factions[j]
			var war := f == "north" and other == "vale"
			diplomacy[pair(f,other)] = {"relation":-65 if war else 0,"war":war,"since":1 if war else 0,"truce":0}

func pair(a: String, b: String) -> String:
	return a + ":" + b if a < b else b + ":" + a

func at_war(a: String, b: String) -> bool:
	return a != b and bool(diplomacy.get(pair(a,b),{}).get("war",false))

func owner(id: String) -> String:
	return settlements.get(id,{}).get("owner","")

func home_of(faction: String) -> String:
	for id in settlements:
		if owner(id) == faction: return id
	return ""

func neighbors(id: String) -> Array[String]:
	var result: Array[String] = []
	for edge in ROADS:
		if edge[0] == id: result.append(edge[1])
		elif edge[1] == id: result.append(edge[0])
	return result

func distance_days(a: String, b: String) -> int:
	return maxi(1,ceili(_towns[a].point.distance_to(_towns[b].point) * 7.0))

func _name(id: String) -> String:
	return _towns[id].name

func _faction_name(id: String, factions: Dictionary) -> String:
	return factions[id].name

func adjust_standing(faction: String, amount: int) -> void:
	if standing.has(faction): standing[faction] = clampi(int(standing[faction])+amount,-100,100)

func enemies(faction: String) -> Array[String]:
	var result: Array[String] = []
	for other in _factions:
		if at_war(faction,other): result.append(other)
	return result

func can_declare_war(a: String, b: String, day: int) -> bool:
	if a == b or not diplomacy.has(pair(a,b)) or at_war(a,b) or home_of(a)=="" or home_of(b)=="": return false
	if day < int(diplomacy[pair(a,b)].truce): return false
	for edge in ROADS:
		if pair(owner(edge[0]),owner(edge[1])) == pair(a,b): return true
	return false

func declare_war(a: String, b: String, day: int) -> bool:
	if not can_declare_war(a,b,day): return false
	var treaty: Dictionary = diplomacy[pair(a,b)]
	treaty.war = true
	treaty.relation = -65
	treaty.since = day
	treaty.truce = 0
	return true

func player_conquer(target: String, faction: String, market: Dictionary) -> bool:
	if not _towns.has(target) or not at_war(faction,owner(target)): return false
	var town: Dictionary = settlements[target]
	var former: String = town.owner
	town.owner = faction
	town.garrison = 5
	town.prosperity = maxi(10,int(town.prosperity)-12)
	town.treasury = int(town.treasury)/2
	market[target] = maxi(0,int(market[target])-8)
	for f in _factions:
		var army: Dictionary = armies[f]
		if army.at == target and f == former:
			army.strength = maxi(0,int(army.strength)-4)
		if army.target == target and not at_war(f,faction): _idle(army)
	return true

func peace(a: String, b: String, day: int) -> bool:
	if not at_war(a,b): return false
	var treaty: Dictionary = diplomacy[pair(a,b)]
	treaty.war = false
	treaty.relation = -15
	treaty.since = 0
	treaty.truce = day + 12
	# Withdraw all offensives against the former enemy immediately.
	for f in [a,b]:
		var army: Dictionary = armies[f]
		if army.state in ["march","siege"] and owner(army.target) == (b if f == a else a):
			_idle(army)
	return true

func _idle(unit: Dictionary) -> void:
	unit.target = ""
	unit.eta = 0
	unit.state = "idle"

func _relations(day: int, factions: Dictionary, events: Array[String]) -> void:
	for i in range(_factions.size()):
		var a: String = _factions[i]
		for j in range(i+1,_factions.size()):
			var b: String = _factions[j]
			var rel: Dictionary = diplomacy[pair(a,b)]
			var active := home_of(a) != "" and home_of(b) != ""
			if rel.war:
				if not active or day-rel.since >= 16:
					peace(a,b,day)
					events.append("Мирный договор: %s и %s." % [_faction_name(a,factions),_faction_name(b,factions)])
				continue
			if not active or day < rel.truce: continue
			var border := false
			for edge in ROADS:
				if pair(owner(edge[0]),owner(edge[1])) == pair(a,b): border = true; break
			rel.relation = clampi(int(rel.relation) + (-3 if border else 1),-100,100)
			if rel.relation <= -60:
				rel.war = true
				rel.since = day
				rel.truce = 0
				events.append("Война: %s и %s." % [_faction_name(a,factions),_faction_name(b,factions)])

func tick(day: int, market: Dictionary, factions: Dictionary, fortifications: Dictionary = {}) -> Array[String]:
	var events: Array[String] = []
	_relations(day,factions,events)
	for id in _towns:
		var town: Dictionary = settlements[id]
		var besieged := threat_at(id) != ""
		# Local production, household demand and damage from a blockade affect the actual market.
		var base_price: int = _towns[id].grain
		var net: int = 3 if base_price <= 7 else (1 if base_price < 10 else -2)
		if town.prosperity >= 75: net -= 1
		if besieged: net = -4
		market[id] = clampi(int(market[id])+net,0,60)
		var well_fed: bool = int(market[id]) >= 15 and not besieged
		town.prosperity = clampi(int(town.prosperity)+(1 if well_fed else -2),10,100)
		town.treasury = mini(400,int(town.treasury)+maxi(1,int(town.prosperity)/15))
		if well_fed and day%3 == 0 and town.garrison < MAX_GARRISON and town.treasury>=6:
			town.garrison += 1
			town.treasury -= 6
	for f in _factions: _army_day(f,market,factions,events,fortifications)
	for f in _factions: _caravan_day(f,market,factions,events)
	return events

func _march(unit: Dictionary, target: String) -> void:
	unit.target = target
	unit.eta = distance_days(unit.at,target)
	unit.state = "march"

func _army_day(f: String, market: Dictionary, factions: Dictionary, events: Array[String], fortifications: Dictionary = {}) -> void:
	var army: Dictionary = armies[f]
	var home := home_of(f)
	if home == "":
		_idle(army)
		army.at = ""
		army.strength = 0
		return
	if army.state == "siege":
		var target: String = army.target
		if not at_war(f,owner(target)):
			_idle(army)
			return
		var town: Dictionary = settlements[target]
		var defense: int = int(town.garrison)+(4 if _towns[target].kind == "Крепость" else 0)+int(fortifications.get(target,0))*2
		var old_owner: String = town.owner
		if int(army.strength) > defense:
			army.strength = maxi(4,int(army.strength)-maxi(3,defense/2))
			town.owner = f
			town.garrison = maxi(5,int(army.strength)/2)
			town.prosperity = maxi(10,int(town.prosperity)-12)
			town.treasury = int(town.treasury)/2
			market[target] = maxi(0,int(market[target])-8)
			army.at = target
			events.append("%s захватил(а) %s у фракции %s." % [_faction_name(f,factions),_name(target),_faction_name(old_owner,factions)])
		else:
			town.garrison = maxi(2,int(town.garrison)-maxi(2,int(army.strength)/3))
			army.strength = maxi(0,int(army.strength)-maxi(5,defense/2))
			events.append("Гарнизон %s отбил наступление: %s." % [_name(target),_faction_name(f,factions)])
		_idle(army)
		return
	if army.state == "march":
		army.eta -= 1
		if army.eta > 0: return
		var dest: String = army.target
		if at_war(f,owner(dest)) and army.strength >= 8:
			army.state = "siege"
			events.append("Войско %s у стен %s." % [_faction_name(f,factions),_name(dest)])
		else:
			if owner(dest) == f: army.at = dest
			_idle(army)
		return
	if owner(army.at) != f:
		# An army whose base fell must regroup at the nearest surviving faction holding.
		army.at = home
		army.strength = maxi(0,int(army.strength)-4)
		return
	var base: Dictionary = settlements[army.at]
	if army.strength < MAX_ARMY and base.treasury>=8 and int(market[army.at])>=10:
		army.strength = mini(MAX_ARMY,int(army.strength)+2)
		base.treasury -= 8
		market[army.at] -= 1
	if army.strength < 14: return
	# Find the nearest enemy border along roads through friendly holdings (BFS).
	var queue: Array = [[army.at,""]]
	var seen := {army.at:true}
	while not queue.is_empty():
		var cursor: Array = queue.pop_front()
		for dest in neighbors(cursor[0]):
			var step: String = dest if cursor[1] == "" else cursor[1]
			if at_war(f,owner(dest)):
				_march(army,step)
				return
			if owner(dest) == f and not seen.has(dest):
				seen[dest] = true
				queue.append([dest,step])

func _caravan_day(f: String, market: Dictionary, factions: Dictionary, events: Array[String]) -> void:
	var cart: Dictionary = caravans[f]
	var home := home_of(f)
	if home == "":
		_idle(cart)
		cart.at = ""
		cart.cargo = 0
		return
	if cart.state == "march":
		cart.eta -= 1
		if cart.eta > 0: return
		var dest: String = cart.target
		if at_war(f,owner(dest)) or threat_at(dest) != "":
			events.append("Караван %s потерял груз у %s." % [_faction_name(f,factions),_name(dest)])
			cart.at = home
		else:
			var town: Dictionary = settlements[dest]
			var sold: int = mini(mini(int(cart.cargo),60-int(market[dest])),int(town.treasury)/2)
			market[dest] += sold
			town.treasury -= sold*2
			if sold > 0: town.prosperity = mini(100,int(town.prosperity)+2)
			settlements[home].treasury = mini(400,int(settlements[home].treasury)+sold*2)
			# Unsold freight is returned to the origin market, rather than silently multiplying it.
			market[cart.at] = mini(60,int(market[cart.at])+int(cart.cargo)-sold)
			cart.at = dest
		cart.cargo = 0
		_idle(cart)
		return
	if cart.at == "" or at_war(f,owner(cart.at)): cart.at = home
	if int(market[cart.at]) < 22 or threat_at(cart.at) != "": return
	var best := ""
	var best_value := -1
	for dest in neighbors(cart.at):
		if at_war(f,owner(dest)) or threat_at(dest) != "" or int(market[dest]) > 50: continue
		var value: int = (60-int(market[dest])) + int(_towns[dest].grain)*2
		if value > best_value: best_value = value; best = dest
	if best == "": return
	cart.cargo = 6
	market[cart.at] -= 6
	_march(cart,best)

func threat_at(town: String) -> String:
	for f in _factions:
		var army: Dictionary = armies[f]
		if army.state == "siege" and army.target == town and at_war(f,owner(town)): return f
	return ""

func repel(f: String, town: String) -> bool:
	if not armies.has(f) or armies[f].state != "siege" or armies[f].target != town or not at_war(f,owner(town)): return false
	armies[f].strength = 0
	_idle(armies[f])
	adjust_standing(owner(town),12)
	adjust_standing(f,-15)
	return true

func serialize() -> Dictionary:
	return {"settlements":settlements,"diplomacy":diplomacy,"armies":armies,"caravans":caravans,"standing":standing}

func _integer(value: Variant, lower: int, upper: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)) and value>=lower and value<=upper

func deserialize(raw: Variant, day: int) -> bool:
	# Called on a fresh instance initialized with the immutable map. Validate before assignment.
	if not raw is Dictionary: return false
	for key in ["settlements","diplomacy","armies","caravans","standing"]:
		if not raw.get(key) is Dictionary or raw[key].size() != serialize()[key].size(): return false
	for id in settlements:
		var t: Variant = raw.settlements.get(id)
		if not t is Dictionary or not _factions.has(t.get("owner")): return false
		if not _integer(t.get("prosperity"),10,100) or not _integer(t.get("treasury"),0,400) or not _integer(t.get("garrison"),2,MAX_GARRISON): return false
	for id in diplomacy:
		var d: Variant = raw.diplomacy.get(id)
		if not d is Dictionary or not d.get("war") is bool or not _integer(d.get("relation"),-100,100): return false
		if not _integer(d.get("since"),0,day) or not _integer(d.get("truce"),0,day+12): return false
		if (d.since > 0) != d.war or (d.war and d.truce != 0): return false
	for f in _factions:
		if not _integer(raw.standing.get(f),-100,100): return false
		for key in ["armies","caravans"]:
			var unit: Variant = raw[key].get(f)
			if not unit is Dictionary or not unit.get("state") in (["idle","march","siege"] if key == "armies" else ["idle","march"]): return false
			if not unit.get("at") is String or not unit.get("target") is String or not _integer(unit.get("eta"),0,6): return false
			if unit.at != "" and not _towns.has(unit.at): return false
			if key == "armies" and not _integer(unit.get("strength"),0,MAX_ARMY): return false
			if key == "caravans" and not _integer(unit.get("cargo"),0,6): return false
			if unit.state == "idle":
				if unit.target != "" or unit.eta != 0 or (key == "caravans" and unit.cargo != 0): return false
			else:
				if not neighbors(unit.at).has(unit.target): return false
				if unit.state == "march" and (unit.eta <= 0 or unit.eta > distance_days(unit.at,unit.target)): return false
				if unit.state == "siege" and (unit.eta != 0 or unit.strength < 8): return false
				if key == "caravans" and unit.cargo != 6: return false
	# Keep canonical iteration order from reset even if JSON object keys arrive in another order.
	for key in ["settlements","diplomacy","armies","caravans","standing"]:
		var target: Dictionary = serialize()[key]
		for id in target:
			if target[id] is Dictionary:
				# JSON decodes numbers as floats; normalize to the model's integer types.
				for field in target[id]:
					target[id][field] = int(raw[key][id][field]) if target[id][field] is int else raw[key][id][field]
			else:
				target[id] = int(raw[key][id])
	return true
