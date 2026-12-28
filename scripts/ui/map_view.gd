extends Control
## World map main screen: land, starfield, backbone arcs, amber demand clusters and DC nodes.
## Pure custom drawing on a Control (no textures), so everything scales crisply.

signal city_clicked(city_id: String)

const Catalog = preload("res://scripts/core/catalog.gd")
const Economy = preload("res://scripts/core/economy.gd")
const UiKit = preload("res://scripts/ui/ui_kit.gd")

const LON_MIN := -170.0
const LON_MAX := 180.0
const LAT_MIN := -56.0
const LAT_MAX := 82.0
const PAD_LEFT := 92.0
const PAD_RIGHT := 36.0
const PAD_TOP := 104.0
const PAD_BOTTOM := 74.0

var state: Dictionary = {}
var selected_city: String = ""
var hover_city: String = ""

var _land: Array = []            # raw rings: PackedVector2Array of (lon, lat)
var _land_paths: Array = []      # projected rings
var _link_paths: Array = []      # [{a: String, b: String, pts: PackedVector2Array}]
var _stars: Array = []           # [{pos, r, phase, speed}]
var _auras: Dictionary = {}      # city_id -> [{off, r, phase, speed}]
var _scale: float = 5.0
var _offset: Vector2 = Vector2.ZERO
var _geo_ready: bool = false
var _time: float = 0.0

var _font_mono: Font
var _font_semibold: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font_mono = UiKit.font("mono_semibold")
	_font_semibold = UiKit.font("semibold")
	_load_land()
	resized.connect(_rebuild_geometry)
	mouse_exited.connect(_on_mouse_exited)
	_rebuild_geometry()


func _process(delta: float) -> void:
	_time += delta
	if not _geo_ready and size.x > 50.0 and size.y > 50.0:
		_rebuild_geometry()
	queue_redraw()


# ---------------------------------------------------------------------------
# Geometry
# ---------------------------------------------------------------------------

func _load_land() -> void:
	var f: FileAccess = FileAccess.open("res://data/land.json", FileAccess.READ)
	if f == null:
		push_warning("data/land.json is missing")
		return
	var json: JSON = JSON.new()
	if json.parse(f.get_as_text()) != OK or typeof(json.data) != TYPE_ARRAY:
		push_warning("data/land.json is corrupted")
		return
	for ring in json.data:
		var pts: PackedVector2Array = PackedVector2Array()
		for p in ring:
			pts.append(Vector2(float(p[0]), float(p[1])))
		_land.append(pts)


func project(lon: float, lat: float) -> Vector2:
	return Vector2(_offset.x + lon * _scale, _offset.y - lat * _scale)


func _rebuild_geometry() -> void:
	if size.x < 200.0 or size.y < 150.0:
		return
	var avail_w: float = maxf(100.0, size.x - PAD_LEFT - PAD_RIGHT)
	var avail_h: float = maxf(100.0, size.y - PAD_TOP - PAD_BOTTOM)
	var span_lon: float = LON_MAX - LON_MIN
	var span_lat: float = LAT_MAX - LAT_MIN
	_scale = minf(avail_w / span_lon, avail_h / span_lat)
	var map_w: float = span_lon * _scale
	var map_h: float = span_lat * _scale
	_offset = Vector2(
		PAD_LEFT + (avail_w - map_w) * 0.5 - LON_MIN * _scale,
		PAD_TOP + (avail_h - map_h) * 0.5 + LAT_MAX * _scale
	)

	_land_paths.clear()
	for ring in _land:
		var pts: PackedVector2Array = PackedVector2Array()
		pts.resize(ring.size())
		for i in ring.size():
			pts[i] = project(ring[i].x, ring[i].y)
		_land_paths.append(pts)

	_link_paths.clear()
	for link in Catalog.LINKS:
		var a: Dictionary = Catalog.city(str(link[0]))
		var b: Dictionary = Catalog.city(str(link[1]))
		if a.is_empty() or b.is_empty():
			continue
		_link_paths.append({"a": str(link[0]), "b": str(link[1]), "pts": _arc_points(project(a["lon"], a["lat"]), project(b["lon"], b["lat"]))})

	_build_stars()
	_build_auras()
	_geo_ready = true


