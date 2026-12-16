# EVERWINTER: долина за перерождением (PROMPT 09)

Пятая земля. Открывается после **первого Rebirth** (`Zones.everwinter.rebirths = 1`), покупать врата не нужно. Здесь полярная ночь, день не наступает. Frostveil остался как был.

Код: рельеф и декор `server/Assets/Everwinter`, стены, врата и камни-порталы `MapService.buildEverwinter`, вмёрзшие находки `ThawService`.

## Как попасть
- Пешком: Frostveil, ущелье на севере долины (x -660…-632), врата z = -10.
- Камень Waystone на площади хаба. Работает после Rebirth (`TravelService`).
- Сервер проверяет доступ сам: `ZoneAccess`, `ZoneGuardService`. Врата у клиента только картинка.

## Места (прямоугольник x -800…-500, z -398…-70)
| Место | Центр (x, z) | Что там |
|---|---|---|
| Hush Pines | -572, -132 | густой снежный бор |
| Starglass Lake | -650, -212 | ровный лёд, под ним вмёрзший сундук |
| Giant's Rest | -748, -150 | курган и рёбра великана |
| Crystal Garden | -556, -248 | ледяные деревья и папоротники |
| Skywatch Terrace | -546, -346 | террасы по 4 studs, телескоп |
| The Winter Throne | -724, -320 | арена Hoarhorn |
| Echo Cavern | -478, -196 | пещера в восточной стене, тропа от x = -594 |

## Слаймы
Flurrkin (сила пылесоса 1), Mittlet (2), Globelin (4), Boreling (5), Frostfawn (6), Wishmallow (7). Где живут и что едят: `Config/Species`, в игре Mellowdex.

## Механики
- **Вмёрзшие находки.** На карте 9 глыб. Держи Drain около 2.5 с, и лёд отдаст ресурс, еду или слайма. Новая глыба появляется через 90–200 с не ближе 45 studs от игроков.
- **Cold Hearths.** Три очага открывают сундук в центре озера.
- **Погода.** Snowfall, Blizzard, Starfall.
- **Исследование.** 7 сундуков `w_*`, 4 секрета, 2 бонусные реликвии (Frozen Hourglass, Winter Crown). Бонусные не нужны для награды «все реликвии».
- **Босс** Hoarhorn: [[BOSSES]].

## Проверка
`rebirthset 1`, `thawcheck`, `pathaudit`, `caveprobe echo_cavern`, `weather everwinter blizzard`. См. [[TESTING]].
