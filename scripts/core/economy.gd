extends RefCounted
## Pure game rules. The whole game state is a plain Dictionary, so saving is just JSON.
## Every function is deterministic and has no scene dependencies (see tests/run_tests.gd).
##
## Hardcore pillars implemented here:
##  - heat above cooling throttles effective TPS (steeper curve on Hardcore);
##  - every DC pays rent/power/cooling upkeep, an empty DC is a slow bleed;
##  - debt below the difficulty limit makes creditors seize your worst assets;
##  - selling a DC returns only part of what was invested;
##  - there is NO offline income: cash only changes inside step().

const Catalog = preload("res://scripts/core/catalog.gd")
const Balance = preload("res://scripts/core/balance.gd")
const Fmt = preload("res://scripts/core/fmt.gd")

const EPS := 0.0001


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

static func new_state(difficulty_id: String) -> Dictionary:
	var diff: Dictionary = Balance.difficulty(difficulty_id)
	return {
		"version": 1,
		"difficulty": str(diff["id"]),
		"cash": float(diff["start_cash"]),
		"centers": [],
		"rnd_points": 0,
		"rnd_timer": 0.0,  # seconds left in the paid research cycle; 0 = idle, nothing ticks by itself
		"play_time": 0.0,
		"total_earned": 0.0,
		"goals_done": [],
		"events": [],
	}


static func diff_of(state: Dictionary) -> Dictionary:
	return Balance.difficulty(str(state.get("difficulty", "normal")))


static func _emit(state: Dictionary, kind: String, text: String) -> void:
	if not state.has("events"):
		state["events"] = []
	state["events"].append({"kind": kind, "text": text})


static func drain_events(state: Dictionary) -> Array:
	var out: Array = state.get("events", [])
	state["events"] = []
	return out


static func _round100(x: float) -> float:
	return round(x / 100.0) * 100.0


# ---------------------------------------------------------------------------
# Lookups
# ---------------------------------------------------------------------------

static func center_at(state: Dictionary, city_id: String) -> Dictionary:
	for c in state["centers"]:
		if c["city"] == city_id:
			return c
	return {}


static func is_occupied(state: Dictionary, city_id: String) -> bool:
	return not center_at(state, city_id).is_empty()


static func gpu_count(center: Dictionary) -> int:
	var n: int = 0
	for gid in center["gpus"]:
		n += int(center["gpus"][gid])
	return n


# ---------------------------------------------------------------------------
# Costs
# ---------------------------------------------------------------------------

static func deploy_cost(state: Dictionary) -> float:
	var diff: Dictionary = diff_of(state)
	var n: int = state["centers"].size()
	return _round100(Balance.DEPLOY_BASE_COST * pow(Balance.DEPLOY_COST_GROWTH, n) * float(diff["deploy_cost_mult"]))


static func cooling_upgrade_cost(center: Dictionary, diff: Dictionary) -> float:
	var bought: int = int(center["cooling_bought"])
	return _round100(Balance.COOLING_UPGRADE_BASE_COST * pow(Balance.COOLING_UPGRADE_GROWTH, bought) * float(diff["cooling_cost_mult"]))


static func expand_cost(center: Dictionary, diff: Dictionary) -> float:
	var lvl: int = int(center["level"])
	if lvl >= Catalog.MAX_LEVEL:
		return -1.0
	var base: float = float(Catalog.level(lvl)["expand_cost"])
	return _round100(base * float(diff["expand_cost_mult"]))


static func sell_refund(center: Dictionary, diff: Dictionary) -> float:
	return _round100(float(center["invested"]) * float(diff["sell_refund"]))


# ---------------------------------------------------------------------------
# Metrics
# ---------------------------------------------------------------------------