func _arc_control(p0: Vector2, p2: Vector2) -> Vector2:
	var mid: Vector2 = (p0 + p2) * 0.5
	var d: Vector2 = p2 - p0
	var normal: Vector2 = d.orthogonal().normalized()
	# Bend arcs upward on screen (classic great-circle look on a flat projection).
	if normal.y > 0.0:
		normal = -normal
	return mid + normal * d.length() * 0.17


func _arc_points(p0: Vector2, p2: Vector2, samples: int = 28) -> PackedVector2Array:
	var c: Vector2 = _arc_control(p0, p2)
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(samples)
	for i in samples:
		var u: float = float(i) / float(samples - 1)
		pts[i] = p0.lerp(c, u).lerp(c.lerp(p2, u), u)
	return pts


func _arc_point(p0: Vector2, p2: Vector2, u: float) -> Vector2:
	var c: Vector2 = _arc_control(p0, p2)
	return p0.lerp(c, u).lerp(c.lerp(p2, u), u)


func _build_stars() -> void:
	_stars.clear()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	var count: int = clampi(int(size.x * size.y / 8500.0), 70, 260)
	for i in count:
		_stars.append({
			"pos": Vector2(rng.randf() * size.x, rng.randf() * size.y),
			"r": rng.randf_range(0.5, 1.55),
			"phase": rng.randf() * TAU,
			"speed": rng.randf_range(0.35, 1.2),
		})


func _build_auras() -> void:
	_auras.clear()
	for i in Catalog.CITIES.size():
		var c: Dictionary = Catalog.CITIES[i]
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 9000 + i * 173
		var parts: Array = []
		var n: int = 11 + (i * 5) % 8
		for k in n:
			var ang: float = rng.randf() * TAU
			var dist: float = rng.randf_range(16.0, 64.0)
			parts.append({
				"off": Vector2(cos(ang), sin(ang)) * dist,
				"r": rng.randf_range(0.9, 2.1),
				"phase": rng.randf() * TAU,
				"speed": rng.randf_range(0.8, 2.2),
			})
		_auras[str(c["id"])] = parts


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------

func _city_at(local_pos: Vector2) -> String:
	if not _geo_ready:
		return ""
	var best_id: String = ""
	var best_d: float = 30.0
	for c in Catalog.CITIES:
		var p: Vector2 = project(float(c["lon"]), float(c["lat"]))
		var d: float = p.distance_to(local_pos)
		if d < best_d:
			best_d = d
			best_id = str(c["id"])
	return best_id


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var id: String = _city_at(event.position)
		if id != hover_city:
			hover_city = id
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_ARROW
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var id: String = _city_at(event.position)
			if id != "":
				city_clicked.emit(id)
				accept_event()


