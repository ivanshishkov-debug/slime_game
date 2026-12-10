# FIGMA GUIDELINES

> Доступа к Figma у ИИ-разработчика сейчас нет. Структура ниже — для ручного создания или будущего подключения Figma MCP.

- Файл: `Mellow Drift — UI`. Страницы: `Tokens`, `Components`, `HUD`, `Shop`, `Mellowdex`, `Mobile`.
- Фреймы: Desktop 1920×1080, Phone landscape 844×390 (safe area), Tablet 1180×820.
- Компоненты: Panel, Button (primary/secondary/disabled), SlotBubble (empty/creature/item/active), PriceTag, MoodBadge, Toast, Tab.
- Auto Layout везде (маппинг на `UIListLayout`/`UIPadding`), отступы кратны 4.
- Размеры в Scale-логике: минимальная зона касания 44×44 px на телефоне.
- Экспорт иконок: PNG 256², прозрачный фон → загрузка в Roblox как Decal/Image, ID в [[ASSET_REGISTRY]].

## Дизайн-система v4 (PROMPT 04, 2026-12-10)
Файл: `https://www.figma.com/design/Jt5ugWeNlqgQ5B2IP39dV3`, страница **«SlimeWorld UI v4 — Design System»**.

- **Переменные** (`SlimeWorld Tokens`, режим Jelly Pop):
  - 22 цвета: ink, panel, card, muted, яркие акценты, drain, goo, 6 редкостей = `Config/Rarity`;
  - radius sm/md/lg/full, space xs–xl, stroke/outline.
  - У каждой переменной заданы scopes и WEB-синтаксис `var(--sw-…)`.
- **Текстовые стили:** Display/Title, Heading/Window, Heading/Card, Label/Button (Fredoka One); Body/Heavy, Body/Regular, Caption (Nunito).
- **Компоненты:**
  - `Button` — 4 стиля (Primary, Success, Info, Danger) × 4 состояния (Default, Hover, Pressed, Disabled). Желейная «губа»: тень 5 px, при нажатии 1 px. Цвета привязаны к переменным;
  - `Rarity Badge` × 6;
  - `Health Bar` — Enemy, Player, Core: заливка, догоняющая подложка и блик;
  - `Currency Pill`;
  - 14 иконок `Icon/*`: Spark, Vigor, Drain, Chest, Skin Capsule, Relic, Glimmer Ore, Ancient Gear, Thistle Heart, Mire Pearl, Slag Core, Matriarch Glass, Kiln Ember, Gnash Fang. Это оригинальные векторные иллюстрации, исходники лежат в `art/icons/svg/`.
- **Экраны:**
  - Screen/Reward Popup;
  - Screen/Chest Interaction;
  - Screen/Boss HP Bar.
- **Перенос в Roblox:**
  - иконки повторены фигурами GUI в `client/UI/Icons.luau` (те же формы и цвета), это работает без загрузки картинок;
  - окно наград `ExplorationController.ShowRewards` собрано по Reward Popup: золотая шапка, карточки с иконкой, количеством и бейджем редкости, кнопка Collect;
  - монета HUD теперь иконка Spark;
  - в Атласе у материалов свои иконки;
  - полоса босса — по Boss HP Bar.
- **Не перенесено:** окно сундука (сундук открывается в мире, окно-подтверждение не нужно) и кнопки как отдельный компонент: `Theme.button` уже использует ту же желейную схему.
