extends PanelContainer
## Right-hand site panel: deploy a DC on a free city, or manage an existing one.
## Emits `action(name, arg)`; Main applies the action to the game state and calls refresh().

signal action(name: String, arg: Variant)
signal closed

const Catalog = preload("res://scripts/core/catalog.gd")
const Economy = preload("res://scripts/core/economy.gd")
const Balance = preload("res://scripts/core/balance.gd")
const Fmt = preload("res://scripts/core/fmt.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")

var state: Dictionary = {}
var city_id: String = ""

var _scroll: ScrollContainer
var _content: VBoxContainer
var _refs: Dictionary = {}
var _bar_colors: Dictionary = {}
var _structure_key: String = ""
var _built: bool = false


func _ready() -> void:
	theme_type_variation = "SitePanel"
	visible = false
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -398.0
	offset_right = -14.0
	offset_top = 84.0
	offset_bottom = -62.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_END
	custom_minimum_size = Vector2(384, 0)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)

	_content = UiKit.vbox(8)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_content)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func show_city(id: String, st: Dictionary) -> void:
	city_id = id
	state = st
	visible = true
	_structure_key = ""
	_rebuild()


func hide_panel() -> void:
	visible = false
	city_id = ""
	_structure_key = ""
	_refs.clear()
	_built = false
	for ch in _content.get_children():
		_content.remove_child(ch)
		ch.queue_free()


func refresh(st: Dictionary) -> void:
	if not visible or city_id == "" or st.is_empty():
		return
	state = st
	if _compute_key() != _structure_key:
		_rebuild()
	else:
		_refresh_dynamic()


# ---------------------------------------------------------------------------
# Structure
# ---------------------------------------------------------------------------

func _compute_key() -> String:
	var center: Dictionary = Economy.center_at(state, city_id)
	if center.is_empty():
		return "free"
	var online: bool = float(center["build_remaining"]) <= Economy.EPS
	return "owned|%s|%d|%d" % [str(online), int(center["level"]), int(center["cooling_bought"])]


func _rebuild() -> void:
	if city_id == "" or state.is_empty():
		return
	var prev_scroll: int = _scroll.scroll_vertical if _built else 0
	for ch in _content.get_children():
		_content.remove_child(ch)
		ch.queue_free()
	_refs.clear()
	_bar_colors.clear()

	var center: Dictionary = Economy.center_at(state, city_id)
	if center.is_empty():
		_structure_key = "free"
		_build_free()
	else:
		_structure_key = _compute_key()
		_build_owned(center)
	_built = true
	_refresh_dynamic()
	_scroll.set_deferred("scroll_vertical", prev_scroll)


func _add_header(title: String, subtitle: String) -> void:
	var h: HBoxContainer = UiKit.hbox(8)
	var tv: VBoxContainer = UiKit.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UiKit.label(title, 19, UiKit.TEXT, "semibold"))
	var sub: Label = UiKit.label(subtitle, 12, UiKit.TEXT_DIM, "medium")
	tv.add_child(sub)
	_refs["subtitle"] = sub
	h.add_child(tv)
	var status: Label = UiKit.label("", 12, UiKit.GREEN, "semibold")
	status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(status)
	_refs["status"] = status
	var close_btn: Button = UiKit.button("", "IconButton", "close", UiKit.TEXT_DIM)
	close_btn.custom_minimum_size = Vector2(34, 34)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.tooltip_text = "Закрыть"
	close_btn.pressed.connect(func() -> void: closed.emit())
	h.add_child(close_btn)
	_content.add_child(h)


func _add_section(title: String) -> void:
	var l: Label = UiKit.label(title, 12, UiKit.TEXT_DIM, "medium")
	_content.add_child(l)


