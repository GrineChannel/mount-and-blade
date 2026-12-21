extends Control
const WORLD_MAP = preload("res://scripts/world_map.gd")
const BATTLE = preload("res://scripts/battle.gd")
const SIEGE = preload("res://siege.tscn")
const PARTY = preload("res://scripts/party.gd")
var screen: Control
var status: Label
var heading: Label
var details: Label
var actions: VBoxContainer
var journal: Label
var tip: Label
var selected_id: String
var page: String = "town"
var map: Control
var battle: Node3D
var message: String = ""
var autosave_path: String = Campaign.SAVE_PATH
var back_action: Callable

func _ready() -> void:
	theme = _theme()
	get_tree().quit_on_go_back=false
	Campaign.changed.connect(refresh)
	Campaign.checkpoint.connect(_on_checkpoint)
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
	back_action=Callable()
	status = null
	heading = null
	details = null
	actions = null
	journal = null
	tip = null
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
	Soundscape.set_battle(false)
	_screen()
	back_action=_exit_request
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
	var primary: Dictionary=Campaign.save_summary(autosave_path)
	var backup: Dictionary=Campaign.save_summary(autosave_path+".bak")
	_button(column,"Новая кампания",_new_campaign_request)
	_button(column,"Продолжить" if primary.is_empty() else "Продолжить · день %d" % primary.day,func():
		if Campaign.load_from(autosave_path):
			message=""
			show_campaign()
		else: message="Сохранение недоступно."; show_menu(),primary.is_empty())
	if not backup.is_empty():
		_button(column,"Резервная копия · день %d" % backup.day,_backup_request)
	if primary.is_empty() and FileAccess.file_exists(autosave_path):
		_label(column,"Основное сохранение повреждено или не поддерживается.",17).modulate=Color("#e4a77d")
	_button(column,"Настройки",func(): show_settings(show_menu))
	_label(column,message,18).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(column,"Версия 1.0.0-rc.1  /  тестовая сборка",16).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _confirm_screen(title: String, description: String, action: String, callback: Callable) -> void:
	_screen()
	back_action=show_menu
	var center:=CenterContainer.new()
	screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column:=VBoxContainer.new()
	column.custom_minimum_size.x=530
	column.add_theme_constant_override("separation",14)
	center.add_child(column)
	_label(column,title,30)
	_label(column,description,20)
	_button(column,action,callback)
	_button(column,"Отмена",show_menu)

func _exit_request() -> void:
	_confirm_screen("Выйти из игры?","Сохранённая кампания останется на устройстве.","Выйти",func(): get_tree().quit())

func _new_campaign_request() -> void:
	if FileAccess.file_exists(autosave_path) or FileAccess.file_exists(autosave_path+".bak"):
		_confirm_screen("Начать заново?","Текущая кампания будет заменена. Последнее исправное сохранение останется резервной копией до следующего сохранения.","Начать новую кампанию",_begin_campaign)
	else:
		_begin_campaign()

func _begin_campaign() -> void:
	Campaign.reset()
	message="" if Campaign.save_to(autosave_path) else "Новую кампанию пока не удалось сохранить."
	show_campaign()

func _backup_request() -> void:
	var backup: Dictionary=Campaign.save_summary(autosave_path+".bak")
	if backup.is_empty():
		message="Резервная копия недоступна."
		show_menu()
		return
	_confirm_screen("Восстановить резерв?", "День %d · %s · золото %d.\nДействия после этой записи будут отменены." % [backup.day,Campaign.entry(backup.location).name,backup.gold],"Восстановить",_restore_backup)

func _restore_backup() -> void:
	if not Campaign.recover_backup(autosave_path):
		message="Не удалось прочитать резервную копию."
		show_menu()
		return
	message="Резерв восстановлен." if Campaign.save_to(autosave_path) else "Резерв загружен, но запись не удалась."
	show_campaign()

