# GAMEPASSES

Постоянные покупки. Конфиг — `Config/Store.luau`, категория `gamepasses`. Цены предварительные. См. [[SHOP_SYSTEM]], [[ROBLOX_PURCHASE_SETUP]].

| id | Название | Цена | Эффект | Где работает |
|---|---|---:|---|---|
| `expanded_bag` | Expanded Bag | 99 R$ | сумка для слаймов +8 | `Logic/Capacity.bag` |
| `big_bag` | Big Bag | 199 R$ | сумка +16, **складывается** с Expanded Bag (вместе +24) | `Logic/Capacity.bag` |
| `vip` | VIP | 249 R$ | титул VIP над головой, тег [VIP] в чате, золотые искры, золотая обводка Sparks в HUD, скин Royal Gilt | `VipController`, `HudController` |
| `extra_storage` | Extra Storage | 149 R$ | стопка в пузыре 20 → 40 | `Logic/Capacity.stackMax` |
| `extra_loadout` | Extra Vacuum Loadout | 99 R$ | наборы пылесоса 2 → 4 | `Logic/Capacity.loadouts`, `LoadoutAction` |
| `collector_pack` | Collector Pack | 149 R$ | золотые рамки Mellowdex, титул Collector, скин Prism Archive | `VipController`, `MellowdexController` |

## Правила
- Владение — `MarketplaceService.UserOwnsGamePassAsync` при каждом входе. Кэш `data.store.passes` нужен на случай сбоя сервиса: при ошибке перк остаётся.
- Ответ Roblox «не владеет» (возврат Robux) снимает перк и его скин.
- Повторно купить нельзя: статус «Owned», сервер откажет.
- Бонусы считаются из списка купленных pass, а не прибавляются к числу: двойного начисления нет.
- VIP и Collector — только косметика, без игровых преимуществ.
- Бесплатная альтернатива сумке: Bag Stitching I/II за Sparks (24 → 32), см. [[INVENTORY_SYSTEM]].
