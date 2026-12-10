--!strict
-- Античит зон (PROMPT 07a): Logic/ZoneAccess и ZoneGuardService.ZoneAt.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ZoneAccess = require(ReplicatedStorage.Shared.Logic.ZoneAccess)
local WorldAreas = require(ReplicatedStorage.Shared.Config.WorldAreas)
local ZoneGuardService = require(ServerScriptService.Server.Services.ZoneGuardService) :: any

return function(t)
	t.check("gated zones lockable", ZoneAccess.isLockable("gloomwood") and ZoneAccess.isLockable("ember") and ZoneAccess.isLockable("frostveil"))
	t.check("free zones not lockable", not ZoneAccess.isLockable("mossmeadow") and not ZoneAccess.isLockable("hub") and not ZoneAccess.isLockable(nil))
	local fresh = { unlockedZones = { hub = true, plots = true, mossmeadow = true } }
	t.check("new player: meadow allowed", ZoneAccess.allowed(fresh, "mossmeadow") and ZoneAccess.allowed(fresh, nil))
	t.check("new player: gloomwood denied", not ZoneAccess.allowed(fresh, "gloomwood"))
	t.check("no data: gated denied", not ZoneAccess.allowed(nil, "ember"))
	local opened = { unlockedZones = { gloomwood = true } }
	t.check("bought gate: allowed", ZoneAccess.allowed(opened, "gloomwood") and not ZoneAccess.allowed(opened, "ember"))

	-- Участки относятся к своей зоне (арены боссов за вратами тоже закрыты).
	for _, id in { "whisperbog", "matriarch_hollow", "obsidian_shelf", "kiln_crown" } do
		local area = WorldAreas.byId[id] :: any
		t.check(`{id} belongs to {area.zone}`, ZoneAccess.areaZoneAt(area.center.X, area.center.Z) == area.zone)
	end
	t.check("hub is not a locked area", ZoneAccess.areaZoneAt(0, 0) == nil or not ZoneAccess.isLockable(ZoneAccess.areaZoneAt(0, 0)))

	-- Серверная зона точки (по ZoneVolume карты; карта строится при старте — ждём).
	local started = os.clock()
	while ZoneGuardService:ZoneAt(Vector3.new(0, 5, -560)) == nil and os.clock() - started < 30 do
		task.wait(0.5)
	end
	t.check("server: Gloomwood center is gloomwood", ZoneGuardService:ZoneAt(Vector3.new(0, 5, -560)) == "gloomwood")
	t.check("server: Ember center is ember", ZoneGuardService:ZoneAt(Vector3.new(592, 5, 0)) == "ember")
	t.check("server: Lantern Hollow is gloomwood", ZoneGuardService:ZoneAt(Vector3.new(0, 5, -784)) == "gloomwood")
	t.check("server: meadow is free", not ZoneAccess.isLockable(ZoneGuardService:ZoneAt(Vector3.new(100, 5, 100))))
	t.check("server: gate gorge is free", ZoneGuardService:ZoneAt(Vector3.new(0, 5, -395)) == nil)
end
