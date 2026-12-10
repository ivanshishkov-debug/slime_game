# MASTER PLAN

## MVP
**Цель MVP:** вертикальный срез с полным игровым циклом на 60–90 минут контента, стабильный для 6 игроков и мобильных устройств.

### Входит в MVP
| Область | Содержимое |
|---|---|
| Мир | Хаб *Lantern Landing* + 6 участков ранчо; биом **Mossmeadow** (с прудом Tidepool); закрытый биом **Gloomwood** (малая зона) за вратами |
| Существа | Mossbun, Fizzpip, Puddlepuff (Mossmeadow), Thornback (Gloomwood) |
| Еда | Rootbulb, Sunberry, Glowmite, Crunchcap |
| Захват | Bubble Wand: захват, выпуск, бросок; 4 пузыря → апгрейд до 6/8 |
| Ранчо | Corral (до 3 шт.), Auto-Feeder, High Walls, Exchange Bin |
| Производство | Сытость → Drop; Harmony-множитель; Chord Gems для 2 пар; Grumpy + побег |
| Экономика | Sparks, динамический рынок сервера, магазин улучшений |
| Прогрессия | 6 улучшений, 1 врата зоны, Mellowdex (4 вида), гид-задания (tutorial) |
| Секреты | 3 Потерянных фонаря |
| UI | HUD, пузыри/слоты, магазин, Mellowdex, уведомления, мобильные кнопки |
| Данные | Сохранение прогресса и ранчо (ProfileStore), миграции схемы |

### НЕ входит в MVP
Огород (Garden), Collector, Silo, ночные виды, Gilded, достижения, монетизация, торговля между игроками, дополнительные биомы, звуковой дизайн сверх базового.

## Фазы
| # | Фаза | Ключевой результат | Статус |
|---|---|---|---|
| 1 | Pre-production | GDD, архитектура, vault, задачи | ✅ done (2026-12-08) |
| 2 | Core Architecture | Rojo-проект, загрузчик сервисов, Net, DataService | ✅ done (2026-12-08) |
| 3 | Player | Спринт, камера/прицел, взаимодействие | ✅ done (2026-12-08) |
| 4 | Creatures | Сущность, AI-цикл, голод, спавн | ✅ done (2026-12-08) |
| 5 | Capture | Bubble Wand, пузыри, выпуск/бросок | ✅ done (2026-12-08) |
| 6 | Farming | Corral, кормление, Drops, Harmony, Grumpy | ⏳ next |
| 7 | Economy | Sparks, рынок, Exchange Bin, магазин | — |
| 8 | Inventory | Слоты-пузыри, стаки, ограничения (базово сделано в 5) | — |
| 9 | World | Mossmeadow, Gloomwood, окружение, фонари | — |
| 10 | UI/UX | Финальный HUD/меню по Figma, мобильная адаптация | — |
| 11 | Progression | Врата, Mellowdex, гид-задания | — |
| 12 | Audio & Polish | Звуки, частицы, анимации | — |
| 13 | Optimization | Профилирование, бюджеты, мобильные | — |
| 14 | Multiplayer testing | 6 игроков, сохранения, сеть | — |
| 15 | Release | Страница игры, иконка, превью, публикация | — |

> **PROMPT 03 (2026-12-10):** фаза 9 (World) расширена — участки, пещеры, сундуки, секреты, реликвии, ритуалы, боссы, агрессивные существа, материалы → Gear. Документы: [[WORLD_EXPANSION]], [[SECRETS_AND_TREASURES]], [[BOSSES]], [[AGGRESSIVE_CREATURES]], [[EXPLORATION_SYSTEM]], [[AUTO_SUCTION]].

> Порядок фаз 7/8: инвентарь-пузыри реализуется вместе с захватом (фаза 5), т.к. это одна система ([[ADR-005-bubbles-as-inventory]]). Фаза 8 — доводка (стаки, лимиты, сохранение).

## Технический план (по фазам)
- **Ф2:** Rojo + Rokit, структура `src/`, `ServiceLoader`, `Net` (обёртка Remotes + валидация + rate-limit), `DataService` (ProfileStore), `Config`-модули, `Types`. Критерий: игрок заходит, профиль загружается/сохраняется, Remote-эхо проходит валидацию.
- **Ф3:** `MovementController` (спринт), `AimController` (прицел ПК/мобильный авто-прицел), ProximityPrompt-взаимодействия.
- **Ф4:** `CreatureService` + `CreatureAI` (единый цикл 5 Гц), `SpawnService` (бюджеты по зонам).
- **Ф5:** `CaptureService` + `WandController` + визуал пузырей на клиенте.
- **Ф6–7:** `RanchService`, `CorralService`, `HarmonyCalculator`, `MarketService`, `ShopService`.
- Детально по задачам — [[TASKS]].

## Монетизация (PROMPT 06, 2026-12-10)
- Сделано: магазин с 7 категориями, 6 gamepasses, 5 products + 4 доната, раздельная вместимость, серверная обработка покупок. [[SHOP_SYSTEM]]
- Перед релизом: создать товары в Creator Dashboard ([[ROBLOX_PURCHASE_SETUP]]), подключить дизайн магазина от друга через `StoreController`, проверить покупки в живой игре.