func _on_mouse_exited() -> void:
	hover_city = ""
	mouse_default_cursor_shape = Control.CURSOR_ARROW


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.BG)

	for s in _stars:
		var tw: float = 0.5 + 0.5 * sin(_time * float(s["speed"]) + float(s["phase"]))
		draw_circle(s["pos"], float(s["r"]), Color(1.0, 1.0, 1.0, 0.07 + 0.2 * tw))

	if not _geo_ready:
		return

	# Land: two neutral steps above the background, coastline as a white hairline.
	var land_fill: Color = Color("16191e")
	var coast: Color = Color(1.0, 1.0, 1.0, 0.08)
	for pts in _land_paths:
		draw_colored_polygon(pts, land_fill)
		draw_polyline(pts, coast, 1.6, true)

	var centers: Dictionary = {}
	var online_cities: Dictionary = {}
	var diff: Dictionary = {}
	if not state.is_empty():
		diff = Economy.diff_of(state)
		for c in state.get("centers", []):
			centers[str(c["city"])] = c
			if float(c.get("build_remaining", 0.0)) <= Economy.EPS:
				online_cities[str(c["city"])] = true
	var setup_mode: bool = centers.is_empty()

	# Amber "demand" clusters around active data centers.
	for city_id in centers:
		var c: Dictionary = centers[city_id]
		var parts: Array = _auras.get(city_id, [])
		if parts.is_empty():
			continue
		var pos: Vector2 = _city_pos(city_id)
		var online: bool = online_cities.has(city_id)
		var boost: float = 1.0 + 0.15 * float(int(c["level"]) - 1)
		for part in parts:
			var a: float = 0.5 + 0.5 * sin(_time * float(part["speed"]) + float(part["phase"]))
			# "Data dust": quiet neutral specks around active sites, no colour.
			var alpha: float = (0.05 + 0.12 * a) * (1.0 if online else 0.3)
			draw_circle(pos + (part["off"] as Vector2) * boost, float(part["r"]), Color(1.0, 1.0, 1.0, alpha))

	# Backbone arcs.
	for lp in _link_paths:
		var active: bool = online_cities.has(lp["a"]) and online_cities.has(lp["b"])
		var pts: PackedVector2Array = lp["pts"]
		if active:
			draw_polyline(pts, Color(UiKit.ICE, 0.07), 5.0, true)
			draw_polyline(pts, Color(UiKit.ICE, 0.62), 1.9, true)
		else:
			draw_polyline(pts, Color(1.0, 1.0, 1.0, 0.08), 1.5, true)

	# Data pulses along active arcs.
	for k in _link_paths.size():
		var lp: Dictionary = _link_paths[k]
		if not (online_cities.has(lp["a"]) and online_cities.has(lp["b"])):
			continue
		var p0: Vector2 = _city_pos(lp["a"])
		var p2: Vector2 = _city_pos(lp["b"])
		for j in 2:
			var u: float = fposmod(_time * 0.11 + float(k) * 0.137 + float(j) * 0.5, 1.0)
			var p: Vector2 = _arc_point(p0, p2, u)
			draw_circle(p, 5.0, Color(UiKit.ICE, 0.10))
			draw_circle(p, 2.0, Color(1.0, 1.0, 1.0, 0.92))

	# Nodes.
	for i in Catalog.CITIES.size():
		var city: Dictionary = Catalog.CITIES[i]
		var id: String = str(city["id"])
		var pos: Vector2 = project(float(city["lon"]), float(city["lat"]))
		var hovered: bool = id == hover_city
		var selected: bool = id == selected_city
		if centers.has(id):
			_draw_owned_node(city, centers[id], diff, pos, hovered, selected)
		else:
			_draw_free_node(city, i, pos, hovered, selected, setup_mode)


func _city_pos(city_id: String) -> Vector2:
	var c: Dictionary = Catalog.city(city_id)
	return project(float(c["lon"]), float(c["lat"]))


func _draw_free_node(city: Dictionary, idx: int, pos: Vector2, hovered: bool, selected: bool, setup_mode: bool) -> void:
	var pulse: float = 0.5 + 0.5 * sin(_time * 2.4 + float(idx) * 0.9)
	if setup_mode:
		draw_arc(pos, 8.5 + pulse * 5.0, 0.0, TAU, 28, Color(UiKit.ICE, 0.06 + 0.18 * pulse), 1.8, true)
	draw_circle(pos, 4.4, Color("0c0e10"))
	draw_arc(pos, 5.3, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.8 if (hovered or selected or setup_mode) else 0.45), 1.9, true)
	if hovered or selected:
		draw_arc(pos, 11.5, 0.0, TAU, 32, Color(UiKit.ICE, 0.75), 1.9, true)
		draw_line(pos + Vector2(-3.0, 0), pos + Vector2(3.0, 0), UiKit.ICE, 1.9, true)
		draw_line(pos + Vector2(0, -3.0), pos + Vector2(0, 3.0), UiKit.ICE, 1.9, true)
	if hovered or selected:
		_draw_pill(pos + Vector2(0, -25), str(city["name"]), UiKit.TEXT, Color("0c0e10", 0.94), Color(UiKit.ICE, 0.35), 11)