static func metrics(center: Dictionary, diff: Dictionary) -> Dictionary:
	var city: Dictionary = Catalog.city(str(center["city"]))
	var lvl: int = int(center["level"])
	var spec: Dictionary = Catalog.level(lvl)
	var slots: int = int(spec["slots"])
	var gcount: int = 0
	var tps_nom: float = 0.0
	var power_mw: float = 0.0
	var gpu_upkeep: float = 0.0
	var heat_k: float = 0.0
	for gid in center["gpus"]:
		var n: int = int(center["gpus"][gid])
		if n <= 0:
			continue
		var g: Dictionary = Catalog.gpu(str(gid))
		if g.is_empty():
			continue
		gcount += n
		tps_nom += float(g["tps"]) * n
		power_mw += float(g["power"]) * n
		gpu_upkeep += float(g["upkeep"]) * n
		heat_k += float(g["heat"]) * n
	heat_k *= float(diff["heat_mult"])

	var cool_mult: float = float(diff["cooling_mult"])
	var base_cool: float = float(spec["base_cooling"]) * cool_mult
	var cool: float = base_cool + float(center["cooling_bought"]) * Balance.COOLING_STEP * cool_mult
	var cap: float = float(spec["cooling_cap"]) * cool_mult

	var build_left: float = maxf(0.0, float(center["build_remaining"]))
	var online: bool = build_left <= EPS

	var eff: float = 0.0
	if online:
		if heat_k <= cool + EPS or heat_k <= 0.0:
			eff = 1.0
		else:
			eff = pow(cool / heat_k, float(diff["overheat_exp"]))
	var tps_eff: float = tps_nom * eff

	var power_cost: float = power_mw * Balance.POWER_PRICE * float(diff["power_cost_mult"]) * float(city.get("power", 1.0))
	var cooling_upkeep: float = (cool * Balance.COOLING_UPKEEP) if (gcount > 0 and online) else 0.0
	var base_upkeep: float = Balance.DC_BASE_UPKEEP

	var revenue: float = 0.0
	var upkeep: float = base_upkeep
	if online:
		revenue = tps_eff * Balance.TOKEN_RATE * float(diff["revenue_mult"])
		upkeep = power_cost + gpu_upkeep + cooling_upkeep + base_upkeep

	return {
		"online": online,
		"build_remaining": build_left,
		"gpu_count": gcount,
		"slots": slots,
		"level": lvl,
		"level_name": str(spec["name"]),
		"city": city,
		"tps_nominal": tps_nom,
		"tps": tps_eff,
		"efficiency": eff,
		"heat": heat_k,
		"cooling": cool,
		"cooling_cap": cap,
		"power_mw": power_mw,
		"power_cost": power_cost,
		"gpu_upkeep": gpu_upkeep,
		"cooling_upkeep": cooling_upkeep,
		"base_upkeep": base_upkeep,
		"revenue": revenue,
		"upkeep": upkeep,
		"net": revenue - upkeep,
	}


static func totals(state: Dictionary) -> Dictionary:
	var diff: Dictionary = diff_of(state)
	var t: Dictionary = {
		"tps_nominal": 0.0, "tps": 0.0, "revenue": 0.0, "upkeep": 0.0, "net": 0.0,
		"power_mw": 0.0, "heat": 0.0, "cooling": 0.0,
		"dc_count": 0, "online_count": 0, "building_count": 0, "overheat_count": 0,
		"invested": 0.0, "valuation": 0.0,
	}
	for c in state["centers"]:
		var m: Dictionary = metrics(c, diff)
		t["tps_nominal"] += float(m["tps_nominal"])
		t["tps"] += float(m["tps"])
		t["revenue"] += float(m["revenue"])
		t["upkeep"] += float(m["upkeep"])
		t["net"] += float(m["net"])
		t["power_mw"] += float(m["power_mw"])
		t["heat"] += float(m["heat"])
		t["cooling"] += float(m["cooling"])
		t["dc_count"] += 1
		t["invested"] += float(c["invested"])
		if m["online"]:
			t["online_count"] += 1
			if float(m["efficiency"]) < 0.999:
				t["overheat_count"] += 1
		else:
			t["building_count"] += 1
	t["valuation"] = float(state["cash"]) + float(t["invested"]) * Balance.VALUATION_INVESTED + float(t["tps"]) * Balance.VALUATION_TPS
	return t


