extends Control
signal selected(id: String)
var focused: String = "vel"
var font: Font
var rng := RandomNumberGenerator.new()
var hills: Array[Vector3] = []
var trees: Array[Vector2] = []
var markers: Dictionary = {}
const REALM = preload("res://scripts/realm.gd")

func _ready() -> void:
	font = ThemeDB.fallback_font
	rng.seed = 168239
	for i in range(75):
		hills.append(Vector3(rng.randf_range(0.06,0.94),rng.randf_range(0.05,0.90),rng.randf_range(8,27)))
	for i in range(120):
		trees.append(Vector2(rng.randf_range(0.08,0.91),rng.randf_range(0.16,0.92)))
	Campaign.changed.connect(queue_redraw)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _p(point: Vector2) -> Vector2:
	return point * size

func _poly(points: Array, color: Color) -> void:
	var result := PackedVector2Array()
	for p in points:
		result.append(_p(p))
	draw_colored_polygon(result,color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#1c3b43"))
	_poly([Vector2(0,0),Vector2(.94,0),Vector2(.91,.18),Vector2(.96,.43),Vector2(.87,.64),Vector2(.96,.89),Vector2(.74,1),Vector2(.16,1),Vector2(.12,.85),Vector2(.04,.77),Vector2(.11,.54),Vector2(0,.35)],Color("#586348"))
	_poly([Vector2(.09,0),Vector2(.92,0),Vector2(.86,.27),Vector2(.68,.30),Vector2(.50,.29),Vector2(.34,.38),Vector2(.14,.28)],Color("#596a69"))
	_poly([Vector2(.11,.42),Vector2(.34,.37),Vector2(.55,.28),Vector2(.68,.30),Vector2(.78,.45),Vector2(.67,.61),Vector2(.34,.62),Vector2(.11,.64)],Color("#82805a"))
	_poly([Vector2(.68,.39),Vector2(.91,.33),Vector2(.87,.65),Vector2(.95,.88),Vector2(.72,.93),Vector2(.61,.71)],Color("#77715d"))
	_poly([Vector2(.12,.66),Vector2(.35,.61),Vector2(.62,.67),Vector2(.70,.94),Vector2(.28,1),Vector2(.12,.85)],Color("#4f7666"))
	for i in range(1,8):
		var y := size.y * float(i) / 8.0
		draw_line(Vector2(0,y),Vector2(size.x,y),Color(1,1,1,.05))
	for i in range(1,10):
		var x := size.x * float(i) / 10.0
		draw_line(Vector2(x,0),Vector2(x,size.y),Color(1,1,1,.05))
	for h in hills:
		if h.y > .31 and h.x < .76:
			continue
		var p := _p(Vector2(h.x,h.y))
		draw_colored_polygon(PackedVector2Array([p+Vector2(-h.z,h.z*.6),p+Vector2(0,-h.z),p+Vector2(h.z,h.z*.6)]),Color("#414e50"))
		draw_colored_polygon(PackedVector2Array([p+Vector2(0,-h.z),p+Vector2(-h.z*.36,-h.z*.42),p+Vector2(h.z*.35,-h.z*.42)]),Color("#a9b5b2"))
	for t in trees:
		if t.y < .28 or (t.x > .43 and t.x < .60):
			continue
		var p := _p(t)
		draw_colored_polygon(PackedVector2Array([p+Vector2(-5,5),p+Vector2(0,-8),p+Vector2(5,5)]),Color("#344f42"))
	var river := PackedVector2Array([_p(Vector2(.57,.05)),_p(Vector2(.59,.22)),_p(Vector2(.55,.39)),_p(Vector2(.58,.51)),_p(Vector2(.48,.63)),_p(Vector2(.42,.77)),_p(Vector2(.32,.98))])
	draw_polyline(river,Color("#345c66"),8.0,true)
	draw_polyline(river,Color("#7fa6a1"),2.0,true)
	for road in REALM.ROADS:
		draw_line(_p(Campaign.entry(road[0]).point),_p(Campaign.entry(road[1]).point),Color("#c1ab79"),2.0,true)
	markers.clear()
	for town in Campaign.TOWNS:
		var pos := _p(town.point)
		var c := Color(Campaign.FACTIONS[Campaign.town_owner(town.id)].color)
		if Campaign.realm.threat_at(town.id) != "":
			draw_arc(pos,25,0,TAU,32,Color("#ef8971"),3.0,true)
		if Campaign.owns_land(town.id):
			draw_arc(pos,21,0,TAU,32,Color("#f8dda0"),3.0,true)
		markers[town.id] = pos
		_marker(pos,town.name,c,false,town.id)
	for camp in Campaign.CAMPS:
		var pos := _p(camp.point)
		markers[camp.id] = pos
		_marker(pos,"Разгромлен" if Campaign.defeated.has(camp.id) else "Лагерь",Color("#cf765c") if not Campaign.defeated.has(camp.id) else Color("#666c61"),true,camp.id)
	# Unit locations interpolate along the same road network used by the daily simulation.
	var index := 0
	for faction in Campaign.FACTIONS:
		var c := Color(Campaign.FACTIONS[faction].color).lightened(.18)
		_draw_unit(Campaign.realm.armies[faction],c,true,index)
		_draw_unit(Campaign.realm.caravans[faction],c,false,index)
		index += 1
	var current := _p(Campaign.point())
	draw_arc(current,29,0,TAU,32,Color("#f8dda0"),3.0,true)
	draw_string(font,current+Vector2(-11,-39),"ВЫ",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("#fff2c2"))
	draw_string(font,Vector2(18,30),"ЭЙРВАЛЬД  /  КАРТА ВЛАДЕНИЙ",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("#e4d8b2"))

func _draw_unit(unit: Dictionary, c: Color, army: bool, index: int) -> void:
	if unit.at == "" or (army and unit.strength <= 0): return
	var pos := _p(Campaign.entry(unit.at).point)
	if unit.state == "march":
		var target := _p(Campaign.entry(unit.target).point)
		var duration: int = Campaign.realm.distance_days(unit.at,unit.target)
		pos = pos.lerp(target,1.0-float(unit.eta)/float(duration))
	elif unit.state == "siege":
		pos = _p(Campaign.entry(unit.target).point)
	# Offset markers so both the settlement and its visitors remain touch-selectable.
	pos += Vector2(-32 + index*20,-21 if army else -39)
	if army:
		draw_colored_polygon(PackedVector2Array([pos+Vector2(0,-8),pos+Vector2(9,0),pos+Vector2(0,8),pos+Vector2(-9,0)]),c)
		draw_arc(pos,10,0,TAU,12,Color("#282b29"),1.5,true)
	else:
		draw_rect(Rect2(pos-Vector2(6,6),Vector2(12,12)),c)
		draw_rect(Rect2(pos-Vector2(6,6),Vector2(12,12)),Color("#282b29"),false,1.5)
func _marker(pos: Vector2, title: String, c: Color, camp: bool, id: String) -> void:
	if focused == id:
		draw_circle(pos,24,Color(1,1,1,.2))
	draw_circle(pos,17,Color("#172327"))
	draw_circle(pos,14,c)
	if camp:
		draw_colored_polygon(PackedVector2Array([pos+Vector2(-8,7),pos+Vector2(0,-9),pos+Vector2(8,7)]),Color("#242a27"))
	else:
		# Distinct original silhouettes identify settlement types on the map.
		var ink:=Color("#273331")
		match Campaign.entry(id).kind:
			"Крепость":
				draw_rect(Rect2(pos+Vector2(-9,-4),Vector2(18,13)),ink)
				for dx in [-7,0,7]: draw_rect(Rect2(pos+Vector2(dx-2,-9),Vector2(4,5)),ink)
			"Порт":
				draw_line(pos+Vector2(0,-10),pos+Vector2(0,5),ink,2.0,true)
				draw_colored_polygon(PackedVector2Array([pos+Vector2(-1,-9),pos+Vector2(-9,2),pos+Vector2(-1,2)]),ink)
				draw_colored_polygon(PackedVector2Array([pos+Vector2(-11,5),pos+Vector2(10,5),pos+Vector2(5,10),pos+Vector2(-6,10)]),ink)
			"Город":
				for dx in [-6,6]:
					draw_rect(Rect2(pos+Vector2(dx-3,-1),Vector2(6,10)),ink)
					draw_colored_polygon(PackedVector2Array([pos+Vector2(dx-5,-1),pos+Vector2(dx,-9),pos+Vector2(dx+5,-1)]),ink)
			_:
				draw_rect(Rect2(pos+Vector2(-7,-1),Vector2(14,10)),ink)
				draw_colored_polygon(PackedVector2Array([pos+Vector2(-10,-1),pos+Vector2(0,-10),pos+Vector2(10,-1)]),ink)
	var width := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	draw_rect(Rect2(pos+Vector2(-width*.5-5,20),Vector2(width+10,22)),Color(0.06,0.09,0.1,.88))
	draw_string(font,pos+Vector2(-width*.5,36),title,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("#f2e8d2"))

func _gui_input(event: InputEvent) -> void:
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	else:
		return
	var best: String = ""
	var dist: float = 43.0
	for id in markers:
		var d: float = pos.distance_to(markers[id])
		if d < dist:
			dist = d
			best = id
	if not best.is_empty():
		focused = best
		queue_redraw()
		selected.emit(best)
