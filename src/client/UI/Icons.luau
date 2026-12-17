--!strict
--[[
	Icons — оригинальные иллюстрации интерфейса, собранные из фигур GUI (без картинок и эмодзи).
	Единый стиль «Jelly Pop»: скруглённые формы, вертикальный градиент объёма (светлее сверху),
	белый блик на крупных формах, тёмно-фиолетовый контур #3B2A4D 2 px; детали (глаза, точки) — без контура.
	Рисуются в квадратную рамку (координаты — доли 0..1 от её стороны), поэтому чёткие на любом размере и UIScale.

	Icons.draw(frame, name) -> boolean   — нарисовать в рамку (false — нет такой иконки)
	Icons.has(name) -> boolean
	Icons.NAMES — список (для витрины и тестов).
]]

local Icons = {}

local ImageAtlas = require(script.Parent:WaitForChild("ImageAtlas"))

local INK = Color3.fromHex("3B2A4D")
local WHITE = Color3.new(1, 1, 1)
local P = {
	cream = Color3.fromHex("FFF6E5"),
	paper = Color3.fromHex("FFFDF8"),
	wood = Color3.fromHex("C98A55"),
	woodDark = Color3.fromHex("9C6638"),
	red = Color3.fromHex("FF6B6B"),
	redDark = Color3.fromHex("D94C55"),
	yellow = Color3.fromHex("FFC93C"),
	gold = Color3.fromHex("F2A922"),
	green = Color3.fromHex("5FD68C"),
	greenDark = Color3.fromHex("3FB36E"),
	mint = Color3.fromHex("7FE8C8"),
	blue = Color3.fromHex("6CC0FF"),
	glass = Color3.fromHex("BDEBFF"),
	pink = Color3.fromHex("FF86BD"),
	pinkDark = Color3.fromHex("E0609C"),
	purple = Color3.fromHex("A98BFF"),
	purpleDark = Color3.fromHex("7E5FE0"),
	orange = Color3.fromHex("FF9F5A"),
	tan = Color3.fromHex("EBC07A"),
	steel = Color3.fromHex("9DB0CC"),
	steelDark = Color3.fromHex("6F82A3"),
	muted = Color3.fromHex("B9A7C9"),
}

-- Фигура: { c = цвет, x, y = центр, w, h = размер, r = скругление (0..0.5), rot = поворот,
--   flat = без контура и градиента (детали), shine = блик, ring = только контур (ручки), t = прозрачность, glyph = текст }
type Shape = {
	c: Color3,
	x: number,
	y: number,
	w: number,
	h: number,
	r: number?,
	rot: number?,
	flat: boolean?,
	shine: boolean?,
	ring: number?,
	half: boolean?,
	t: number?,
	glyph: string?,
}

local function s(c: Color3, x: number, y: number, w: number, h: number, r: number?, extra: { [string]: any }?): Shape
	local shape: any = { c = c, x = x, y = y, w = w, h = h, r = r or 0.15 }
	for k, v in extra or {} do
		shape[k] = v
	end
	return shape
end

local DEFS: { [string]: { Shape } } = {}

-- Дом (Home): труба, крыша-ромб, кремовый дом, окна, дверь.
DEFS.home = {
	s(P.redDark, 0.73, 0.27, 0.11, 0.22, 0.15),
	s(P.red, 0.5, 0.47, 0.56, 0.56, 0.14, { rot = 45, shine = true }),
	s(P.cream, 0.5, 0.67, 0.62, 0.46, 0.12),
	s(P.blue, 0.3, 0.6, 0.15, 0.15, 0.25),
	s(P.blue, 0.7, 0.6, 0.15, 0.15, 0.25),
	s(P.wood, 0.5, 0.77, 0.19, 0.27, 0.35),
	s(P.gold, 0.55, 0.78, 0.04, 0.04, 0.5, { flat = true }),
}

