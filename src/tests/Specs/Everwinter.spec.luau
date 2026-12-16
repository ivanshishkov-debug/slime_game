--!strict
-- PROMPT 09: доступ в Everwinter, миграция v8, рюкзаки, обучение, меши. Чистая логика и целостность конфигов.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local ZoneAccess = require(Shared.Logic.ZoneAccess)
local Rebirth = require(Shared.Logic.Rebirth)
local Goals = require(Shared.Logic.Goals)
local Suction = require(Shared.Logic.Suction)
local Species = require(Shared.Config.Species)
local Zones = require(Shared.Config.Zones)
local Tutorial = require(Shared.Config.Tutorial)
local BackpackSkins = require(Shared.Config.BackpackSkins)
local Rarity = require(Shared.Config.Rarity)
local Exploration = require(Shared.Config.Exploration)
local WorldAreas = require(Shared.Config.WorldAreas)
local Loot = require(Shared.Logic.Loot)
local BackpackModels = require(Shared.Visual.BackpackModels)
local CreatureModels = require(Shared.Visual.CreatureModels)
local Migrations = require(ServerScriptService.Server.Data.Migrations)
local Sanitize = require(ServerScriptService.Server.Data.Sanitize)
local Template = require(ServerScriptService.Server.Data.Template) :: any

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for k, v in value do
		result[k] = copy(v)
	end
	return result
end

