extends Control
## HUD layer: top KPI bar, left navigation, ticker (with the current goal) and toasts.
## Deliberately quiet: neutral surfaces, mono figures, one accent for the R&D action.
## Only reflects state; all game logic lives in scripts/core/economy.gd.

signal nav_pressed(id: String)
signal settings_pressed
signal rnd_pressed

const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Icons = preload("res://scripts/ui/icons.gd")
const Fmt = preload("res://scripts/core/fmt.gd")
const Balance = preload("res://scripts/core/balance.gd")
const Economy = preload("res://scripts/core/economy.gd")

const NAV_ITEMS := [
	{"id": "map", "icon": "map", "title": "Карта"},
	{"id": "infra", "icon": "infra", "title": "Инфраструктура"},
	{"id": "models", "icon": "models", "title": "Модели"},
	{"id": "tech", "icon": "tech", "title": "Технологии и R&D"},
	{"id": "market", "icon": "market", "title": "Маркет"},
	{"id": "contracts", "icon": "contracts", "title": "Контракты"},
	{"id": "staff", "icon": "staff", "title": "Сотрудники"},
	{"id": "rating", "icon": "rating", "title": "Рейтинг"},
]

var _cash_val: Label
var _cash_sub: Label
var _net_val: Label
var _net_sub: Label
var _val_val: Label
var _val_sub: Label
var _tps_val: Label
var _tps_sub: Label
var _rnd_val: Label
var _rnd_sub: Label
var _rnd_bar: ProgressBar
var _rnd_card: PanelContainer
var _diff_lbl: Label
var _dc_lbl: Label
var _goal_lbl: Label
var _ticker_lbl: Label
var _toast_box: VBoxContainer
var _nav_buttons: Dictionary = {}
var _active_nav: String = "map"

var _ticker_t: float = 0.0
var _ticker_idx: int = 0
const TICKER_PERIOD := 7.5


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_topbar()
	_build_sidebar()
	_build_ticker()
	_build_toasts()
	set_nav_active("map")
	set_process(true)


func _process(delta: float) -> void:
	if _ticker_lbl == null:
		return
	_ticker_t += delta
	if _ticker_t >= TICKER_PERIOD:
		_ticker_t = 0.0
		_ticker_idx = (_ticker_idx + 1) % Balance.TICKER.size()
		_ticker_lbl.text = Balance.TICKER[_ticker_idx]


# ---------------------------------------------------------------------------
# Top bar
# ---------------------------------------------------------------------------

