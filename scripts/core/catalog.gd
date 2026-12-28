extends RefCounted
## Static game catalog: cities, backbone links, GPU models, data center levels.
## Pure data + tiny lookups. No state, no side effects.

const CITIES := [
	{"id": "tokyo", "name": "Токио", "country": "Япония", "lat": 35.68, "lon": 139.69, "power": 1.20},
	{"id": "singapore", "name": "Сингапур", "country": "Сингапур", "lat": 1.35, "lon": 103.82, "power": 1.15},
	{"id": "sydney", "name": "Сидней", "country": "Австралия", "lat": -33.87, "lon": 151.21, "power": 1.20},
	{"id": "mumbai", "name": "Мумбаи", "country": "Индия", "lat": 19.08, "lon": 72.88, "power": 1.05},
	{"id": "dubai", "name": "Дубай", "country": "ОАЭ", "lat": 25.20, "lon": 55.27, "power": 0.90},
	{"id": "moscow", "name": "Москва", "country": "Россия", "lat": 55.76, "lon": 37.62, "power": 0.70},
	{"id": "frankfurt", "name": "Франкфурт", "country": "Германия", "lat": 50.11, "lon": 8.68, "power": 1.10},
	{"id": "london", "name": "Лондон", "country": "Великобритания", "lat": 51.51, "lon": -0.13, "power": 1.15},
	{"id": "ashburn", "name": "Ашберн", "country": "США", "lat": 39.04, "lon": -77.49, "power": 0.90},
	{"id": "sanfrancisco", "name": "Сан-Франциско", "country": "США", "lat": 37.77, "lon": -122.42, "power": 1.15},
	{"id": "saopaulo", "name": "Сан-Паулу", "country": "Бразилия", "lat": -23.55, "lon": -46.63, "power": 0.95},
	{"id": "johannesburg", "name": "Йоханнесбург", "country": "ЮАР", "lat": -26.20, "lon": 28.05, "power": 1.00},
]

## Backbone / "магистрали" between hubs. Drawn on the map, active once both ends are online.
const LINKS := [
	["tokyo", "singapore"],
	["tokyo", "sanfrancisco"],
	["tokyo", "moscow"],
	["singapore", "sydney"],
	["singapore", "mumbai"],
	["mumbai", "dubai"],
	["mumbai", "johannesburg"],
	["mumbai", "moscow"],
	["dubai", "frankfurt"],
	["frankfurt", "moscow"],
	["frankfurt", "london"],
	["london", "ashburn"],
	["ashburn", "sanfrancisco"],
	["ashburn", "saopaulo"],
	["saopaulo", "johannesburg"],
]

## Data center GPUs. tps in K TPS, heat in K, power in MW, upkeep in $/s, cost in $.
const GPUS := {
	"vtx1000": {
		"id": "vtx1000", "name": "VTX 1000", "tier": 1,
		"cost": 30000.0, "tps": 1.2, "heat": 2.0, "power": 0.05, "upkeep": 6.0,
		"note": "Рабочая лошадка начального DC.",
	},
	"vtx3000": {
		"id": "vtx3000", "name": "VTX 3000", "tier": 2,
		"cost": 95000.0, "tps": 4.0, "heat": 5.0, "power": 0.15, "upkeep": 18.0,
		"note": "Больше TPS на слот, но греется вдвое сильнее.",
	},
	"vtx5000": {
		"id": "vtx5000", "name": "VTX 5000", "tier": 3,
		"cost": 260000.0, "tps": 11.5, "heat": 11.0, "power": 0.40, "upkeep": 48.0,
		"note": "Флагман. На Lv.1 помещается только один — и тот впритык.",
	},
}

const GPU_ORDER := ["vtx1000", "vtx3000", "vtx5000"]

## Data center levels. Lv.N uses LEVELS[N-1]. expand_cost < 0 means max level.
const LEVELS := [
	{"name": "Edge", "slots": 4, "base_cooling": 4.0, "cooling_cap": 12.0, "expand_cost": 600000.0},
	{"name": "Regional", "slots": 8, "base_cooling": 8.0, "cooling_cap": 32.0, "expand_cost": 1800000.0},
	{"name": "Hyperscale", "slots": 16, "base_cooling": 16.0, "cooling_cap": 72.0, "expand_cost": 5500000.0},
	{"name": "Mega", "slots": 32, "base_cooling": 32.0, "cooling_cap": 160.0, "expand_cost": 18000000.0},
	{"name": "Gigawatt", "slots": 64, "base_cooling": 64.0, "cooling_cap": 360.0, "expand_cost": -1.0},
]

const MAX_LEVEL := 5


static func city(city_id: String) -> Dictionary:
	for c in CITIES:
		if c["id"] == city_id:
			return c
	return {}


static func gpu(gpu_id: String) -> Dictionary:
	return GPUS.get(gpu_id, {})


static func level(level_num: int) -> Dictionary:
	var idx: int = clampi(level_num, 1, LEVELS.size()) - 1
	return LEVELS[idx]


static func level_name(level_num: int) -> String:
	return str(level(level_num).get("name", "?"))