return function(t)
	-- Доступ: и флаг зоны, и перерождение. Одного флага мало (подмена), одного перерождения — тоже (до unlockZones).
	t.check("everwinter is lockable", ZoneAccess.isLockable("everwinter"))
	t.check("closed for a new player", not ZoneAccess.allowed(Template, "everwinter"))
	t.check("flag without rebirth is not enough", not ZoneAccess.allowed({ rebirths = 0, unlockedZones = { everwinter = true } }, "everwinter"))
	t.check("open after rebirth", ZoneAccess.allowed({ rebirths = 1, unlockedZones = { everwinter = true } }, "everwinter"))
	t.check("locked text mentions rebirth", string.find(ZoneAccess.lockedText("everwinter"), "Rebirth") ~= nil)
	local rich = copy(Template)
	rich.sparks, rich.unlockedZones.gloomwood = 1e6, true
	rich.backpacks.owned.geode, rich.backpacks.equipped = true, "geode"
	rich.tutorial.done = true
	local after = Rebirth.apply(rich, Template)
	t.check("rebirth opens everwinter", after.unlockedZones.everwinter == true and after.unlockedZones.gloomwood == nil)
	t.check("rebirth keeps backpacks and tutorial", after.backpacks.equipped == "geode" and after.tutorial.done == true)
	t.check("vale is everwinter, pass gorge is not", ZoneAccess.areaZoneAt(-650, -200) == "everwinter" and ZoneAccess.areaZoneAt(-646, 20) ~= "everwinter")

	-- Со стартовым пылесосом там есть кого ловить, и каждая редкость представлена.
	local kinds, weakest, rarities = 0, math.huge, {}
	for id, def in Species do
		if def.zoneId == "everwinter" then
			kinds += 1
			weakest = math.min(weakest, Suction.resist(id, nil))
			rarities[def.rarity] = true
			t.check(`{id}: habitat exists`, Zones.everwinter.habitats ~= nil and (Zones.everwinter.habitats :: any)[def.habitat or ""] ~= nil)
			t.check(`{id}: has its own model`, CreatureModels.get(id):FindFirstChild("Shell") ~= nil)
		end
	end
	t.check("6 everwinter kinds, starter vacuum works", kinds == 6 and weakest == 1)
	t.check("every rarity lives there", rarities.Common and rarities.Uncommon and rarities.Rare and rarities.Epic and rarities.Legendary and rarities.Mythic or false)

	-- Реликвии земли за перерождение не мешают собрать скин Cartographer.
	local relics = {}
	for _, relic in Exploration.RELICS do
		if not relic.bonus then
			relics[relic.id] = true
		end
	end
	t.check("all relics ignores bonus ones", Loot.allRelics(relics))
	t.check("winter relics still make a zone set", not Loot.zoneRelicsComplete("everwinter", relics))

	-- Миграция v7 → v8.
	local fresh: any = { schemaVersion = 7, guideStep = 1, stats = { caught = 0 }, rebirths = 0, unlockedZones = { mossmeadow = true } }
	t.check("v8 runs", (Migrations.run(fresh)) and fresh.schemaVersion == Migrations.CURRENT_VERSION)
	t.check("v8: newcomer gets the tour", fresh.tutorial.done == false and fresh.backpacks.equipped == "explorer")
	local veteran: any = { schemaVersion = 7, guideStep = 12, stats = { caught = 90 }, rebirths = 2, unlockedZones = { mossmeadow = true } }
	Migrations.run(veteran)
	t.check("v8: veteran skips the tour", veteran.tutorial.done == true and veteran.tutorial.rewarded == true)
	t.check("v8: old rebirths open everwinter", veteran.unlockedZones.everwinter == true)
	local broken = copy(Template)
	broken.backpacks = { owned = {}, equipped = "gone" }
	broken.tutorial.step = 0 / 0
	local fixes = Sanitize.run(broken, Template)
	t.check("sanitize repairs backpack and tutorial", #fixes >= 2 and broken.backpacks.equipped == "explorer" and broken.tutorial.step == 1)
	t.check("sanitize leaves a clean profile alone", #Sanitize.run(copy(Template), Template) == 0)

	-- Рюкзаки: у каждого своя модель с местами для слаймов, покупка честная.
	for _, def in BackpackSkins.list do
		local model = BackpackModels.build(def.id)
		local slots = BackpackModels.slots(model)
		t.check(`backpack {def.id}: model with slots`, #slots >= 3 and #slots <= 5)
		t.check(`backpack {def.id}: config`, Rarity.defs[def.rarity] ~= nil and (def.id == BackpackSkins.DEFAULT or def.cost ~= nil or def.source ~= nil))
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and (part.CanCollide or not part.Massless or part.Anchored) then
				t.check(`backpack {def.id}: parts must not affect physics`, false)
				break
			end
		end
		model:Destroy()
	end
	local slime = BackpackModels.slime("mossbun", "shimmer", 0.8)
	local shell = slime:FindFirstChild("Shell") :: BasePart
	local alive = slime:FindFirstChildWhichIsA("Constraint", true) or slime:FindFirstChildWhichIsA("ParticleEmitter", true) or slime:FindFirstChildWhichIsA("Light", true)
	t.check("pack slime is a light copy of the right size", shell ~= nil and math.abs(shell.Size.X - 0.8) < 0.02 and alive == nil)
	slime:Destroy()
	local data = { sparks = 500, rebirths = 0, backpacks = { owned = { explorer = true }, equipped = "explorer" } }
	t.check("backpack: not enough sparks", not (BackpackSkins.check(data, "picnic")))
	data.sparks = 1e6
	t.check("backpack: can buy", (BackpackSkins.check(data, "picnic")))
	t.check("backpack: orrery needs a rebirth", not (BackpackSkins.check(data, "orrery")))
	t.check("backpack: trophy is not for sale", not (BackpackSkins.check(data, "frost_lantern")))

	-- Обучение: ссылки живые, без тупиков.
	local problems = {}
	local MOODS = { happy = true, joy = true, surprised = true, thinking = true, worried = true, proud = true, sleepy = true, wink = true }
	local controllers = game:GetService("StarterPlayer"):FindFirstChild("Controllers", true)
	for index, step in Tutorial.STEPS do
		if #step.lines == 0 then
			table.insert(problems, `{step.id}: silent`)
		end
		for _, line in step.lines do
			if not MOODS[line.mood] or #line.text > 190 then
				table.insert(problems, `{step.id}: bad line`)
			end
		end
		if step.goal.kind == "metric" and not Goals.hasMetric(step.goal.name :: string) then
			table.insert(problems, `{step.id}: unknown metric`)
		elseif step.goal.kind == "window" and controllers and controllers:FindFirstChild(step.goal.name :: string) == nil then
			table.insert(problems, `{step.id}: unknown window`)
		end
		if step.goal.kind ~= "talk" and (step.task == nil or step.hint == nil) then
			table.insert(problems, `{step.id}: needs a task and a hint`)
		end
		if index == #Tutorial.STEPS and step.goal.kind ~= "talk" then
			table.insert(problems, "last step must always finish")
		end
	end
	for _, chat in Tutorial.CHATS do
		if not MOODS[chat.mood] or (chat.when and not Goals.hasMetric(chat.when.metric)) then
			table.insert(problems, `chat: {string.sub(chat.text, 1, 20)}`)
		end
	end
	t.check("tutorial config", #problems == 0, table.concat(problems, "; "))

	-- Входы в пещеры не закрыты невидимой стеной (так был недоступен Mossy Grotto).
	local world = workspace:WaitForChild("World", 30)
	for _, area in WorldAreas.list do
		if area.cave and world then
			local points = table.clone(area.cave.path)
			table.insert(points, area.cave.hall)
			local blocked = false
			for i = 1, #points - 1 do
				for s = 0, 10 do
					local p = points[i]:Lerp(points[i + 1], s / 10)
					for _, wall in world:GetChildren() do
						if wall.Name == "BoundaryWall" and wall:IsA("BasePart") then
							local d = wall.CFrame:PointToObjectSpace(p)
							if math.abs(d.X) < wall.Size.X / 2 + 1 and math.abs(d.Y) < wall.Size.Y / 2 and math.abs(d.Z) < wall.Size.Z / 2 + 1 then
								blocked = true
							end
						end
					end
				end
			end
			t.check(`cave {area.id} is not walled off`, not blocked)
		end
	end

	-- Вход в Echo Cavern не засыпан: склон у стены был выше потолка туннеля.
	local Everwinter = require(ServerScriptService.Server.Assets.Everwinter) :: any
	local highest = 0
	for x = -546, -510, 4 do
		highest = math.max(highest, Everwinter.surface(x, -190, 22, 10, 20) or 99)
	end
	t.check("echo_cavern mouth is open", highest <= 5, tostring(highest))
end
