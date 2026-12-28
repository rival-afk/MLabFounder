extends Control
## Root scene: wires the map, HUD, site panel and modals to the pure game rules in scripts/core.
## Dev flags (after `--`):
##   --shot=docs/screens/x.png  save a viewport screenshot and quit
##   --demo=start|map|panel|free|setup  scripted state for screenshots / visual smoke tests
##   --shot-delay=1.2           seconds to wait before the screenshot

const Economy = preload("res://scripts/core/economy.gd")
const Balance = preload("res://scripts/core/balance.gd")
const Catalog = preload("res://scripts/core/catalog.gd")
const SaveGame = preload("res://scripts/core/save.gd")
const Fmt = preload("res://scripts/core/fmt.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")
const MapViewScript = preload("res://scripts/ui/map_view.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const SitePanelScript = preload("res://scripts/ui/site_panel.gd")
const ModalScript = preload("res://scripts/ui/modal.gd")

const GITHUB_URL := "https://github.com/rival-afk/MLabFounder"
const AUTOSAVE_INTERVAL := 5.0

const NAV_INFO := {
	"infra": {
		"title": "Инфраструктура", "icon": "infra",
		"body": "Здесь будет обзор всей сети: суммарные нагрузка, нагрев и КПД, сортировка дата-центров по слабым местам и быстрые переходы к ним.\n\nВ v0.2 всё это уже доступно на карте: кликни по DC, чтобы увидеть его телеметрию, а карточки сверху показывают сумму по всей сети.",
	},
	"models": {
		"title": "Модели", "icon": "models",
		"body": "Линейка моделей (Lite / Medium / Flagship) и обучение на свободных GPU — следующий большой шаг. В оригинале здесь были Open-Source релизы и крошечные стартовые модели; перенесём их без донатных ускорений.\n\nОчки R&D для будущих технологий добываются в разделе «Технологии»: цикл исследований запускается вручную и стоит денег.",
	},
	"tech": {
		"title": "Исследования", "icon": "tech",
		"body": "R&D не идёт само по себе: цикл запускается вручную, стоит денег вперёд и длится 3 минуты. Одно завершённое исследование даёт одно очко, после чего таймер останавливается.\n\nДерево технологий (Compute, Thermals & DCs, AI Architecture, Business & R&D) появится в следующих версиях. В оригинале R&D ускоряли за Robux — здесь только оплата игровыми деньгами.",
	},
	"market": {
		"title": "Маркет", "icon": "market",
		"body": "Аудитория, тарифы Free / Pro / Ultra / API и рекламные планы. В v0.2 цена токена фиксированная, поэтому весь доход идёт с эффективных TPS.\n\nВ оригинале это была внутриигровая экономика без доната — перенесём как есть, но без VIP-надбавок к доходу.",
	},
	"contracts": {
		"title": "Контракты", "icon": "contracts",
		"body": "B2B-заказы с объёмом, дедлайном (SLA) и штрафами за срыв — тот самый хардкор из оригинала. Реролл заказов: бесплатно по таймеру, без R$ и кейсов.\n\nСейчас в игре только базовый рынок токенов по фиксированной цене.",
	},
	"staff": {
		"title": "Сотрудники", "icon": "staff",
		"body": "Найм инженеров и исследователей, распределение по дата-центрам, зарплаты и штрафы за перегрузку.\n\nВ оригинале слоты и удачу покупали за Robux — здесь их можно будет получить только за игру.",
	},
	"rating": {
		"title": "Рейтинг", "icon": "rating",
		"body": "Таблица лидеров по оценке, чистой прибыли и TPS. В одиночной нативной версии — локальные рекорды и цели.\n\nПока ориентир — цепочка целей в правом верхнем углу: от первого DC до оценки $1B.",
	},
}

var state: Dictionary = {}
var map_view: Control
var hud: Control
var site_panel: PanelContainer
var modal: Control

var _selected_city: String = ""
var _autosave_t: float = 0.0

# Dev / screenshot mode
var _shot_path: String = ""
var _shot_mode: String = ""
var _shot_delay: float = 1.2
var _shot_elapsed: float = 0.0
var _shot_done: bool = false


func _ready() -> void:
	theme = UiKit.build_theme()
	var win: Window = get_window()
	win.min_size = Vector2i(1120, 700)
	win.title = "DATACORE"

	map_view = MapViewScript.new()
	add_child(map_view)
	map_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	hud = HudScript.new()
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	site_panel = SitePanelScript.new()
	add_child(site_panel)

	modal = ModalScript.new()
	add_child(modal)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	map_view.city_clicked.connect(_on_city_clicked)
	hud.nav_pressed.connect(_on_nav_pressed)
	hud.settings_pressed.connect(_on_settings_pressed)
	hud.rnd_pressed.connect(_on_research_requested)
	site_panel.action.connect(_on_panel_action)
	site_panel.closed.connect(_on_panel_closed)

	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a.begins_with("--demo="):
			_shot_mode = a.substr(7)
		elif a.begins_with("--shot-delay="):
			_shot_delay = float(a.substr(13))

	if _shot_path != "":
		_start_demo(_shot_mode)
		return

	var loaded: Dictionary = SaveGame.load_game()
	if not loaded.is_empty():
		_set_state(loaded)
		hud.show_toast("Сохранение загружено • офлайн-дохода нет, счётчик идёт только в игре", "info", 5.0)
		return
	_open_start()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not state.is_empty():
		SaveGame.save_game(state)


func _unhandled_key_input(event: InputEvent) -> void:
	# Esc closes the site panel when no modal is open (modals handle Esc themselves).
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if not modal.is_open() and _selected_city != "":
			_on_panel_closed()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Session flow
# ---------------------------------------------------------------------------

func _open_start() -> void:
	modal.open_start(_new_game)


func _new_game(difficulty_id: String) -> void:
	SaveGame.delete_save()
	_selected_city = ""
	site_panel.hide_panel()
	_set_state(Economy.new_state(difficulty_id))
	hud.set_ticker("Кликни по светящейся точке на карте и разверни первый дата-центр. Дешёвое электричество — в Москве, Дубае и Ашберне.")
	hud.show_toast("Выбери город для первого дата-центра — кликни по точке на карте", "info", 6.5)


func _set_state(st: Dictionary) -> void:
	state = st
	_selected_city = ""
	map_view.state = state
	map_view.selected_city = ""
	map_view.hover_city = ""
	site_panel.hide_panel()
	hud.set_difficulty(str(state["difficulty"]))
	_autosave_t = 0.0
	Economy.drain_events(state)


func _save_now() -> void:
	if not state.is_empty():
		SaveGame.save_game(state)
		_autosave_t = 0.0


# ---------------------------------------------------------------------------
# Frame loop
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not state.is_empty():
		var dt: float = minf(delta, 0.5)
		Economy.step(state, dt)
		_handle_events()

		var totals: Dictionary = Economy.totals(state)
		hud.update_view(state, totals)
		hud.set_goal(Economy.current_goal(state))
		site_panel.refresh(state)

		_autosave_t += dt
		if _autosave_t >= AUTOSAVE_INTERVAL:
			_autosave_t = 0.0
			if _shot_path == "":
				SaveGame.save_game(state)

	if _shot_path != "" and not _shot_done:
		_shot_elapsed += delta
		if _shot_elapsed >= _shot_delay:
			_shot_done = true
			_capture_and_quit()


func _handle_events() -> void:
	for e in Economy.drain_events(state):
		hud.show_toast(str(e["text"]), str(e["kind"]))


# ---------------------------------------------------------------------------
# Map / panel interactions
# ---------------------------------------------------------------------------

func _on_city_clicked(city_id: String) -> void:
	if state.is_empty():
		return
	_selected_city = city_id
	map_view.selected_city = city_id
	site_panel.show_city(city_id, state)


func _on_panel_closed() -> void:
	_selected_city = ""
	map_view.selected_city = ""
	site_panel.hide_panel()


func _on_panel_action(action: String, arg: Variant) -> void:
	if state.is_empty() or _selected_city == "":
		return
	if action == "sell":
		_confirm_sell()
		return
	var res: Dictionary = {"ok": false, "reason": "Неизвестное действие"}
	match action:
		"deploy":
			res = Economy.deploy_center(state, _selected_city)
		"buy_gpu":
			res = Economy.buy_gpu(state, _selected_city, str(arg))
		"buy_cooling":
			res = Economy.buy_cooling(state, _selected_city)
		"expand":
			res = Economy.expand_center(state, _selected_city)
	if bool(res["ok"]):
		_handle_events()
		site_panel.refresh(state)
		_save_now()
	else:
		hud.show_toast(str(res["reason"]), "warn", 2.5)


func _confirm_sell() -> void:
	var center: Dictionary = Economy.center_at(state, _selected_city)
	if center.is_empty():
		return
	var diff: Dictionary = Economy.diff_of(state)
	var refund: float = Economy.sell_refund(center, diff)
	var city_name: String = str(Catalog.city(_selected_city)["name"])
	modal.confirm(
		"Снести DC «%s»?" % city_name,
		"Вернётся %s — %d%% вложений. Видеокарты, охлаждение и деньги, потраченные на расширения, пропадут вместе с объектом." % [
			Fmt.money(refund), roundi(float(diff["sell_refund"]) * 100.0)],
		"Снести DC",
		func() -> void:
			var res: Dictionary = Economy.sell_center(state, _selected_city)
			if bool(res["ok"]):
				_handle_events()
				site_panel.refresh(state)
				_save_now()
	)


# ---------------------------------------------------------------------------
# HUD callbacks
# ---------------------------------------------------------------------------

func _on_research_requested() -> void:
	if state.is_empty():
		return
	hud.set_nav_active("tech")
	modal.open_research(state, _start_research, func() -> void: hud.set_nav_active("map"))


func _start_research() -> void:
	var res: Dictionary = Economy.start_research(state)
	if bool(res["ok"]):
		_handle_events()
		_save_now()
		# Re-open the modal so it shows the running cycle instead of the launch button.
		modal.open_research(state, _start_research, func() -> void: hud.set_nav_active("map"))
	else:
		hud.show_toast(str(res["reason"]), "warn", 2.5)

func _on_nav_pressed(id: String) -> void:
	if id == "map":
		hud.set_nav_active("map")
		return
	if id == "tech":
		_on_research_requested()
		return
	var info: Dictionary = NAV_INFO.get(id, {})
	modal.open_info(str(info.get("title", "В разработке")), "В разработке • следующий шаг роадмапа",
		str(info.get("body", "")), str(info.get("icon", "info")),
		func() -> void: hud.set_nav_active("map"))


func _on_settings_pressed() -> void:
	if state.is_empty():
		return
	var totals: Dictionary = Economy.totals(state)
	modal.open_settings(state, totals,
		func() -> void:
			_save_now()
			hud.show_toast("Сохранено", "good", 2.0),
		func() -> void:
			modal.confirm(
				"Начать заново?",
				"Текущий прогресс будет удалён безвозвратно. Сложность и город первого дата-центра придётся выбрать заново.",
				"Сбросить прогресс",
				func() -> void:
					SaveGame.delete_save()
					state = {}
					_selected_city = ""
					site_panel.hide_panel()
					map_view.state = {}
					map_view.selected_city = ""
					_open_start()
			),
		func() -> void:
			OS.shell_open(GITHUB_URL))


# ---------------------------------------------------------------------------
# Dev demo / screenshot helpers
# ---------------------------------------------------------------------------

func _start_demo(mode: String) -> void:
	if mode == "start":
		_open_start()
		return
	if mode == "setup":
		_set_state(Economy.new_state("normal"))
		hud.set_ticker("Кликни по светящейся точке на карте и разверни первый дата-центр. Дешёвое электричество — в Москве, Дубае и Ашберне.")
		return
	var sel_city: String = "frankfurt" if mode in ["panel", "sell"] else ("sydney" if mode == "free" else "")
	var diff: String = "hardcore" if mode == "hardcore" else "normal"
	_set_state(_demo_state(sel_city, diff))
	if sel_city != "":
		_on_city_clicked(sel_city)
	if mode == "idle":
		state["rnd_timer"] = 0.0  # R&D idle: nothing researches until the player pays for a cycle
	elif mode == "research":
		state["rnd_timer"] = 0.0  # show the idle state with the "start research" action
		_on_research_requested()
	elif mode == "toast":
		hud.show_toast("DC «Сингапур» введён в эксплуатацию", "good", 9.0)
		hud.show_toast("Перегрев: выработка 67% от максимума", "warn", 9.0)
	elif mode == "info":
		_on_nav_pressed("contracts")
	elif mode == "settings":
		_on_settings_pressed()
	elif mode == "sell":
		_confirm_sell()


func _demo_state(selected_city: String, difficulty: String = "normal") -> Dictionary:
	# Mid-game showcase state built through the real economy actions, so all numbers are consistent.
	var s: Dictionary = Economy.new_state(difficulty)
	s["cash"] = 100000000.0

	# Frankfurt — Lv.2 Regional, healthy
	Economy.deploy_center(s, "frankfurt")
	var c: Dictionary = Economy.center_at(s, "frankfurt")
	c["build_remaining"] = 0.0
	Economy.expand_center(s, "frankfurt")
	Economy.buy_gpu(s, "frankfurt", "vtx3000")
	Economy.buy_gpu(s, "frankfurt", "vtx3000")
	Economy.buy_gpu(s, "frankfurt", "vtx1000")
	Economy.buy_gpu(s, "frankfurt", "vtx1000")
	Economy.buy_cooling(s, "frankfurt")
	Economy.buy_cooling(s, "frankfurt")

	# Ashburn — Lv.1, full and warm
	Economy.deploy_center(s, "ashburn")
	c = Economy.center_at(s, "ashburn")
	c["build_remaining"] = 0.0
	Economy.buy_gpu(s, "ashburn", "vtx3000")
	Economy.buy_gpu(s, "ashburn", "vtx3000")
	Economy.buy_gpu(s, "ashburn", "vtx1000")
	Economy.buy_cooling(s, "ashburn")
	Economy.buy_cooling(s, "ashburn")

	# Tokyo — Lv.1 with one GPU too many: demonstrates real overheating
	Economy.deploy_center(s, "tokyo")
	c = Economy.center_at(s, "tokyo")
	c["build_remaining"] = 0.0
	Economy.buy_gpu(s, "tokyo", "vtx1000")
	Economy.buy_gpu(s, "tokyo", "vtx1000")
	Economy.buy_gpu(s, "tokyo", "vtx1000")

	# London — Lv.1, two GPUs
	Economy.deploy_center(s, "london")
	c = Economy.center_at(s, "london")
	c["build_remaining"] = 0.0
	Economy.buy_gpu(s, "london", "vtx1000")
	Economy.buy_gpu(s, "london", "vtx1000")

	# Moscow — Lv.1, cheap power
	Economy.deploy_center(s, "moscow")
	c = Economy.center_at(s, "moscow")
	c["build_remaining"] = 0.0
	Economy.buy_gpu(s, "moscow", "vtx1000")
	Economy.buy_gpu(s, "moscow", "vtx1000")

	# Singapore — under construction
	Economy.deploy_center(s, "singapore")
	Economy.center_at(s, "singapore")["build_remaining"] = 9.4

	s["cash"] = 1280000.0
	s["play_time"] = 2280.0
	s["total_earned"] = 6840000.0
	s["rnd_timer"] = 112.0
	s["rnd_points"] = 2
	# Pricey demo purchases above temporarily inflated the valuation; recompute goals honestly.
	s["goals_done"] = []
	Economy.drain_events(s)
	Economy.check_goals(s)
	Economy.drain_events(s)
	return s


func _capture_and_quit() -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var out_path: String = _shot_path
	if not out_path.is_absolute_path():
		out_path = ProjectSettings.globalize_path("res://" + out_path)
	var dir: String = out_path.get_base_dir()
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	var err: int = img.save_png(out_path)
	print("screenshot saved: %s (err %d)" % [out_path, err])
	get_tree().quit()
