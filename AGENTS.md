# AGENTS.md — правила разработки DATACORE

Нативная игра на Godot 4.7.2 (GDScript, рендер Vulkan Mobile, MSAA 2D 4×). До v0.2 проект назывался MLab Founder; GitHub-репозиторий по-прежнему `rival-afk/MLabFounder`. Прочитай этот файл перед изменениями.

## Команды

```bash
godot --headless --path . --import                                  # после свежего клона / новых ассетов
godot --headless --path . --script res://tests/run_tests.gd         # юнит-тесты правил (должно быть RESULT: N passed, 0 failed)
godot --headless --path . --script res://tests/test_ui_layout.gd    # раскладка на 1600x900, 1280x720, 1120x700, 1920x1080
godot --headless --path . --script res://tests/test_flow.gd         # сквозной сценарий первой сессии (бэкапит и возвращает user://save.json*)
godot --path .                                                      # запуск игры
godot --path . -- --shot=docs/screens/panel.png --demo=panel --shot-delay=1.0   # скриншот без ручного тыканья
godot --headless --path . --export-release "Windows Desktop" build/windows/DATACORE.exe
```

На Windows бинарник Godot — `F:\progs\godot\Godot_v4.7.2-stable_win64_console.exe` (консольная версия для логов). Шаблоны экспорта 4.7.2 лежат в `%APPDATA%\Godot\export_templates\4.7.2.stable\`. В dev-режиме доступны демо: `start | setup | map | idle | panel | free | hardcore | research | sell | info | settings | toast`.

## Архитектура

- `scripts/core/` — чистые правила, без сцены и UI: `balance.gd` (все числа, сложности, R&D-цены, цели), `catalog.gd` (города, магистрали, GPU, уровни), `economy.gd` (метрики, действия `can_*`/`*`, R&D-цикл, `step`, долг, цели), `save.gd` (JSON v2 + `.bak` + миграция + санитизация), `fmt.gd` (формат чисел).
- `scripts/ui/` — только отображение: `ui_kit.gd` (палитра, шрифты, тема, хелперы, `brand_mark`), `icons.gd` (inline SVG), `map_view.gd` (кастомная отрисовка карты), `hud.gd` (топбар, сайдбар, тикер с целью, тосты), `site_panel.gd` (панель площадки), `modal.gd` (старт, инфо, исследования, настройки, подтверждения).
- `scripts/main.gd` — склейка: цикл `_process`, сигналы, автосохранение, dev-режим скриншотов.
- Сцены: только `scenes/main.tscn` (один `Control` со скриптом); весь UI строится кодом. Не добавляйте ручные `.tscn`-простыни без необходимости.
- Состояние — обычный `Dictionary` (`Economy.new_state`). UI никогда не меняет деньги/центры/R&D напрямую: только через `Economy.*` и сигналы (`site_panel.action`, `hud.rnd_pressed`).

## Правила игры (не нарушать)

- **Никакого доната**: ни премиум-валюты, ни ускорений за деньги, ни VIP, ни кейсов, ни платных рероллов. Всё, что было за Robux, — удалено или зарабатывается.
- **Офлайн-дохода нет**: деньги меняются только в `Economy.step`. `saved_at` не начисляет доход.
- **R&D не идёт само по себе**: `rnd_timer = 0` — простой. Цикл запускается только `Economy.start_research` (списывает `round100(25000 × 1.35^points)` вперёд, ставит 180 с), по завершении даёт 1 очко и останавливается; автоперезапуска нет. Не возвращай пассивный таймер.
- **Хардкор**: перегрев режет выработку; пустой DC платит аренду; продажа возвращает часть вложений; долг ниже лимита → изъятие активов → банкротство (сброс на той же сложности).
- **Две сложности** (`normal`, `hardcore`) задаются только в `balance.gd::DIFFICULTIES`; все множители применяются в `economy.gd`.
- Все цены и возвраты округляются до $100 (`_round100`).
- Баланс меняете — обновите `docs/DESIGN.md` и тесты.
- `SAVE_VERSION = 2`. Меняете формат — поднимайте версию и добавляйте миграцию + тест; сохранения новее `SAVE_VERSION` отклоняются.

## Правила кода и визуала

- GDScript со статической типизацией там, где это не мешает (`var x: int = 0`, `-> Dictionary`). Скрипты ядра подключаются через `preload`, а не только через `class_name`.
- Никаких `assert()` в тестовых раннерах: считаем ошибки и выходим с `quit(1)`. Каждый тест возвращает `true` в конце, раннер падает, если `call(t) != true`.
- Тема — одна (`UiKit.build_theme()`), вариации типов (`PrimaryButton`, `Card`, `SitePanel`, …). Инлайновые `add_theme_*_override` — только для точечных исключений.
- **Палитра монохромная**: графитовые поверхности (`BG`, `PANEL`, `PANEL_2`, `INSET`), без синих подложек и градиентов. Акцент один — `UiKit.ICE` (из иконки), только для живых данных/выбора. `GREEN`/`AMBER`/`RED` — только по смыслу. Не возвращайте `CYAN`, `PURPLE`, неоновые рамки и цветные тени.
- **Рамки не тоньше 2 px**: `UiKit.sb(...)` автоматически поднимает `border_w = 1` до 2. Если рисуете рамку вручную (`draw_arc`, `draw_polyline`, `draw_rect`), используйте ширину ≥ 1.5–2 px и `antialiased = true`. Тонкие 1-px контуры запрещены — на дробном масштабе они дают «лесенки».
- **Сглаживание**: `rendering_method = "mobile"` (Vulkan) + `anti_aliasing/quality/msaa_2d = 2` (4×). GL Compatibility не поддерживает 2D-MSAA — не переключайте рендер обратно без причины (это запасной путь для систем без Vulkan).
- Иконки — только из `icons.gd` (SVG-пути, штрих 1.8), без эмодзи. Цвет иконки = цвет текста (или `RED` для опасных действий). Логотип — `UiKit.brand_mark()` из `icon.png`.
- Копирайт-правила (unslop): sentence case, без восклицаний и точек в коротких строках/кнопках/тостах, абзацы из нескольких предложений — с точками. Числа — mono-шрифтом (`mono` / `mono_semibold`), один формат.
- Спасительные пути: `res://` только для чтения; сохранения — в `user://`. События (`events`) в файл не пишутся.
- Не тащить тяжёлые зависимости и сетевые вызовы в рантайм.