-- Лавка (Shop — телепорт): полосатый навес, витрина, дверь.
DEFS.store = {
	s(P.cream, 0.5, 0.66, 0.74, 0.5, 0.1),
	s(P.blue, 0.35, 0.7, 0.24, 0.22, 0.2, { shine = true }),
	s(P.wood, 0.67, 0.74, 0.19, 0.32, 0.3),
	s(P.woodDark, 0.5, 0.21, 0.84, 0.09, 0.5),
}
for i = 0, 4 do
	table.insert(DEFS.store, s(if i % 2 == 0 then P.red else P.paper, 0.18 + i * 0.16, 0.36, 0.17, 0.22, 0.45))
end

-- Мешок с монетой (Sell).
DEFS.sell = {
	s(P.tan, 0.5, 0.21, 0.42, 0.17, 0.5),
	s(P.tan, 0.5, 0.62, 0.7, 0.62, 0.45, { shine = true }),
	s(P.woodDark, 0.5, 0.32, 0.34, 0.09, 0.5),
	s(P.yellow, 0.5, 0.64, 0.34, 0.34, 0.5),
	s(P.gold, 0.5, 0.64, 0.2, 0.2, 0.5, { flat = true }),
	s(WHITE, 0.78, 0.26, 0.11, 0.11, 0.1, { rot = 45, flat = true }),
}

-- Пакет покупок со звёздочкой (Market — окно магазина).
DEFS.market = {
	s(P.pinkDark, 0.5, 0.3, 0.36, 0.34, 0.5, { ring = 3.5 }),
	s(P.pink, 0.5, 0.63, 0.7, 0.6, 0.14, { shine = true }),
	s(P.yellow, 0.5, 0.65, 0.22, 0.22, 0.12, { flat = true }),
	s(P.yellow, 0.5, 0.65, 0.22, 0.22, 0.12, { rot = 45, flat = true }),
	s(WHITE, 0.5, 0.65, 0.08, 0.08, 0.5, { flat = true }),
}

-- Палец вверх (окно кодов: просьба о лайке).
DEFS.like = {
	s(P.yellow, 0.5, 0.36, 0.2, 0.52, 0.4, { rot = 16, shine = true }),
	s(P.yellow, 0.6, 0.62, 0.54, 0.5, 0.28, { shine = true }),
	s(P.yellow, 0.82, 0.5, 0.2, 0.13, 0.5),
	s(P.yellow, 0.84, 0.63, 0.2, 0.13, 0.5),
	s(P.yellow, 0.82, 0.76, 0.2, 0.13, 0.5),
	s(P.blue, 0.2, 0.64, 0.24, 0.54, 0.2, { shine = true }),
}

-- Рюкзак (Bag — инвентарь).
DEFS.bag = {
	s(P.greenDark, 0.5, 0.15, 0.28, 0.16, 0.5, { ring = 3.5 }),
	s(P.green, 0.5, 0.57, 0.68, 0.72, 0.32, { shine = true }),
	s(P.greenDark, 0.5, 0.37, 0.68, 0.3, 0.4),
	s(P.mint, 0.5, 0.72, 0.44, 0.24, 0.3),
	s(P.yellow, 0.5, 0.5, 0.13, 0.11, 0.25),
}

-- Книга со слаймом (Dex / Creature Collection).
DEFS.dex = {
	s(P.redDark, 0.64, 0.12, 0.08, 0.2, 0.2),
	s(P.purpleDark, 0.53, 0.53, 0.68, 0.78, 0.1),
	s(P.paper, 0.51, 0.51, 0.62, 0.74, 0.06),
	s(P.purple, 0.46, 0.5, 0.62, 0.76, 0.1, { shine = true }),
	s(P.mint, 0.46, 0.6, 0.36, 0.26, 0.45),
	s(P.mint, 0.46, 0.5, 0.16, 0.12, 0.5, { flat = true }),
	s(INK, 0.4, 0.59, 0.05, 0.08, 0.5, { flat = true }),
	s(INK, 0.52, 0.59, 0.05, 0.08, 0.5, { flat = true }),
}

