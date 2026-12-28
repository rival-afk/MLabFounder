extends RefCounted
## Visual language of MLab Founder: palette, Inter fonts, styleboxes, theme and tiny UI helpers.
## Everything is built in code so the look lives in one place and diffs cleanly.

const Icons = preload("res://scripts/ui/icons.gd")

# Palette
const BG := Color("060a11")
const PANEL := Color("0d141f")
const PANEL_2 := Color("131c2a")
const INSET := Color("080e17")
const BORDER := Color(1.0, 1.0, 1.0, 0.07)
const BORDER_STRONG := Color(1.0, 1.0, 1.0, 0.14)
const TEXT := Color("e8eef6")
const TEXT_DIM := Color("8c9bb0")
const TEXT_FAINT := Color("5c6a7e")
const CYAN := Color("67d8ec")
const GREEN := Color("3ddc97")
const AMBER := Color("f5b942")
const RED := Color("ff6b6b")
const PURPLE := Color("a78bfa")
const PRIMARY_BG := Color("dce8f2")
const PRIMARY_TEXT := Color("0a1220")

const FONT_DIR := "res://assets/fonts/"

static var _fonts: Dictionary = {}


static func font(weight: String = "regular") -> Font:
	if _fonts.is_empty():
		_fonts = {
			"regular": load(FONT_DIR + "Inter-Regular.ttf"),
			"medium": load(FONT_DIR + "Inter-Medium.ttf"),
			"semibold": load(FONT_DIR + "Inter-SemiBold.ttf"),
			# Figures, prices and map pills use a mono face: the "operations console" character.
			"mono": load(FONT_DIR + "JetBrainsMono-Medium.ttf"),
			"mono_semibold": load(FONT_DIR + "JetBrainsMono-SemiBold.ttf"),
		}
	return _fonts.get(weight, _fonts["regular"]) as Font


static func sb(bg: Color, radius: int = 12, border: Color = BORDER, border_w: int = 1, mh: float = 14.0, mv: float = 10.0, shadow: int = 0, shadow_col: Color = Color(0, 0, 0, 0.4)) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 8
	s.border_color = border
	s.set_border_width_all(border_w)
	s.content_margin_left = mh
	s.content_margin_right = mh
	s.content_margin_top = mv
	s.content_margin_bottom = mv
	s.anti_aliasing = true
	if shadow > 0:
		s.shadow_size = shadow
		s.shadow_color = shadow_col
		s.shadow_offset = Vector2(0, 6)
	return s


static func flat_sb(bg: Color, radius: int = 8, border: Color = Color(0, 0, 0, 0), border_w: int = 0, mh: float = 0.0, mv: float = 0.0) -> StyleBoxFlat:
	return sb(bg, radius, border, border_w, mh, mv)


static func _reg_button(t: Theme, vname: String, normal: StyleBox, hover: StyleBox, pressed: StyleBox, disabled: StyleBox,
		fg: Color, fg_hover: Color, fg_pressed: Color, fg_disabled: Color, weight: String = "medium", fsize: int = 13) -> void:
	if vname != "Button":
		t.set_type_variation(vname, "Button")
	t.set_font("font", vname, font(weight))
	t.set_font_size("font_size", vname, fsize)
	t.set_color("font_color", vname, fg)
	t.set_color("font_hover_color", vname, fg_hover)
	t.set_color("font_pressed_color", vname, fg_pressed)
	t.set_color("font_focus_color", vname, fg_hover)
	t.set_color("font_disabled_color", vname, fg_disabled)
	t.set_color("icon_normal_color", vname, Color.WHITE)
	t.set_stylebox("normal", vname, normal)
	t.set_stylebox("hover", vname, hover)
	t.set_stylebox("pressed", vname, pressed)
	t.set_stylebox("hover_pressed", vname, pressed)
	t.set_stylebox("disabled", vname, disabled)
	t.set_stylebox("focus", vname, StyleBoxEmpty.new())
	t.set_constant("h_separation", vname, 7)
	t.set_constant("icon_max_width", vname, 18)