func _on_checkpoint() -> void:
	# Battle settlement is saved after replacing the battlefield UI.
	if not is_instance_valid(status) or Campaign.pending!="": return
	if not Campaign.save_to(autosave_path):
		message="Автосохранение не удалось — попробуйте «Сохранить»."
		if is_instance_valid(journal): journal.text=message+"\n"+"\n".join(Campaign.logbook.slice(0,3))
	elif message.begins_with("Автосохранение не удалось"):
		message=""
		if is_instance_valid(journal): journal.text="\n".join(Campaign.logbook.slice(0,3))

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED and is_instance_valid(status):
		_on_checkpoint()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()

func _handle_back() -> void:
	if Campaign.pending!="" and is_instance_valid(battle):
		battle.set_battle_paused(true)
	elif back_action.is_valid():
		back_action.call()


func show_settings(return_to: Callable) -> void:
	_screen()
	back_action=return_to
	var center := CenterContainer.new()
	screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 560
	column.add_theme_constant_override("separation",10)
	center.add_child(column)
	_label(column,"Настройки",36)
	_label(column,"Хранятся на устройстве отдельно от кампании.",18)
	var feedback := _label(column,"",17)
	for pair in [["fps","Лимит кадров",[30,60]],["music","Музыка, %",[0,25,50,75,100]],["effects","Эффекты, %",[0,25,50,75,100]]]:
		var key: String = pair[0]
		var choices: Array = pair[2]
		var row := HBoxContainer.new()
		column.add_child(row)
		_label(row,pair[1]).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var option := OptionButton.new()
		option.custom_minimum_size=Vector2(145,48)
		row.add_child(option)
		for value in choices: option.add_item(str(value),value)
		option.select(choices.find(Preferences.values[key]))
		option.item_selected.connect(func(index: int):
			if Preferences.set_value(key,choices[index]): feedback.text="Сохранено."
			else:
				option.select(choices.find(Preferences.values[key]))
				feedback.text="Не удалось сохранить настройку.")
	for pair in [["shadows","Тени в бою"],["hints","Подсказки обучения"]]:
		var key: String=pair[0]
		var toggle := CheckButton.new()
		toggle.text=pair[1]
		toggle.custom_minimum_size.y=48
		toggle.button_pressed=Preferences.values[key]
		column.add_child(toggle)
		toggle.toggled.connect(func(enabled: bool):
			if Preferences.set_value(key,enabled): feedback.text="Сохранено."
			else:
				toggle.set_pressed_no_signal(Preferences.values[key])
				feedback.text="Не удалось сохранить настройку.")
	_button(column,"Лицензии и авторство",func(): show_licenses(func(): show_settings(return_to)))
	_button(column,"Назад",return_to)

func license_text() -> String:
	var lines:=PackedStringArray(["PROJECT ZERO: Crown of Ash — оригинальный мир Эйрвальд. Модели, география, интерфейс, музыка и эффекты созданы процедурно в проекте.\n\nGODOT ENGINE\n",Engine.get_license_text()])
	for part in Engine.get_copyright_info():
		lines.append("\n"+str(part.get("name","")))
		for record in part.get("parts",[]):
			lines.append("Лицензия: "+str(record.get("license","")))
			for holder in record.get("copyright",[]): lines.append(str(holder))
	var licenses:=Engine.get_license_info()
	for key in licenses:
		lines.append("\n"+str(key)+"\n"+str(licenses[key]))
	return "\n".join(lines)

func show_licenses(return_to: Callable) -> void:
	_screen()
	back_action=return_to
	var frame:=MarginContainer.new()
	screen.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top","bottom","left","right"]: frame.add_theme_constant_override("margin_"+side,24)
	var column:=VBoxContainer.new()
	frame.add_child(column)
	_label(column,"Лицензии и авторство",32)
	var body:=RichTextLabel.new()
	body.text=license_text()
	body.add_theme_font_size_override("normal_font_size",17)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.selection_enabled=true
	column.add_child(body)
	_button(column,"Назад",return_to)