-- Атлас: сложенная карта (три панели), тропа пунктиром, озерцо и красная булавка.
DEFS.atlas = {
	s(P.woodDark, 0.5, 0.56, 0.84, 0.66, 0.08),
	s(P.tan, 0.24, 0.52, 0.28, 0.62, 0.06, { rot = -4 }),
	s(P.cream, 0.5, 0.5, 0.28, 0.62, 0.04),
	s(P.tan, 0.76, 0.52, 0.28, 0.62, 0.06, { rot = 4, shine = true }),
	s(P.blue, 0.72, 0.62, 0.16, 0.12, 0.5, { flat = true }),
	s(P.green, 0.28, 0.4, 0.14, 0.12, 0.5, { flat = true }),
	s(P.woodDark, 0.32, 0.64, 0.06, 0.06, 0.5, { flat = true }),
	s(P.woodDark, 0.42, 0.58, 0.06, 0.06, 0.5, { flat = true }),
	s(P.woodDark, 0.52, 0.52, 0.06, 0.06, 0.5, { flat = true }),
	s(P.redDark, 0.6, 0.38, 0.05, 0.16, 0.3),
	s(P.red, 0.6, 0.28, 0.16, 0.16, 0.5, { shine = true }),
}

-- Пылесос (Vacuum Collection): бак, корпус, шланг, насадка, колесо, огонёк.
DEFS.vacuum = {
	s(P.purpleDark, 0.2, 0.66, 0.15, 0.34, 0.4, { rot = -18 }),
	s(P.steel, 0.82, 0.56, 0.3, 0.3, 0.3, { shine = true }),
	s(P.purple, 0.5, 0.57, 0.58, 0.4, 0.35, { shine = true }),
	s(P.glass, 0.45, 0.33, 0.36, 0.26, 0.45, { t = 0.05, shine = true }),
	s(P.mint, 0.45, 0.35, 0.16, 0.1, 0.5, { flat = true }),
	s(P.steelDark, 0.95, 0.56, 0.08, 0.24, 0.4),
	s(P.mint, 0.97, 0.56, 0.04, 0.14, 0.5, { flat = true }),
	s(P.yellow, 0.5, 0.62, 0.1, 0.1, 0.5, { flat = true }),
	s(P.purpleDark, 0.5, 0.75, 0.42, 0.06, 0.5, { flat = true }),
}

-- Палитра с красками (Skin Collection).
DEFS.skins = {
	s(P.tan, 0.5, 0.54, 0.84, 0.66, 0.5, { rot = -12, shine = true }),
	s(P.paper, 0.64, 0.7, 0.14, 0.12, 0.5),
	s(P.pink, 0.3, 0.46, 0.14, 0.14, 0.5),
	s(P.blue, 0.48, 0.34, 0.14, 0.14, 0.5),
	s(P.yellow, 0.68, 0.4, 0.14, 0.14, 0.5),
	s(P.green, 0.34, 0.68, 0.14, 0.14, 0.5),
}

-- Календарь со звездой (Daily).
DEFS.daily = {
	s(P.paper, 0.5, 0.58, 0.76, 0.68, 0.14),
	s(P.red, 0.5, 0.33, 0.76, 0.2, 0.3, { shine = true }),
	s(INK, 0.33, 0.21, 0.07, 0.17, 0.5, { flat = true }),
	s(INK, 0.67, 0.21, 0.07, 0.17, 0.5, { flat = true }),
	s(P.yellow, 0.5, 0.66, 0.26, 0.26, 0.15),
	s(P.yellow, 0.5, 0.66, 0.26, 0.26, 0.15, { rot = 45, flat = true }),
}

-- Шестерёнка (Settings): 4 бруска = 8 зубцов, диск, отверстие.
DEFS.settings = {}
for k = 0, 3 do
	table.insert(DEFS.settings, s(P.steelDark, 0.5, 0.5, 0.2, 0.9, 0.25, { rot = k * 45 }))
end
table.insert(DEFS.settings, s(P.steel, 0.5, 0.5, 0.7, 0.7, 0.5, { shine = true }))
table.insert(DEFS.settings, s(P.cream, 0.5, 0.5, 0.28, 0.28, 0.5))

-- Меню: четыре цветных «желе»-квадрата.
DEFS.menu = {
	s(P.pink, 0.3, 0.3, 0.36, 0.36, 0.3, { shine = true }),
	s(P.blue, 0.7, 0.3, 0.36, 0.36, 0.3, { shine = true }),
	s(P.green, 0.3, 0.7, 0.36, 0.36, 0.3, { shine = true }),
	s(P.yellow, 0.7, 0.7, 0.36, 0.36, 0.3, { shine = true }),
}