static func build_theme() -> Theme:
	var t: Theme = Theme.new()
	t.default_font = font("regular")
	t.default_font_size = 14

	# Labels
	t.set_font("font", "Label", font("regular"))
	t.set_font_size("font_size", "Label", 14)
	t.set_color("font_color", "Label", TEXT)

	# Base button
	_reg_button(t, "Button",
		sb(PANEL_2, 10, BORDER, 1, 14, 8), sb(Color("1c2839"), 10, BORDER_STRONG, 1, 14, 8),
		sb(Color("0c1724"), 10, Color(CYAN, 0.5), 1, 14, 8), sb(Color(INSET, 0.65), 10, Color(1, 1, 1, 0.04), 1, 14, 8),
		TEXT, Color.WHITE, CYAN, Color(TEXT_FAINT, 0.8))

	# Primary — light, impossible to miss (deploy, start, confirm)
	_reg_button(t, "PrimaryButton",
		sb(PRIMARY_BG, 10, Color(1, 1, 1, 0.6), 1, 16, 10), sb(Color.WHITE, 10, Color.WHITE, 1, 16, 10),
		sb(Color("c3d6e6"), 10, Color.WHITE, 1, 16, 10), sb(Color("1a2433"), 10, Color(1, 1, 1, 0.04), 1, 16, 10),
		PRIMARY_TEXT, PRIMARY_TEXT, PRIMARY_TEXT, Color(TEXT_FAINT, 0.7), "semibold", 14)

	# Danger — sell / reset
	_reg_button(t, "DangerButton",
		sb(Color(RED, 0.06), 10, Color(RED, 0.30), 1, 14, 8), sb(Color(RED, 0.16), 10, Color(RED, 0.6), 1, 14, 8),
		sb(Color(RED, 0.26), 10, Color(RED, 0.8), 1, 14, 8), sb(Color(INSET, 0.5), 10, Color(1, 1, 1, 0.04), 1, 14, 8),
		Color("ff8a8a"), Color("ffd0d0"), Color.WHITE, Color(TEXT_FAINT, 0.6))

	# Ghost — quiet secondary actions (close, links)
	_reg_button(t, "GhostButton",
		sb(Color(0, 0, 0, 0), 10, Color(0, 0, 0, 0), 0, 10, 6), sb(Color(1, 1, 1, 0.07), 10, Color(1, 1, 1, 0.08), 1, 10, 6),
		sb(Color(1, 1, 1, 0.12), 10, Color(1, 1, 1, 0.12), 1, 10, 6), sb(Color(0, 0, 0, 0), 10, Color(0, 0, 0, 0), 0, 10, 6),
		TEXT_DIM, TEXT, TEXT, Color(TEXT_FAINT, 0.6))

	# Small chip / icon buttons
	_reg_button(t, "IconButton",
		sb(Color(0, 0, 0, 0), 10, Color(0, 0, 0, 0), 0, 8, 8), sb(Color(1, 1, 1, 0.08), 10, Color(1, 1, 1, 0.08), 1, 8, 8),
		sb(Color(CYAN, 0.16), 10, Color(CYAN, 0.3), 1, 8, 8), sb(Color(0, 0, 0, 0), 10, Color(0, 0, 0, 0), 0, 8, 8),
		TEXT_DIM, TEXT, CYAN, Color(TEXT_FAINT, 0.5), "medium", 13)
	t.set_constant("h_separation", "IconButton", 0)

	# Sidebar navigation
	_reg_button(t, "SideButton",
		sb(Color(0, 0, 0, 0), 11, Color(0, 0, 0, 0), 0, 6, 6), sb(Color(1, 1, 1, 0.07), 11, Color(1, 1, 1, 0.08), 1, 6, 6),
		sb(Color(CYAN, 0.14), 11, Color(CYAN, 0.35), 1, 6, 6), sb(Color(0, 0, 0, 0), 11, Color(0, 0, 0, 0), 0, 6, 6),
		TEXT_DIM, TEXT, CYAN, Color(TEXT_FAINT, 0.5))
	t.set_constant("icon_max_width", "SideButton", 22)
	t.set_constant("h_separation", "SideButton", 0)

	# Difficulty select cards (toggle buttons)
	_reg_button(t, "ChoiceButton",
		sb(PANEL_2, 14, BORDER, 1, 16, 14), sb(Color("1a2536"), 14, BORDER_STRONG, 1, 16, 14),
		sb(Color(CYAN, 0.10), 14, Color(CYAN, 0.55), 2, 16, 14), sb(PANEL_2, 14, BORDER, 1, 16, 14),
		TEXT, Color.WHITE, TEXT, Color(TEXT_FAINT, 0.7))

	# Panels (PanelContainer variations)
	t.set_stylebox("panel", "PanelContainer", sb(PANEL, 12, BORDER, 1, 14, 10))
	t.set_type_variation("KpiCard", "PanelContainer")
	t.set_stylebox("panel", "KpiCard", sb(Color(PANEL, 0.88), 14, BORDER, 1, 14, 8))
	t.set_type_variation("Sidebar", "PanelContainer")
	t.set_stylebox("panel", "Sidebar", sb(Color(PANEL, 0.9), 16, BORDER, 1, 6, 8))
	t.set_type_variation("SitePanel", "PanelContainer")
	t.set_stylebox("panel", "SitePanel", sb(Color("0c131e", 0.97), 18, BORDER_STRONG, 1, 16, 14, 26, Color(0, 0, 0, 0.5)))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", sb(PANEL_2, 12, BORDER, 1, 12, 10))
	t.set_type_variation("InsetCard", "PanelContainer")
	t.set_stylebox("panel", "InsetCard", sb(INSET, 10, Color(1, 1, 1, 0.05), 1, 10, 8))
	t.set_type_variation("InfoCard", "PanelContainer")
	t.set_stylebox("panel", "InfoCard", sb(Color(CYAN, 0.06), 12, Color(CYAN, 0.18), 1, 12, 10))
	t.set_type_variation("WarnCard", "PanelContainer")
	t.set_stylebox("panel", "WarnCard", sb(Color(RED, 0.07), 12, Color(RED, 0.28), 1, 12, 10))
	t.set_type_variation("Pill", "PanelContainer")
	t.set_stylebox("panel", "Pill", sb(Color(PANEL, 0.88), 14, BORDER, 1, 11, 5))
	t.set_type_variation("Ticker", "PanelContainer")
	t.set_stylebox("panel", "Ticker", sb(Color(PANEL, 0.82), 12, BORDER, 1, 14, 6))
	t.set_type_variation("Modal", "PanelContainer")
	t.set_stylebox("panel", "Modal", sb(Color("0c131e", 0.985), 20, BORDER_STRONG, 1, 24, 20, 36, Color(0, 0, 0, 0.55)))
	t.set_type_variation("Toast", "PanelContainer")
	t.set_stylebox("panel", "Toast", sb(Color(PANEL_2, 0.97), 12, BORDER_STRONG, 1, 14, 8, 14, Color(0, 0, 0, 0.4)))
	t.set_type_variation("ToastBad", "PanelContainer")
	t.set_stylebox("panel", "ToastBad", sb(Color("2a1418"), 12, Color(RED, 0.5), 1, 14, 8, 14, Color(0, 0, 0, 0.45)))

	# Tooltips
	t.set_stylebox("panel", "TooltipPanel", sb(Color("111a28"), 8, BORDER_STRONG, 1, 10, 6))
	t.set_font("font", "TooltipLabel", font("regular"))
	t.set_font_size("font_size", "TooltipLabel", 12)
	t.set_color("font_color", "TooltipLabel", TEXT)

	# Scrollbars
	t.set_stylebox("scroll", "VScrollBar", sb(Color(1, 1, 1, 0.03), 3, Color(0, 0, 0, 0), 0, 3, 3))
	t.set_stylebox("grabber", "VScrollBar", sb(Color(1, 1, 1, 0.16), 3, Color(0, 0, 0, 0), 0, 3, 3))
	t.set_stylebox("grabber_highlight", "VScrollBar", sb(Color(1, 1, 1, 0.28), 3, Color(0, 0, 0, 0), 0, 3, 3))
	t.set_stylebox("grabber_pressed", "VScrollBar", sb(Color(CYAN, 0.5), 3, Color(0, 0, 0, 0), 0, 3, 3))

	# Sliders / separators / line edit (used by modals)
	t.set_stylebox("separator", "HSeparator", sb(Color(1, 1, 1, 0.07), 0, Color(0, 0, 0, 0), 0, 0, 0))
	t.set_constant("separation", "HSeparator", 1)
	return t


