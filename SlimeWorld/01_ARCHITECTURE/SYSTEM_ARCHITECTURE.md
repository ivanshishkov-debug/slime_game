# SYSTEM ARCHITECTURE

## Принципы
1. **Server-authoritative**: всё состояние игры живёт на сервере; клиент — ввод и отображение.
2. **Data-driven**: виды, еда, цены, улучшения — в `Shared/Config`. Добавление вида = запись в конфиге + модель.
3. **Сервисы/контроллеры**: сервер — `Services`, клиент — `Controllers`. Без внешних фреймворков (Knit не используем), свой минимальный загрузчик.
4. **Централизованные циклы**: никаких скриптов внутри существ/объектов. Один AI-цикл, один цикл производства.
5. **Теги**: интерактивные объекты карты помечаются через `CollectionService` (`FoodSource`, `ExchangeBin`, `ZoneGate`, `LostLantern`, `PlotAnchor`).

## Загрузка
`Main.server.luau` → `Shared/Util/ModuleLoader` (общий для сервера и клиента) require'ит все модули в `Services/`, вызывает `:Init()` у всех (без зависимостей между вызовами), затем `:Start()` у всех (можно обращаться к другим сервисам). Клиент — аналогично для `Controllers/`.

```luau
-- Контракт модуля сервиса
export type Service = {
	Name: string,
	Init: (self: Service) -> (),   -- создать состояние, Remotes
	Start: (self: Service) -> (),  -- подписки, циклы
}
```

## Серверные сервисы (MVP)
| Сервис | Ответственность |
|---|---|
| `DataService` | Профили (ProfileStore), get/update данных игрока, репликация изменений владельцу |
| `PlotService` | Назначение участка ранчо при входе, освобождение при выходе, проверка владения позициями |
| `CreatureService` | Реестр сущностей (id → state), создание/удаление моделей, сериализация |
| `CreatureAI` | Единый цикл поведения (5 Гц): блуждание, прыжки, поиск еды, побег |
| `SpawnService` | Дикие существа и еда по зонам с бюджетами |
| `CaptureService` | Запросы захвата/выпуска/броска, валидация, слоты-пузыри |
| `CorralService` | Загоны: вместимость, кормушки, производство Drops |
| `HarmonyService` | Расчёт гармонии загона, состояния Content/Happy/Grumpy, Chord Gems |
| `MarketService` | Цены рынка, продажа в Exchange Bin |
| `ShopService` | Покупка улучшений/загонов/врат |
| `ZoneService` | Врата зон, доступ по разблокировкам |
| `DiscoveryService` | Mellowdex, фонари, гид-задания |

## Клиентские контроллеры (MVP)
`DataController` (кэш реплицированных данных), `InputController` (ПК/геймпад/тач → действия), `AimController`, `WandController`, `BubbleVisualController`, `MovementController`, `UIController` (+ экраны), `NotificationController`.

## Shared
`Config/*` (Species, Foods, Resources, Economy, Upgrades, Zones, Harmony), `Types`, `Net/Remotes` (декларация всех Remote), `Util/*` (RateLimiter, Signal, TableUtil, Guard — проверка типов).

## Связанные документы
[[DATA_FLOW]] · [[NETWORK_ARCHITECTURE]] · [[DATABASE]] · [[FOLDER_STRUCTURE]] · ADR в `07_DECISIONS/ADR/`.

## PROMPT 08: новые модули
- Сервер: `GoalsService`, `Data/Sanitize`. Загоны и сборник остаются в `RanchService`.
- Общие: `Config/Goals`, `Logic/Goals`, `Logic/Offline`, `Visual/SkinOrnaments`.
- Клиент: `GoalsController`, `RanchController`, `PerformanceController`, `UI/TouchButtons`.
