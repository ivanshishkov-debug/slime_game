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