func _kpi_card(caption: String) -> Dictionary:
	var card: PanelContainer = UiKit.panel("KpiCard")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.x = 148
	var v: VBoxContainer = UiKit.vbox(2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var top: HBoxContainer = UiKit.hbox(6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(UiKit.label(caption, 11, UiKit.TEXT_DIM, "medium"))
	var sub: Label = UiKit.label("", 11, UiKit.TEXT_DIM, "regular")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.clip_text = true
	top.add_child(sub)
	v.add_child(top)
	var val: Label = UiKit.label("—", 18, UiKit.TEXT, "mono_semibold")
	val.add_theme_font_override("font", UiKit.font("mono_semibold"))
	val.clip_text = true
	v.add_child(val)
	return {"card": card, "vbox": v, "sub": sub, "val": val}


func _build_topbar() -> void:
	var bar: HBoxContainer = UiKit.hbox(10)
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = 14.0
	bar.offset_right = -14.0
	bar.offset_top = 12.0
	bar.offset_bottom = 68.0
	add_child(bar)

	# Brand: icon mark + wordmark + current difficulty as quiet text
	var brand: PanelContainer = UiKit.panel("KpiCard")
	brand.custom_minimum_size.x = 200
	var bh: HBoxContainer = UiKit.hbox(10)
	bh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand.add_child(bh)
	bh.add_child(UiKit.brand_mark(38))
	var bv: VBoxContainer = UiKit.vbox(0)
	bv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bv.add_child(UiKit.label("DATACORE", 16, UiKit.TEXT, "semibold"))
	_diff_lbl = UiKit.label("Обычная", 11, UiKit.TEXT_DIM, "regular")
	bv.add_child(_diff_lbl)
	bh.add_child(bv)
	bar.add_child(brand)

	# KPI cards
	var k: Dictionary = _kpi_card("Кэш")
	_cash_val = k["val"]
	_cash_sub = k["sub"]
	bar.add_child(k["card"])

	k = _kpi_card("Чистый доход")
	_net_val = k["val"]
	_net_sub = k["sub"]
	bar.add_child(k["card"])

	k = _kpi_card("Оценка")
	_val_val = k["val"]
	_val_sub = k["sub"]
	bar.add_child(k["card"])

	k = _kpi_card("Токены")
	_tps_val = k["val"]
	_tps_sub = k["sub"]
	_dc_lbl = k["sub"]
	bar.add_child(k["card"])

	k = _kpi_card("R&D")
	_rnd_val = k["val"]
	_rnd_sub = k["sub"]
	_rnd_bar = UiKit.bar(UiKit.ICE, 4.0)
	(k["vbox"] as VBoxContainer).add_child(_rnd_bar)
	_rnd_card = k["card"]
	_rnd_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_rnd_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rnd_card.tooltip_text = "Открыть исследования R&D"
	_rnd_card.gui_input.connect(_on_rnd_card_input)
	bar.add_child(_rnd_card)

	# Settings
	var gear: Button = Button.new()
	gear.icon = Icons.get_icon("settings", UiKit.TEXT_DIM, 22)
	gear.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear.focus_mode = Control.FOCUS_NONE
	gear.custom_minimum_size = Vector2(54, 0)
	gear.tooltip_text = "Настройки"
	gear.add_theme_constant_override("icon_max_width", 22)
	gear.add_theme_stylebox_override("normal", UiKit.sb(Color(UiKit.PANEL, 0.9), 12, UiKit.BORDER, 1, 8, 8))
	gear.add_theme_stylebox_override("hover", UiKit.sb(Color("1d2025"), 12, UiKit.BORDER_STRONG, 1, 8, 8))
	gear.add_theme_stylebox_override("pressed", UiKit.sb(Color(1, 1, 1, 0.1), 12, Color(1, 1, 1, 0.14), 1, 8, 8))
	gear.pressed.connect(func() -> void: settings_pressed.emit())
	bar.add_child(gear)


func _on_rnd_card_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		rnd_pressed.emit()


# ---------------------------------------------------------------------------
# Left navigation
# ---------------------------------------------------------------------------

func _build_sidebar() -> void:
	var side: PanelContainer = UiKit.panel("Sidebar")
	side.anchor_left = 0.0
	side.anchor_right = 0.0
	side.anchor_top = 0.0
	side.anchor_bottom = 1.0
	side.offset_left = 14.0
	side.offset_right = 72.0
	side.offset_top = 82.0
	side.offset_bottom = -64.0
	side.grow_vertical = Control.GROW_DIRECTION_END
	add_child(side)

	var v: VBoxContainer = UiKit.vbox(4)
	side.add_child(v)
	for item in NAV_ITEMS:
		var b: Button = Button.new()
		b.theme_type_variation = "SideButton"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(46, 42)
		b.tooltip_text = str(item["title"])
		b.icon = Icons.get_icon(str(item["icon"]), UiKit.TEXT_DIM, 22)
		b.pressed.connect(_on_nav_button.bind(str(item["id"])))
		v.add_child(b)
		_nav_buttons[str(item["id"])] = b
	v.add_child(UiKit.spacer(true))
	v.add_child(UiKit.divider())
	var gear: Button = Button.new()
	gear.theme_type_variation = "SideButton"
	gear.focus_mode = Control.FOCUS_NONE
	gear.custom_minimum_size = Vector2(46, 42)
	gear.tooltip_text = "Настройки"
	gear.icon = Icons.get_icon("settings", UiKit.TEXT_DIM, 22)
	gear.pressed.connect(func() -> void: settings_pressed.emit())
	v.add_child(gear)


func _on_nav_button(id: String) -> void:
	nav_pressed.emit(id)


func set_nav_active(id: String) -> void:
	_active_nav = id
	for item in NAV_ITEMS:
		var item_id: String = str(item["id"])
		var b: Button = _nav_buttons.get(item_id)
		if b == null:
			continue
		var is_active: bool = item_id == _active_nav
		b.set_pressed_no_signal(is_active)
		b.icon = Icons.get_icon(str(item["icon"]), UiKit.TEXT if is_active else UiKit.TEXT_DIM, 22)


# ---------------------------------------------------------------------------
# Ticker: current goal + rotating hint
# ---------------------------------------------------------------------------

func _build_ticker() -> void:
	var ticker: PanelContainer = UiKit.panel("Ticker")
	ticker.anchor_left = 0.0
	ticker.anchor_right = 1.0
	ticker.anchor_top = 1.0
	ticker.anchor_bottom = 1.0
	ticker.offset_left = 84.0
	ticker.offset_right = -16.0
	ticker.offset_top = -44.0
	ticker.offset_bottom = -12.0
	add_child(ticker)
	var h: HBoxContainer = UiKit.hbox(10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_lbl = UiKit.label("Цель: —", 12, UiKit.TEXT, "medium")
	_goal_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_goal_lbl)
	var sep: ColorRect = ColorRect.new()
	sep.color = Color(1, 1, 1, 0.14)
	sep.custom_minimum_size = Vector2(1, 12)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(sep)
	_ticker_lbl = UiKit.label(Balance.TICKER[0], 12, UiKit.TEXT_DIM, "regular")
	_ticker_lbl.clip_text = true
	_ticker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ticker_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_ticker_lbl)
	ticker.add_child(h)


# ---------------------------------------------------------------------------
# Toasts
# ---------------------------------------------------------------------------

func _build_toasts() -> void:
	_toast_box = UiKit.vbox(8)
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.anchor_top = 0.0
	_toast_box.anchor_bottom = 0.0
	_toast_box.offset_left = 0.0
	_toast_box.offset_right = 0.0
	_toast_box.offset_top = 86.0
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_box)


