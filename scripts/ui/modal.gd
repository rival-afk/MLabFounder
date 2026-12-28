extends Control
## Modal layer: new-game / difficulty choice, "in development" info cards, settings and confirmations.

const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Icons = preload("res://scripts/ui/icons.gd")
const Balance = preload("res://scripts/core/balance.gd")
const Economy = preload("res://scripts/core/economy.gd")
const Fmt = preload("res://scripts/core/fmt.gd")

var _dim: ColorRect
var _center: CenterContainer
var _panel: PanelContainer
var _box: VBoxContainer
var _closable: bool = false
var _on_close: Callable = Callable()
var _selected_diff: String = "normal"
var _difficulty_cards: Dictionary = {}
var _start_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP

	_dim = ColorRect.new()
	_dim.color = Color(0.015, 0.03, 0.055, 0.74)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_dim.gui_input.connect(_on_dim_input)

	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)

	_panel = UiKit.panel("Modal")
	_panel.custom_minimum_size.x = 560
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_center.add_child(_panel)

	_box = UiKit.vbox(14)
	_panel.add_child(_box)


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _closable:
		close()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and _closable:
		close()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return visible


# ---------------------------------------------------------------------------
# Low-level open / close
# ---------------------------------------------------------------------------

func _clear() -> void:
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	_difficulty_cards.clear()
	_start_btn = null


func _open(min_width: float, closable: bool, on_close: Callable = Callable()) -> void:
	_clear()
	_closable = closable
	_on_close = on_close
	_panel.custom_minimum_size.x = min_width
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	_clear()
	var cb: Callable = _on_close
	_on_close = Callable()
	if cb.is_valid():
		cb.call()


func _title_row(title: String, subtitle: String, icon_name: String = "", danger: bool = false) -> HBoxContainer:
	var h: HBoxContainer = UiKit.hbox(12)
	if icon_name != "":
		var tile: PanelContainer = PanelContainer.new()
		tile.custom_minimum_size = Vector2(38, 38)
		tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if danger:
			tile.add_theme_stylebox_override("panel", UiKit.sb(Color(UiKit.RED, 0.07), 10, Color(UiKit.RED, 0.28), 1, 0.0, 0.0))
		else:
			tile.add_theme_stylebox_override("panel", UiKit.sb(Color(1, 1, 1, 0.04), 10, Color(1, 1, 1, 0.10), 1, 0.0, 0.0))
		var ic: TextureRect = TextureRect.new()
		ic.texture = Icons.get_icon(icon_name, UiKit.RED if danger else UiKit.TEXT_DIM, 20)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		tile.add_child(ic)
		h.add_child(tile)
	var tv: VBoxContainer = UiKit.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UiKit.label(title, 21, UiKit.TEXT, "semibold"))
	if subtitle != "":
		tv.add_child(UiKit.label(subtitle, 12, UiKit.TEXT_DIM, "medium"))
	h.add_child(tv)
	if _closable:
		var x: Button = UiKit.button("", "IconButton", "close", UiKit.TEXT_DIM)
		x.custom_minimum_size = Vector2(36, 36)
		x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		x.tooltip_text = "Закрыть"
		x.pressed.connect(close)
		h.add_child(x)
	return h


# ---------------------------------------------------------------------------
# Start / difficulty choice
# ---------------------------------------------------------------------------

func open_start(on_start: Callable) -> void:
	_open(640.0, false)
	_selected_diff = "normal"

	var brand: HBoxContainer = UiKit.hbox(12)
	brand.add_child(UiKit.brand_mark(60))
	var bv: VBoxContainer = UiKit.vbox(1)
	bv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bv.add_child(UiKit.label("DATACORE", 30, UiKit.TEXT, "semibold"))
	bv.add_child(UiKit.label("AI data center tycoon  •  v0.2", 12, UiKit.TEXT_FAINT, "medium"))
	brand.add_child(bv)
	_box.add_child(brand)

	_box.add_child(UiKit.label(
		"Из первой стойки — в оператора дата-центров. Без доната, VIP и офлайн-дохода: только тепло, издержки, долги и твои решения.",
		14, UiKit.TEXT_DIM, "regular", true))

	_box.add_child(UiKit.label("Выбери сложность", 12, UiKit.TEXT_DIM, "medium"))

	var row: HBoxContainer = UiKit.hbox(12)
	for diff_id in Balance.DIFFICULTY_ORDER:
		row.add_child(_build_difficulty_card(str(diff_id)))
	_box.add_child(row)

	_start_btn = UiKit.button("Начать", "PrimaryButton", "", UiKit.PRIMARY_TEXT, 50.0)
	_start_btn.add_theme_font_size_override("font_size", 15)
	_start_btn.pressed.connect(func() -> void:
		var chosen: String = _selected_diff
		visible = false
		_clear()
		_on_close = Callable()
		on_start.call(chosen)
	)
	_box.add_child(_start_btn)

	_box.add_child(UiKit.label(
		"Один слот автосохранения. Сложность нельзя изменить после старта. Офлайн-дохода нет — счётчик идёт только при запущенной игре.",
		11, UiKit.TEXT_FAINT, "regular", true))

	_select_diff("normal")


