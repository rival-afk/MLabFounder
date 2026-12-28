# AGENTS.md — правила разработки MLab Founder

Нативная игра на Godot 4.7.2 (GDScript, GL Compatibility). Прочитай этот файл перед изменениями.

## Команды

```bash
godot --headless --path . --import                                  # после свежего клона / новых ассетов
godot --headless --path . --script res://tests/run_tests.gd         # юнит-тесты правил (должно быть RESULT: N passed, 0 failed)
godot --headless --path . --script res://tests/test_ui_layout.gd    # раскладка на 1600x900, 1280x720, 1120x700, 1920x1080
godot --headless --path . --script res://tests/test_flow.gd         # сквозной сценарий первой сессии (бэкапит и возвращает user://save.json*)
godot --path .                                                      # запуск игры
godot --path . -- --shot=docs/screens/panel.png --demo=panel --shot-delay=1.0   # скриншот без ручного тыканья
godot --headless --path . --export-release "Windows Desktop" build/windows/MLabFounder.exe
```

На Windows бинарник Godot — `F:\progs\godot\Godot_v4.7.2-stable_win64_console.exe` (консольная версия для логов). Шаблоны экспорта 4.7.2 лежат в `%APPDATA%\Godot\export_templates\4.7.2.stable\`.

## Архитектура

- `scripts/core/` — чистые правила, без сцены и UI: `balance.gd` (все числа и сложности), `catalog.gd` (города, магистрали, GPU, уровни), `economy.gd` (метрики, действия `can_*`/`*`, `step`, долг, цели), `save.gd` (JSON + `.bak` + санитизация), `fmt.gd` (формат чисел).
- `scripts/ui/` — только отображение: `ui_kit.gd` (палитра, шрифты, тема, хелперы), `icons.gd` (inline SVG), `map_view.gd` (кастомная отрисовка карты), `hud.gd` (топбар, сайдбар, статусы, тикер, тосты), `site_panel.gd` (панель площадки), `modal.gd` (старт, инфо, настройки, подтверждения).
- `scripts/main.gd` — склейка: цикл `_process`, сигналы, автосохранение, dev-режим скриншотов.
- Сцены: только `scenes/main.tscn` (один `Control` со скриптом); весь UI строится кодом. Не добавляйте ручные `.tscn`-простыни без необходимости.
- Состояние — обычный `Dictionary` (`Economy.new_state`). UI никогда не меняет деньги/центры напрямую: только через `Economy.*` и сигнал `site_panel.action`.

## Правила игры (не нарушать)

- **Никакого доната**: ни премиум-валюты, ни ускорений за деньги, ни VIP, ни кейсов, ни платных рероллов. Всё, что было за Robux, — удалено или зарабатывается.
- **Офлайн-дохода нет**: деньги меняются только в `Economy.step`. `saved_at` не начисляет доход.
- **Хардкор**: перегрев режет выработку; пустой DC платит аренду; продажа возвращает часть вложений; долг ниже лимита → изъятие активов → банкротство (сброс на той же сложности).
- **Две сложности** (`normal`, `hardcore`) задаются только в `balance.gd::DIFFICULTIES`; все множители применяются в `economy.gd`.
- Все цены и возвраты округляются до $100 (`_round100`).
- Баланс меняете — обновите `docs/DESIGN.md` и тесты.

## Правила кода

- GDScript со статической типизацией там, где это не мешает (`var x: int = 0`, `-> Dictionary`). Скрипты ядра подключаются через `preload`, а не только через `class_name`.
- Никаких `assert()` в тестовых раннерах: считаем ошибки и выходим с `quit(1)`. Каждый тест возвращает `true` в конце, раннер падает, если `call(t) != true`.
- Тема — одна (`UiKit.build_theme()`), вариации типов (`PrimaryButton`, `Card`, `SitePanel`, …). Инлайновые `add_theme_*_override` — только для точечных исключений.
- Иконки — только из `icons.gd` (SVG-пути, штрих 1.8), без эмодзи. Цвет иконки = цвет текста.
- Копирайт-правила (unslop): sentence case, без восклицаний и точек в коротких строках/кнопках/тостах, абзацы из нескольких предложений — с точками. Числа — mono-шрифтом, один формат.
- Спасительные пути: `res://` только для чтения; сохранения — в `user://`. События (`events`) в файл не пишутся.
- Не тащить тяжёлые зависимости и сетевые вызовы в рантайм.

## Тесты и приёмка

1. `--import` без `SCRIPT ERROR|ERROR|Parse Error` в логе.
2. `run_tests.gd` → `RESULT: N passed, 0 failed`.
3. `test_ui_layout.gd` → `UI layout: 0 failed` (контролы вне `ScrollContainer` не вылезают за экран; стартовая модалка помещается).
4. `test_flow.gd` → `FLOW RESULT: N passed, 0 failed`.
5. Для визуальных изменений — переснять затронутые скриншоты (`--shot=... --demo=...`) и посмотреть их глазами.
6. Для релиза — экспортнуть exe и прогнать его с `-- --shot=<tmp> --demo=panel` (release-сборка не пишет `SCRIPT ERROR` в лог, поэтому проверяем результат по скриншоту).

CI: `.github/workflows/ci.yml` (Godot 4.7.2, те же три набора + Grep по логам).

## Ресурсы и приёмы, которые мы используем

- **unslop** (CC BY 4.0, Damir Sokolovsky) — аудит интерфейса и направление: см. `docs/ART_DIRECTION.md`.
- **awesome-gamedev-agent-skills**: `godot-ui-control` (якоря/контейнеры, headless-проверка раскладки), `godot-gdscript-headless-testing` (раннер с реальным кодом выхода, grep по логам в CI), `godot-export` (шаблоны, `flush_stdout_on_print`, проверка релиза), `save-systems` (атомарная запись, `.bak`, версии).
- **awesome-opus-game-art-styles** — стилевые опоры: spot-colour, vector-wireframe, bureaucratic.
- **vex** — пайплайн векторных ассетов как кода на будущее (v0.2+), в v0.1 не подключён.
