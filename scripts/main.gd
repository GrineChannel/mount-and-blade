extends Control
const WORLD_MAP = preload("res://scripts/world_map.gd")
const BATTLE = preload("res://scripts/battle.gd")
const PARTY = preload("res://scripts/party.gd")
var screen: Control
var status: Label
var heading: Label
var details: Label
var actions: VBoxContainer
var journal: Label
var selected_id: String
var page: String = "town"
var map: Control
var battle: Node3D
var message: String = ""
var autosave_path: String = Campaign.SAVE_PATH

func _ready() -> void:
	theme = _theme()
	Campaign.changed.connect(refresh)
	show_menu()

func _theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	for kind in ["normal","hover","pressed","disabled"]:
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color("#283c42") if kind == "normal" else Color("#3d5357")
		if kind == "pressed":
			panel.bg_color = Color("#73623d")
		elif kind == "disabled":
			panel.bg_color = Color("#202b2c")
		panel.border_color = Color("#796b4d") if kind != "disabled" else Color("#394343")
		panel.set_border_width_all(1)
		panel.set_corner_radius_all(7)
		panel.content_margin_left = 14
		panel.content_margin_right = 14
		panel.content_margin_top = 9
		panel.content_margin_bottom = 9
		t.set_stylebox(kind,"Button",panel)
	t.set_color("font_color","Button",Color("#f2e8cd"))
	t.set_color("font_disabled_color","Button",Color("#82908d"))
	t.set_color("font_color","Label",Color("#f1e8d5"))
	return t

func _screen() -> void:
	status = null
	heading = null
	details = null
	actions = null
	journal = null
	if is_instance_valid(screen):
		remove_child(screen)
		screen.queue_free()
	screen = Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#131f25")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _label(parent: Node, value: String, size: int = 20) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size",size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(parent: Node, value: String, callback: Callable, disabled: bool = false) -> Button:
	var btn := Button.new()
	btn.text = value
	btn.custom_minimum_size = Vector2(0,44)
	btn.disabled = disabled
	parent.add_child(btn)
	btn.pressed.connect(callback)
	return btn

func show_menu() -> void:
	_screen()
	var center := CenterContainer.new()
	screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 480
	column.add_theme_constant_override("separation",14)
	center.add_child(column)
	var brand := _label(column,"PROJECT ZERO",21)
	brand.modulate = Color("#c1ad77")
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(column,"ПЕПЕЛЬНАЯ КОРОНА",46).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(column,"Средневековая RPG-стратегия  •  Эйрвальд",20).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(column,"Новая кампания",func(): Campaign.reset(); show_campaign())
	_button(column,"Продолжить",func():
		if Campaign.load_from(): show_campaign()
		else: message = "Сохранение недоступно."; show_menu(), not FileAccess.file_exists(Campaign.SAVE_PATH))
	_label(column,message,18).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(column,"Версия 0.2.0  /  разработка",16).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func show_campaign() -> void:
	_screen()
	selected_id = Campaign.location
	page = "town"
	var frame := MarginContainer.new()
	screen.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top","bottom","left","right"]:
		frame.add_theme_constant_override("margin_"+side,14)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation",10)
	frame.add_child(layout)
	var top := HBoxContainer.new()
	layout.add_child(top)
	status = _label(top,"",22)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(top,"Сохранить",func(): message="Кампания сохранена." if Campaign.save_to() else "Ошибка сохранения."; refresh())
	_button(top,"Меню",show_menu)
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",12)
	layout.add_child(content)
	map = WORLD_MAP.new()
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map.focused = selected_id
	content.add_child(map)
	map.selected.connect(func(id: String): selected_id=id; page="town"; refresh())
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x = 380
	content.add_child(sidebar)
	var tabs := HBoxContainer.new()
	sidebar.add_child(tabs)
	for pair in [["town","Место"],["party","Отряд"],["tasks","Задания"]]:
		var key: String = pair[0]
		var tab := _button(tabs,pair[1],func(): page=key; refresh())
		tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(scroll)
	var panel := VBoxContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel.add_theme_constant_override("separation",9)
	scroll.add_child(panel)
	heading = _label(panel,"",27)
	details = _label(panel,"",19)
	actions = VBoxContainer.new()
	actions.add_theme_constant_override("separation",7)
	panel.add_child(actions)
	_label(panel,"ЖУРНАЛ ОТРЯДА",17).modulate = Color("#cebb87")
	journal = _label(panel,"",17)
	journal.custom_minimum_size.y = 95
	_label(layout,"Коснитесь поселения или лагеря, чтобы выбрать маршрут.",17).modulate=Color("#b0b9b3")
	refresh()