func _leave_campaign() -> void:
	if Campaign.save_to(autosave_path):
		message="Кампания сохранена."
		show_menu()
	else:
		message="Не удалось сохранить кампанию."
		refresh()

func _campaign_settings() -> void:
	var reopen_page := page
	var reopen_id := selected_id
	show_settings(func():
		show_campaign()
		page=reopen_page
		selected_id=reopen_id
		map.focused=reopen_id
		refresh())

func show_campaign() -> void:
	_screen()
	back_action=_leave_campaign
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
	_button(top,"Сохранить",func(): message="Кампания сохранена." if Campaign.save_to(autosave_path) else "Ошибка сохранения."; refresh())
	_button(top,"Настройки",_campaign_settings)
	_button(top,"Меню",_leave_campaign)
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
	sidebar.custom_minimum_size.x = 420
	content.add_child(sidebar)
	var tabs := HBoxContainer.new()
	sidebar.add_child(tabs)
	for pair in [["town","Место"],["party","Отряд"],["tasks","Задания"],["realm","Мир"],["clan","Клан"]]:
		var key: String = pair[0]
		var tab := _button(tabs,pair[1],func(): page=key; refresh())
		tab.add_theme_font_size_override("font_size",17)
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
	tip = _label(layout,"",17)
	tip.modulate=Color("#d2c49c")
	refresh()

func refresh() -> void:
	if not is_instance_valid(status):
		return
	tip.text = ("Обучение %d/6 · %s" % [Campaign.guide_count(),Campaign.guide_hint()]) if Preferences.values.hints else "Коснитесь поселения или лагеря. Ромб — армия, квадрат — караван."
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
	if page == "realm":
		_realm_page()
		return
	if page == "clan":
		_clan_page()
		return
	heading.text = item.name
	var current: bool = selected_id == Campaign.location
	if item.has("grain"):
		var t: Dictionary = Campaign.realm.settlements[selected_id]
		details.text = "%s · %s\nПровиант: %d / ед. · Запас %d\nРекруты %d · Гарнизон %d\nБлагосостояние %d/100 · Казна %d\nОтношение к вам: %d" % [item.kind,Campaign.FACTIONS[t.owner].name,Campaign.price_at(selected_id),Campaign.market[selected_id],Campaign.recruit_stock.get(selected_id,0),t.garrison,t.prosperity,t.treasury,Campaign.realm.standing[t.owner]]
		if Campaign.owns_land(selected_id):
			var estate: Dictionary = Campaign.clan.fiefs[selected_id]
			details.text += "\nВаше владение · укрепления %d/3 · доход %d" % [estate.works,estate.income]
		var threat: String = Campaign.realm.threat_at(selected_id)
		if threat != "":
			details.text += "\nУ стен: %s (%d бойцов)" % [Campaign.FACTIONS[threat].name,Campaign.realm.armies[threat].strength]
	else:
		details.text = "Лагерь противника · %d бойцов\n%s" % [item.strength,"Разгромлен" if Campaign.defeated.has(item.id) else "Отряд готов к столкновению"]
	if not current:
		var duration: int=Campaign.travel_days(selected_id)
		var food: int=duration*Campaign.daily_food()
		var wages: int=duration*Campaign.party.wage()
		_label(actions,"Расход в пути: примерно %d еды и %d золота." % [food,wages],17)
		if Campaign.grain<food or Campaign.gold<wages:
			_label(actions,"Запасов может не хватить: возможны ранения и уход бойцов.",17).modulate=Color("#efae82")
		_button(actions,"Отправиться • %d дн." % duration,func(): Campaign.travel(selected_id))
	elif item.has("grain"):
		var allowed: bool = Campaign.services_available()
		var threat: String = Campaign.defense_threat()
		if Campaign.hostile_town():
			_label(actions,"Вражеское владение. Обычные услуги закрыты.",17)
			_button(actions,"Осада · %d защитников" % Campaign.realm.settlements[selected_id].garrison,start_siege,not Campaign.can_siege())
			_label(actions,"Штурм доступен вассалу с 4 готовыми бойцами.",16)
			_button(actions,"Ждать один день",func(): Campaign.wait_day())
			return
		if threat != "":
			_button(actions,"Защитить поселение • %d врагов" % Campaign.realm.armies[threat].strength,start_battle)
		if not allowed: _label(actions,"Местные торговцы и наставники отказываются обслуживать ваш отряд.",17)
		_button(actions,"Нанять бойца   −%d" % item.recruit,func():
			if Campaign.recruit(): Soundscape.cue("trade"),not allowed or Campaign.gold < item.recruit or Campaign.troops >= PARTY.MAX_SIZE or int(Campaign.recruit_stock.get(selected_id,0)) <= 0)
		var price: int = Campaign.price_at(selected_id)
		_button(actions,"Купить 5 провианта   −%d" % (price*5),func():
			if Campaign.trade(true): Soundscape.cue("trade"),not allowed or Campaign.gold < price*5 or Campaign.market[selected_id]<5)
		_button(actions,"Продать 5 провианта   +%d" % (maxi(1,price-2)*5),func():
			if Campaign.trade(false): Soundscape.cue("trade"),not allowed or Campaign.grain<5 or Campaign.market[selected_id]>55 or Campaign.realm.settlements[selected_id].treasury<maxi(1,price-2)*5)
		_button(actions,"Отдохнуть   −12",func(): Campaign.rest(),not allowed or Campaign.gold<12)
		if Campaign.can_work():
			_button(actions,"Подённая работа • +%d зол." % Campaign.work_pay(),func(): Campaign.work_day())
			_label(actions,"1 день · собрать 3 еды · восстановить 25 здоровья · +2 отношения. Обычные расходы отряда сохраняются.",16)
		_button(actions,"Передать гарнизону 10 еды",func(): Campaign.donate_supply(),not Campaign.can_donate_supply())
		_button(actions,"Ждать один день",func(): Campaign.wait_day())
		if Campaign.owns_land(selected_id):
			_land_actions()
	else:
		_button(actions,"Вступить в бой",start_battle,Campaign.defeated.has(item.id))

