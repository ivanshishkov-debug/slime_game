# FROSTVEIL — снежная долина (PROMPT 05)

Четвёртая земля. Лежит на западе за перевалом. Открывается улучшением **Frostveil Pass** (`gate_frostveil`): 2500 Sparks, 4 пойманных вида, открытый Gloomwood, пылесос Aether Relic. Это дешевле Ember Reach, поэтому зона идёт второй после Gloomwood.

## Раскладка (MapService)
- Прямоугольник x ∈ [-784, -464], z ∈ [40, 360]. Перевал — коридор x ∈ [-480, -380], z = 180 ± 14.
- Врата `FrostveilGate` стоят на x = -416. До них ведёт дикая тропа луга под углом 150°, она идёт мимо пруда.
- Регион Terrain расширен на запад до x = -896, там горы спускаются к морю.

| Место | Центр | Что там | Вид |
|---|---|---|---|
| Drift Fields | (-560, 110) | мягкие дюны, снеговики | **Drifflet** (Common) |
| Whitepine Wood | (-705, 115) | густой бор заснеженных сосен, трава под соснами | **Pinepuff** (Common) |
| Glassmere | (-635, 225) | замёрзшее озеро (Terrain Glacier), трещины, камыш | **Shardle** (Uncommon) |
| Steamwell Springs | (-535, 300) | три тёплые чаши с водой, пар, тёплый свет | **Brrbble** (Uncommon) |
| Aurora Ridge | (-735, 300) | плато, лёд пятнами, ленты сияния (Beam) | **Glimmerfrost** (Rare, только ночью) |
| Icicle Spires | (-625, 330) | роща ледяных шпилей (стекло и неон) | **Yetling** (Epic, Grumpy, одиночка) |
| Polar Peak | (-745, 62) | конус уступами по 4 studs, звезда-маяк | **Polaris** (Legendary) |

- Еда: **Snowroot** (Veggie), **Frostberry** (Fruit), Glowmite. Меши взяты из Blender-моделей корнеплода и ягоды, раскраска своя.
- Агрессивные: Gnashling, Zipling, Gloopert в сизом оттенке (`Hostiles.ZONES.frostveil`).
- Погода: Crisp (ясно), **Snowfall** (снегопад, редкие ×1.5), **Aurora** (редкие ×2.5).
- Атмосфера: холодный голубой туман, медленные снежинки, спокойная музыка из уже используемых лицензированных треков.
- Исследование: 7 сундуков (`f_*`), в том числе невидимый на гребне (нужна Seeker Lens) и позолоченный на пике с реликвией **Aurora Bell**. 3 секрета: Glassmere, Steamwell Springs, Polar Peak.

## Новые виды старых земель
- **Cloverkin** — Mossmeadow, Uncommon, четырёхлистник на макушке.
- **Lumiwick** — Gloomwood, Lantern Glade, Rare, свеча с огоньком.
- **Geyserling** — Ember Reach, Cinder Flats, Uncommon, кратер-носик и пар.

## Dev
- `gate frostveil` — открыть зону без покупки.
- `tp ice_lake`, `tp frost_peak` и т.д. — телепорт к месту обитания вида (работает для всех `Zones.habitats`).
- `weather frostveil snowfall` или `weather frostveil aurora` — включить погоду.