func refresh() -> void:
	if not is_instance_valid(status):
		return
	status.text = "День %d  ·  Золото %d  ·  Еда %d  ·  Отряд %d/%d  ·  Слава %d" % [Campaign.day,Campaign.gold,Campaign.grain,Campaign.party.ready_count(),Campaign.troops,Campaign.renown]
	var item: Dictionary = Campaign.entry(selected_id)
	if item.is_empty():
		return
	for node in actions.get_children():
		actions.remove_child(node)
		node.queue_free()
	journal.text = (message+"\n" if message != "" else "") + "\n".join(Campaign.logbook.slice(0,3))
	if is_instance_valid(map):
		map.queue_redraw()
	if page == "party":
		_party_page()
		return
	if page == "tasks":
		_tasks_page()
		return
	heading.text = item.name
	var current: bool = selected_id == Campaign.location
	if item.has("grain"):
		details.text = "%s · %s\nПровиант: %d / ед. · Запас %d\nРекруты: %d · Здоровье: %d" % [item.kind,Campaign.FACTIONS[item.faction].name,Campaign.price_at(selected_id),Campaign.market[selected_id],Campaign.recruit_stock.get(selected_id,0),Campaign.hp]
	else:
		details.text = "Лагерь противника · %d бойцов\n%s" % [item.strength,"Разгромлен" if Campaign.defeated.has(item.id) else "Отряд готов к столкновению"]
	if not current:
		_button(actions,"Отправиться • %d дн." % maxi(1,ceili(Campaign.point().distance_to(item.point)*7)),func(): Campaign.travel(selected_id))
	elif item.has("grain"):
		_button(actions,"Нанять бойца   −%d" % item.recruit,func(): Campaign.recruit(),Campaign.gold < item.recruit or Campaign.troops >= 40 or int(Campaign.recruit_stock.get(selected_id,0)) <= 0)
		var price: int = Campaign.price_at(selected_id)
		_button(actions,"Купить 5 провианта   −%d" % (price*5),func(): Campaign.trade(true),Campaign.gold < price*5 or Campaign.market[selected_id]<5)
		_button(actions,"Продать 5 провианта   +%d" % (maxi(1,price-2)*5),func(): Campaign.trade(false),Campaign.grain<5 or Campaign.market[selected_id]>55)
		_button(actions,"Отдохнуть   −12",func(): Campaign.rest(),Campaign.gold<12)
	else:
		_button(actions,"Вступить в бой",start_battle,Campaign.defeated.has(item.id))

func _party_page() -> void:
	heading.text = "Ваш отряд"
	details.text = "Уровень %d · Опыт %d · Здоровье %d\nГотовы %d из %d · Жалование %d/день" % [
		Campaign.level(),Campaign.hero_xp,Campaign.hp,Campaign.party.ready_count(),Campaign.troops,Campaign.party.wage()]
	for role in PARTY.ROLES:
		var total := 0
		var wounded := 0
		for member in Campaign.party.members:
			if member.role == role:
				total+=1
				if member.wounds>0: wounded+=1
		_label(actions,"%s: %d (ранены: %d)" % [PARTY.ROLES[role].name,total,wounded],18)
	var training: bool = Campaign.is_town() and Campaign.party.can_train() and Campaign.gold>=PARTY.TRAIN_PRICE
	_button(actions,"Обучить мечника  −%d" % PARTY.TRAIN_PRICE,func(): Campaign.promote("swordsman"),not training)
	_button(actions,"Обучить копейщика  −%d" % PARTY.TRAIN_PRICE,func(): Campaign.promote("spearman"),not training)
	_label(actions,"Для повышения: 20 опыта и обучение в поселении.",16)
	for id in Campaign.GEAR:
		var key: String = id
		var item: Dictionary = Campaign.GEAR[id]
		var bought: bool = Campaign.gear.has(key)
		var description := "%s  ·  %s" % [item.name, "урон +" + str(item.damage) if item.damage>0 else "броня +" + str(item.armor)]
		_button(actions,description+(" · надето" if bought else "  −%d" % item.price),func(): Campaign.buy_gear(key),bought or not Campaign.is_town() or Campaign.gold<item.price)

func _tasks_page() -> void:
	heading.text = "Договоры"
	details.text = "Возьмите договор в поселении, победите противника и вернитесь за наградой."
	for contract in Campaign.CONTRACTS:
		var id: String = contract.id
		var state: String = Campaign.contracts.get(id,"new")
		var title: String = Campaign.entry(id).name
		var town: String = Campaign.entry(contract.town).name
		_label(actions,"%s\n%s · Награда %d" % [title,town,contract.reward],18)
		var here: bool = Campaign.location == contract.town
		if state=="paid":
			_label(actions,"Награда получена",16)
		elif state=="active":
			var completed: bool = Campaign.defeated.has(id)
			_button(actions,"Получить награду" if completed else "Договор принят",func(): Campaign.claim_contract(id),not (completed and here))
		else:
			if Campaign.defeated.has(id): _label(actions,"Лагерь уже разгромлен",16)
			else: _button(actions,"Принять договор",func(): Campaign.take_contract(id),not here)

func start_battle() -> void:
	var info: Dictionary = Campaign.start_battle()
	if info.is_empty():
		return
	_screen()
	# Canvas controls must not obscure the 3D viewport.
	screen.hide()
	battle = BATTLE.new()
	battle.setup(info)
	battle.finished.connect(_battle_result)
	add_child(battle)

func _battle_result(id: String, won: bool, results: Array, health: int) -> void:
	if not Campaign.finish_battle(id,won,results,health):
		return
	battle.queue_free()
	message = "Победа в сражении!" if won else "Отряд потерпел поражение."
	show_campaign()
	if not Campaign.save_to(autosave_path):
		message = "Результат не удалось сохранить."
	refresh()