func _add_kv(parent: Container, ref_key: String, left_text: String, size: int = 12, weight: String = "semibold", color: Color = UiKit.TEXT) -> Label:
	var h: HBoxContainer = UiKit.hbox(8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k: Label = UiKit.label(left_text, size, UiKit.TEXT_DIM, "regular")
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(k)
	var v: Label = UiKit.label("", size, color, "mono_semibold" if weight != "regular" else "mono")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(v)
	parent.add_child(h)
	_refs[ref_key] = v
	return v


func _mono_label(text: String, size: int, color: Color, weight: String = "mono") -> Label:
	var l: Label = UiKit.label(text, size, color, weight)
	l.add_theme_font_override("font", UiKit.font(weight))
	return l


func _add_reason(ref_key: String) -> Label:
	var l: Label = UiKit.label("", 11, UiKit.AMBER, "medium", true)
	l.custom_minimum_size.x = 290
	l.visible = false
	_refs[ref_key] = l
	return l


# ---------------------------------------------------------------------------
# Free city
# ---------------------------------------------------------------------------

func _build_free() -> void:
	var diff: Dictionary = Economy.diff_of(state)
	var city: Dictionary = Catalog.city(city_id)
	_add_header("%s • %s" % [str(city["name"]), str(city["country"])], "Свободная площадка")
	(_refs["status"] as Label).text = ""

	var info: PanelContainer = UiKit.panel("InfoCard")
	var iv: VBoxContainer = UiKit.vbox(6)
	info.add_child(iv)
	iv.add_child(UiKit.label("Новый дата-центр", 13, UiKit.TEXT, "semibold"))
	var body: Label = UiKit.label(
		"Старт — крошечный Edge на 4 слота. Его можно расширять до Gigawatt, докупать видеокарты и охлаждение. Каждый следующий DC в другом городе дороже предыдущего на 60%.",
		12, UiKit.TEXT_DIM, "regular", true)
	body.custom_minimum_size.x = 310
	iv.add_child(body)
	_content.add_child(info)

	var card: PanelContainer = UiKit.panel("Card")
	var cv: VBoxContainer = UiKit.vbox(8)
	card.add_child(cv)
	_add_kv(cv, "free_energy", "Энергия региона: ×%.2f к цене" % (float(city["power"]) * float(diff["power_cost_mult"])))
	_add_kv(cv, "free_build", "Стройка: %d с" % int(Balance.DEPLOY_TIME))
	_add_kv(cv, "free_idle", "Простой без GPU: $%d/с" % int(Balance.DC_BASE_UPKEEP))
	_add_kv(cv, "free_cool", "Старт: Lv.1 Edge • 4 слота • %s охлаждения" % Fmt.heat_k(4.0 * float(diff["cooling_mult"])))
	_content.add_child(card)

	var note_text: String = ""
	if (state["centers"] as Array).is_empty():
		note_text = "Первый дата-центр — самый дешёвый в игре. Выбери город с дешёвым электричеством (Москва ×0.70, Ашберн и Дубай ×0.90)."
	else:
		note_text = "Цена растёт с каждым новым DC: сейчас %s." % Fmt.money(Economy.deploy_cost(state))
	var note: Label = UiKit.label(note_text, 12, UiKit.TEXT_FAINT, "regular", true)
	note.custom_minimum_size.x = 310
	_content.add_child(note)

	var btn: Button = UiKit.button("Развернуть дата-центр", "PrimaryButton", "", UiKit.PRIMARY_TEXT, 46.0)
	btn.pressed.connect(func() -> void: action.emit("deploy", city_id))
	_refs["deploy_btn"] = btn
	_content.add_child(btn)
	_content.add_child(_add_reason("deploy_reason"))


# ---------------------------------------------------------------------------
# Existing data center
# ---------------------------------------------------------------------------

func _build_owned(center: Dictionary) -> void:
	var diff: Dictionary = Economy.diff_of(state)
	var city: Dictionary = Catalog.city(city_id)
	var level: int = int(center["level"])
	_add_header("%s • %s" % [str(city["name"]), str(city["country"])], "Lv.%d %s" % [level, Catalog.level_name(level)])

	# --- Telemetry
	var card: PanelContainer = UiKit.panel("Card")
	var v: VBoxContainer = UiKit.vbox(7)
	card.add_child(v)

	var top: HBoxContainer = UiKit.hbox(6)
	top.add_child(UiKit.label("Видеокарты", 12, UiKit.TEXT_DIM, "medium"))
	top.add_child(UiKit.spacer(true))
	_refs["gpu_load"] = _mono_label("0 / 4", 12, UiKit.TEXT, "mono_semibold")
	top.add_child(_refs["gpu_load"])
	v.add_child(top)

	_refs["tps_line"] = _mono_label("0 TPS", 15, UiKit.TEXT, "mono_semibold")
	v.add_child(_refs["tps_line"])

	_refs["load_bar"] = UiKit.bar(UiKit.ICE, 6.0)
	v.add_child(_refs["load_bar"])

	var top2: HBoxContainer = UiKit.hbox(6)
	top2.add_child(UiKit.label("Охлаждение", 12, UiKit.TEXT_DIM, "medium"))
	top2.add_child(UiKit.spacer(true))
	_refs["cool_line"] = _mono_label("—", 11, UiKit.TEXT, "mono")
	top2.add_child(_refs["cool_line"])
	_refs["heat_pct"] = _mono_label("нагрев 0%", 11, UiKit.GREEN, "mono_semibold")
	top2.add_child(_refs["heat_pct"])
	v.add_child(top2)

	_refs["heat_bar"] = UiKit.bar(UiKit.GREEN, 6.0)
	v.add_child(_refs["heat_bar"])

	var warn: Label = UiKit.label("", 12, UiKit.AMBER, "medium", true)
	warn.custom_minimum_size.x = 310
	warn.visible = false
	_refs["warn"] = warn
	v.add_child(warn)
	_content.add_child(card)

	# --- GPUs
	_add_section("Видеокарты")
	for gid in Catalog.GPU_ORDER:
		_add_gpu_card(str(gid), diff)

	# --- Cooling
	_add_section("Охлаждение")
	var cool_card: PanelContainer = UiKit.panel("Card")
	var cv: VBoxContainer = UiKit.vbox(7)
	cool_card.add_child(cv)
	var ch: HBoxContainer = UiKit.hbox(8)
	var ctv: VBoxContainer = UiKit.vbox(2)
	ctv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var step_k: float = Balance.COOLING_STEP * float(diff["cooling_mult"])
	ctv.add_child(UiKit.label("Шаг +%s" % Fmt.heat_k(step_k), 13, UiKit.TEXT, "semibold"))
	var cap_k: float = float(Catalog.level(level)["cooling_cap"]) * float(diff["cooling_mult"])
	ctv.add_child(UiKit.label("Лимит Lv.%d: %s" % [level, Fmt.heat_k(cap_k)], 11, UiKit.TEXT_DIM))
	ch.add_child(ctv)
	var cbtn: Button = UiKit.button("Улучшить • $—", "", "cooling", UiKit.TEXT_DIM)
	cbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cbtn.pressed.connect(func() -> void: action.emit("buy_cooling", city_id))
	_refs["cool_btn"] = cbtn
	ch.add_child(cbtn)
	cv.add_child(ch)
	cv.add_child(_add_reason("cool_reason"))
	_content.add_child(cool_card)

	# --- Expansion
	_add_section("Инфраструктура")
	var exp_card: PanelContainer = UiKit.panel("Card")
	var ev: VBoxContainer = UiKit.vbox(7)
	exp_card.add_child(ev)
	if level < Catalog.MAX_LEVEL:
		var nxt: Dictionary = Catalog.level(level + 1)
		ev.add_child(UiKit.label("До Lv.%d %s" % [level + 1, str(nxt["name"])], 13, UiKit.TEXT, "semibold"))
		ev.add_child(UiKit.label("%d слотов • база %s • лимит %s" % [
			int(nxt["slots"]),
			Fmt.heat_k(float(nxt["base_cooling"]) * float(diff["cooling_mult"])),
			Fmt.heat_k(float(nxt["cooling_cap"]) * float(diff["cooling_mult"])),
		], 11, UiKit.TEXT_DIM))
		var ebtn: Button = UiKit.button("Расширить", "", "expand", UiKit.TEXT)
		ebtn.pressed.connect(func() -> void: action.emit("expand", city_id))
		_refs["expand_btn"] = ebtn
		ev.add_child(ebtn)
		ev.add_child(_add_reason("expand_reason"))
	else:
		ev.add_child(UiKit.label("Lv.%d %s — максимальный уровень" % [level, Catalog.level_name(level)], 12, UiKit.TEXT_DIM, "medium", true))
	_content.add_child(exp_card)

	# --- Orchestration numbers
	_add_section("Оркестрация")
	var orch: PanelContainer = UiKit.panel("Card")
	var ov: VBoxContainer = UiKit.vbox(6)
	orch.add_child(ov)
	_add_kv(ov, "kv_power", "Нагрузка на сеть")
	_add_kv(ov, "kv_energy", "Энергия (регион × сложность)")
	_add_kv(ov, "kv_rev", "Доход")
	_add_kv(ov, "kv_cost", "Издержки")
	ov.add_child(UiKit.divider())
	_add_kv(ov, "kv_net", "Чистый поток", 14, "semibold")
	_content.add_child(orch)

	# --- Sell
	var sell: Button = UiKit.button("Снести DC", "DangerButton", "trash", Color("e0a5a1"))
	sell.pressed.connect(func() -> void: action.emit("sell", city_id))
	_refs["sell_btn"] = sell
	_content.add_child(sell)
	var sell_note: Label = UiKit.label("", 11, UiKit.TEXT_FAINT, "regular", true)
	sell_note.custom_minimum_size.x = 300
	_refs["sell_note"] = sell_note
	_content.add_child(sell_note)


func _add_gpu_card(gid: String, diff: Dictionary) -> void:
	var g: Dictionary = Catalog.gpu(gid)
	var card: PanelContainer = UiKit.panel("Card")
	card.tooltip_text = str(g["note"])
	var v: VBoxContainer = UiKit.vbox(4)
	card.add_child(v)

	var top: HBoxContainer = UiKit.hbox(6)
	top.add_child(UiKit.label(str(g["name"]), 14, UiKit.TEXT, "semibold"))
	var count_lbl: Label = _mono_label("", 11, UiKit.TEXT_DIM, "mono")
	count_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(count_lbl)
	top.add_child(UiKit.spacer(true))
	var price_lbl: Label = _mono_label(Fmt.money(float(g["cost"])), 12, UiKit.TEXT, "mono_semibold")
	price_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(price_lbl)
	var btn: Button = UiKit.button("Купить", "", "plus", UiKit.TEXT, 32.0)
	btn.custom_minimum_size.x = 96
	btn.pressed.connect(func() -> void: action.emit("buy_gpu", gid))
	top.add_child(btn)
	v.add_child(top)

	var heat_eff: float = float(g["heat"]) * float(diff["heat_mult"])
	v.add_child(UiKit.label("%s  •  +%s тепла  •  %s  •  $%d/с" % [
		Fmt.tps(float(g["tps"])), Fmt.heat_k(heat_eff), Fmt.power(float(g["power"])), int(g["upkeep"]),
	], 11, UiKit.TEXT_DIM))

	var reason: Label = UiKit.label("", 11, UiKit.AMBER, "medium", true)
	reason.custom_minimum_size.x = 290
	reason.visible = false
	v.add_child(reason)

	_content.add_child(card)
	_refs["gpu|" + gid] = {"btn": btn, "reason": reason, "count": count_lbl}


# ---------------------------------------------------------------------------
# Dynamic values
# ---------------------------------------------------------------------------

func _set_bar(key: String, bar: ProgressBar, value: float, color: Color) -> void:
	bar.value = clampf(value, 0.0, 1.0)
	if _bar_colors.get(key) != color:
		_bar_colors[key] = color
		UiKit.set_bar_color(bar, color)


func _set_reason(ref_key: String, chk: Dictionary) -> void:
	var r: Label = _refs.get(ref_key)
	if r == null:
		return
	var allowed: bool = bool(chk["ok"])
	r.text = "" if allowed else str(chk["reason"])
	r.visible = not allowed


func _refresh_dynamic() -> void:
	if city_id == "" or state.is_empty():
		return
	var diff: Dictionary = Economy.diff_of(state)
	var center: Dictionary = Economy.center_at(state, city_id)

	# --- Free city
	if center.is_empty():
		var cc: Dictionary = Economy.can_deploy(state, city_id)
		var btn: Button = _refs.get("deploy_btn")
		if btn != null:
			btn.text = "Развернуть дата-центр • %s" % Fmt.money(Economy.deploy_cost(state))
			btn.disabled = not cc["ok"]
		_set_reason("deploy_reason", cc)
		return

	# --- Existing DC
	var m: Dictionary = Economy.metrics(center, diff)
	var online: bool = m["online"]
	var eff: float = float(m["efficiency"])

	var status: Label = _refs["status"]
	if not online:
		status.text = "● Стройка"
		status.add_theme_color_override("font_color", UiKit.AMBER)
	elif eff < 0.999:
		status.text = "● Перегрев"
		status.add_theme_color_override("font_color", UiKit.RED)
	else:
		status.text = "● В сети"
		status.add_theme_color_override("font_color", UiKit.GREEN)

	(_refs["gpu_load"] as Label).text = "%d / %d" % [int(m["gpu_count"]), int(m["slots"])]
	var tps_line: Label = _refs["tps_line"]
	if online:
		tps_line.text = "%s  •  КПД %s" % [Fmt.tps(float(m["tps"])), Fmt.percent(eff)]
		tps_line.add_theme_color_override("font_color", UiKit.TEXT if eff >= 0.999 else UiKit.AMBER)
	else:
		tps_line.text = "Стройка: %s" % Fmt.duration(float(m["build_remaining"]))
		tps_line.add_theme_color_override("font_color", UiKit.AMBER)

	var load_bar: ProgressBar = _refs["load_bar"]
	if online:
		_set_bar("load_bar", load_bar, float(m["gpu_count"]) / maxf(1.0, float(m["slots"])), UiKit.ICE)
	else:
		_set_bar("load_bar", load_bar, 1.0 - float(m["build_remaining"]) / Balance.DEPLOY_TIME, UiKit.AMBER)

	(_refs["cool_line"] as Label).text = "%s / %s" % [Fmt.heat_k(float(m["heat"])), Fmt.heat_k(float(m["cooling"]))]
	var ratio: float = (float(m["heat"]) / float(m["cooling"])) if float(m["cooling"]) > 0.0 else 0.0
	var heat_col: Color = UiKit.GREEN
	if ratio > 1.0 + Economy.EPS:
		heat_col = UiKit.RED
	elif ratio > 0.75:
		heat_col = UiKit.AMBER
	var hp: Label = _refs["heat_pct"]
	hp.text = "нагрев %d%%" % roundi(ratio * 100.0)
	hp.add_theme_color_override("font_color", heat_col)
	_set_bar("heat_bar", _refs["heat_bar"], clampf(ratio, 0.0, 1.0), heat_col)

	var warn: Label = _refs["warn"]
	if not online:
		warn.text = "Объект строится. Видеокарты и охлаждение можно заказать уже сейчас — они заработают после запуска."
		warn.add_theme_color_override("font_color", UiKit.TEXT_DIM)
		warn.visible = true
	elif eff < 0.999:
		warn.text = "Перегрев: выработка %s от максимума. Не хватает %s охлаждения." % [
			Fmt.percent(eff), Fmt.heat_k(float(m["heat"]) - float(m["cooling"]))]
		warn.add_theme_color_override("font_color", UiKit.RED)
		warn.visible = true
	else:
		warn.visible = false

	# GPU cards
	for gid in Catalog.GPU_ORDER:
		var refs: Dictionary = _refs.get("gpu|" + gid, {})
		if refs.is_empty():
			continue
		var cnt: int = int((center["gpus"] as Dictionary).get(gid, 0))
		var cl: Label = refs["count"]
		cl.text = ("×%d" % cnt) if cnt > 0 else ""
		var chk: Dictionary = Economy.can_buy_gpu(state, city_id, gid)
		var btn: Button = refs["btn"]
		btn.disabled = not chk["ok"]
		var r: Label = refs["reason"]
		r.text = "" if chk["ok"] else str(chk["reason"])
		r.visible = not chk["ok"]

	# Cooling & expansion
	if _refs.has("cool_btn"):
		var cchk: Dictionary = Economy.can_buy_cooling(state, city_id)
		var cbtn: Button = _refs["cool_btn"]
		cbtn.text = "Улучшить • %s" % Fmt.money(Economy.cooling_upgrade_cost(center, diff))
		cbtn.disabled = not cchk["ok"]
		_set_reason("cool_reason", cchk)
	if _refs.has("expand_btn"):
		var echk: Dictionary = Economy.can_expand(state, city_id)
		var ebtn: Button = _refs["expand_btn"]
		ebtn.text = "Расширить • %s" % Fmt.money(Economy.expand_cost(center, diff))
		ebtn.disabled = not echk["ok"]
		_set_reason("expand_reason", echk)

	# Orchestration
	(_refs["kv_power"] as Label).text = Fmt.power(float(m["power_mw"]))
	(_refs["kv_energy"] as Label).text = "×%.2f" % (float(m["city"].get("power", 1.0)) * float(diff["power_cost_mult"]))
	var rev: Label = _refs["kv_rev"]
	rev.text = "%s/с" % Fmt.money_signed(float(m["revenue"]))
	rev.add_theme_color_override("font_color", UiKit.GREEN if float(m["revenue"]) > 0.0 else UiKit.TEXT_DIM)
	(_refs["kv_cost"] as Label).text = "-%s/с" % Fmt.money(float(m["upkeep"]))
	var net: Label = _refs["kv_net"]
	net.text = Fmt.rate(float(m["net"]))
	net.add_theme_color_override("font_color", UiKit.GREEN if float(m["net"]) >= 0.0 else UiKit.RED)

	(_refs["sell_note"] as Label).text = "Вернётся %s — %d%% вложений. Видеокарты и охлаждение уйдут вместе с DC." % [
		Fmt.money(Economy.sell_refund(center, diff)), roundi(float(diff["sell_refund"]) * 100.0)]