-- Газета (News).
DEFS.news = {
	s(P.paper, 0.52, 0.53, 0.7, 0.78, 0.08, { rot = -6 }),
	s(P.blue, 0.5, 0.33, 0.46, 0.2, 0.15, { rot = -6 }),
	s(P.muted, 0.47, 0.55, 0.46, 0.05, 0.5, { rot = -6, flat = true }),
	s(P.muted, 0.48, 0.65, 0.46, 0.05, 0.5, { rot = -6, flat = true }),
	s(P.muted, 0.46, 0.75, 0.32, 0.05, 0.5, { rot = -6, flat = true }),
}

-- Подарок (Redeem Code).
DEFS.gift = {
	s(P.yellow, 0.37, 0.22, 0.22, 0.17, 0.5),
	s(P.yellow, 0.63, 0.22, 0.22, 0.17, 0.5),
	s(P.red, 0.5, 0.64, 0.68, 0.5, 0.1, { shine = true }),
	s(P.redDark, 0.5, 0.37, 0.8, 0.17, 0.15),
	s(P.yellow, 0.5, 0.6, 0.14, 0.62, 0.1),
}

-- Облачко с вопросом (Help).
DEFS.help = {
	s(P.blue, 0.33, 0.78, 0.17, 0.17, 0.15, { rot = 45 }),
	s(P.blue, 0.5, 0.46, 0.8, 0.68, 0.5, { shine = true }),
	s(WHITE, 0.5, 0.47, 0.5, 0.5, 0, { flat = true, glyph = "?" }),
}

-- Слайм (Creatures).
DEFS.slime = {
	s(P.mint, 0.5, 0.36, 0.4, 0.32, 0.5),
	s(P.mint, 0.5, 0.62, 0.8, 0.58, 0.5, { shine = true }),
	s(INK, 0.38, 0.6, 0.09, 0.14, 0.5, { flat = true }),
	s(INK, 0.62, 0.6, 0.09, 0.14, 0.5, { flat = true }),
	s(WHITE, 0.4, 0.57, 0.035, 0.05, 0.5, { flat = true }),
	s(WHITE, 0.64, 0.57, 0.035, 0.05, 0.5, { flat = true }),
	s(P.pink, 0.27, 0.72, 0.1, 0.06, 0.5, { flat = true, t = 0.2 }),
	s(P.pink, 0.73, 0.72, 0.1, 0.06, 0.5, { flat = true, t = 0.2 }),
}

-- ===== Погода (чип в HUD, WeatherController) =====
local function cloud(color: Color3, dy: number): { Shape }
	return {
		s(color, 0.33, 0.52 + dy, 0.36, 0.36, 0.5),
		s(color, 0.57, 0.43 + dy, 0.46, 0.46, 0.5, { shine = true }),
		s(color, 0.74, 0.57 + dy, 0.3, 0.3, 0.5),
		s(color, 0.53, 0.64 + dy, 0.66, 0.22, 0.5),
	}
end
local function with(base: { Shape }, extra: { Shape }): { Shape }
	local out = table.clone(base)
	for _, shape in extra do
		table.insert(out, shape)
	end
	return out
end

DEFS.sun = {}
for k = 0, 3 do
	table.insert(DEFS.sun, s(P.gold, 0.5, 0.5, 0.12, 0.94, 0.5, { rot = k * 45 }))
end
table.insert(DEFS.sun, s(P.yellow, 0.5, 0.5, 0.58, 0.58, 0.5, { shine = true }))

DEFS.rain = with(cloud(P.paper, -0.1), {
	s(P.blue, 0.34, 0.82, 0.08, 0.17, 0.5, { rot = 15 }),
	s(P.blue, 0.55, 0.86, 0.08, 0.17, 0.5, { rot = 15 }),
	s(P.blue, 0.76, 0.8, 0.08, 0.17, 0.5, { rot = 15 }),
})

