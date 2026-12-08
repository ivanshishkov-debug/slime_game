# ASSET REGISTRY

Статусы: `planned` → `generated` → `imported` → `optimized` → `in-game`. Статус меняется только после подтверждения.

| Id | Назначение | Размер (studs) | Формат | Tris | Текстуры | Анимации | Путь | Статус |
|---|---|---|---|---|---|---|---|---|
| `mdl_mossbun` | существо | 3×3×3 | Primitive | ≤1500 | цвет | hop, idle, eat | assets/creatures/mossbun | planned |
| `mdl_fizzpip` | существо | 2.5×3×2.5 | Primitive | ≤1500 | цвет + неон-частицы | hop, idle, eat | assets/creatures/fizzpip | planned |
| `mdl_puddlepuff` | существо | 3×3×3 | Primitive | ≤1500 | Glass-материал | float, idle, eat | assets/creatures/puddlepuff | planned |
| `mdl_thornback` | существо | 3.5×3×3.5 | Primitive | ≤1500 | цвет | hop, idle, eat, grumpy | assets/creatures/thornback | planned |
| `mdl_food_*` (4) | еда | ~1 | Primitive | ≤400 | цвет | — | assets/foods | planned |
| `mdl_res_*` (6) | ресурсы/Chord | ~1 | Primitive | ≤400 | цвет/неон | spin (код) | assets/resources | planned |
| `mdl_corral` | загон (L1/L2/HighWalls) | 24×24 | Primitive | ≤3000 | атлас | — | assets/ranch | planned |
| `mdl_exchange_bin` | продажа | 6×6×6 | Primitive | ≤2000 | атлас | — | assets/ranch | planned |
| `mdl_wand` | Tool | 0.4×3 | Primitive | ≤800 | цвет | — | assets/tools | planned |

> До готовности ассетов используются **плейсхолдеры** из примитивов Studio (сферы нужного цвета) — разработка не блокируется.
