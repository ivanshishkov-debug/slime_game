# FIGMA GUIDELINES

> Доступа к Figma у ИИ-разработчика сейчас нет. Структура ниже — для ручного создания или будущего подключения Figma MCP.

- Файл: `Mellow Drift — UI`. Страницы: `Tokens`, `Components`, `HUD`, `Shop`, `Mellowdex`, `Mobile`.
- Фреймы: Desktop 1920×1080, Phone landscape 844×390 (safe area), Tablet 1180×820.
- Компоненты: Panel, Button (primary/secondary/disabled), SlotBubble (empty/creature/item/active), PriceTag, MoodBadge, Toast, Tab.
- Auto Layout везде (маппинг на `UIListLayout`/`UIPadding`), отступы кратны 4.
- Размеры в Scale-логике: минимальная зона касания 44×44 px на телефоне.
- Экспорт иконок: PNG 256², прозрачный фон → загрузка в Roblox как Decal/Image, ID в [[ASSET_REGISTRY]].