DEFS.rainbow = {
	s(P.red, 0.5, 0.72, 0.9, 0.9, 0.5, { ring = 5, half = true }),
	s(P.yellow, 0.5, 0.72, 0.66, 0.66, 0.5, { ring = 5, half = true }),
	s(P.blue, 0.5, 0.72, 0.42, 0.42, 0.5, { ring = 5, half = true }),
	s(P.paper, 0.18, 0.76, 0.3, 0.2, 0.5),
	s(P.paper, 0.82, 0.76, 0.3, 0.2, 0.5),
}

DEFS.fog = with(cloud(P.muted, -0.12), {
	s(P.muted, 0.46, 0.78, 0.62, 0.07, 0.5, { flat = true }),
	s(P.muted, 0.56, 0.9, 0.5, 0.07, 0.5, { flat = true, t = 0.3 }),
})

DEFS.snow = with(cloud(P.paper, -0.12), {
	s(P.paper, 0.3, 0.84, 0.1, 0.1, 0.3, { rot = 45, shine = true }),
	s(P.paper, 0.55, 0.92, 0.12, 0.12, 0.3, { rot = 45, shine = true }),
	s(P.paper, 0.78, 0.82, 0.1, 0.1, 0.3, { rot = 45, shine = true }),
})

DEFS.aurora = {
	s(P.mint, 0.3, 0.5, 0.18, 0.8, 0.5, { rot = 12, shine = true }),
	s(P.purple, 0.5, 0.46, 0.18, 0.84, 0.5, { rot = -6, shine = true }),
	s(P.mint, 0.7, 0.52, 0.18, 0.78, 0.5, { rot = 10, shine = true }),
}

DEFS.petals = {
	s(P.pink, 0.32, 0.36, 0.34, 0.2, 0.5, { rot = -30, shine = true }),
	s(P.pinkDark, 0.66, 0.5, 0.3, 0.18, 0.5, { rot = 25 }),
	s(P.pink, 0.42, 0.74, 0.3, 0.18, 0.5, { rot = 60 }),
	s(P.green, 0.74, 0.22, 0.2, 0.12, 0.5, { rot = -40 }),
}

DEFS.spores = {
	s(P.cream, 0.5, 0.74, 0.18, 0.32, 0.3),
	s(P.purple, 0.5, 0.5, 0.64, 0.36, 0.5, { shine = true }),
	s(P.mint, 0.2, 0.24, 0.12, 0.12, 0.5, { flat = true }),
	s(P.mint, 0.8, 0.2, 0.1, 0.1, 0.5, { flat = true }),
	s(P.mint, 0.86, 0.66, 0.08, 0.08, 0.5, { flat = true }),
	s(P.mint, 0.14, 0.7, 0.08, 0.08, 0.5, { flat = true }),
}

DEFS.ash = with(cloud(P.steelDark, -0.12), {
	s(P.muted, 0.32, 0.82, 0.08, 0.08, 0.2, { rot = 30, flat = true }),
	s(P.muted, 0.56, 0.9, 0.07, 0.07, 0.2, { rot = 10, flat = true }),
	s(P.muted, 0.78, 0.8, 0.08, 0.08, 0.2, { rot = 50, flat = true }),
})

DEFS.storm = with(cloud(P.steelDark, -0.14), {
	s(P.orange, 0.34, 0.8, 0.13, 0.13, 0.15, { rot = 45 }),
	s(P.yellow, 0.6, 0.88, 0.1, 0.1, 0.15, { rot = 45 }),
	s(P.red, 0.8, 0.78, 0.09, 0.09, 0.15, { rot = 45 }),
})

-- ===== Игровые предметы (PROMPT 04, по Figma «Icons — game assets») =====
local G = {
	spark = Color3.fromHex("FFC93C"),
	ember = Color3.fromHex("FF8A3D"),
	rock = Color3.fromHex("7E7698"),
	crystal = Color3.fromHex("8FD3FF"),
	brass = Color3.fromHex("D9A35E"),
	slag = Color3.fromHex("4A3A40"),
	shell = Color3.fromHex("6A5A9E"),
	pearl = Color3.fromHex("E6D4FF"),
	amber = Color3.fromHex("FFD58A"),
	bone = Color3.fromHex("F4E8CF"),
	teal = Color3.fromHex("5BD6B8"),
}

