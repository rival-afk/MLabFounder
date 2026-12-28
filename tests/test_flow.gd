extends SceneTree
## Headless end-to-end smoke test: drives the real main scene through the first session:
## start modal -> pick difficulty -> deploy first DC -> wait for construction -> buy GPU ->
## cooling -> expand -> sell (confirm) -> settings -> save -> reset (confirm) -> start modal again.
## The player's real save (user://save.json*) is backed up before the run and restored afterwards.
## Run: godot --headless --path . --script res://tests/test_flow.gd

const MainScene = preload("res://scenes/main.tscn")
const Economy = preload("res://scripts/core/economy.gd")
const SaveGame = preload("res://scripts/core/save.gd")

const SAVE_BASE := "user://save.json"
const BACKUP_BASE := "user://save.flowtest"
const SUFFIXES := ["", ".bak", ".tmp"]

var _failed: int = 0
var _passed: int = 0
var _backed_up: Array = []


func _initialize() -> void:
	_backup_user_save()
	await _run()
	_restore_user_save()
	print("FLOW RESULT: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL FLOW: " + msg)


func _backup_user_save() -> void:
	_backed_up.clear()
	for sfx in SUFFIXES:
		_remove_if_exists(BACKUP_BASE + sfx)
	for sfx in SUFFIXES:
		var src: String = SAVE_BASE + sfx
		if FileAccess.file_exists(src):
			DirAccess.rename_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(BACKUP_BASE + sfx))
			_backed_up.append(sfx)


func _restore_user_save() -> void:
	SaveGame.delete_save(SAVE_BASE)
	for sfx in _backed_up:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(BACKUP_BASE + sfx), ProjectSettings.globalize_path(SAVE_BASE + sfx))


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _find_button(node: Node, prefix: String) -> Button:
	for n in node.find_children("*", "Button", true, false):
		var b: Button = n as Button
		if b != null and b.is_visible_in_tree() and b.text.strip_edges().begins_with(prefix):
			return b
	return null