static func rnd_progress(state: Dictionary) -> float:
	## 0.0 when no research cycle is running; otherwise 0..1 progress of the current cycle.
	if not research_active(state):
		return 0.0
	return clampf(1.0 - float(state.get("rnd_timer", 0.0)) / Balance.RND_CYCLE, 0.0, 1.0)


# ---------------------------------------------------------------------------
# R&D: research cycles are started manually and paid for up front.
# Nothing "researches itself" while the player has not invested in it.
# ---------------------------------------------------------------------------

static func research_active(state: Dictionary) -> bool:
	return float(state.get("rnd_timer", 0.0)) > EPS


static func research_cost(state: Dictionary) -> float:
	var points: int = int(state.get("rnd_points", 0))
	return _round100(Balance.RND_BASE_COST * pow(Balance.RND_COST_GROWTH, points))


static func can_start_research(state: Dictionary) -> Dictionary:
	if research_active(state):
		return _no("Исследование уже идёт")
	var cost: float = research_cost(state)
	if float(state["cash"]) + EPS < cost:
		return _no("Не хватает %s" % Fmt.money(cost - float(state["cash"])))
	return _ok()


static func start_research(state: Dictionary) -> Dictionary:
	var chk: Dictionary = can_start_research(state)
	if not chk["ok"]:
		return chk
	var cost: float = research_cost(state)
	state["cash"] = float(state["cash"]) - cost
	state["rnd_timer"] = Balance.RND_CYCLE
	_emit(state, "info", "R&D: исследование запущено • %s, готово через %s" % [Fmt.money(cost), Fmt.duration(Balance.RND_CYCLE)])
	check_goals(state)
	return _ok()


# ---------------------------------------------------------------------------
# Validation ("can I do this?")
# ---------------------------------------------------------------------------

static func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func can_deploy(state: Dictionary, city_id: String) -> Dictionary:
	if Catalog.city(city_id).is_empty():
		return _no("Неизвестный город")
	if is_occupied(state, city_id):
		return _no("В этом городе уже есть дата-центр")
	var cost: float = deploy_cost(state)
	if float(state["cash"]) + EPS < cost:
		return _no("Не хватает %s" % Fmt.money(cost - float(state["cash"])))
	return _ok()


static func can_buy_gpu(state: Dictionary, city_id: String, gpu_id: String) -> Dictionary:
	var center: Dictionary = center_at(state, city_id)
	if center.is_empty():
		return _no("Нет дата-центра")
	var g: Dictionary = Catalog.gpu(gpu_id)
	if g.is_empty():
		return _no("Неизвестная видеокарта")
	var diff: Dictionary = diff_of(state)
	var m: Dictionary = metrics(center, diff)
	if int(m["gpu_count"]) >= int(m["slots"]):
		return _no("Нет свободных слотов — расширь DC")
	var cost: float = float(g["cost"])
	if float(state["cash"]) + EPS < cost:
		return _no("Не хватает %s" % Fmt.money(cost - float(state["cash"])))
	return _ok()


static func can_buy_cooling(state: Dictionary, city_id: String) -> Dictionary:
	var center: Dictionary = center_at(state, city_id)
	if center.is_empty():
		return _no("Нет дата-центра")
	var diff: Dictionary = diff_of(state)
	var m: Dictionary = metrics(center, diff)
	var step: float = Balance.COOLING_STEP * float(diff["cooling_mult"])
	if float(m["cooling"]) + step > float(m["cooling_cap"]) + EPS:
		return _no("Достигнут лимит охлаждения для Lv.%d" % int(center["level"]))
	var cost: float = cooling_upgrade_cost(center, diff)
	if float(state["cash"]) + EPS < cost:
		return _no("Не хватает %s" % Fmt.money(cost - float(state["cash"])))
	return _ok()


static func can_expand(state: Dictionary, city_id: String) -> Dictionary:
	var center: Dictionary = center_at(state, city_id)
	if center.is_empty():
		return _no("Нет дата-центра")
	var diff: Dictionary = diff_of(state)
	var m: Dictionary = metrics(center, diff)
	if not m["online"]:
		return _no("Объект ещё строится")
	if int(center["level"]) >= Catalog.MAX_LEVEL:
		return _no("Максимальный уровень")
	var cost: float = expand_cost(center, diff)
	if float(state["cash"]) + EPS < cost:
		return _no("Не хватает %s" % Fmt.money(cost - float(state["cash"])))
	return _ok()