-- Sparks (валюта): четырёхлучевая звезда.
DEFS.spark = {
	s(G.spark, 0.5, 0.5, 0.22, 0.92, 0.5),
	s(G.spark, 0.5, 0.5, 0.92, 0.22, 0.5),
	s(G.spark, 0.5, 0.5, 0.42, 0.42, 0.18, { rot = 45, shine = true }),
	s(Color3.fromHex("FFF6C8"), 0.5, 0.5, 0.16, 0.16, 0.2, { rot = 45, flat = true }),
	s(WHITE, 0.8, 0.2, 0.08, 0.08, 0.5, { flat = true }),
}

-- Vigor (здоровье игрока): сердце с крестиком.
DEFS.vigor = {
	s(P.pinkDark, 0.5, 0.58, 0.46, 0.46, 0.14, { rot = 45 }),
	s(P.pink, 0.35, 0.4, 0.4, 0.4, 0.5, { shine = true }),
	s(P.pink, 0.65, 0.4, 0.4, 0.4, 0.5),
	s(P.pink, 0.5, 0.56, 0.38, 0.38, 0.12, { rot = 45, flat = true }),
	s(WHITE, 0.5, 0.5, 0.26, 0.08, 0.5, { flat = true }),
	s(WHITE, 0.5, 0.5, 0.08, 0.26, 0.5, { flat = true }),
}

-- Drain (атака): розовый вихрь затягивания.
DEFS.drain = {
	s(Color3.fromHex("FF5C8A"), 0.5, 0.5, 0.82, 0.82, 0.5, { ring = 4 }),
	s(Color3.fromHex("FF8FB0"), 0.5, 0.5, 0.5, 0.5, 0.5, { ring = 4 }),
	s(Color3.fromHex("FF5C8A"), 0.5, 0.5, 0.2, 0.2, 0.5, { shine = true }),
}

-- Сундук: крышка, корпус, обручи, замок.
DEFS.chest = {
	s(P.wood, 0.5, 0.38, 0.84, 0.36, 0.45, { shine = true }),
	s(P.wood, 0.5, 0.68, 0.84, 0.44, 0.1),
	s(P.tan, 0.27, 0.55, 0.09, 0.66, 0.2, { flat = true }),
	s(P.tan, 0.73, 0.55, 0.09, 0.66, 0.2, { flat = true }),
	s(P.yellow, 0.5, 0.56, 0.2, 0.24, 0.25),
	s(INK, 0.5, 0.56, 0.05, 0.08, 0.5, { flat = true }),
}

-- Капсула скина: бело-розовая пилюля под наклоном.
DEFS.capsule = {
	s(P.paper, 0.5, 0.52, 0.44, 0.82, 0.5, { rot = -35 }),
	s(Color3.fromHex("FF4FA3"), 0.39, 0.36, 0.44, 0.46, 0.5, { rot = -35, shine = true }),
	s(INK, 0.47, 0.47, 0.5, 0.06, 0.5, { rot = -35, flat = true }),
	s(Color3.fromHex("FFE27A"), 0.82, 0.2, 0.14, 0.14, 0.15, { rot = 45 }),
}

-- Реликвия: золотой амулет с бирюзовым камнем.
DEFS.relic = {
	s(P.gold, 0.5, 0.17, 0.3, 0.18, 0.5, { ring = 3 }),
	s(P.yellow, 0.5, 0.6, 0.56, 0.56, 0.16, { rot = 45, shine = true }),
	s(G.teal, 0.5, 0.6, 0.3, 0.3, 0.5),
	s(WHITE, 0.45, 0.55, 0.08, 0.06, 0.5, { flat = true }),
}