func _party_page() -> void:
	heading.text = "Ваш отряд"
	details.text = "Уровень %d · Опыт %d · Здоровье %d\nГотовы %d из %d · Жалование %d/день\nПровиант %d/день · Дней работы %d" % [
		Campaign.level(),Campaign.hero_xp,Campaign.hp,Campaign.party.ready_count(),Campaign.troops,Campaign.party.wage(),Campaign.daily_food(),Campaign.work_days]
	for role in PARTY.ROLES:
		var total := 0
		var wounded := 0
		for member in Campaign.party.members:
			if member.role == role:
				total+=1
				if member.wounds>0: wounded+=1
		_label(actions,"%s: %d (ранены: %d)" % [PARTY.ROLES[role].name,total,wounded],18)
	var training: bool = Campaign.services_available() and Campaign.party.can_train() and Campaign.gold>=PARTY.TRAIN_PRICE
	_button(actions,"Обучить мечника  −%d" % PARTY.TRAIN_PRICE,func(): Campaign.promote("swordsman"),not training)
	_button(actions,"Обучить копейщика  −%d" % PARTY.TRAIN_PRICE,func(): Campaign.promote("spearman"),not training)
	_button(actions,"Обучить лучника  −%d" % PARTY.TRAIN_PRICE,func(): Campaign.promote("archer"),not training)
	_label(actions,"Для повышения: 20 опыта и обучение в поселении.",16)
	for id in Campaign.GEAR:
		var key: String = id
		var item: Dictionary = Campaign.GEAR[id]
		var bought: bool = Campaign.gear.has(key)
		var description := "%s  ·  %s" % [item.name, item.get("description","урон +" + str(item.damage) if item.damage>0 else "броня +" + str(item.armor))]
		_button(actions,description+(" · надето" if bought else "  −%d" % item.price),func(): Campaign.buy_gear(key),bought or not Campaign.services_available() or Campaign.gold<item.price)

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
	if Preferences.values.hints:
		_label(actions,"Путь капитана · %d/6" % Campaign.guide_count(),22)
		for step in Campaign.GUIDE_STEPS:
			var done: bool = bool(Campaign.guide_mask & int(step.bit))
			var lesson := _label(actions,("✓ " if done else "○ ")+str(step.title),17)
			lesson.modulate=Color("#9dbf9e") if done else Color("#e8d9b3")
		_label(actions,Campaign.guide_hint(),17)

