# CURRENT STATE

**Дата:** 2026-12-17
**Фаза:** игра **опубликована** 2026-12-17 для игроков 16+. v0.4.0, PROMPT 10: компас, промокоды с сообществом, обучение сверху, правила капсул, превью. Дальше [[RELEASE_CHECKLIST]], итог проверок [[FINAL_TEST_REPORT]]. Ранее: v0.3.0, PROMPT 09: Everwinter после Rebirth, Hoarhorn, анимации боссов, гид Button, рюкзаки, живой мир. Ждёт плейтеста [[PLAYTEST_CHECKLIST]] 7o. Ранее: v0.2.0 — PROMPT 08: аудит и исправления, сохранения v7, цели, окно загона и офлайн-ранчо, детали скинов, телефон. Ждёт плейтеста [[PLAYTEST_CHECKLIST]] 7n, порядок работ в [[REMAINING_WORK]]. Ранее: v0.1.3 — PROMPT 06: магазин за Robux (gamepasses, products, донат), раздельная вместимость, наборы пылесоса, VIP-косметика; реальные ID товаров вписаны, живая покупка не проверена ([[ROBLOX_PURCHASE_SETUP]]), ждёт плейтеста [[PLAYTEST_CHECKLIST]] 7l. Ранее: v0.1.2 — слита ветка друга `ui-v3-jelly`: бои с боссами (фазы, рывок на Q в бою, броски, окна уязвимости), ждёт плейтеста [[PLAYTEST_CHECKLIST]] 7k. Ранее: v0.1.1 — PROMPT 05c: фиксы меню, атаки без shift lock, боссов; сумка для слаймов (Q, 24 места), +30% к продаже, редкие спавнятся чаще; ждёт плейтеста [[PLAYTEST_CHECKLIST]] 7j. Ранее: v0.1.0 — PROMPT 05: четвёртая земля Frostveil ([[FROSTVEIL]]), +10 видов, нарисованное меню и иконки, новый магазин, еда из Blender. Ждёт плейтеста [[PLAYTEST_CHECKLIST]] 7i. Ранее: v0.0.9 — PROMPT 04 (Figma-дизайн-система, PvE через удержание drain вместо стана, 4 агрессивных вида, доступ к боссам и Boss Lab; ждёт плейтеста [[PLAYTEST_CHECKLIST]] 7h). Ранее: v0.0.8 — PROMPT 03 (мир, исследование, боссы, Gnashling, авто-всасывание; ждёт плейтеста [[PLAYTEST_CHECKLIST]] 7g). Ранее: v0.0.7 — PROMPT 02 + слияние ветки `ui-v3-jelly` (Jelly Pop, Daily, лидеры, частицы) + кнопки v3.1 с иллюстрациями и главное меню по центру; ждёт плейтеста по [[PLAYTEST_CHECKLIST]] 7c–7e, остаток — [[REMAINING_WORK]]. Рабочая ветка `phase-2-core` пушится на GitHub после каждого коммита.

## Что есть
- Vault `SlimeWorld/`: GDD, архитектура, ADR 001–013.
- Код (`src/`, Rojo): загрузчик модулей, `Net` (Remotes + валидация + rate-limit), `Signal`/`Guard`/`RateLimiter`/`PathUtil`, `Types`, `Config/*`, `DataService` (ProfileStore) + `DataController`.
- Игрок: ввод (ПК/геймпад/тач), бег с выносливостью, камера через плечо + прицел, подсветка цели, палочка в руке, серверная проверка скорости.
- Существа и предметы: модели-«желе» из эллипсоидов (Shimmer-вариант 2 %), поведение диких (Logic/Behavior: убегают/подходят, приманка едой), реестры, AI-цикл (прыжки, голод, еда, производство ресурса), спавн по зонам `ZoneVolume`, клиентская squash-анимация.
- Захват: палочка ловит существ/предметы в пузыри (стеки, сохранение), выпуск броском; пузыри у плеча.
- UI v3 «Jelly Pop» (`Client/UI/Theme`, [[UI_DESIGN]], [[ADR-010-jelly-pop-ui]]): кремовые панели с контуром, «желейные» кнопки, FredokaOne + Nunito, меню-иконки слева; HUD, Market, Mellowdex, тосты; FX-шарики; метка-подсказка (вкл. путь в Gloomwood); dev-клавиши L/K/J/P/O в Studio.
- Мир v3 (MapService, [[MAP_DESIGN]]): остров на Terrain — ровный центр с хабом и 6 участками, холмистый лес, пруд, горы со снегом, Gloomwood за ущельем с вратами. Ember Reach — вулканическая долина на востоке за вратами gate_ember. Смена дня и ночи (DayNightService, 16 мин), атмосфера зон (AmbienceController).
- Ферма: загоны, гармония/настроение, множитель производства, Chord Gems, побег Grumpy, Auto-Feeder; рынок с динамическим спросом, продажа в Exchange Bin; магазин улучшений (временное окно); цель-подсказка; планирование Puffer Pack.
- Тесты: `ServerScriptService.Tests` — 788/788 в Studio (2026-12-17); `selene src` — чисто. Раннер ждёт атрибут `Server.ServicesReady`.
- Проверено в Studio: загрузка профиля, дельта sparks сервер → клиент, сохранение между сессиями.

