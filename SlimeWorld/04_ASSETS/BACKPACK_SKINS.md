# BACKPACK SKINS (PROMPT 09)

Рюкзак за спиной, внутри сидят последние пойманные слаймы из настоящей сумки. Только внешний вид: вместимость задаёт [[INVENTORY_SYSTEM]].

| Id | Название | Редкость | Слаймы внутри | Как получить |
|---|---|---|---|---|
| explorer | Explorer Pack | Common | сидят | есть у всех |
| picnic | Picnic Basket | Common | выглядывают | 600 Sparks |
| fishbowl | Wandering Fishbowl | Uncommon | плавают | 1500 |
| toadstool | Toadstool Cottage | Uncommon | сидят | 2500 |
| snail | Snail Caravan | Rare | сидят | 4000 |
| greenhouse | Pocket Greenhouse | Rare | сидят | 4500 |
| cloud_nest | Cloud Nest | Epic | спят | 7500 |
| geode | Amethyst Heart | Epic | плавают | 9000 |
| neon_tubes | Neon Lift | Epic | ездят в лифтах | 10000 |
| frost_lantern | Winter Lantern | Legendary | плавают | победить Hoarhorn |
| orrery | Little Orrery | Legendary | летают по кругу | 20000 и 1 Rebirth |

## Устройство
- `Config/BackpackSkins`: список и проверка покупки. `Visual/BackpackModels`: форма и места для слаймов.
- Сервер `BackpackService` (Remote `BackpackAction`: buy, equip) хранит `data.backpacks`, ставит игроку атрибуты `Backpack` и `BackpackView`.
- Клиент `BackpackController` строит рюкзаки у всех видимых игроков и двигает слаймов.
- Окно: Collection, вкладка Backpacks. Карточка-ссылка: Market, Special Items.
- Materials: внутри рюкзаков нельзя `Glass`, он прячет прозрачных слаймов за собой. Используем SmoothPlastic.

## Добавить рюкзак
Запись в `Config/BackpackSkins`, функция формы с тем же id в `BackpackModels`. Тест `Everwinter.spec` проверит, что форма есть.