func _realm_page() -> void:
	heading.text = "Хроника Эйрвальда"
	details.text = "Войска и караваны движутся по дорогам каждый игровой день. Пожертвования и защита поселений улучшают отношения."
	var f: String = Campaign.town_owner(Campaign.location)
	for id in Campaign.FACTIONS:
		var name_text: String = Campaign.FACTIONS[id].name
		var count := 0
		for town in Campaign.TOWNS:
			if Campaign.town_owner(town.id) == id: count += 1
		var army: Dictionary = Campaign.realm.armies[id]
		var caravan: Dictionary = Campaign.realm.caravans[id]
		_label(actions,"%s · владений %d · отношение %d" % [name_text,count,Campaign.realm.standing[id]],20).modulate = Color(Campaign.FACTIONS[id].color).lightened(.28)
		_label(actions,"Войско: %d · %s" % [army.strength,_unit_description(army)],17)
		_label(actions,"Караван: %d еды · %s" % [caravan.cargo,_unit_description(caravan)],17)
	_label(actions,"Дипломатия",23)
	for key in Campaign.realm.diplomacy:
		var ids: PackedStringArray = key.split(":")
		var treaty: Dictionary = Campaign.realm.diplomacy[key]
		var state := "Война" if treaty.war else ("Перемирие до дня %d" % treaty.truce if treaty.truce > Campaign.day else "Мир")
		_label(actions,"%s / %s\n%s · отношения %d" % [Campaign.FACTIONS[ids[0]].name,Campaign.FACTIONS[ids[1]].name,state,treaty.relation],17)
		if treaty.war and f in ids:
			var other: String = ids[1] if f == ids[0] else ids[0]
			_button(actions,"Посредничество   −%d" % Campaign.REALM.PEACE_COST,func(): Campaign.mediate(other),Campaign.gold<Campaign.REALM.PEACE_COST or Campaign.realm.standing[f]<10)
			_label(actions,"Нужно отношение от +10.",16)

func _land_actions() -> void:
	var town: Dictionary=Campaign.realm.settlements[Campaign.location]
	var estate: Dictionary=Campaign.clan.fiefs[Campaign.location]
	var available: bool=Campaign.can_manage_land()
	_label(actions,"Управление владением",23)
	_button(actions,"Собрать доход +%d" % estate.income,func(): Campaign.collect_income(),not available or estate.income<=0)
	_button(actions,"Гарнизон +2 · 36 зол. / 4 еды",func(): Campaign.reinforce_garrison(),not available or town.garrison>Campaign.REALM.MAX_GARRISON-2 or Campaign.gold<Campaign.garrison_cost() or Campaign.grain<4)
	_button(actions,"Укрепления · %d зол. / 8 еды" % Campaign.works_cost(),func(): Campaign.improve_land(),not available or estate.works>=3 or Campaign.gold<Campaign.works_cost() or Campaign.grain<8)
	_label(actions,"Каждый уровень усиливает оборону и хозяйство. Под осадой управление закрыто.",16)

