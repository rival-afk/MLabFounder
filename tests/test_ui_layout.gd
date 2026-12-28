extends SceneTree
## Headless UI layout smoke test: builds the real main scene at several desktop sizes and checks
## that visible HUD controls stay inside the viewport, the start modal fits, and the key figures
## are filled. Content inside the ScrollContainer is allowed to scroll and is skipped.
## Run: godot --headless --path . --script res://tests/test_ui_layout.gd

const MainScene = preload("res://scenes/main.tscn")
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(1120, 700), Vector2i(1920, 1080)]

var _failed: int = 0


func _initialize() -> void:
	await _run()
	print("UI layout: %d failed" % _failed)
	quit(1 if _failed > 0 else 0)


func _fail(msg: String) -> void:
	_failed += 1
	print("  FAIL UI: " + msg)


func _inside_scroll(node: Node, root_node: Node) -> bool:
	var p: Node = node.get_parent()
	while p != null and p != root_node:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


func _run() -> void:
	for size in SIZES:
		var vp: SubViewport = SubViewport.new()
		vp.size = size
		vp.gui_disable_input = true
		root.add_child(vp)
		var main = MainScene.instantiate()
		vp.add_child(main)
		await process_frame
		await process_frame

		var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(size)).grow(1.0)
		# Fresh profile: the start / difficulty modal is open and must fit.
		if not main.modal.visible:
			_fail("start modal is not open on a fresh profile at %s" % size)
		else:
			var mr: Rect2 = main.modal._panel.get_global_rect()
			if not screen.encloses(mr):
				_fail("start modal does not fit %s: %s" % [size, mr])

		# Mid-game state with the site panel open and live toasts.
		main.modal.close()
		main._set_state(main._demo_state("frankfurt", "normal"))
		main._on_city_clicked("frankfurt")
		main.hud.show_toast("DC «Сингапур» введён в эксплуатацию", "good", 9.0)
		await process_frame
		await process_frame
		await process_frame

		for node in main.find_children("*", "Control", true, false):
			var c: Control = node as Control
			if not c.is_visible_in_tree() or _inside_scroll(c, main):
				continue
			var r: Rect2 = c.get_global_rect()
			if not screen.encloses(r):
				_fail("%s off-screen at %s: %s (screen %s)" % [main.get_path_to(c), size, r, screen])

		for lbl in [main.hud._cash_val, main.hud._net_val, main.hud._val_val, main.hud._tps_val, main.hud._rnd_val, main.hud._goal_lbl, main.hud._dc_lbl]:
			var text: String = (lbl as Label).text
			if text == "" or text == "—":
				_fail("HUD label is empty at %s" % size)
		if not main.site_panel.visible:
			_fail("site panel did not open at %s" % size)
		elif main.site_panel.get_global_rect().size.x < 300.0:
			_fail("site panel collapsed at %s: %s" % [size, main.site_panel.get_global_rect()])

		vp.queue_free()
		await process_frame
		await process_frame
