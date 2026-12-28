extends Control
## HUD layer: top KPI bar, left navigation, status pills, ticker and toasts.
## Only reflects state; all game logic lives in scripts/core/economy.gd.

signal nav_pressed(id: String)
signal settings_pressed

const UiKit = preload("res://scripts/ui/ui_kit.gd")
const Icons = preload("res://scripts/ui/icons.gd")
const Fmt = preload("res://scripts/core/fmt.gd")
const Balance = preload("res://scripts/core/balance.gd")
const Economy = preload("res://scripts/core/economy.gd")

const NAV_ITEMS := [
	{"id": "map", "icon": "map", "title": "Карта"},
	{"id": "infra", "icon": "infra", "title": "Инфраструктура"},
	{"id": "models", "icon": "models", "title": "Модели"},
	{"id": "tech", "icon": "tech", "title": "Технологии"},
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
var _diff_pill: PanelContainer
var _diff_dot: Label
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
	_build_status()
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
	bar.offset_bottom = 70.0
	add_child(bar)

	# Brand
	var brand: PanelContainer = UiKit.panel("KpiCard")
	brand.custom_minimum_size.x = 226
	var bh: HBoxContainer = UiKit.hbox(10)
	bh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand.add_child(bh)
	var logo: PanelContainer = PanelContainer.new()
	logo.custom_minimum_size = Vector2(36, 36)
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.add_theme_stylebox_override("panel", UiKit.sb(Color(UiKit.CYAN, 0.13), 10, Color(UiKit.CYAN, 0.35), 1, 0.0, 0.0))
	var logo_icon: TextureRect = TextureRect.new()
	logo_icon.texture = Icons.get_icon("building", UiKit.CYAN, 20)
	logo_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	logo.add_child(logo_icon)
	bh.add_child(logo)
	var bv: VBoxContainer = UiKit.vbox(0)
	bv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bv.add_child(UiKit.label("MLab Founder", 15, UiKit.TEXT, "semibold"))
	bv.add_child(UiKit.label("AI data center tycoon", 11, UiKit.TEXT_FAINT, "regular"))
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
	bar.add_child(k["card"])

	k = _kpi_card("R&D")
	_rnd_val = k["val"]
	_rnd_sub = k["sub"]
	_rnd_bar = UiKit.bar(UiKit.CYAN, 4.0)
	(k["vbox"] as VBoxContainer).add_child(_rnd_bar)
	bar.add_child(k["card"])

	# Settings
	var gear: Button = Button.new()
	gear.icon = Icons.get_icon("settings", UiKit.TEXT_DIM, 22)
	gear.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear.focus_mode = Control.FOCUS_NONE
	gear.custom_minimum_size = Vector2(54, 0)
	gear.tooltip_text = "Настройки"
	gear.add_theme_constant_override("icon_max_width", 22)
	gear.add_theme_stylebox_override("normal", UiKit.sb(Color(UiKit.PANEL, 0.88), 14, UiKit.BORDER, 1, 8, 8))
	gear.add_theme_stylebox_override("hover", UiKit.sb(Color("1a2536"), 14, UiKit.BORDER_STRONG, 1, 8, 8))
	gear.add_theme_stylebox_override("pressed", UiKit.sb(Color(UiKit.CYAN, 0.14), 14, Color(UiKit.CYAN, 0.4), 1, 8, 8))
	gear.pressed.connect(func() -> void: settings_pressed.emit())
	bar.add_child(gear)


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
	side.offset_top = 84.0
	side.offset_bottom = -66.0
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
		b.icon = Icons.get_icon(str(item["icon"]), UiKit.CYAN if is_active else UiKit.TEXT_DIM, 22)


# ---------------------------------------------------------------------------
# Status pills (top right)
# ---------------------------------------------------------------------------

func _build_status() -> void:
	var row: HBoxContainer = UiKit.hbox(8)
	row.anchor_left = 0.25
	row.anchor_right = 1.0
	row.anchor_top = 0.0
	row.anchor_bottom = 0.0
	row.offset_left = 0.0
	row.offset_right = -16.0
	row.offset_top = 84.0
	row.offset_bottom = 116.0
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	_diff_pill = UiKit.panel("Pill")
	var dh: HBoxContainer = UiKit.hbox(6)
	dh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_diff_dot = UiKit.label("●", 8, UiKit.CYAN)
	_diff_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_diff_lbl = UiKit.label("Обычная", 12, UiKit.TEXT, "semibold")
	dh.add_child(_diff_dot)
	dh.add_child(_diff_lbl)
	_diff_pill.add_child(dh)
	row.add_child(_diff_pill)

	var dc_pill: PanelContainer = UiKit.panel("Pill")
	_dc_lbl = UiKit.label("DC 0 / 12", 12, UiKit.TEXT_DIM, "medium")
	dc_pill.add_child(_dc_lbl)
	row.add_child(dc_pill)

	var goal_pill: PanelContainer = UiKit.panel("Pill")
	_goal_lbl = UiKit.label("Цель: —", 12, UiKit.AMBER, "semibold")
	goal_pill.add_child(_goal_lbl)
	row.add_child(goal_pill)


# ---------------------------------------------------------------------------
# Ticker
# ---------------------------------------------------------------------------

func _build_ticker() -> void:
	var ticker: PanelContainer = UiKit.panel("Ticker")
	ticker.anchor_left = 0.0
	ticker.anchor_right = 1.0
	ticker.anchor_top = 1.0
	ticker.anchor_bottom = 1.0
	ticker.offset_left = 84.0
	ticker.offset_right = -16.0
	ticker.offset_top = -46.0
	ticker.offset_bottom = -12.0
	add_child(ticker)
	var h: HBoxContainer = UiKit.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot: Label = UiKit.label("●", 8, UiKit.CYAN)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ticker_lbl = UiKit.label(Balance.TICKER[0], 12, UiKit.TEXT_DIM, "regular")
	_ticker_lbl.clip_text = true
	_ticker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ticker_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(dot)
	h.add_child(_ticker_lbl)
	var mode: Label = UiKit.label("Режим: карта", 11, UiKit.TEXT_FAINT, "medium")
	mode.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(mode)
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
	_toast_box.offset_top = 126.0
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_box)