func _build_difficulty_card(diff_id: String) -> Button:
	var diff: Dictionary = Balance.difficulty(diff_id)
	var is_hard: bool = diff_id == "hardcore"
	var accent: Color = UiKit.AMBER if is_hard else UiKit.TEXT_DIM

	var b: Button = Button.new()
	b.theme_type_variation = "ChoiceButton"
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 268)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void: _select_diff(diff_id))

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(margin)

	var v: VBoxContainer = UiKit.vbox(7)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(v)

	var head: HBoxContainer = UiKit.hbox(8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic: TextureRect = TextureRect.new()
	ic.texture = Icons.get_icon("flame" if is_hard else "shield", accent, 20)
	ic.custom_minimum_size = Vector2(20, 20)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(ic)
	var title: Label = UiKit.label(str(diff["name"]), 18, UiKit.TEXT, "semibold")
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	v.add_child(head)

	var tag: Label = UiKit.label(str(diff["tagline"]), 12, UiKit.TEXT_DIM, "regular", true)
	v.add_child(tag)
	v.add_child(UiKit.spacer(false, Vector2(0, 2)))
	for perk in diff["perks"]:
		var line: Label = UiKit.label("•  " + str(perk), 12, UiKit.TEXT, "regular", true)
		v.add_child(line)

	_difficulty_cards[diff_id] = {"btn": b}
	return b


func _select_diff(diff_id: String) -> void:
	_selected_diff = diff_id
	for k in _difficulty_cards:
		var b: Button = _difficulty_cards[k]["btn"]
		b.set_pressed_no_signal(k == diff_id)
	if _start_btn != null:
		var diff: Dictionary = Balance.difficulty(diff_id)
		_start_btn.text = "Начать • %s" % str(diff["name"])


# ---------------------------------------------------------------------------
# Info modal (roadmap / "in development")
# ---------------------------------------------------------------------------

func open_info(title: String, subtitle: String, body: String, icon_name: String = "info", on_close: Callable = Callable()) -> void:
	_open(540.0, true, on_close)
	_box.add_child(_title_row(title, subtitle, icon_name))
	_box.add_child(UiKit.label(body, 13, UiKit.TEXT_DIM, "regular", true))
	_box.add_child(UiKit.spacer(false, Vector2(0, 2)))
	var ok_btn: Button = UiKit.button("Понятно", "PrimaryButton", "", UiKit.PRIMARY_TEXT, 44.0)
	ok_btn.pressed.connect(close)
	_box.add_child(ok_btn)


# ---------------------------------------------------------------------------
# R&D: paid research cycles. Nothing runs until the player starts (and pays for) a cycle.
# ---------------------------------------------------------------------------

func open_research(state: Dictionary, on_start: Callable, on_close: Callable = Callable()) -> void:
	_open(540.0, true, on_close)
	_box.add_child(_title_row("Исследования", "R&D • очки за оплаченные циклы", "tech"))

	var active: bool = Economy.research_active(state)
	var cost: float = Economy.research_cost(state)
	var chk: Dictionary = Economy.can_start_research(state)

	var info: PanelContainer = UiKit.panel("Card")
	var v: VBoxContainer = UiKit.vbox(7)
	info.add_child(v)
	_kv(v, "Очки исследований", str(int(state.get("rnd_points", 0))))
	_kv(v, "Статус", ("идёт • осталось " + Fmt.duration(float(state["rnd_timer"]))) if active else "не запущено",
		UiKit.TEXT if active else UiKit.TEXT_DIM)
	_kv(v, "Цена следующего цикла", Fmt.money(cost))
	_kv(v, "Длительность цикла", Fmt.duration(Balance.RND_CYCLE))
	_box.add_child(info)

	_box.add_child(UiKit.label(
		"R&D не идёт само по себе: цикл запускается вручную и стоит денег вперёд. Одно завершённое исследование даёт одно очко, после чего таймер останавливается. Дерево технологий появится в следующих версиях.",
		13, UiKit.TEXT_DIM, "regular", true))

	if active:
		_box.add_child(UiKit.label("Цикл уже запущен. Когда он закончится, таймер остановится — следующий запускается вручную.", 12, UiKit.TEXT_DIM, "regular", true))
	else:
		var start_btn: Button = UiKit.button("Запустить исследование • %s" % Fmt.money(cost), "PrimaryButton", "", UiKit.PRIMARY_TEXT, 46.0)
		start_btn.disabled = not bool(chk["ok"])
		start_btn.pressed.connect(func() -> void: on_start.call())
		_box.add_child(start_btn)
		if not bool(chk["ok"]):
			_box.add_child(UiKit.label(str(chk["reason"]), 12, UiKit.TEXT_DIM, "medium", true))

	var close_btn: Button = UiKit.button("Понятно", "", "", UiKit.TEXT, 42.0)
	close_btn.pressed.connect(close)
	_box.add_child(close_btn)


# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

func open_settings(state: Dictionary, totals: Dictionary, on_save: Callable, on_reset: Callable, on_github: Callable) -> void:
	_open(560.0, true)
	var diff: Dictionary = Balance.difficulty(str(state["difficulty"]))
	_box.add_child(_title_row("Настройки", "DATACORE v0.2.0 • один слот сохранения", "settings"))

	var stats: PanelContainer = UiKit.panel("Card")
	var sv: VBoxContainer = UiKit.vbox(7)
	stats.add_child(sv)
	_kv(sv, "Сложность", str(diff["name"]), UiKit.TEXT)
	_kv(sv, "В игре", Fmt.duration(float(state.get("play_time", 0.0))))
	_kv(sv, "Заработано", Fmt.money(float(state.get("total_earned", 0.0))))
	_kv(sv, "Дата-центров", "%d / 12" % int(totals["dc_count"]))
	_kv(sv, "Оценка", Fmt.money(float(totals["valuation"])))
	_box.add_child(stats)

	var buttons: HBoxContainer = UiKit.hbox(10)
	var save_btn: Button = UiKit.button("Сохранить сейчас", "", "save", UiKit.TEXT, 42.0)
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(func() -> void: on_save.call())
	buttons.add_child(save_btn)
	var reset_btn: Button = UiKit.button("Сбросить прогресс", "DangerButton", "reset", Color("e0a5a1"), 42.0)
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.pressed.connect(func() -> void: on_reset.call())
	buttons.add_child(reset_btn)
	_box.add_child(buttons)

	_box.add_child(UiKit.divider())
	_box.add_child(UiKit.label("Хардкор-манифест", 12, UiKit.TEXT_DIM, "medium"))
	var manifest: String = "\n".join([
		"•  Никаких донатов, VIP, кейсов и платных рероллов — их нет в коде",
		"•  Тепло, электричество и охлаждение — реальные статьи расходов",
		"•  Долг ниже лимита: кредиторы изымают активы, вплоть до банкротства",
		"•  Офлайн-дохода нет: счётчик идёт только при запущенной игре",
	])
	_box.add_child(UiKit.label(manifest, 12, UiKit.TEXT_DIM, "regular", true))

	var footer: HBoxContainer = UiKit.hbox(10)
	var gh: Button = UiKit.button("GitHub проекта", "GhostButton", "external", UiKit.TEXT_DIM, 40.0)
	gh.pressed.connect(func() -> void: on_github.call())
	footer.add_child(gh)
	footer.add_child(UiKit.spacer(true))
	var close_btn: Button = UiKit.button("Закрыть", "PrimaryButton", "", UiKit.PRIMARY_TEXT, 42.0)
	close_btn.custom_minimum_size.x = 150
	close_btn.pressed.connect(close)
	footer.add_child(close_btn)
	_box.add_child(footer)


func _kv(parent: Container, key: String, value: String, value_color: Color = UiKit.TEXT) -> void:
	var h: HBoxContainer = UiKit.hbox(8)
	var k: Label = UiKit.label(key, 13, UiKit.TEXT_DIM, "regular")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(k)
	var v: Label = UiKit.label(value, 12, value_color, "mono_semibold")
	v.add_theme_font_override("font", UiKit.font("mono_semibold"))
	h.add_child(v)
	parent.add_child(h)


# ---------------------------------------------------------------------------
# Confirmation
# ---------------------------------------------------------------------------

func confirm(title: String, body: String, confirm_text: String, on_confirm: Callable, danger: bool = true) -> void:
	_open(500.0, true)
	_box.add_child(_title_row(title, "", "trash" if danger else "info", danger))
	_box.add_child(UiKit.label(body, 13, UiKit.TEXT_DIM, "regular", true))
	_box.add_child(UiKit.spacer(false, Vector2(0, 4)))
	var row: HBoxContainer = UiKit.hbox(10)
	row.add_child(UiKit.spacer(true))
	var cancel: Button = UiKit.button("Отмена", "", "", UiKit.TEXT, 44.0)
	cancel.custom_minimum_size.x = 130
	cancel.pressed.connect(close)
	row.add_child(cancel)
	var go: Button = UiKit.button(confirm_text, "DangerButton" if danger else "PrimaryButton",
		"" if danger else "check", Color("e0a5a1") if danger else UiKit.PRIMARY_TEXT, 44.0)
	go.custom_minimum_size.x = 190
	go.pressed.connect(func() -> void:
		var cb: Callable = on_confirm
		close()
		cb.call()
	)
	row.add_child(go)
	_box.add_child(row)
