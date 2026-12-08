# UI IMPLEMENTATION

- UI строится **кодом** в `src/client/UI` ([[ADR-006-ui-in-code]]): `Theme.luau` (токены), `Components/*` (функции-фабрики), `Screens/*` (экран = модуль с `Mount/Unmount/Update`).
- Данные — только из `DataController` (подписка на изменения пути), UI никогда не изменяет данные сам, только шлёт запросы.
- Адаптивность: `UIScale` по короткой стороне экрана, `UIAspectRatioConstraint` для карточек, `GuiService:GetGuiInset()` для safe area.
- `ScreenGui.ResetOnSpawn = false`, `IgnoreGuiInset` осознанно для HUD.
- Статус: не начато (Ф10; минимальный HUD — в Ф5–Ф7 для тестов).
