extends RefCounted
## Balance constants and difficulty modifiers.
## Units: money in $, time in seconds, TPS in K tokens/s, heat/cooling in K, power in MW.
## No offline income anywhere: the world only ticks while the game is running.

const TOKEN_RATE := 240.0              # $/s per 1K effective TPS
const POWER_PRICE := 380.0             # $/s per MW at city multiplier 1.0
const COOLING_UPKEEP := 4.0            # $/s per K of installed cooling (only when DC has GPUs)
const DC_BASE_UPKEEP := 10.0           # $/s for any existing DC (standby rent, paid even when empty)

const DEPLOY_BASE_COST := 15000.0      # first DC
const DEPLOY_COST_GROWTH := 1.6        # each next DC costs this much more
const DEPLOY_TIME := 15.0              # seconds of construction

const COOLING_STEP := 4.0              # K of cooling per upgrade
const COOLING_UPGRADE_BASE_COST := 18000.0
const COOLING_UPGRADE_GROWTH := 1.38

const RND_CYCLE := 180.0               # seconds per research cycle
const RND_BASE_COST := 25000.0         # price of the first research cycle (paid up front, never automatic)
const RND_COST_GROWTH := 1.35          # each next point costs this much more
const VALUATION_TPS := 200.0           # $ of valuation per 1K effective TPS
const VALUATION_INVESTED := 1.25       # multiplier for invested capital

const DIFFICULTY_ORDER := ["normal", "hardcore"]

const DIFFICULTIES := {
	"normal": {
		"id": "normal",
		"name": "Обычная",
		"tagline": "Честный тайкун: тепло душит выработку, издержки съедают прибыль.",
		"start_cash": 60000.0,
		"power_cost_mult": 1.0,
		"heat_mult": 1.0,
		"cooling_mult": 1.0,
		"revenue_mult": 1.0,
		"deploy_cost_mult": 1.0,
		"cooling_cost_mult": 1.0,
		"expand_cost_mult": 1.0,
		"sell_refund": 0.45,
		"seize_refund": 0.30,
		"debt_limit": -50000.0,
		"overheat_exp": 1.0,
		"perks": [
			"Старт: $60 000",
			"Перегрев душит выработку линейно",
			"Кредиторы забирают убыточные DC при долге ниже −$50 000",
		],
	},
	"hardcore": {
		"id": "hardcore",
		"name": "Хардкор",
		"tagline": "Дороже электричество, жарче железо, злее перегрев и кредиторы.",
		"start_cash": 50000.0,
		"power_cost_mult": 1.35,
		"heat_mult": 1.25,
		"cooling_mult": 0.85,
		"revenue_mult": 0.9,
		"deploy_cost_mult": 1.3,
		"cooling_cost_mult": 1.25,
		"expand_cost_mult": 1.25,
		"sell_refund": 0.30,
		"seize_refund": 0.15,
		"debt_limit": -15000.0,
		"overheat_exp": 1.5,
		"perks": [
			"Старт: $50 000",
			"Электричество +35%, тепло +25%, охлаждение −15%",
			"Выручка −10%, расширение и охлаждение дороже",
			"Долг допустим только до −$15 000, кредиторы безжалостны",
		],
	},
}

## Milestones shown as the "goal" chip and toasted on completion.
const GOALS := [
	{"id": "first_dc", "text": "Разверни первый дата-центр", "type": "dc", "value": 1},
	{"id": "first_research", "text": "Заверши первое исследование R&D", "type": "research", "value": 1},
	{"id": "val_500k", "text": "Оценка $500K", "type": "valuation", "value": 500000.0},
	{"id": "val_2m", "text": "Оценка $2M", "type": "valuation", "value": 2000000.0},
	{"id": "val_10m", "text": "Оценка $10M", "type": "valuation", "value": 10000000.0},
	{"id": "val_50m", "text": "Оценка $50M", "type": "valuation", "value": 50000000.0},
	{"id": "val_250m", "text": "Оценка $250M", "type": "valuation", "value": 250000000.0},
	{"id": "val_1b", "text": "Оценка $1B", "type": "valuation", "value": 1000000000.0},
]

## Rotating bottom ticker lines.
const TICKER := [
	"Перегрев — главный враг: если тепло больше охлаждения, выработка падает.",
	"Никаких донатов, VIP и платных рероллов. Только решения и математика.",
	"Свободный город на карте — кликни и разверни там дата-центр.",
	"Офлайн-дохода нет: пока игра закрыта, счётчик стоит.",
	"VTX 5000 греется на 11K — на Lv.1 он помещается только с максимальным охлаждением.",
	"Пустой дата-центр всё равно платит $10/с. Стройка ради стройки разоряет.",
	"Долг ниже лимита — кредиторы изымают худший актив. Хардкор не прощает.",
	"R&D само не идёт: открой «Технологии» или кликни по карточке R&D и оплати цикл исследований.",
	"Одно исследование — 3 минуты и одно очко R&D. Цена следующего цикла выше на 35%.",
	"Если исследование не запущено, ничего не капает. Это не инфляция, это твой выбор.",
	"Электричество в Москве и Ашберне дешевле, чем в Токио и Сиднее.",
	"Продажа DC возвращает лишь часть вложений. Думай перед расширением.",
]


static func difficulty(difficulty_id: String) -> Dictionary:
	return DIFFICULTIES.get(difficulty_id, DIFFICULTIES["normal"])


static func difficulty_name(difficulty_id: String) -> String:
	return str(difficulty(difficulty_id)["name"])
