# THUMBNAIL DESIGN

Рендеры из **наших** моделей (`art/blender/*.fbx`) в Blender Cycles. Чужих картинок и нейросетей нет. Сцена: `art/promo/keyart.py`.

| Файл | Размер | Куда |
|---|---|---|
| `art/promo/thumbnail_hero.png` | 1920×1080 | главное превью |
| `art/promo/thumbnail_winter.png` | 1920×1080 | второе: Everwinter и Hoarhorn |
| `art/promo/thumbnail_ranch.png` | 1920×1080 | третье: слаймы на ранчо |
| `art/promo/game_icon.png` | 1024×1024 | иконка игры, Roblox уменьшит |
| `art/promo/community_icon.png` | 1024×1024 | иконка сообщества |
| `art/promo/community_cover.png` | 1920×720 | обложка сообщества, обрезать под форму на сайте |

## Концепции
| Вариант | Идея | Решение |
|---|---|---|
| A. Вихрь | пылесос затягивает слаймов, они в восторге, Button подмигивает, за спиной все земли | **выбран**: главная механика видна с первого взгляда |
| B. Король зимы | огромный сонный Hoarhorn и маленькие слаймы | второе превью |
| C. Ранчо | довольные слаймы у забора | третье превью |

## Перерисовать
`blender -b --python art/promo/keyart.py -- hero 1920 1080 300 out.png`. Виды: hero, winter, ranch, icon, community, cover.

## Игровые скриншоты
Не сняты: их лучше сделать руками. В Studio запусти Play, впиши `photo on` в `src/tests/AutorunScript.luau` (`return "photo on"`): интерфейс пропадёт. Встань красиво и сними экран. После верни `return ""`.

Что снять: ранчо вечером, светящийся лес Gloomwood, бой с Kilnmother, озеро Everwinter под сиянием, окно Collection с рюкзаками (с интерфейсом).
