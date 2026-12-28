extends SceneTree
## Headless unit tests for the core rules.
## Run: godot --headless --path . -s tests/run_tests.gd

const Economy = preload("res://scripts/core/economy.gd")
const SaveGame = preload("res://scripts/core/save.gd")
const Balance = preload("res://scripts/core/balance.gd")
const Catalog = preload("res://scripts/core/catalog.gd")
const Fmt = preload("res://scripts/core/fmt.gd")

var _passed: int = 0
var _failed: int = 0
var _current: String = ""


func _initialize() -> void:
	var tests: Array = [
		"test_new_state",
		"test_deploy_first_dc",
		"test_deploy_cost_growth",
		"test_buy_gpu_and_income",
		"test_slots_and_overheat",
		"test_cooling_upgrades",
		"test_expand_levels",
		"test_sell_center",
		"test_hardcore_modifiers",
		"test_debt_repossession",
		"test_bankruptcy_reset",
		"test_no_offline_income",
		"test_research_paid_cycle",
		"test_goals",
		"test_save_roundtrip",
		"test_format_helpers",
	]
	for t in tests:
		_current = t
		# A test that dies on a runtime error returns null instead of true and must fail the run.
		if call(t) != true:
			_failed += 1
			print("  FAIL [%s] test did not finish (runtime error?)" % t)
	print("")
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------------------
# Assertions
# ---------------------------------------------------------------------------

