# SHOP SYSTEM

Единый магазин (PROMPT 06, 2026-12-10). Связано: [[GAMEPASSES]], [[DEVELOPER_PRODUCTS]], [[INVENTORY_SYSTEM]], [[ECONOMY]], [[MONETIZATION_BALANCE]], [[ROBLOX_PURCHASE_SETUP]].

## Где что лежит
| Что | Файл |
|---|---|
| Каталог товаров за Robux (цены, ID, награды, вкл/выкл) | `src/shared/Config/Store.luau` |
| Товары за Sparks (не дублируются в каталоге) | `Config/Vacuums` (пылесосы), `Config/VacuumSkins` (скины), `Config/Upgrades` (категория `Bag` — сумка) |
| Правила: статус товара, награда, чеки | `src/shared/Logic/StoreRules.luau` |
| Вместимость | `src/shared/Logic/Capacity.luau` |
| Сервер: окна покупки, ProcessReceipt, владение gamepasses | `src/server/Services/PurchaseService.luau` |
| Клиент: API магазина без UI | `src/client/Controllers/StoreController.luau` |
| Временный UI (вкладка Store в Market) | `src/client/Controllers/ShopController.luau` |
| Косметика VIP / Collector | `src/client/Controllers/VipController.luau`, `MellowdexController` |

## Категории
| id | Название | Валюта | Откуда товары |
|---|---|---|---|
| `gamepasses` | Gamepasses | Robux | `Store.ITEMS` kind = gamepass |
| `products` | Sparks Packs | Robux | kind = product |
| `vacuums` | Vacuum Upgrades | Sparks | `Config/Vacuums` |
| `skins` | Vacuum Skins | капсулы / исследование / магазин | `Config/VacuumSkins` |
| `inventory` | Inventory Upgrades | Sparks + Robux | `Upgrades` (Bag) + товары с `alsoIn = { "inventory" }` |
| `offers` | Special Offers | Robux | kind = product, обычно `limit = 1` |
| `donation` | Support | Robux | kind = donation (без игровых наград) |

## Поля товара (Config/Store)
`id`, `category`, `alsoIn`, `kind` (`gamepass` / `product` / `donation`), `displayName`, `description`, `price` (Robux, для показа), `robloxId` (ID из Creator Dashboard, **0 = ещё не создан**), `reward`, `limit`, `requires`, `enabled`, `order`, `icon` (rbxassetid картинки), `glyph` / `accent` (запасная иконка), `badge`.
Награды (`reward`): `sparks`, `bagSlots`, `stackBonus`, `loadoutSlots`, `vip`, `collector`, `skin`, `tempBag = { slots, minutes }`, `thanks`.

**Как поменять цену:** поправить `price` в `Store.luau` **и** цену в Creator Dashboard (Roblox списывает свою цену; `price` — только надпись).
**Как выключить товар:** `enabled = false`. **Как добавить:** новая запись в `ITEMS`, награды — из списка выше.

## Поток покупки
1. UI вызывает `StoreController:Purchase(itemId)` → Remote `StoreAction("buy", itemId)`.
2. Сервер проверяет `StoreRules.status` (включён, не куплен, лимит, условия, есть `robloxId`).
3. Сервер открывает окно Roblox: `PromptGamePassPurchase` / `PromptProductPurchase`.
4. Gamepass: `PromptGamePassPurchaseFinished` (событие сервера) → перк выдан, при следующем входе владение сверяется `UserOwnsGamePassAsync`.
   Product: награда **только** в `ProcessReceipt`. Окно закрыто без покупки → `StoreEvent "cancelled"`.
5. Клиент получает `StoreEvent(kind, itemId, lines)` → `StoreController.PurchaseResult`.

Клиент не может выдать себе ничего: он только просит открыть окно. Ответ «оплачено» от клиента сервер не принимает.

## Защиты
- PurchaseId хранится в `data.store.receipts` (последние 200, `Store.RECEIPT_HISTORY`). Повтор чека → `PurchaseGranted` без новой награды.
- Изменения награды и отметка чека считаются заранее и применяются вместе (без yield между ними).
- Профиль не загружен / игрока нет / ошибка → `NotProcessedYet`, Roblox повторит.
- После выдачи — `DataService:Save` (внеочередное сохранение ProfileStore).
- Второе окно не открывается, пока первое не закрыто (30 с).
- Перерождение сохраняет `store` и `loadouts` (`Rebirth.KEEP`).
- Песочница Studio: товары с `robloxId = 0` выдаются без окна Roblox, через тот же обработчик. Только при `RunService:IsStudio()`; в опубликованной игре такие товары показывают «Coming soon».