## Тесты и приёмка

1. `--import` без `SCRIPT ERROR|ERROR|Parse Error|WARNING` в логе.
2. `run_tests.gd` → `RESULT: N passed, 0 failed`.
3. `test_ui_layout.gd` → `UI layout: 0 failed` (контролы вне `ScrollContainer` не вылезают за экран; стартовая модалка помещается).
4. `test_flow.gd` → `FLOW RESULT: N passed, 0 failed` (включая регрессию «R&D не идёт само на входе» и ручной запуск цикла).
5. Для визуальных изменений — переснять затронутые скриншоты (`--shot=... --demo=...`) и посмотреть их глазами.
6. Для релиза — экспортнуть exe и прогнать его с `-- --shot=<tmp> --demo=panel` (release-сборка не пишет `SCRIPT ERROR` в лог, поэтому проверяем результат по скриншоту).

CI: `.github/workflows/ci.yml` (Godot 4.7.2, те же три набора + Grep по логам). На ubuntu-раннере Vulkan недоступен, но headless-тестам он и не нужен: логика и раскладка считаются без GPU.

## Ресурсы и приёмы, которые мы используем

- **unslop** (CC BY 4.0, Damir Sokolovsky) — аудит интерфейса и направление: см. `docs/ART_DIRECTION.md`.
- **awesome-gamedev-agent-skills**: `godot-ui-control` (якоря/контейнеры, headless-проверка раскладки), `godot-gdscript-headless-testing` (раннер с реальным кодом выхода, grep по логам в CI), `godot-export` (шаблоны, `flush_stdout_on_print`, проверка релиза), `save-systems` (атомарная запись, `.bak`, версии и миграции).
- **awesome-opus-game-art-styles** — стилевые опоры: spot-colour, vector-wireframe, bureaucratic.
- **vex** — пайплайн векторных ассетов как кода на будущее (v0.3+), в v0.1–v0.2 не подключён.