-- Материалы (Config/Materials.icon).
DEFS.ore = {
	s(G.crystal, 0.44, 0.4, 0.16, 0.48, 0.3, { rot = -12, shine = true }),
	s(G.crystal, 0.64, 0.45, 0.14, 0.36, 0.3, { rot = 22 }),
	s(G.crystal, 0.27, 0.55, 0.12, 0.26, 0.3, { rot = -28 }),
	s(G.rock, 0.5, 0.74, 0.84, 0.34, 0.42, { shine = true }),
	s(WHITE, 0.82, 0.2, 0.07, 0.07, 0.5, { flat = true }),
}
DEFS.gear = {
	s(G.brass, 0.5, 0.5, 0.92, 0.2, 0.2),
	s(G.brass, 0.5, 0.5, 0.2, 0.92, 0.2),
	s(G.brass, 0.5, 0.5, 0.92, 0.2, 0.2, { rot = 45 }),
	s(G.brass, 0.5, 0.5, 0.92, 0.2, 0.2, { rot = -45 }),
	s(G.brass, 0.5, 0.5, 0.72, 0.72, 0.5, { shine = true }),
	s(Color3.fromHex("6B4A2A"), 0.5, 0.5, 0.28, 0.28, 0.5),
}
DEFS.thistle = {
	s(P.purple, 0.38, 0.2, 0.1, 0.3, 0.5, { rot = -25 }),
	s(P.purple, 0.62, 0.2, 0.1, 0.3, 0.5, { rot = 25 }),
	s(P.purple, 0.5, 0.16, 0.1, 0.34, 0.5),
	s(P.greenDark, 0.5, 0.64, 0.46, 0.46, 0.14, { rot = 45 }),
	s(P.green, 0.36, 0.46, 0.38, 0.38, 0.5, { shine = true }),
	s(P.green, 0.64, 0.46, 0.38, 0.38, 0.5),
	s(P.green, 0.5, 0.62, 0.36, 0.36, 0.12, { rot = 45, flat = true }),
}
DEFS.pearl = {
	s(G.shell, 0.5, 0.76, 0.88, 0.34, 0.5),
	s(G.pearl, 0.5, 0.46, 0.52, 0.52, 0.5, { shine = true }),
	s(WHITE, 0.58, 0.56, 0.07, 0.07, 0.5, { flat = true, t = 0.3 }),
}
DEFS.core = {
	s(G.ember, 0.5, 0.5, 0.96, 0.96, 0.5, { flat = true, t = 0.7 }),
	s(G.slag, 0.5, 0.52, 0.78, 0.74, 0.34, { rot = 8, shine = true }),
	s(G.ember, 0.4, 0.42, 0.26, 0.05, 0.5, { rot = 40, flat = true }),
	s(G.ember, 0.62, 0.48, 0.24, 0.05, 0.5, { rot = -20, flat = true }),
	s(G.ember, 0.5, 0.66, 0.05, 0.22, 0.5, { rot = 15, flat = true }),
	s(Color3.fromHex("FFF1A8"), 0.5, 0.52, 0.16, 0.16, 0.5, { flat = true }),
}
DEFS.lantern = {
	s(G.amber, 0.5, 0.5, 0.96, 0.96, 0.5, { flat = true, t = 0.65 }),
	s(G.amber, 0.5, 0.52, 0.44, 0.62, 0.2, { rot = 45, shine = true }),
	s(Color3.fromHex("D9902E"), 0.5, 0.52, 0.03, 0.56, 0.5, { flat = true, t = 0.4 }),
	s(WHITE, 0.84, 0.18, 0.07, 0.07, 0.5, { flat = true }),
}
DEFS.flame = {
	s(G.ember, 0.5, 0.3, 0.3, 0.3, 0.2, { rot = 45 }),
	s(G.ember, 0.5, 0.46, 0.44, 0.44, 0.5, { shine = true }),
	s(Color3.fromHex("FFF4A8"), 0.5, 0.52, 0.2, 0.2, 0.5, { flat = true }),
	s(Color3.fromHex("B85A36"), 0.5, 0.78, 0.8, 0.3, 0.45),
}
DEFS.fang = {
	s(G.bone, 0.52, 0.5, 0.32, 0.86, 0.5, { rot = 22, shine = true }),
	s(P.tan, 0.38, 0.2, 0.36, 0.14, 0.5, { rot = 22 }),
}

Icons.NAMES = {}
for name in DEFS do
	table.insert(Icons.NAMES, name)
end
table.sort(Icons.NAMES)

function Icons.has(name: string): boolean
	return DEFS[name] ~= nil or ImageAtlas.has(name)