func _press(node: Node, prefix: String, what: String) -> bool:
	var b: Button = _find_button(node, prefix)
	if b == null:
		_ok(false, "button not found: %s (%s)" % [prefix, what])
		return false
	if b.disabled:
		_ok(false, "button is disabled: %s (%s)" % [prefix, what])
		return false
	b.pressed.emit()
	return true


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1600, 900)
	vp.gui_disable_input = true
	root.add_child(vp)
	var main = MainScene.instantiate()
	vp.add_child(main)
	await _frames(2)

	# 1. Fresh profile: start modal, default difficulty Normal
	_ok(main.modal.visible, "start modal is shown on a fresh profile")
	_ok(main.state.is_empty(), "no state before the run starts")
	if not _press(main.modal, "Начать", "start"):
		return
	await _frames(2)
	_ok(not main.state.is_empty(), "state created after pressing Start")
	_ok(main.state["difficulty"] == "normal", "Normal difficulty selected by default")
	_ok(is_equal_approx(float(main.state["cash"]), 60000.0), "starting cash is $60K")
	_ok(not main.modal.visible, "start modal closed")
	_ok(not SaveGame.has_save(), "a new game starts without a save file")

	# 1b. Regression: R&D must not start by itself when the player has not invested in it.
	await create_timer(0.3).timeout
	await _frames(2)
	_ok(int(main.state["rnd_points"]) == 0, "no R&D points on entry")
	_ok(float(main.state["rnd_timer"]) == 0.0, "R&D timer stays idle until started")
	_ok(main.hud._rnd_val.text == "не идёт", "HUD says R&D is not running")
	_ok(main.hud._rnd_sub.text == "запустить", "HUD hints how to start research")

	# 2. Choose a city and deploy the first DC through the panel button
	main.map_view.city_clicked.emit("moscow")
	await _frames(2)
	_ok(main.site_panel.visible, "site panel opened for the free city")
	_ok(main.site_panel._structure_key == "free", "free-city panel shown")
	if not _press(main.site_panel, "Развернуть дата-центр", "deploy"):
		return
	await _frames(2)
	_ok(Economy.center_at(main.state, "moscow").size() > 0, "DC created in Moscow")
	_ok(is_equal_approx(float(main.state["cash"]), 45000.0), "$15K charged for the first DC")
	_ok(main.site_panel._structure_key.begins_with("owned"), "panel switched to the owned-DC view")
	_ok(SaveGame.has_save(), "state saved after the action")
	_ok(main.state["goals_done"].has("first_dc"), "first_dc goal completed")

	# 3. Construction finishes on its own and yields a toast
	Economy.center_at(main.state, "moscow")["build_remaining"] = 0.05
	await create_timer(0.35).timeout
	await _frames(2)
	var m: Dictionary = Economy.metrics(Economy.center_at(main.state, "moscow"), Economy.diff_of(main.state))
	_ok(m["online"], "DC is online after the build timer")
	_ok(main.hud._toast_box.get_child_count() > 0, "completion toast is visible")

	# 4. Buy a GPU, cooling and expand using the panel buttons
	main.state["cash"] = 5000000.0
	await _frames(1)
	if not _press(main.site_panel, "Купить", "buy gpu"):
		return
	await _frames(2)
	_ok(Economy.gpu_count(Economy.center_at(main.state, "moscow")) == 1, "GPU installed via panel")
	if not _press(main.site_panel, "Улучшить", "buy cooling"):
		return
	await _frames(2)
	_ok(int(Economy.center_at(main.state, "moscow")["cooling_bought"]) == 1, "cooling upgraded via panel")
	if not _press(main.site_panel, "Расширить", "expand"):
		return
	await _frames(2)
	_ok(int(Economy.center_at(main.state, "moscow")["level"]) == 2, "DC expanded to Lv.2 via panel")
	_ok(main.site_panel._structure_key.begins_with("owned|true|2|1"), "panel rebuilt for the new level")

	# 4b. R&D is started manually from the HUD card: it costs money up front and only then ticks.
	var cash_before_rnd: float = float(main.state["cash"])
	var rnd_cost: float = Economy.research_cost(main.state)
	main.hud.rnd_pressed.emit()
	await _frames(2)
	_ok(main.modal.visible, "research modal opened from the R&D card")
	_ok(main.hud._nav_buttons["tech"].button_pressed, "Tech nav item is highlighted while the modal is open")
	if not _press(main.modal, "Запустить исследование", "start research"):
		return
	await _frames(2)
	_ok(Economy.research_active(main.state), "research cycle is active after pressing start")
	_ok(absf(float(main.state["cash"]) - (cash_before_rnd - rnd_cost)) < 250.0, "research is charged up front")
	_ok(absf(float(main.state["rnd_timer"]) - 180.0) < 3.0, "cycle timer is set to 180 s")
	_ok(main.hud._rnd_val.text != "не идёт", "HUD switched from the idle hint to the countdown")
	_ok(main.modal.visible and _find_button(main.modal, "Запустить исследование") == null, "modal rebuilt to show the running cycle")
	if not _press(main.modal, "Понятно", "close research"):
		return
	await _frames(2)
	_ok(not main.modal.visible, "research modal closed")
	_ok(not main.hud._nav_buttons["tech"].button_pressed, "Tech nav item is released after closing")

	# 5. Sell with confirmation
	if not _press(main.site_panel, "Снести DC", "sell"):
		return
	await _frames(2)
	_ok(main.modal.visible, "sell confirmation modal opened")
	if not _press(main.modal, "Снести DC", "confirm sell"):
		return
	await _frames(2)
	_ok(Economy.center_at(main.state, "moscow").is_empty(), "DC removed after confirmation")
	_ok(main.site_panel._structure_key == "free", "panel returns to the free-city view")
	# 5 000 000 − 30 000 (GPU) − 18 000 (cooling) − 600 000 (expand) − rnd_cost (R&D) before the sale;
	# invested 663 000 → 45% refund = $298 400.
	var expected_cash: float = 4352000.0 - rnd_cost + round(663000.0 * 0.45 / 100.0) * 100.0
	_ok(absf(float(main.state["cash"]) - expected_cash) < 100.0, "sale refund credited (cash %.0f, expected ~%.0f)" % [float(main.state["cash"]), expected_cash])

	# 6. Settings: save, then reset with confirmation
	main.hud.settings_pressed.emit()
	await _frames(2)
	_ok(main.modal.visible, "settings modal opened")
	if not _press(main.modal, "Сохранить сейчас", "save now"):
		return
	await _frames(2)
	_ok(SaveGame.has_save(), "manual save wrote the file")
	if not _press(main.modal, "Сбросить прогресс", "reset"):
		return
	await _frames(2)
	if not _press(main.modal, "Сбросить прогресс", "confirm reset"):
		return
	await _frames(2)
	_ok(main.state.is_empty(), "state cleared after reset")
	_ok(main.modal.visible, "start modal reopened after reset")
	_ok(not SaveGame.has_save(), "save deleted after reset")
	_ok(_find_button(main.modal, "Начать") != null, "Start button available for a new run")

	vp.queue_free()
	await _frames(2)
