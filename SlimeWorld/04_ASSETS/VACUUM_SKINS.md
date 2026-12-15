# VACUUM SKINS

Скины — `shared/Config/VacuumSkins.luau`, применяются `VacuumModels.applySkin(model, skinId)` к деталям по ролям (`Role`: Body, Trim, Accent, Dark, Glow, Tank, Fill). Скин задаёт цвет, материал и блеск каждой роли, цвет свечения и бака, эффект частиц и анимацию свечения.

| Редкость | Скины |
|---|---|
| Common | Graphite (стартовый), Brushed Steel, Mint Fresh, Coral Pop |
| Uncommon | Lemon Zest, Forest Ranger, Bubblegum (пузырьки) |
| Rare | Neon Pulse (пульс), Deep Ocean (пузырьки), Frostbite (снежинки) |
| Epic | Crystal Prism (переливы), Volcanic (угольки, мерцание), Cybernetic (пульс) |
| Legendary | Golden Relic (искры), Celestial (звёзды), Plasma Storm (молнии, мерцание) |
| Mythic | Cosmic Void (звёзды), Aurora (переливы), Ancient Spirit (огоньки) |

## Получение
- **Капсула** (Market → Skins): 750 Sparks, только игровая валюта. Шансы по `Rarity.capsuleWeight`: Common 46%, Uncommon 27%, Rare 15%, Epic 8%, Legendary 3.2%, Mythic 0.8%. Стартовый скин не выпадает.
- Повтор возвращает Sparks: 150 / 250 / 400 / 600 / 900 / 1500 по редкости.
- Epic и выше — объявление всем игрокам.

## Коллекция
Вкладка Skins: капсула с шансами + сетка всех скинов (3D-превью на текущей модели, рамка цвета редкости, Equip / Equipped; закрытые — «?»). Надетый скин сохраняется (`data.skins.equipped`) и виден всем.

## Редкость (`shared/Config/Rarity.luau`)
Общая для скинов и существ: Common (серый), Uncommon (зелёный), Rare (синий), Epic (фиолетовый), Legendary (золотой), Mythic (розово-красный). Limited — зарезервировано.

## Объёмные детали (PROMPT 08)
У всех скинов, кроме стартового Graphite, есть свои детали: корона, фонарь, кораллы, крылья. Код: `shared/Visual/SkinOrnaments`. Деталь не знает форму пылесоса и встаёт в точки крепления стиля (`MOUNTS`), поэтому любой скин подходит любой модели. Собраны кодом из примитивов, не в Blender.
- Новый скин: функция в `SkinOrnaments`, тест `VacuumVisual.spec`.
- Новая модель: строка в `MOUNTS`.
