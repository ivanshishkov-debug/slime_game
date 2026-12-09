--!strict
-- Редкие варианты дикого Меллоу. Шанс — на каждое появление в дикой зоне (сумма ~4%).
--   produce — множитель урожая; skittish — всегда пугливый (см. Logic/Behavior);
--   hopSpeed/hopRate — множители скорости и частоты прыжков; scale — размер модели.

export type VariantDef = {
	id: string,
	displayName: string,
	chance: number,
	produce: number,
	resistBonus: number, -- прибавка к resist вида (не выше потолка зоны, Logic/Suction)
	skittish: boolean,
	hopSpeed: number,
	hopRate: number,
	scale: number,
	color: Color3, -- цвет отметки в HUD и Mellowdex
}

local Variants: { [string]: VariantDef } = {
	shimmer = { id = "shimmer", displayName = "Shimmer", chance = 0.012, produce = 2, resistBonus = 0, skittish = true, hopSpeed = 1, hopRate = 1, scale = 1, color = Color3.fromHex("FFE27A") },
	giant = { id = "giant", displayName = "Giant", chance = 0.012, produce = 3, resistBonus = 1, skittish = false, hopSpeed = 0.8, hopRate = 0.7, scale = 1.7, color = Color3.fromHex("9BE36B") },
	swift = { id = "swift", displayName = "Swift", chance = 0.012, produce = 2, resistBonus = 1, skittish = true, hopSpeed = 1.8, hopRate = 1.8, scale = 0.85, color = Color3.fromHex("7FD3FF") },
	rainbow = { id = "rainbow", displayName = "Rainbow", chance = 0.004, produce = 4, resistBonus = 1, skittish = true, hopSpeed = 1.3, hopRate = 1.2, scale = 1.1, color = Color3.fromHex("FF8FD8") },
}

-- Порядок проверки при броске (детерминированный).
local ORDER = { "rainbow", "giant", "swift", "shimmer" }

local module = {
	defs = table.freeze(Variants),
	ORDER = table.freeze(ORDER),
}

-- roll(r, rainbowMult?) — r в [0,1): id варианта или nil. rainbowMult — погода «радуга» (Logic/Weather).
function module.roll(r: number, rainbowMult: number?): string?
	local acc = 0
	for _, id in ORDER do
		acc += Variants[id].chance * (if id == "rainbow" then rainbowMult or 1 else 1)
		if r < acc then
			return id
		end
	end
	return nil
end

function module.get(id: string?): VariantDef?
	return if id then Variants[id] else nil
end

return table.freeze(module)