## Подключение дизайна Figma
Новый UI берёт данные только из `StoreController`:
- `GetCategories()` — вкладки;
- `GetItems(categoryId)` — карточки: `displayName`, `description`, `icon` / `glyph` / `accent`, `badge`, `priceText`, `currency`, `owned`, `canBuy`, `reason`, `label`, `state` (`idle` / `pending`);
- `Purchase(id)` — кнопка;
- `Changed` — перерисовать; `PurchaseResult(id, ok, message, lines)` — уведомление об успехе / ошибке;
- `GetCapacity()`, `GetBoosterLeft()` — счётчики вместимости.
Текущая вкладка Store в `ShopController` — пример такого UI, её можно удалить, когда будет новый.

## Иконки и анимации (PROMPT 06b)
- **Иконки:** 16 нарисованных иконок одним листом 4×4 по 256 px — Figma AI (gemini-3.1-flash-image), стиль кнопок меню, белый фон вырезан `art/key_white.py`. Файл `art/store/store_sheet.png`, в Roblox `rbxassetid://70950260537851`, ячейки `st_*` и `up_bag_stitch_*` в `UI/ImageAtlas`. Товар указывает ячейку полем `art` в `Config/Store`.
- **Лучи:** `art/store/burst.png` (Figma AI, белые лучи на чёрном → `art/lum_alpha.py`: белый цвет, прозрачность = яркость), `rbxassetid://97077084506115`. В игре перекрашиваются в цвет товара (`ImageColor3`).
- **Анимации** `client/UI/PurchaseFx` (только визуал), включает `PurchaseFxController` по `StoreController.PurchaseResult`:
  - праздничное окно: затемнение, два слоя лучей крутятся навстречу, иконка прыгает (Back) и покачивается, заголовок UNLOCKED! / PURCHASED! / THANK YOU! / UPGRADED! / NEW VACUUM!, награды по очереди, кнопка; само закрывается через 6 с видимого времени;
  - конфетти (70 для gamepass, 45 для остального), искры Sparks летят в счётчик HUD, сердечки для доната, вспышка искр вокруг персонажа;
  - ошибка или отмена — карточка трясётся; пока открыто окно Roblox — бегущие точки на кнопке.
- Главное меню прячет все экраны: праздник ждёт его закрытия, таймер и эффекты стоят (так бывает, если Roblox досылает чек при входе).
- Новый UI из Figma получает анимации без доработок: они висят на результате покупки. Можно вызывать и напрямую: `PurchaseFx.celebrate`, `shake`, `pending`, `worldBurst`.
- Dev: `purchasefx <itemId>` — показать анимацию без покупки (только Studio).

## Иконки разделов (PROMPT 06c)
- Второй лист `art/store/shop_sheet.png` (`rbxassetid://130911836597064`), ячейки в `UI/ImageAtlas`: `tab_store`, `tab_vacuums`, `tab_skins`, `tab_upgrades`, `tab_special`, `tab_orders`, `tab_prices`, `sec_passes`, `sk_capsule`, `rebirth`, `skin_locked`, `corral`, `cat_ranch`, `cat_gear`, `cat_zone`, `boost`.
- Где стоят:
  - вкладки Market: иконка сверху, подпись снизу (`Theme.buttonArt(button, art, size, "top")`), высота вкладок 62;
  - кнопки разделов Store: иконка слева (`"left"`). Sparks, Inventory, Offers, Support и Loadouts используют иконки товаров из первого листа;
  - капсула скинов (маленькая в Skins, крупная в Special), перерождение, сундук с замком вместо «?» у закрытых скинов, загон у «Corral:», ярлычки категорий улучшений, молния у плашки BOOST в HUD.
- Как собран лист: Figma AI (gemini-3.1-flash-image) → `art/key_white.py` (белый фон → прозрачный) → `art/repack_grid.py` (модель рисует сетку неровно: скрипт вырезает каждую иконку и ставит в центр ячейки 256 с полями 22).