static func can_sell_center(state: Dictionary, city_id: String) -> Dictionary:
	if center_at(state, city_id).is_empty():
		return _no("Нет дата-центра")
	return _ok()


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

static func deploy_center(state: Dictionary, city_id: String) -> Dictionary:
	var chk: Dictionary = can_deploy(state, city_id)
	if not chk["ok"]:
		return chk
	var diff: Dictionary = diff_of(state)
	var cost: float = deploy_cost(state)
	state["cash"] = float(state["cash"]) - cost
	var center: Dictionary = {
		"city": city_id,
		"level": 1,
		"gpus": {},
		"cooling_bought": 0,
		"build_remaining": Balance.DEPLOY_TIME,
		"invested": cost,
	}
	state["centers"].append(center)
	_emit(state, "info", "Стройка: «%s» • запуск через %d с" % [Catalog.city(city_id)["name"], int(Balance.DEPLOY_TIME)])
	check_goals(state)
	return _ok()


static func buy_gpu(state: Dictionary, city_id: String, gpu_id: String) -> Dictionary:
	var chk: Dictionary = can_buy_gpu(state, city_id, gpu_id)
	if not chk["ok"]:
		return chk
	var center: Dictionary = center_at(state, city_id)
	var g: Dictionary = Catalog.gpu(gpu_id)
	var cost: float = float(g["cost"])
	state["cash"] = float(state["cash"]) - cost
	center["gpus"][gpu_id] = int(center["gpus"].get(gpu_id, 0)) + 1
	center["invested"] = float(center["invested"]) + cost
	check_goals(state)
	return _ok()


static func buy_cooling(state: Dictionary, city_id: String) -> Dictionary:
	var chk: Dictionary = can_buy_cooling(state, city_id)
	if not chk["ok"]:
		return chk
	var center: Dictionary = center_at(state, city_id)
	var diff: Dictionary = diff_of(state)
	var cost: float = cooling_upgrade_cost(center, diff)
	state["cash"] = float(state["cash"]) - cost
	center["cooling_bought"] = int(center["cooling_bought"]) + 1
	center["invested"] = float(center["invested"]) + cost
	check_goals(state)
	return _ok()


static func expand_center(state: Dictionary, city_id: String) -> Dictionary:
	var chk: Dictionary = can_expand(state, city_id)
	if not chk["ok"]:
		return chk
	var center: Dictionary = center_at(state, city_id)
	var diff: Dictionary = diff_of(state)
	var cost: float = expand_cost(center, diff)
	state["cash"] = float(state["cash"]) - cost
	center["level"] = int(center["level"]) + 1
	center["invested"] = float(center["invested"]) + cost
	var spec: Dictionary = Catalog.level(int(center["level"]))
	_emit(state, "good", "«%s»: Lv.%d %s • %d слотов, лимит охлаждения %s" % [
		Catalog.city(city_id)["name"], int(center["level"]), str(spec["name"]),
		int(spec["slots"]), Fmt.heat_k(float(spec["cooling_cap"]) * float(diff["cooling_mult"])),
	])
	check_goals(state)
	return _ok()


static func sell_center(state: Dictionary, city_id: String) -> Dictionary:
	var chk: Dictionary = can_sell_center(state, city_id)
	if not chk["ok"]:
		return chk
	var diff: Dictionary = diff_of(state)
	var center: Dictionary = center_at(state, city_id)
	var refund: float = sell_refund(center, diff)
	state["centers"].erase(center)
	state["cash"] = float(state["cash"]) + refund
	_emit(state, "warn", "DC «%s» снесён • возврат %s (%d%% вложений)" % [
		Catalog.city(city_id)["name"], Fmt.money(refund), roundi(float(diff["sell_refund"]) * 100.0),
	])
	check_goals(state)
	return _ok()


