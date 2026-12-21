extends Node
## Device preferences are independent of campaign saves.
signal changed
const PATH := "user://crown_preferences.cfg"
const DEFAULTS := {"fps":60,"shadows":true,"music":50,"effects":75,"hints":true}
var values: Dictionary = DEFAULTS.duplicate()

func _ready() -> void:
	load_from()
	apply()

func valid(key: String, value: Variant) -> bool:
	match key:
		"fps": return value is int and value in [30,60]
		"shadows","hints": return value is bool
		"music","effects": return value is int and value in [0,25,50,75,100]
	return false

func apply() -> void:
	Engine.max_fps = int(values.fps)
	changed.emit()

func set_value(key: String, value: Variant, path: String = PATH) -> bool:
	if not valid(key,value): return false
	var previous: Variant = values[key]
	values[key] = value
	if not save_to(path):
		values[key] = previous
		return false
	apply()
	return true

func save_to(path: String = PATH) -> bool:
	var file := ConfigFile.new()
	for key in DEFAULTS:
		file.set_value("device",key,values[key])
	if file.save(path+".tmp")!=OK: return false
	return DirAccess.rename_absolute(path+".tmp",path)==OK

func load_from(path: String = PATH) -> bool:
	var file := ConfigFile.new()
	if file.load(path)!=OK: return false
	var next: Dictionary = DEFAULTS.duplicate()
	for key in DEFAULTS:
		var value: Variant = file.get_value("device",key,DEFAULTS[key])
		if not valid(key,value): return false
		next[key] = value
	values = next
	apply()
	return true