func _draw_owned_node(city: Dictionary, center: Dictionary, diff: Dictionary, pos: Vector2, hovered: bool, selected: bool) -> void:
	var m: Dictionary = Economy.metrics(center, diff)
	var online: bool = m["online"]
	var overheat: bool = online and float(m["efficiency"]) < 0.999
	var level: int = int(center["level"])

	# Halo + ring: off-white by default, amber only for construction / overheat.
	var glow_a: float = 0.05 if online else 0.03
	draw_circle(pos, 22.0, Color(UiKit.ICE, glow_a * 0.5))
	draw_circle(pos, 13.0, Color(UiKit.ICE, glow_a))
	var ring_color: Color = Color("e8eaec") if online else Color(UiKit.AMBER, 0.9)
	if overheat:
		ring_color = UiKit.AMBER
	draw_arc(pos, 9.6, 0.0, TAU, 36, ring_color, 2.3, true)

	if online:
		draw_circle(pos, 3.4, UiKit.AMBER if overheat else Color("f3f5f7"))
		if overheat:
			draw_arc(pos, 13.4, 0.0, TAU, 36, Color(UiKit.RED, 0.45), 1.7, true)
	else:
		# dashed "under construction" ring
		var spin: float = _time * 2.0
		draw_arc(pos, 11.2, spin, spin + PI * 0.7, 18, UiKit.AMBER, 2.5, true)
		draw_arc(pos, 11.2, spin + PI, spin + PI * 1.7, 18, UiKit.AMBER, 2.5, true)

	if selected:
		var pr: float = 16.0 + 1.8 * sin(_time * 3.2)
		draw_arc(pos, pr, 0.0, TAU, 44, Color(1.0, 1.0, 1.0, 0.6), 1.9, true)

	# Label pill above the node
	var label_text: String = "Lv.%d" % level
	var fg: Color = UiKit.TEXT
	var border: Color = UiKit.BORDER_STRONG
	if not online:
		label_text = "Стройка %dс" % int(ceil(float(m["build_remaining"])))
		fg = UiKit.AMBER
		border = Color(UiKit.AMBER, 0.35)
	elif overheat:
		fg = UiKit.AMBER
		border = Color(UiKit.AMBER, 0.45)
	_draw_pill(pos + Vector2(0, -27), label_text, fg, Color("0c0e10", 0.94), border, 11)

	# City name under the node when hovered/selected
	if hovered or selected:
		draw_string(_font_semibold, Vector2(pos.x - 110.0, pos.y + 29.0), str(city["name"]),
			HORIZONTAL_ALIGNMENT_CENTER, 220.0, 12, UiKit.TEXT)


func _draw_pill(center: Vector2, text: String, fg: Color, bg: Color, border: Color, fsize: int = 11) -> void:
	var ts: Vector2 = _font_mono.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var pad_x: float = 8.0
	var pad_y: float = 4.0
	var r: Rect2 = Rect2(center.x - ts.x * 0.5 - pad_x, center.y - ts.y * 0.5 - pad_y, ts.x + pad_x * 2.0, ts.y + pad_y * 2.0)
	draw_style_box(UiKit.sb(bg, 8, border, 1, 0.0, 0.0), r)
	var baseline: float = r.position.y + (r.size.y - ts.y) * 0.5 + _font_mono.get_ascent(fsize)
	draw_string(_font_mono, Vector2(r.position.x + pad_x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, fg)