# ---------------------------------------------------------------------------
# Simulation tick
# ---------------------------------------------------------------------------

static func step(state: Dictionary, dt: float) -> void:
	if dt <= 0.0:
		return
	var diff: Dictionary = diff_of(state)
	state["play_time"] = float(state.get("play_time", 0.0)) + dt

	# R&D only runs an already paid cycle. When it finishes, it stops: the next cycle
	# must be started (and paid for) by the player again.
	if float(state["rnd_timer"]) > 0.0:
		state["rnd_timer"] = maxf(0.0, float(state["rnd_timer"]) - dt)
		if float(state["rnd_timer"]) <= EPS:
			state["rnd_timer"] = 0.0
			state["rnd_points"] = int(state["rnd_points"]) + 1
			_emit(state, "good", "R&D: исследование завершено, +1 очко (всего %d)" % int(state["rnd_points"]))

	# Construction timers.
	for c in state["centers"]:
		var left: float = float(c["build_remaining"])
		if left > 0.0:
			left = maxf(0.0, left - dt)
			c["build_remaining"] = left
			if left <= EPS:
				_emit(state, "good", "DC «%s» введён в эксплуатацию" % Catalog.city(str(c["city"]))["name"])

	# Money only moves here: never offline, never in the UI layer.
	var t: Dictionary = totals(state)
	state["cash"] = float(state["cash"]) + float(t["net"]) * dt
	state["total_earned"] = float(state.get("total_earned", 0.0)) + maxf(0.0, float(t["revenue"])) * dt

	_handle_debt(state, diff)
	check_goals(state)


static func _handle_debt(state: Dictionary, diff: Dictionary) -> void:
	var limit: float = float(diff["debt_limit"])
	var guard: int = 0
	while float(state["cash"]) < limit and guard < 64:
		guard += 1
		if not state["centers"].is_empty():
			# Creditors take the least profitable DC first (ties: the newest one).
			var worst_i: int = -1
			var worst_net: float = INF
			for i in state["centers"].size():
				var m: Dictionary = metrics(state["centers"][i], diff)
				if float(m["net"]) <= worst_net + EPS:
					worst_net = float(m["net"])
					worst_i = i
			var c: Dictionary = state["centers"][worst_i]
			var salvage: float = _round100(float(c["invested"]) * float(diff["seize_refund"]))
			var city_name: String = str(Catalog.city(str(c["city"]))["name"])
			state["centers"].remove_at(worst_i)
			state["cash"] = float(state["cash"]) + salvage
			_emit(state, "bad", "Кредиторы изъяли DC «%s» в счёт долга (+%s)" % [city_name, Fmt.money(salvage)])
		else:
			# Nothing left to seize: full bankruptcy, same difficulty, city choice again.
			var fresh: Dictionary = new_state(str(state["difficulty"]))
			for k in fresh.keys():
				state[k] = fresh[k]
			_emit(state, "bad", "Банкротство: кредиторы забрали всё, новая попытка — выбери город заново")
			break


# ---------------------------------------------------------------------------
# Goals
# ---------------------------------------------------------------------------

static func check_goals(state: Dictionary) -> Array:
	var newly: Array = []
	var done: Array = state["goals_done"]
	var t: Dictionary = totals(state)
	for g in Balance.GOALS:
		if done.has(str(g["id"])):
			continue
		var reached: bool = false
		if g["type"] == "dc":
			reached = int(t["dc_count"]) >= int(g["value"])
		elif g["type"] == "research":
			reached = int(state.get("rnd_points", 0)) >= int(g["value"])
		elif g["type"] == "valuation":
			reached = float(t["valuation"]) >= float(g["value"])
		if reached:
			done.append(str(g["id"]))
			newly.append(str(g["id"]))
			_emit(state, "good", "Цель достигнута: %s" % str(g["text"]))
	return newly


static func current_goal(state: Dictionary) -> Dictionary:
	var done: Array = state.get("goals_done", [])
	for g in Balance.GOALS:
		if not done.has(str(g["id"])):
			return g
	return {}