func _clan_page() -> void:
	heading.text = Campaign.CLAN.NAME
	var clan = Campaign.clan
	var allegiance: String="Независим" if clan.faction=="" else Campaign.FACTIONS[clan.faction].name
	details.text="%s · %s\nВлияние %d/100 · Слава %d\nВладений %d" % [clan.title(),allegiance,clan.influence,Campaign.renown,clan.fiefs.size()]
	if clan.rank=="free":
		var lord: String=Campaign.CLAN.LORDS.get(Campaign.town_owner(Campaign.location),"—")
		_label(actions,"Местный лорд: "+lord,20)
		_button(actions,"Поступить на службу",func(): Campaign.join_service(),not Campaign.can_join_service())
		_label(actions,"20 славы, отношение от 0. Наёмник получает до 4 золота в день из казны.",16)
	else:
		_label(actions,"Сюзерен: "+Campaign.CLAN.LORDS[clan.faction],20)
		if clan.rank=="mercenary":
			_button(actions,"Принести вассальную клятву",func(): Campaign.pledge(),not Campaign.can_pledge())
			_label(actions,"50 славы, 10 влияния, отношение от +5. Победы и помощь гарнизонам дают влияние.",16)
		else:
			_button(actions,"Просить пожалование земли",func(): Campaign.request_land(),not Campaign.can_request_land())
			_label(actions,"25 влияния, своё поселение, без других владений. Новые земли можно взять штурмом.",16)
			for id in clan.fiefs:
				var target: String=id
				var estate: Dictionary=clan.fiefs[id]
				_label(actions,"%s · укрепления %d/3 · доход %d" % [Campaign.entry(id).name,estate.works,estate.income],18)
				_button(actions,"К владению",func(): selected_id=target; page="town"; map.focused=target; refresh())
			_label(actions,"Совет лордов · 20 влияния",21)
			for id in Campaign.FACTIONS:
				if id==clan.faction: continue
				var other: String=id
				var war: bool=not Campaign.realm.at_war(clan.faction,id)
				_button(actions,("Война: " if war else "Мир: ")+Campaign.FACTIONS[id].name,func(): Campaign.council(other,war),not Campaign.can_council(other,war))
		var at_home: bool=Campaign.town_owner(Campaign.location)==clan.faction
		_button(actions,"Покинуть службу и вернуть земли",func(): Campaign.leave_service(),not at_home)
		_label(actions,"Выход лишает всех владений и влияния.",16)
	_label(actions,"Лорды Эйрвальда",22)
	for id in Campaign.FACTIONS:
		_label(actions,"%s · %s · отношение %d" % [Campaign.CLAN.LORDS[id],Campaign.FACTIONS[id].name,Campaign.realm.standing[id]],17)

func _unit_description(unit: Dictionary) -> String:
	if unit.at == "": return "нет владений"
	if unit.state == "siege": return "у стен " + Campaign.entry(unit.target).name
	if unit.state == "march": return "%s → %s (%d дн.)" % [Campaign.entry(unit.at).name,Campaign.entry(unit.target).name,unit.eta]
	return Campaign.entry(unit.at).name

func _save_before_encounter() -> bool:
	if Campaign.pending!="": return false
	if Campaign.save_to(autosave_path): return true
	message="Не удалось создать контрольную точку перед боем."
	refresh()
	return false

func start_battle() -> void:
	if _save_before_encounter(): _open_battle(Campaign.start_battle())

func start_siege() -> void:
	if _save_before_encounter(): _open_battle(Campaign.start_siege())

func _open_battle(info: Dictionary) -> void:
	if info.is_empty():
		return
	_screen()
	# Canvas controls must not obscure the 3D viewport.
	screen.hide()
	Soundscape.set_battle(true)
	battle = SIEGE.instantiate() if info.get("mode")=="siege" else BATTLE.new()
	battle.setup(info)
	battle.finished.connect(_battle_result)
	add_child(battle)

func _battle_result(id: String, won: bool, results: Array, health: int) -> void:
	if not Campaign.finish_battle(id,won,results,health):
		return
	battle.queue_free()
	Soundscape.set_battle(false)
	Soundscape.cue("victory" if won else "defeat")
	message = "Победа в сражении!" if won else "Отряд потерпел поражение."
	show_campaign()
	if not Campaign.save_to(autosave_path):
		message = "Результат не удалось сохранить."
	refresh()