end

local function lighten(color: Color3, amount: number): Color3
	return color:Lerp(WHITE, amount)
end

function Icons.draw(frame: GuiObject, name: string): boolean
	-- Сначала нарисованная картинка из атласа (UI/ImageAtlas), иначе — фигуры ниже.
	if ImageAtlas.apply(frame, name) then
		return true
	end
	local def = DEFS[name]
	if def == nil then
		return false
	end
	local baseZ = frame.ZIndex
	for index, shape in def do
		local z = baseZ + index
		if shape.glyph then
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(shape.x, shape.y)
			label.Size = UDim2.fromScale(shape.w, shape.h)
			label.Text = shape.glyph
			label.TextScaled = true
			label.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
			label.TextColor3 = shape.c
			label.ZIndex = z
			local outline = Instance.new("UIStroke")
			outline.Color = INK
			outline.Thickness = 1.5
			outline.Parent = label
			label.Parent = frame
			continue
		end
		local f = Instance.new("Frame")
		f.Name = name
		f.BorderSizePixel = 0
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(shape.x, shape.y)
		f.Size = UDim2.fromScale(shape.w, shape.h)
		f.Rotation = shape.rot or 0
		f.ZIndex = z
		f.BackgroundColor3 = shape.c
		f.BackgroundTransparency = if shape.ring then 1 else (shape.t or 0)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(shape.r or 0.15, 0)
		corner.Parent = f
		if shape.ring then
			-- Ручка: цветное кольцо с тёмной обводкой снаружи (два контура).
			local outer = Instance.new("UIStroke")
			outer.Color = INK
			outer.Thickness = shape.ring + 3
			outer.Parent = f
			local inner = Instance.new("Frame")
			inner.BackgroundTransparency = 1
			inner.Size = UDim2.fromScale(1, 1)
			inner.ZIndex = z
			local innerCorner = Instance.new("UICorner")
			innerCorner.CornerRadius = UDim.new(shape.r or 0.15, 0)
			innerCorner.Parent = inner
			local color = Instance.new("UIStroke")
			color.Color = shape.c
			color.Thickness = shape.ring
			color.Parent = inner
			inner.Parent = f
		elseif not shape.flat then
			local stroke = Instance.new("UIStroke")
			stroke.Color = INK
			stroke.Thickness = 2
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			stroke.Parent = f
			local gradient = Instance.new("UIGradient")
			gradient.Rotation = 90 - (shape.rot or 0)
			gradient.Color = ColorSequence.new(lighten(shape.c, 0.3), shape.c:Lerp(INK, 0.08))
			gradient.Parent = f
		end
		if shape.shine then
			local shine = Instance.new("Frame")
			shine.BorderSizePixel = 0
			shine.BackgroundColor3 = WHITE
			shine.BackgroundTransparency = 0.35
			shine.AnchorPoint = Vector2.new(0.5, 0.5)
			shine.Position = UDim2.fromScale(0.36, 0.24)
			shine.Size = UDim2.fromScale(0.34, 0.14)
			shine.Rotation = -18
			shine.ZIndex = z
			local shineCorner = Instance.new("UICorner")
			shineCorner.CornerRadius = UDim.new(0.5, 0)
			shineCorner.Parent = shine
			shine.Parent = f
		end
		if shape.half then
			-- Полукольцо (радуга): верхняя половина фигуры в обрезающей рамке (с запасом 8 px под контур).
			local clip = Instance.new("Frame")
			clip.BackgroundTransparency = 1
			clip.ClipsDescendants = true
			clip.AnchorPoint = Vector2.new(0.5, 0)
			clip.Position = UDim2.new(shape.x, 0, shape.y - shape.h / 2, -8)
			clip.Size = UDim2.new(shape.w, 16, shape.h / 2, 8)
			clip.ZIndex = z
			f.AnchorPoint = Vector2.new(0.5, 0)
			f.Position = UDim2.new(0.5, 0, 0, 8)
			f.Size = UDim2.new(1, -16, 2, -16)
			f.Parent = clip
			clip.Parent = frame
		else
			f.Parent = frame
		end
	end
	return true
end

return Icons