# ---------------------------------------------------------------------------
# Widget helpers
# ---------------------------------------------------------------------------

static func label(text: String, size: int = 14, color: Color = TEXT, weight: String = "regular", wrap: bool = false) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func button(text: String, variation: String = "", icon_name: String = "", icon_color: Color = TEXT, min_height: float = 0.0) -> Button:
	var b: Button = Button.new()
	b.text = text
	if variation != "":
		b.theme_type_variation = variation
	if icon_name != "":
		b.icon = Icons.get_icon(icon_name, icon_color, 18)
	b.focus_mode = Control.FOCUS_NONE
	if min_height > 0.0:
		b.custom_minimum_size.y = min_height
	return b


static func vbox(sep: int = 8) -> VBoxContainer:
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 8) -> HBoxContainer:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func spacer(expand: bool = true, min_size: Vector2 = Vector2.ZERO) -> Control:
	var c: Control = Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if min_size != Vector2.ZERO:
		c.custom_minimum_size = min_size
	return c


static func panel(variation: String = "Card") -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	p.theme_type_variation = variation
	return p


static func pill(text: String, color: Color = TEXT_DIM, variation: String = "Pill") -> PanelContainer:
	var p: PanelContainer = panel(variation)
	var h: HBoxContainer = hbox(6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot: Label = label("●", 8, color)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(dot)
	h.add_child(label(text, 12, color, "medium"))
	p.add_child(h)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func bar(fill: Color, height: float = 6.0) -> ProgressBar:
	var b: ProgressBar = ProgressBar.new()
	b.show_percentage = false
	b.min_value = 0.0
	b.max_value = 1.0
	b.step = 0.0
	b.value = 0.0
	b.custom_minimum_size.y = height
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_bar_color(b, fill)
	return b


static func set_bar_color(b: ProgressBar, fill: Color) -> void:
	b.add_theme_stylebox_override("background", sb(Color(1, 1, 1, 0.07), 99, Color(0, 0, 0, 0), 0, 0, 0))
	b.add_theme_stylebox_override("fill", sb(fill, 99, Color(0, 0, 0, 0), 0, 0, 0))


static func divider() -> ColorRect:
	var r: ColorRect = ColorRect.new()
	r.color = Color(1, 1, 1, 0.07)
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