func show_toast(text: String, kind: String = "info", duration: float = -1.0) -> void:
	if _toast_box == null or text == "":
		return
	var col: Color = UiKit.CYAN
	match kind:
		"good": col = UiKit.GREEN
		"warn": col = UiKit.AMBER
		"bad": col = UiKit.RED
	var p: PanelContainer = UiKit.panel("ToastBad" if kind == "bad" else "Toast")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var h: HBoxContainer = UiKit.hbox(9)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot: Label = UiKit.label("●", 9, col)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(dot)
	h.add_child(UiKit.label(text, 13, Color("ffe4e4") if kind == "bad" else UiKit.TEXT, "semibold" if kind == "bad" else "medium"))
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
		_set_label(_tps_sub, "DC в сети: %d" % int(totals["online_count"]), UiKit.TEXT_DIM)

	_set_label(_rnd_val, Fmt.duration(float(state["rnd_timer"])))
	_set_label(_rnd_sub, "очки: %d" % int(state["rnd_points"]))
	_rnd_bar.value = Economy.rnd_progress(state)


func set_difficulty(difficulty_id: String) -> void:
	var diff: Dictionary = Balance.difficulty(difficulty_id)
	_diff_lbl.text = str(diff["name"])
	if difficulty_id == "hardcore":
		_diff_dot.add_theme_color_override("font_color", UiKit.AMBER)
		_diff_lbl.add_theme_color_override("font_color", UiKit.AMBER)
		_diff_pill.add_theme_stylebox_override("panel", UiKit.sb(Color(UiKit.AMBER, 0.08), 14, Color(UiKit.AMBER, 0.38), 1, 11, 5))
	else:
		_diff_dot.add_theme_color_override("font_color", UiKit.CYAN)
		_diff_lbl.add_theme_color_override("font_color", UiKit.TEXT)
		_diff_pill.add_theme_stylebox_override("panel", UiKit.sb(Color(UiKit.PANEL, 0.88), 14, UiKit.BORDER, 1, 11, 5))


func set_ticker(text: String) -> void:
	if _ticker_lbl == null:
		return
	_ticker_lbl.text = text
	_ticker_t = 0.0


func set_dc_count(count: int) -> void:
	_set_label(_dc_lbl, "DC %d / %d" % [count, 12])


func set_goal(goal: Dictionary) -> void:
	if goal.is_empty():
		_set_label(_goal_lbl, "Все цели достигнуты", UiKit.GREEN)
	else:
		_set_label(_goal_lbl, "Цель: " + str(goal["text"]), UiKit.AMBER if str(goal["id"]) == "first_dc" else UiKit.TEXT)
