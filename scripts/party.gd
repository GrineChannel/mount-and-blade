extends RefCounted
## Persistent individual soldiers. IDs link a battlefield outcome to its roster.
const ROLES = {
	"levy": {"name":"Ополченец", "hp":65, "damage":13, "armor":0, "reach":1.85, "speed":3.3, "wage":1},
	"swordsman": {"name":"Мечник", "hp":85, "damage":20, "armor":3, "reach":1.9, "speed":3.5, "wage":2},
	"spearman": {"name":"Копейщик", "hp":82, "damage":18, "armor":2, "reach":2.7, "speed":3.1, "wage":2},
	"archer": {"name":"Лучник", "hp":60, "damage":11, "armor":0, "reach":1.8, "speed":3.3, "wage":2}
}
const MAX_SIZE = 40
const TRAIN_XP = 20
const TRAIN_PRICE = 24
var members: Array[Dictionary] = []
var next_id: int = 1

func add(role: String = "levy") -> bool:
	if not ROLES.has(role) or members.size() >= MAX_SIZE:
		return false
	members.append({"id":next_id, "role":role, "xp":0, "wounds":0})
	next_id += 1
	return true

func clear() -> void:
	members.clear()
	next_id = 1

func desert() -> bool:
	if members.is_empty(): return false
	# Least experienced soldier leaves first.
	var index := 0
	for i in range(1, members.size()):
		if members[i].xp < members[index].xp:
			index = i
	members.remove_at(index)
	return true

func wage() -> int:
	var total := 0
	for m in members: total += int(ROLES[m.role].wage)
	return total

func ready_count() -> int:
	var total := 0
	for m in members:
		if m.wounds == 0: total += 1
	return total

func heal_day() -> void:
	for m in members: m.wounds = maxi(0, m.wounds - 1)

func deploy() -> Array[Dictionary]:
	var deployed: Array[Dictionary] = []
	for m in members:
		if m.wounds == 0:
			deployed.append({"id":m.id, "role":m.role})
	return deployed

func can_train() -> bool:
	for m in members:
		if m.role == "levy" and m.xp >= TRAIN_XP and m.wounds == 0: return true
	return false

func train(role: String) -> bool:
	if not ["swordsman","spearman","archer"].has(role): return false
	for m in members:
		if m.role == "levy" and m.xp >= TRAIN_XP and m.wounds == 0:
			m.role = role
			m.xp -= TRAIN_XP
			return true
	return false

func apply_result(deployed: Array[Dictionary], results: Array, won: bool) -> bool:
	# Validate the complete result before mutating; reserve wounded soldiers are untouched.
	var allowed := {}
	for m in deployed: allowed[m.id] = true
	var by_id := {}
	for result in results:
		if not result is Dictionary: return false
		var id: Variant = result.get("id")
		var health: Variant = result.get("hp")
		if not id is int or not health is int or not allowed.has(id) or by_id.has(id):
			return false
		if health < 0 or health > 100: return false
		by_id[id] = health
	if by_id.size() != allowed.size(): return false
	var kept: Array[Dictionary] = []
	for m in members:
		if not by_id.has(m.id):
			kept.append(m)
			continue
		var health: int = by_id[m.id]
		if health == 0 and not won: continue
		# Victorious parties recover fallen allies; some are incapacitated for several days.
		var max_hp: int = ROLES[m.role].hp
		m.wounds = 3 if health == 0 else (1 if health * 3 < max_hp else 0)
		m.xp = mini(100000, int(m.xp) + (20 if won else 5))
		kept.append(m)
	members = kept
	return true

func serialize() -> Dictionary:
	return {"members":members, "next_id":next_id}

func deserialize(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("members") is Array: return false
	if raw.members.size() > MAX_SIZE: return false
	var restored: Array[Dictionary] = []
	var seen := {}
	var maximum := 0
	for value in raw.members:
		if not value is Dictionary: return false
		for field in ["id","xp","wounds"]:
			if not (value.get(field) is int or value.get(field) is float): return false
			if not is_finite(float(value[field])) or float(value[field]) != floorf(float(value[field])): return false
		if not value.get("role") is String or not ROLES.has(value.role): return false
		if value.id < 1 or value.id >= 1000000000: return false
		var id := int(value.id)
		if seen.has(id): return false
		if value.xp < 0 or value.xp > 100000 or value.wounds < 0 or value.wounds > 3: return false
		seen[id] = true
		maximum = maxi(maximum,id)
		restored.append({"id":id,"role":value.role,"xp":int(value.xp),"wounds":int(value.wounds)})
	var raw_next: Variant = raw.get("next_id")
	if not (raw_next is float or raw_next is int): return false
	if not is_finite(float(raw_next)) or float(raw_next) != floorf(float(raw_next)) or raw_next <= maximum or raw_next >= 1000000000: return false
	members = restored
	next_id = int(raw_next)
	return true