func show_toast(text: String, kind: String = "info", duration: float = -1.0) -> void:
	if _toast_box == null or text == "":
		return
	var col: Color = UiKit.ICE
	match kind:
		"good": col = UiKit.GREEN
		"warn": col = UiKit.AMBER
		"bad": col = UiKit.RED
	var p: PanelContainer = UiKit.panel("ToastBad" if kind == "bad" else "Toast")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var h: HBoxContainer = UiKit.hbox(9)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot: Label = UiKit.label("●", 8, col)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(dot)
	h.add_child(UiKit.label(text, 13, Color("f4d6d4") if kind == "bad" else UiKit.TEXT, "medium"))
	p.add_child(h)
	_toast_box.add_child(p)
	while _toast_box.get_child_count() > 3:
		var oldest: Node = _toast_box.get_child(0)
		_toast_box.remove_child(oldest)
		oldest.queue_free()
	if duration < 0.0:
		duration = 6.0 if kind in ["warn", "bad"] else 4.2
	p.modulate.a = 0.0
	var tw: Tween = p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.18)
	tw.tween_interval(duration)
	tw.tween_property(p, "modulate:a", 0.0, 0.35)
	tw.tween_callback(p.queue_free)


# ---------------------------------------------------------------------------
# State -> view
# ---------------------------------------------------------------------------

func _set_label(lbl: Label, text: String, color: Variant = null) -> void:
	if lbl.text != text:
		lbl.text = text
	if color != null and lbl.get_theme_color("font_color") != color:
		lbl.add_theme_color_override("font_color", color)


func update_view(state: Dictionary, totals: Dictionary) -> void:
	if state.is_empty():
		return
	var cash: float = float(state["cash"])
	_set_label(_cash_val, Fmt.money(cash), UiKit.TEXT if cash >= 0.0 else UiKit.RED)
	_set_label(_cash_sub, "всего " + Fmt.money_signed(float(state.get("total_earned", 0.0))))

	var net: float = float(totals["net"])
	_set_label(_net_val, Fmt.rate(net), UiKit.GREEN if net >= 0.0 else UiKit.RED)
	_set_label(_net_sub, "издержки %s/с" % Fmt.money(float(totals["upkeep"])))

	_set_label(_val_val, Fmt.money(float(totals["valuation"])))
	_set_label(_val_sub, "вложено " + Fmt.money(float(totals["invested"])))

	_set_label(_tps_val, Fmt.tps(float(totals["tps"])))
	if int(totals["overheat_count"]) > 0:
		_set_label(_tps_sub, "перегрев: %d" % int(totals["overheat_count"]), UiKit.AMBER)
	else:
		_set_label(_tps_sub, "DC %d / 12" % int(totals["dc_count"]), UiKit.TEXT_DIM)

	# R&D: a paid cycle started by the player. Idle by default — make that obvious and clickable.
	if Economy.research_active(state):
		_set_label(_rnd_val, Fmt.duration(float(state["rnd_timer"])), UiKit.TEXT)
		_set_label(_rnd_sub, "очки: %d" % int(state["rnd_points"]), UiKit.TEXT_DIM)
		_rnd_bar.value = Economy.rnd_progress(state)
	else:
		_set_label(_rnd_val, "не идёт", UiKit.TEXT_DIM)
		_set_label(_rnd_sub, "запустить", UiKit.ICE)
		_rnd_bar.value = 0.0


func set_ticker(text: String) -> void:
	if _ticker_lbl == null:
		return
	_ticker_lbl.text = text
	_ticker_t = 0.0


func set_difficulty(difficulty_id: String) -> void:
	_diff_lbl.text = str(Balance.difficulty(difficulty_id)["name"])


func set_dc_count(count: int) -> void:
	# Kept for compatibility with callers; the visible counter lives in the "Токены" card.
	if _dc_lbl == null:
		return


func set_goal(goal: Dictionary) -> void:
	if goal.is_empty():
		_set_label(_goal_lbl, "Все цели достигнуты", UiKit.GREEN)
	else:
		_set_label(_goal_lbl, "Цель: " + str(goal["text"]), UiKit.TEXT)