func ok(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL [%s] %s" % [_current, msg])


func eq(actual: Variant, expected: Variant, msg: String) -> void:
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL [%s] %s — expected <%s>, got <%s>" % [_current, msg, str(expected), str(actual)])


func almost(actual: float, expected: float, msg: String, tol: float = 0.01) -> void:
	if absf(actual - expected) <= tol:
		_passed += 1
	else:
		_failed += 1
		print("  FAIL [%s] %s — expected %.6f, got %.6f" % [_current, msg, expected, actual])


func has_event(state: Dictionary, needle: String, kind: String = "") -> bool:
	for e in state["events"]:
		if str(e["text"]).findn(needle) >= 0 and (kind == "" or e["kind"] == kind):
			return true
	return false


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

## Fresh state with money and one already-built, empty DC.
func make_dc(city: String = "moscow", cash: float = 1000000.0, difficulty: String = "normal") -> Dictionary:
	var s: Dictionary = Economy.new_state(difficulty)
	var res: Dictionary = Economy.deploy_center(s, city)
	assert(res["ok"], "helper deploy failed: " + str(res["reason"]))
	Economy.center_at(s, city)["build_remaining"] = 0.0
	s["cash"] = cash  # `cash` is the balance after the shell is already built
	Economy.drain_events(s)
	return s


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

func test_new_state() -> bool:
	var s: Dictionary = Economy.new_state("normal")
	eq(float(s["cash"]), 60000.0, "normal start cash")
	eq(s["centers"].size(), 0, "no centers at start")
	eq(s["difficulty"], "normal", "difficulty stored")
	almost(float(s["rnd_timer"]), 0.0, "R&D starts idle: nothing researches by itself")
	var h: Dictionary = Economy.new_state("hardcore")
	eq(float(h["cash"]), 50000.0, "hardcore start cash")
	eq(Economy.new_state("nonsense")["difficulty"], "normal", "unknown difficulty falls back to normal")
	return true

func test_deploy_first_dc() -> bool:
	var s: Dictionary = Economy.new_state("normal")
	almost(Economy.deploy_cost(s), 15000.0, "first DC base cost")
	var res: Dictionary = Economy.deploy_center(s, "tokyo")
	ok(res["ok"], "deploy ok")
	almost(float(s["cash"]), 45000.0, "cash after deploy")
	eq(s["centers"].size(), 1, "one center")
	var c: Dictionary = Economy.center_at(s, "tokyo")
	eq(int(c["level"]), 1, "starts at level 1")
	almost(float(c["build_remaining"]), Balance.DEPLOY_TIME, "build timer set")
	var m: Dictionary = Economy.metrics(c, Economy.diff_of(s))
	ok(not m["online"], "not online while building")
	almost(float(m["revenue"]), 0.0, "no revenue while building")
	almost(float(m["efficiency"]), 0.0, "no efficiency while building")
	almost(float(m["upkeep"]), Balance.DC_BASE_UPKEEP, "only standby rent while building")
	ok(has_event(s, "Стройка"), "construction event emitted")

	Economy.drain_events(s)
	Economy.step(s, 5.0)
	almost(float(s["cash"]), 44950.0, "standby rent burns cash while building")
	almost(float(c["build_remaining"]), 10.0, "build timer ticks")
	Economy.step(s, 10.0)
	ok(Economy.metrics(c, Economy.diff_of(s))["online"], "online after build time")
	ok(has_event(s, "введён в эксплуатацию", "good"), "completion event emitted")

	ok(not Economy.deploy_center(s, "tokyo")["ok"], "cannot deploy twice in one city")
	almost(Economy.deploy_cost(s), 24000.0, "second DC is more expensive")
	ok(Economy.deploy_center(s, "moscow")["ok"], "can deploy in another city")
	almost(float(s["cash"]), 44850.0 - 24000.0, "cash after second deploy")
	return true

func test_deploy_cost_growth() -> bool:
	var s: Dictionary = Economy.new_state("normal")
	s["cash"] = 10000000.0
	almost(Economy.deploy_cost(s), 15000.0, "1st cost")
	Economy.deploy_center(s, "tokyo")
	almost(Economy.deploy_cost(s), 24000.0, "2nd cost = base * 1.6")
	Economy.deploy_center(s, "moscow")
	almost(Economy.deploy_cost(s), 38400.0, "3rd cost = base * 1.6^2")
	var h: Dictionary = Economy.new_state("hardcore")
	almost(Economy.deploy_cost(h), 19500.0, "hardcore first cost = base * 1.3")
	Economy.deploy_center(h, "tokyo")
	almost(Economy.deploy_cost(h), 31200.0, "hardcore second cost")
	return true

func test_buy_gpu_and_income() -> bool:
	var s: Dictionary = make_dc("moscow", 100000.0)
	var c: Dictionary = Economy.center_at(s, "moscow")
	var res: Dictionary = Economy.buy_gpu(s, "moscow", "vtx1000")
	ok(res["ok"], "buy vtx1000")
	almost(float(s["cash"]), 70000.0, "cash after GPU")
	almost(float(c["invested"]), 45000.0, "invested includes GPU")
	var m: Dictionary = Economy.metrics(c, Economy.diff_of(s))
	eq(int(m["gpu_count"]), 1, "one GPU")
	almost(float(m["tps"]), 1.2, "nominal TPS")
	almost(float(m["efficiency"]), 1.0, "no overheat with 1 GPU on base cooling")
	almost(float(m["heat"]), 2.0, "heat")
	almost(float(m["cooling"]), 4.0, "base cooling")
	almost(float(m["revenue"]), 1.2 * 240.0, "gross revenue = TPS * 240")
	almost(float(m["power_cost"]), 0.05 * 380.0 * 0.70, "power uses city multiplier (Moscow 0.70)")
	almost(float(m["upkeep"]), 13.3 + 6.0 + 16.0 + 10.0, "upkeep = power + GPU + cooling + rent")
	almost(float(m["net"]), 288.0 - 45.3, "net profit")
	almost(float(Economy.totals(s)["tps"]), 1.2, "totals TPS")

	Economy.drain_events(s)
	Economy.step(s, 10.0)
	almost(float(s["cash"]), 70000.0 + 242.7 * 10.0, "cash grows by net * dt")
	almost(float(s["total_earned"]), 288.0 * 10.0, "total earned tracks gross revenue")

	# Broke check
	s["cash"] = 100.0
	var broke: Dictionary = Economy.buy_gpu(s, "moscow", "vtx1000")
	ok(not broke["ok"], "cannot buy without money")
	ok(str(broke["reason"]).findn("Не хватает") >= 0, "reason explains missing money")
	eq(econ_gpu_count(s, "moscow"), 1, "failed purchase did not add a GPU")
	return true

func econ_gpu_count(s: Dictionary, city: String) -> int:
	return Economy.gpu_count(Economy.center_at(s, city))


func test_slots_and_overheat() -> bool:
	var s: Dictionary = make_dc("moscow", 1000000.0)
	var c: Dictionary = Economy.center_at(s, "moscow")
	var diff: Dictionary = Economy.diff_of(s)
	# 2 GPUs: heat 4 = cooling 4, no throttle
	Economy.buy_gpu(s, "moscow", "vtx1000")
	Economy.buy_gpu(s, "moscow", "vtx1000")
	var m: Dictionary = Economy.metrics(c, diff)
	almost(float(m["efficiency"]), 1.0, "2 GPUs fit into base cooling")
	almost(float(m["net"]), 2.0 * 288.0 - (2.0 * 13.3 + 12.0 + 16.0 + 10.0), "net with 2 GPUs")
	# 3rd GPU: heat 6 > cooling 4 -> efficiency 4/6
	Economy.buy_gpu(s, "moscow", "vtx1000")
	m = Economy.metrics(c, diff)
	almost(float(m["heat"]), 6.0, "heat with 3 GPUs")
	almost(float(m["efficiency"]), 4.0 / 6.0, "linear throttling on Normal")
	almost(float(m["tps"]), 3.6 * 4.0 / 6.0, "effective TPS is throttled")
	almost(float(m["revenue"]), 3.6 * (4.0 / 6.0) * 240.0, "revenue is throttled")
	# 4th GPU fills the Lv.1 slots
	Economy.buy_gpu(s, "moscow", "vtx1000")
	m = Economy.metrics(c, diff)
	almost(float(m["efficiency"]), 0.5, "4 GPUs -> half output on 4K cooling")
	var full: Dictionary = Economy.buy_gpu(s, "moscow", "vtx1000")
	ok(not full["ok"], "5th GPU rejected on Lv.1")
	ok(str(full["reason"]).findn("слот") >= 0, "reason mentions slots")
	eq(int(m["slots"]), 4, "Lv.1 has 4 slots")
	return true

func test_cooling_upgrades() -> bool:
	var s: Dictionary = make_dc("moscow", 1000000.0)
	var c: Dictionary = Economy.center_at(s, "moscow")
	var diff: Dictionary = Economy.diff_of(s)
	for i in 4:
		Economy.buy_gpu(s, "moscow", "vtx1000")
	almost(float(Economy.cooling_upgrade_cost(c, diff)), 18000.0, "first cooling upgrade price")
	var res: Dictionary = Economy.buy_cooling(s, "moscow")
	ok(res["ok"], "buy cooling #1")
	almost(float(Economy.metrics(c, diff)["cooling"]), 8.0, "cooling +4K")
	almost(float(Economy.metrics(c, diff)["efficiency"]), 1.0, "8 GPUs heat / 8K cooling = no throttle")
	almost(float(Economy.cooling_upgrade_cost(c, diff)), 24800.0, "second cooling upgrade price (18K * 1.38)")
	ok(Economy.buy_cooling(s, "moscow")["ok"], "buy cooling #2")
	almost(float(Economy.metrics(c, diff)["cooling"]), 12.0, "cooling at Lv.1 cap")
	var cap: Dictionary = Economy.buy_cooling(s, "moscow")
	ok(not cap["ok"], "cannot exceed Lv.1 cooling cap")
	ok(str(cap["reason"]).findn("лимит") >= 0, "reason mentions cap")
	almost(float(c["invested"]), 15000.0 + 4.0 * 30000.0 + 18000.0 + 24800.0, "invested tracks cooling upgrades")
	return true

func test_expand_levels() -> bool:
	var s: Dictionary = make_dc("moscow", 5000000.0)
	var c: Dictionary = Economy.center_at(s, "moscow")
	var diff: Dictionary = Economy.diff_of(s)
	almost(Economy.expand_cost(c, diff), 600000.0, "Lv.1 -> Lv.2 price")
	ok(Economy.expand_center(s, "moscow")["ok"], "expand to Lv.2")
	eq(int(c["level"]), 2, "level 2")
	almost(float(s["cash"]), 5000000.0 - 600000.0, "expansion charged")
	var m: Dictionary = Economy.metrics(c, diff)
	eq(int(m["slots"]), 8, "Lv.2 slots")
	almost(float(m["cooling"]), 8.0, "Lv.2 base cooling")
	almost(float(m["cooling_cap"]), 32.0, "Lv.2 cooling cap")
	almost(Economy.expand_cost(c, diff), 1800000.0, "Lv.2 -> Lv.3 price")
	ok(Economy.expand_center(s, "moscow")["ok"], "expand to Lv.3")
	almost(Economy.expand_cost(c, diff), 5500000.0, "Lv.3 -> Lv.4 price")
	s["cash"] = 1000.0
	ok(not Economy.expand_center(s, "moscow")["ok"], "cannot expand without money")
	c["level"] = Catalog.MAX_LEVEL
	ok(not Economy.expand_center(s, "moscow")["ok"], "cannot expand past max level")
	almost(Economy.expand_cost(c, diff), -1.0, "max level has no price")
	# Lv.1 at 12K cooling -> expand keeps bought cooling on top of the new base
	var s2: Dictionary = make_dc("tokyo", 5000000.0)
	var c2: Dictionary = Economy.center_at(s2, "tokyo")
	c2["level"] = 3
	c2["cooling_bought"] = 2
	almost(float(Economy.metrics(c2, Economy.diff_of(s2))["cooling"]), 16.0 + 8.0, "bought cooling carries over on expansion")
	return true

func test_sell_center() -> bool:
	var s: Dictionary = make_dc("moscow", 1000000.0)
	Economy.buy_gpu(s, "moscow", "vtx1000")
	var cash_before: float = float(s["cash"])
	var c: Dictionary = Economy.center_at(s, "moscow")
	almost(float(c["invested"]), 45000.0, "invested = DC + GPU")
	Economy.drain_events(s)
	var res: Dictionary = Economy.sell_center(s, "moscow")
	ok(res["ok"], "sell ok")
	almost(float(s["cash"]), cash_before + round(45000.0 * 0.45 / 100.0) * 100.0, "refund = 45% of invested on Normal, rounded to $100")
	eq(s["centers"].size(), 0, "center removed")
	ok(has_event(s, "снесён", "warn"), "sale event emitted")
	ok(not Economy.sell_center(s, "moscow")["ok"], "cannot sell twice")
	return true

func test_hardcore_modifiers() -> bool:
	var h: Dictionary = make_dc("moscow", 1000000.0, "hardcore")
	var c: Dictionary = Economy.center_at(h, "moscow")
	Economy.buy_gpu(h, "moscow", "vtx1000")
	Economy.buy_gpu(h, "moscow", "vtx1000")
	var diff: Dictionary = Economy.diff_of(h)
	var m: Dictionary = Economy.metrics(c, diff)
	almost(float(m["heat"]), 2.0 * 2.0 * 1.25, "hardcore heat +25%")
	almost(float(m["cooling"]), 4.0 * 0.85, "hardcore cooling -15%")
	var expected_eff: float = pow((4.0 * 0.85) / 5.0, 1.5)
	almost(float(m["efficiency"]), expected_eff, "hardcore overheat is steeper: (cool/heat)^1.5")
	ok(expected_eff < 3.4 / 5.0, "hardcore efficiency below linear")
	almost(float(m["revenue"]), 2.4 * expected_eff * 240.0 * 0.9, "hardcore revenue -10%")
	var expected_power: float = 0.10 * 380.0 * 1.35 * 0.70
	almost(float(m["power_cost"]), expected_power, "hardcore power +35%")

	# hardcore start is still enough for one DC + one GPU
	var start: Dictionary = Economy.new_state("hardcore")
	almost(Economy.deploy_cost(start), 19500.0, "hardcore first DC price")
	ok(Economy.deploy_center(start, "moscow")["ok"], "hardcore can deploy first DC")
	ok(Economy.buy_gpu(start, "moscow", "vtx1000")["ok"], "hardcore can still afford first GPU")
	almost(float(start["cash"]), 500.0, "hardcore starts tight: $500 left")
	# GPUs can be pre-ordered during construction; once built, one GPU fits hardcore base cooling
	var c2: Dictionary = Economy.center_at(start, "moscow")
	ok(not Economy.metrics(c2, Balance.difficulty("hardcore"))["online"], "still under construction")
	Economy.step(start, Balance.DEPLOY_TIME)
	almost(float(Economy.metrics(c2, Balance.difficulty("hardcore"))["efficiency"]), 1.0, "one GPU fits hardcore base cooling")

	# sell refund is lower on hardcore
	var h2: Dictionary = make_dc("moscow", 1000000.0, "hardcore")
	Economy.buy_gpu(h2, "moscow", "vtx1000")
	var before: float = float(h2["cash"])
	Economy.sell_center(h2, "moscow")
	almost(float(h2["cash"]), before + round(49500.0 * 0.30 / 100.0) * 100.0, "hardcore refund is 30% of DC+GPU")
	return true

func test_debt_repossession() -> bool:
	var s: Dictionary = make_dc("moscow", 1000000.0)
	# Empty DC burns $10/s; push cash just below the Normal limit (-50 000).
	s["cash"] = -50100.0
	Economy.step(s, 1.0)
	eq(s["centers"].size(), 0, "creditors seized the loss-making DC")
	almost(float(s["cash"]), -50110.0 + round(15000.0 * 0.30 / 100.0) * 100.0, "salvage (30% of invested) credited to debt")
	ok(has_event(s, "Кредиторы изъяли", "bad"), "seizure event emitted")

	# If the salvage does not cover the debt, everything goes and the run restarts.
	var s2: Dictionary = make_dc("moscow", 1000000.0, "hardcore")
	Economy.buy_gpu(s2, "moscow", "vtx1000")
	s2["cash"] = -200000.0
	var diff: Dictionary = Economy.diff_of(s2)
	ok(-200000.0 < float(diff["debt_limit"]), "test starts below hardcore limit")
	Economy.step(s2, 0.1)
	eq(s2["centers"].size(), 0, "centers gone after cascade")
	almost(float(s2["cash"]), 50000.0, "bankruptcy resets to fresh start cash")
	eq(s2["difficulty"], "hardcore", "difficulty kept after bankruptcy")
	ok(has_event(s2, "Банкротство", "bad"), "bankruptcy event emitted")

	# A healthy company that only briefly dips is not punished once it is above the limit again.
	var s3: Dictionary = make_dc("moscow", 1000000.0)
	Economy.buy_gpu(s3, "moscow", "vtx1000")
	s3["cash"] = -40000.0
	Economy.step(s3, 1.0)
	eq(s3["centers"].size(), 1, "no seizure while above debt limit")
	ok(float(s3["cash"]) > -40000.0, "profitable DC recovers from debt by itself")
	return true

func test_bankruptcy_reset() -> bool:
	var s: Dictionary = Economy.new_state("normal")
	s["cash"] = -60000.0
	s["rnd_points"] = 7
	s["goals_done"] = ["first_dc"]
	Economy.step(s, 0.1)
	almost(float(s["cash"]), 60000.0, "fresh cash after bankruptcy")
	eq(s["rnd_points"], 0, "R&D points reset")
	eq(s["goals_done"].size(), 0, "goals reset")
	almost(float(s["rnd_timer"]), 0.0, "R&D is idle after bankruptcy")
	ok(has_event(s, "Банкротство", "bad"), "bankruptcy event emitted")
	return true

func test_no_offline_income() -> bool:
	# There is no function that grants offline income. Loading a save with an old timestamp
	# must leave cash exactly as saved, no matter how much real time has passed.
	var s: Dictionary = make_dc("moscow", 100000.0)
	Economy.buy_gpu(s, "moscow", "vtx1000")
	var cash_saved: float = float(s["cash"])
	var path: String = "user://test_save_offline.json"
	var data: Dictionary = s.duplicate(true)
	data.erase("events")
	data["saved_at"] = Time.get_unix_time_from_system() - 86400.0 * 30.0
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	var loaded: Dictionary = SaveGame.load_game(path)
	almost(float(loaded["cash"]), cash_saved, "old save keeps the exact cash amount (no offline income)")
	ok(SaveGame.load_game(path).has("saved_at") == false, "saved_at is not even carried into runtime state")
	# And the economy only moves through step(): a newly created state next to a loaded one does nothing.
	var untouched: Dictionary = loaded.duplicate(true)
	Economy.check_goals(loaded)
	eq(float(loaded["cash"]), float(untouched["cash"]), "non-step calls do not change cash")
	SaveGame.delete_save(path)
	return true

func test_research_paid_cycle() -> bool:
	# Regression: R&D must NOT run on its own from the first second.
	var s: Dictionary = Economy.new_state("normal")
	ok(not Economy.research_active(s), "research is idle on a fresh state")
	Economy.step(s, 500.0)
	eq(int(s["rnd_points"]), 0, "no R&D points without a started cycle")
	almost(float(s["rnd_timer"]), 0.0, "timer stays at zero while idle")
	almost(Economy.rnd_progress(s), 0.0, "idle progress is zero")
	ok(not has_event(s, "R&D"), "idle R&D emits no events")

	# Starting costs money up front ($25K for the first cycle) and fails when broke.
	almost(Economy.research_cost(s), 25000.0, "first cycle price")
	s["cash"] = 10000.0
	var poor: Dictionary = Economy.start_research(s)
	ok(not poor["ok"], "cannot start research without money")
	ok(str(poor["reason"]).findn("Не хватает") >= 0, "reason explains missing money")
	almost(float(s["cash"]), 10000.0, "failed start does not charge")
	ok(not Economy.research_active(s), "failed start leaves R&D idle")

	s["cash"] = 100000.0
	Economy.drain_events(s)
	var res: Dictionary = Economy.start_research(s)
	ok(res["ok"], "research starts when paid")
	almost(float(s["cash"]), 75000.0, "$25K charged up front")
	ok(Economy.research_active(s), "research is active")
	almost(float(s["rnd_timer"]), 180.0, "cycle lasts 180 s")
	ok(has_event(s, "исследование запущено", "info"), "start event emitted")
	var again: Dictionary = Economy.start_research(s)
	ok(not again["ok"], "cannot start a second cycle while one is running")
	ok(str(again["reason"]).findn("уже идёт") >= 0, "reason mentions running research")

	Economy.step(s, 90.0)
	almost(float(s["rnd_timer"]), 90.0, "timer ticks down only while active")
	almost(Economy.rnd_progress(s), 0.5, "progress 50%")
	eq(int(s["rnd_points"]), 0, "no point before cycle ends")
	Economy.drain_events(s)
	Economy.step(s, 90.0)
	eq(int(s["rnd_points"]), 1, "one R&D point after the full cycle")
	almost(float(s["rnd_timer"]), 0.0, "timer stops at zero instead of restarting")
	ok(not Economy.research_active(s), "R&D goes idle after completion")
	ok(has_event(s, "исследование завершено", "good"), "completion event emitted")
	ok(s["goals_done"].has("first_research"), "first_research goal completed")

	# No auto-restart: a long wait gives nothing until the next cycle is paid for.
	Economy.step(s, 10000.0)
	eq(int(s["rnd_points"]), 1, "still one point after a long idle wait")
	almost(float(s["rnd_timer"]), 0.0, "idle timer never refills by itself")

	# Next cycle is 35% more expensive.
	var cost2: float = Economy.research_cost(s)
	almost(cost2, round(25000.0 * 1.35 / 100.0) * 100.0, "next cycle is 35% pricier")
	var cash_before: float = float(s["cash"])
	ok(Economy.start_research(s)["ok"], "second cycle starts")
	almost(float(s["cash"]), cash_before - cost2, "second cycle charged its own price")
	Economy.step(s, 180.0)
	eq(int(s["rnd_points"]), 2, "second completed cycle gives the second point")
	return true

func test_goals() -> bool:
	var s: Dictionary = Economy.new_state("normal")
	eq(str(Economy.current_goal(s)["id"]), "first_dc", "first goal is the first DC")
	s["cash"] = 2000000.0
	Economy.deploy_center(s, "tokyo")
	ok(s["goals_done"].has("first_dc"), "first_dc goal completes on deploy")
	ok(s["goals_done"].has("val_500k"), "valuation goal completes")
	ok(s["goals_done"].has("val_2m"), "higher valuation goals complete in order")
	ok(not s["goals_done"].has("first_research"), "research goal is not free: it needs a completed cycle")
	ok(has_event(s, "Цель достигнута", "good"), "goal event emitted")
	eq(str(Economy.current_goal(s)["id"]), "first_research", "next goal after the first DC is R&D")
	s["rnd_points"] = 1
	Economy.check_goals(s)
	ok(s["goals_done"].has("first_research"), "first_research goal completes after a finished cycle")
	eq(str(Economy.current_goal(s)["id"]), "val_10m", "current goal advances to valuation")
	var count_before: int = s["goals_done"].size()
	Economy.check_goals(s)
	eq(s["goals_done"].size(), count_before, "goals are not awarded twice")
	return true

func test_save_roundtrip() -> bool:
	var s: Dictionary = make_dc("moscow", 5000000.0)
	var c: Dictionary = Economy.center_at(s, "moscow")
	Economy.buy_gpu(s, "moscow", "vtx1000")
	Economy.buy_cooling(s, "moscow")
	Economy.expand_center(s, "moscow")
	Economy.deploy_center(s, "tokyo")
	Economy.step(s, 3.0)
	var path: String = "user://test_save_roundtrip.json"
	ok(SaveGame.save_game(s, path), "save ok")
	ok(SaveGame.has_save(path), "save file exists")
	var loaded: Dictionary = SaveGame.load_game(path)
	almost(float(loaded["cash"]), float(s["cash"]), "cash persists")
	eq(loaded["difficulty"], s["difficulty"], "difficulty persists")
	eq(loaded["centers"].size(), 2, "centers persist")
	var lc: Dictionary = Economy.center_at(loaded, "moscow")
	eq(int(lc["level"]), 2, "level persists as int")
	eq(int(lc["cooling_bought"]), 1, "cooling_bought persists as int")
	eq(int(lc["gpus"].get("vtx1000", 0)), 1, "gpus persist")
	almost(float(lc["invested"]), float(c["invested"]), "invested persists")
	ok(loaded["events"].is_empty(), "events are not saved")
	ok(typeof(loaded["rnd_points"]) == TYPE_INT, "rnd_points is an int after load")
	# roundtrip is stable
	ok(SaveGame.save_game(loaded, path), "second save ok")
	var again: Dictionary = SaveGame.load_game(path)
	almost(float(again["cash"]), float(loaded["cash"]), "cash stable across roundtrips")
	SaveGame.delete_save(path)

	# Corrupted / hostile input is sanitized
	var junk: Dictionary = SaveGame.sanitize({
		"difficulty": "godmode",
		"cash": "a lot",
		"centers": [
			{"city": "atlantis", "level": 1},
			{"city": "tokyo", "level": 99, "gpus": {"vtx1000": 2, "rtx9090": 5}, "cooling_bought": -4},
			{"city": "tokyo", "level": 1},
		],
		"goals_done": "nope",
	})
	eq(junk["difficulty"], "normal", "unknown difficulty sanitized")
	eq(junk["centers"].size(), 1, "unknown and duplicate cities dropped")
	eq(int(Economy.center_at(junk, "tokyo")["level"]), Catalog.MAX_LEVEL, "level clamped")
	eq(int(Economy.center_at(junk, "tokyo")["cooling_bought"]), 0, "negative cooling clamped")
	ok(not Economy.center_at(junk, "tokyo")["gpus"].has("rtx9090"), "unknown GPU dropped")
	eq(junk["goals_done"].size(), 0, "non-array goals sanitized")
	# Garbage file returns an empty dictionary instead of crashing
	var bad_path: String = "user://test_save_corrupt.json"
	var f: FileAccess = FileAccess.open(bad_path, FileAccess.WRITE)
	f.store_string("{ definitely not json")
	f.close()
	eq(SaveGame.load_game(bad_path).size(), 0, "corrupted save ignored")
	SaveGame.delete_save(bad_path)

	# Atomic-style writes: the previous good save survives as .bak and is used if the main file breaks.
	var p2: String = "user://test_save_backup.json"
	SaveGame.delete_save(p2)
	var s1: Dictionary = Economy.new_state("normal")
	s1["cash"] = 111111.0
	ok(SaveGame.save_game(s1, p2), "save A")
	var s2: Dictionary = Economy.new_state("normal")
	s2["cash"] = 222222.0
	ok(SaveGame.save_game(s2, p2), "save B")
	ok(FileAccess.file_exists(p2 + ".bak"), "previous save kept as .bak")
	almost(float(SaveGame.load_game(p2)["cash"]), 222222.0, "newest save loads")
	var fb: FileAccess = FileAccess.open(p2, FileAccess.WRITE)
	fb.store_string("garbage, not json")
	fb.close()
	almost(float(SaveGame.load_game(p2)["cash"]), 111111.0, "corrupted main file falls back to .bak")
	var fn: FileAccess = FileAccess.open(p2, FileAccess.WRITE)
	fn.store_string(JSON.stringify({"version": 999, "difficulty": "normal", "cash": 5.0}))
	fn.close()
	almost(float(SaveGame.load_game(p2)["cash"]), 111111.0, "save from a newer version is refused, backup used")
	SaveGame.delete_save(p2)
	ok(not FileAccess.file_exists(p2) and not FileAccess.file_exists(p2 + ".bak") and not FileAccess.file_exists(p2 + ".tmp"),
		"delete_save removes main, backup and temp files")
	# Huge / NaN-ish values never reach the runtime state.
	var weird: Dictionary = SaveGame.sanitize({"difficulty": "normal", "cash": INF, "rnd_timer": -5.0})
	ok(is_finite(float(weird["cash"])), "non-finite cash replaced with the starting balance")
	almost(float(weird["rnd_timer"]), 0.0, "negative R&D timer becomes idle, not a free cycle")
	var weird2: Dictionary = SaveGame.sanitize({"difficulty": "normal", "rnd_timer": 99999.0})
	almost(float(weird2["rnd_timer"]), Balance.RND_CYCLE, "R&D timer clamped to one cycle length")

	# v1 -> v2 migration: the old free passive R&D timer is cancelled, points and cash are kept.
	var old_path: String = "user://test_save_v1.json"
	SaveGame.delete_save(old_path)
	var old_file: FileAccess = FileAccess.open(old_path, FileAccess.WRITE)
	old_file.store_string(JSON.stringify({
		"version": 1, "difficulty": "normal", "cash": 123456.0, "centers": [],
		"rnd_points": 4, "rnd_timer": 90.0, "goals_done": ["first_dc"],
	}))
	old_file.close()
	var migrated: Dictionary = SaveGame.load_game(old_path)
	almost(float(migrated["cash"]), 123456.0, "v1 cash kept")
	eq(int(migrated["rnd_points"]), 4, "v1 R&D points kept")
	almost(float(migrated["rnd_timer"]), 0.0, "v1 free passive R&D timer cancelled on migration")
	ok(migrated["goals_done"].has("first_dc"), "v1 goals kept")
	SaveGame.delete_save(old_path)
	# A current-version save with an active cycle keeps its timer.
	var cur_path: String = "user://test_save_v2.json"
	SaveGame.delete_save(cur_path)
	var cur: Dictionary = Economy.new_state("normal")
	cur["cash"] = 100000.0
	Economy.start_research(cur)
	SaveGame.save_game(cur, cur_path)
	almost(float(SaveGame.load_game(cur_path)["rnd_timer"]), 180.0, "v2 active research cycle persists")
	SaveGame.delete_save(cur_path)
	return true

func test_format_helpers() -> bool:
	eq(Fmt.money(0.0), "$0", "zero money")
	eq(Fmt.money(999.4), "$999", "hundreds")
	eq(Fmt.money(1234.5), "$1.23K", "thousands")
	eq(Fmt.money(12345.0), "$12.3K", "tens of thousands")
	eq(Fmt.money(123456.0), "$123K", "hundreds of thousands")
	eq(Fmt.money(1500000.0), "$1.50M", "millions")
	eq(Fmt.money(-56000.0), "-$56.0K", "negative money")
	eq(Fmt.money_signed(242.7), "+$243", "signed money")
	eq(Fmt.rate(242.7), "+$243/с", "positive rate")
	eq(Fmt.rate(-45.3), "-$45.3/с", "negative rate")
	eq(Fmt.rate(0.0), "$0/с", "zero rate")
	eq(Fmt.tps(0.0), "0 TPS", "zero TPS")
	eq(Fmt.tps(1.2), "1.20K TPS", "TPS below 10K")
	eq(Fmt.tps(12.5), "12.5K TPS", "TPS below 100K")
	eq(Fmt.tps(123.4), "123K TPS", "TPS below 1M")
	eq(Fmt.tps(1234.0), "1.23M TPS", "TPS above 1M")
	eq(Fmt.duration(180.0), "3:00", "duration minutes")
	eq(Fmt.duration(65.0), "1:05", "duration pads seconds")
	eq(Fmt.heat_k(4.0), "4.00K", "small heat")
	eq(Fmt.heat_k(12.0), "12.0K", "medium heat")
	eq(Fmt.heat_k(123.4), "123K", "big heat")
	eq(Fmt.plural(1, ["дата-центр", "дата-центра", "дата-центров"]), "дата-центр", "plural one")
	eq(Fmt.plural(3, ["дата-центр", "дата-центра", "дата-центров"]), "дата-центра", "plural few")
	eq(Fmt.plural(11, ["дата-центр", "дата-центра", "дата-центров"]), "дата-центров", "plural many")
	eq(Fmt.plural(21, ["дата-центр", "дата-центра", "дата-центров"]), "дата-центр", "plural 21")
	return true
