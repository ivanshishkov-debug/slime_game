# NETWORK ARCHITECTURE

## Правила
- Все Remotes объявлены в одном месте: `Shared/Net/Remotes.luau`; сервер создаёт **все** при первом require `Net` (папка публикуется заполненной), клиент ждёт `ReplicatedStorage.Remotes` (таймаут 30 с). API — `Shared/Net` (`onServerEvent`, `onServerInvoke`, `fireClient`, `fireServer`, …).
- Каждый входящий запрос: `Guard` (типы/диапазоны, NaN/inf) → `RateLimiter` (на игрока, на remote) → проверка состояния (дистанция по серверной позиции персонажа, владение, кулдаун) → действие.
- Неверный запрос молча отклоняется + счётчик подозрительности (лог, без кика в MVP).
- `RemoteFunction` с сервера к клиенту **не используем** (риск зависания). Клиент→сервер `RemoteFunction` — только для запросов с ответом (покупка).
- Чисто косметика (эффекты) — `UnreliableRemoteEvent`.
- Взаимодействия с объектами мира — по возможности через `ProximityPrompt.Triggered` на сервере (без своих Remotes).

## Каталог Remotes (MVP)
| Имя | Тип | Направление | Аргументы | Лимит | Серверные проверки |
|---|---|---|---|---|---|
| `WandCapture` | RemoteEvent | C→S | `targetId: string` (`^[ci]%d+$`) | 8/с | цель существует, свободный/стековый слот, дистанция ≤ дальность палочки + 4, кулдаун 0.2 с, цель не в чужом загоне, предмет не защищён |
| `WandRelease` | RemoteEvent | C→S | `slot: number, aimDir: Vector3` (‖aimDir‖ ≤ 2) | 8/с | слот 1..8 занят, aimDir нормализуется, точка выпуска от сервера |
| `ShopPurchase` | RemoteFunction | C→S | `itemId: string` | 2/с | существует, условия, баланс → `{ok, reason}` |
| `VacuumAction` | RemoteFunction | C→S | `action: "buy"|"equip", vacuumId` | 2/с | модель есть; buy — Shop.checkVacuum; equip — куплена и лишние пузыри пусты → `{ok, reason}` |
| `SkinAction` | RemoteFunction | C→S | `action: "equip"|"open", skinId?` | 2/с | equip — скин открыт; open — 750 Sparks → `{ok, skinId, duplicate, refund}` |
| `Caught` | RemoteEvent | S→C | `speciesId, variant?, isNew, newRare, creatureId` | — | окно поимки у поймавшего |
| `DataInit` | RemoteEvent | S→C | полный снимок данных игрока | — | только владельцу |
| `DataDelta` | RemoteEvent | S→C | `path: {string}, value: any` | — | только владельцу |
| `MarketPrices` | RemoteEvent | S→All | `{[resId]: price}` | каждые 10 с | — |
| `Notify` | RemoteEvent | S→C | `kind, text, data?` | — | — |
| `FxEvent` | UnreliableRemoteEvent | S→All | `kind, position` | — | — |
| `SaveSettings` | RemoteEvent | C→S | `{ [key]: value }` (≤ 20 ключей) | 3/с | каждое значение проверяет `Settings.validate` |
| `RedeemCode` | RemoteFunction | C→S | `code` (≤ 32 символов) → `{ ok, reason?, rewards? }` | 1/с | коды только на сервере (`server/Config/Codes`), одна активация, срок, награды выдаёт сервер |
| `NewsSeen` | RemoteEvent | C→S | `newsId` | 2/с | не больше id последней новости |

Продажа — не Remote: игрок выпускает пузырь с ресурсом в `ExchangeBin` (физическое попадание детектирует сервер). Врата/фонари — `ProximityPrompt`.

## Репликация мира
- Модели существ/предметов создаются сервером в `Workspace.Runtime`, network owner — сервер (`SetNetworkOwner(nil)`).
- `StreamingEnabled = true`, `StreamingTargetRadius` ~ 512, участки ранчо — `ModelStreamingMode.Atomic`. Клиентский код обязан переживать отсутствие инстансов (стриминг).
- Состояние существа для UI (голод, настроение) — атрибуты модели (`Hunger`, `Mood`, `SpeciesId`, `OwnerUserId`).

## PROMPT 06
| Remote | Вид | Аргументы | Проверка |
|---|---|---|---|
| `StoreAction` | Function C→S | `("buy", itemId)` / `("refresh")` | action из списка, itemId есть в `Config/Store`, 2/с; итог решает сервер (`StoreRules.status`) |
| `LoadoutAction` | Function C→S | `("save"\|"apply"\|"clear", index 1..16)` | index ≤ `Capacity.loadouts`, владение пылесосом и скином |
| `StoreEvent` | Event S→C | `(kind, itemId, lines?)` | — |

## Античит зон (PROMPT 07a)
- Врата Gloomwood / Ember Reach / Frostveil открываются **у клиента** (локально CanCollide), поэтому сервер проверяет сам: `server/Services/ZoneGuardService` + чистая логика `shared/Logic/ZoneAccess`.
- Зона точки: участки `WorldAreas` (rect / corridor / радиус) → невидимые `ZoneVolume`. Закрываемые зоны — с `gateUpgrade` в `Config/Zones`.
- Раз в 0.5 с: игрок в закрытой ему зоне возвращается на последнее разрешённое место (или к точке появления, если и оно закрылось, например после перерождения), получает подсказку, в Output пишется `[ZoneGuard] …` со счётчиком нарушений. Банов нет.
- Действия проверяют `ZoneGuardService:CanAct(player, position)` (и точку цели, и где стоит игрок): ловля слаймов и предметов (`CaptureService`), высасывание врагов и боссов (`CombatService.reach`, причина `locked`), сундуки и ритуалы (`ExplorationService`), алтари, урон и награды боссов (`BossService`).
- Dev: `lockzone <zone>` закрыть себе зону, `gate <zone>` открыть, `zonecheck` где стою и пропустит ли сервер, `progress` открытые зоны и победы над боссами.

## PROMPT 08
| Remote | Вид | Аргументы | Проверка |
|---|---|---|---|
| `CorralAction` | Function C→S | `("take"\|"collect"\|"fill", corral, species?, variant?)` | действие из списка, свой загон, дальность 60, 4/с |
| `GoalClaim` | Function C→S | `achievementId` | id есть в `Config/Goals`, ступень достигнута и не забрана, 3/с |
| `GoalEvent` | Event S→C | `(kind, text, sparks)` | — |

Атрибуты, которые ставит клиент (`MenuOpen`), сервер не видит: проверять их на сервере нельзя.

## PROMPT 09
| Remote | Вид | Что | Проверка |
|---|---|---|---|
| `BackpackAction` | C→S | купить или надеть рюкзак | id из конфига, цена, перерождения, владение |
| `TutorialAction` | C→S | шаг тура, пропуск, повтор | только текущий шаг, игровые шаги сервер считает сам, награда один раз |

Боссы: сервер реплицирует один `Root` и вид атаки, позы считает клиент. `GoalClaim` теперь 5/с с запасом 14.

## PROMPT 10
| Remote | Вид | Что | Проверка |
|---|---|---|---|
| `CommunityCheck` | Function C→S | `() -> { status }` | 1 раз в 2 с, ответ даёт сервер |
| `RedeemCode` | Function C→S | теперь требует сообщество | один запрос за раз, пауза после 6 ошибок |

Атрибут `CapsuleBlocked` ставит сервер по `PolicyService`. Нет ответа Roblox: капсула закрыта.