- Исследование (PROMPT 03): 11 новых участков и 3 пещеры, 29 сундуков, 16 секретов, 9 реликвий, 3 ритуала, 7 материалов, Атлас; 5 боссов и мини-боссов; агрессивный Gnashling; переключатель авто-всасывания. См. [[EXPLORATION_SYSTEM]].
- PROMPT 05:
  - Frostveil — снежная долина на западе, 7 видов в своих местах обитания;
  - Cloverkin, Lumiwick, Geyserling в старых землях;
  - атласы иконок `UI/ImageAtlas` (меню из Figma AI, предметы SVG);
  - еда — Blender-меши в `ServerStorage.FoodMeshes`. Хранятся в `assets/place/FoodMeshes.rbxm` и синхронизируются Rojo (как и `NatureAssets`, `PropAssets`), см. [[ASSET_REGISTRY]].
- PvE (PROMPT 04): удержание атаки вытягивает HP ([[PVE_DRAIN]]), здоровье игрока Vigor, 4 агрессивных вида ([[AGGRESSIVE_CREATURES]]), Boss Lab для Studio ([[BOSSES]]).

- PROMPT 09: [[EVERWINTER]], [[TUTORIAL]], [[BACKPACK_SKINS]], [[BOSSES]], живой мир в [[WORLD_EXPANSION]]. Схема данных v8.

## Окружение
| Инструмент | Состояние |
|---|---|
| Git | ✅ ветка `phase-2-core` (фазы 1–5), `main` — исходный |
| Roblox Studio | ✅; тестовое место «SlimeWorld Test», **Place ID 106098551313782**, личный аккаунт, Team Create вкл., API-доступ вкл. |
| Rokit 1.2.0 · Rojo 7.7.1 · Wally 0.3.2 · Selene 0.33.0 | ✅ (`~/.rokit/bin`); плагин Rojo в Studio |
| StyLua 2.6.0 | ⚠️ блокируется Windows Smart App Control — не используется |
| ProfileStore 1.0.3 | ✅ `ServerPackages/` (в .gitignore → после клонирования `wally install`) |
| Obsidian | ✅ vault открыт |
| Figma | ✅ MCP-плагин; файл Jt5ugWeNlqgQ5B2IP39dV3, дизайн-система v4 ([[FIGMA_GUIDELINES]]) |
| 3D-модели | ✅ примитивы → Studio AI → внешние ([[ADR-008-3d-pipeline-without-waspes]]) |

## Как запустить
1. `rojo serve` в корне репозитория → Studio: Plugins → Rojo → Connect.
2. Play (F5): Output — `[TEST] done: N passed, 0 failed`, `[DataService] loaded ...`.

## Известные особенности
- Command Bar имеет отдельный кэш модулей — для ручных проверок использовать `DevCommand` (см. [[TESTING]]).
- В Play курсор зафиксирован (режим прицела): **Ctrl** — свободный курсор, чтобы кликать по интерфейсу Studio. Вкладки Client/Server иногда требуют двойного клика; прокрутка Output работает только после Stop.
- В Output постоянное предупреждение `rbxassetid://203785492 ... Asset type does not match` — не наше (встроенный ассет места/Studio), игнорировать.

## Открытые вопросы
- ~~Финальное название игры~~ **SlimeWorld** (решение владельца, 2026-12-17).
- Владелец игры: личный аккаунт или группа (M3) — решить до загрузки анимаций.
- Способ закрытия врат зоны — Ф11.

## Следующий шаг
Плейтест 7o и 7n (ПК, телефон, геймпад, два игрока) → исправить → баланс → публикация. Подробно: [[REMAINING_WORK]].

## Не проверено
- Удержание захвата с реальным прицеливанием мышью (серверный путь проверен через FireServer), тач/геймпад на устройстве.

## Магазин и монетизация (PROMPT 06)
- Каталог `Config/Store` (7 категорий), сервер `PurchaseService` (ProcessReceipt, защита по PurchaseId, проверка gamepasses через Roblox), клиентский API `StoreController` для будущего UI из Figma. [[SHOP_SYSTEM]]
- Вместимость раздельная (`Logic/Capacity`): сумка 24 → 32 за Sparks → 56 с pass (+12 буст), стопка 20 → 40, наборы 2 → 4. [[INVENTORY_SYSTEM]]
- Данные: схема v6, `data.store`, `data.loadouts`; перерождение их сохраняет.
- 6 passes и 9 products созданы, ID вписаны. Покупка за настоящие Robux в живой игре не проверена.
