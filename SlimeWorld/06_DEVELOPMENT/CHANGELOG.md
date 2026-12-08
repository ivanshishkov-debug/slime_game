# CHANGELOG

## 2026-12-08 — Phase 1 Pre-production
- Создан vault `SlimeWorld/`: GDD, архитектура, геймплейные системы, мир, ассеты, UI, задачи, ADR 001–007.
- Определены MVP, концепция *Mellow Drift*, 4 вида Меллоу, экономика, прогрессия.

## 2026-12-08 — Phase 2 Core Architecture
- Инструменты: Rokit, Rojo 7.7.1, Wally, Selene; ProfileStore 1.0.3.
- Код: ModuleLoader, Net + каталог Remotes, Signal/Guard/RateLimiter/PathUtil, Types, Config/*, DataService/DataController, миграции схемы.
- Тесты: раннер `Tests/Specs` (63 проверки), dev-команды через атрибут `DevCommand`.
- Исправлено: клиент не находил `DataDelta`, т.к. сервер создавал Remotes лениво → теперь все Remotes создаются при старте сервера.
- ADR-008: 3D-пайплайн без Waspes.

## 2026-12-08 — Phase 3 Player System
- InputController (действия для ПК/геймпада/тача, Ctrl — свободный курсор), MovementController (бег + выносливость), AimController (камера через плечо, прицел, выбор цели с прямой видимостью, Highlight), PlayerService (выдача палочки, проверка скорости), WandTool из примитивов.
- Чистая логика `Logic/Stamina`, `Logic/AimMath` + спецификации (80 проверок).
- Исправлено: фиксация курсора блокировала клики по Studio → Ctrl; ПКМ в режиме свободного курсора уходила в Release → кнопки мыши — действия только в режиме прицела.
- ADR-009: камера через плечо.

## 2026-12-08 — Phase 4 Creature System
- Модели 4 видов и предметов из примитивов; CreatureService/ItemService (реестры, лимиты 260/400, авто-удаление ничейных предметов через 10 мин).
- CreatureAI: единый цикл 5 Гц — прыжки вокруг дома, голод, поиск еды по диете, поедание, производство ресурса (сигнал `Produced` для фермы).
- SpawnService: зоны по тегу `ZoneVolume`, бюджеты из Config/Zones (добавлен список еды зоны).
- CreatureVisualController: squash & stretch через локальный SpecialMesh.
- Тест-раннер ждёт `ServicesReady`; новые спецификации Diet/Hop/реестров (102 проверки).
- Замер: 30 существ — тик AI 0.18 мс в среднем.

## 2026-12-08 — Phase 5 Capture System
- CaptureService: `WandCapture`/`WandRelease` с серверными проверками (дальность +4, кулдаун 0.2 с, загон, защита предмета 1 с), стеки предметов, mellowdex/stats.
- Клиент: WandController (удержание 0.4 с, слоты 1–4/колесо), BubbleVisualController (пузыри у левого плеча, атрибут `Bubbles` для чужих), временный HudController.
- `Logic/Bubbles` + спецификация (116 проверок). `WandSelect` убран — активный слот на клиенте.
- Исправлено: dev-полка спавнила предметы внутрь соседних; пузыри закрывали голову; панель Sparks пряталась под списком игроков.

## 2026-12-08 — Базовая играбельная версия
- MapService: процедурная карта (хаб, 6 участков с мостами, Mossmeadow 360×360, Gloomwood за вратами), шаблонная плита убирается в игре.
- RanchService: выдача участка, загоны из данных, существа внутри становятся Penned, удержание за забором, гармония каждые 2 с, множитель производства + Chord Gems (хук CreatureAI), побег Grumpy, Auto-Feeder, Exchange Bin (промпт + бросок в бак).
- MarketService (спрос, дневной множитель, рассылка цен), ShopService (все улучшения из Config/Upgrades), клиент: ShopController, TraversalController (врата, Puffer Pack), HUD — кнопка Shop, цель, подсказка управления.
- Logic: Harmony, Market, Shop + Farming.spec (145 проверок). Запуск в Studio без ошибок.

## 2026-12-08 — Визуал карты
- Острова из Terrain: трава (LeafyGrass — на Grass Roblox рисует высокие травинки, если в месте включено Terrain.Decoration), полоса земли, каменное основание; море облаков; пруд из воды; гладкие холмы; тропинки и мощёная площадь хаба.
- Декор без коллизий и лучей: пышные деревья, кусты, цветы, светящиеся грибы Gloomwood, гигантский гриб; мосты с перилами и невидимыми бортами.
- Ларёк с полосатым навесом, фонарь на постаменте, врата с колоннами; загоны — столбики и перекладины (коллизия — невидимые стены), бак с ободом, кормушка с крышей.
- Освещение: Atmosphere, ColorCorrection, Bloom, SunRays, Clouds.
