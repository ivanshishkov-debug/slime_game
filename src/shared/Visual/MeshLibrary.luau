--!strict
--[[
	MeshLibrary — Blender-меши PROMPT 09 (art/blender/world_models.py): Everwinter, рюкзаки, гид, Hoarhorn.
	Каждый меш вписан в куб 1×1×1 (в ассете 100 единиц): Scale = размер детали / 100 заполняет деталь целиком.
	aspect — естественные пропорции (X, Y, Z), наибольшая сторона = 1.
	Импорт развернул меши на 180°: +X из Blender смотрит в −X, перед (+Y) — в +Z (рога и рёбра растут в −X).

	MeshLibrary.size(key, scale) -> Vector3          -- размер детали с правильными пропорциями
	MeshLibrary.apply(part, key) -> SpecialMesh       -- надеть меш на деталь (по её Size)
]]

local UNIT = 100

local MESHES: { [string]: { id: string, aspect: Vector3 } } = {
	antler = { id = "94764750955886", aspect = Vector3.new(0.83, 1, 0.558) },
	mitten = { id = "115169325761157", aspect = Vector3.new(0.818, 1, 0.585) },
	star = { id = "125081781798823", aspect = Vector3.new(1, 0.951, 0.344) },
	hat = { id = "101781797613608", aspect = Vector3.new(1, 0.405, 1) },
	snail = { id = "92500684498516", aspect = Vector3.new(0.539, 0.835, 1) },
	shroom = { id = "113874052944319", aspect = Vector3.new(1, 0.479, 1) },
	basket = { id = "96467972096163", aspect = Vector3.new(1, 0.884, 1) },
	satchel = { id = "119345573826266", aspect = Vector3.new(0.949, 1, 0.536) },
	flap = { id = "97796712804668", aspect = Vector3.new(1, 0.607, 0.66) },
	geode = { id = "97145244825672", aspect = Vector3.new(1, 1, 0.659) },
	cage = { id = "85513147311968", aspect = Vector3.new(0.744, 1, 0.694) },
	pine = { id = "76872374533024", aspect = Vector3.new(0.985, 0.952, 1) },
	pinesnow = { id = "111990220108136", aspect = Vector3.new(0.857, 1, 0.87) },
	frosttree = { id = "132648450943654", aspect = Vector3.new(0.859, 1, 0.789) },
	fern = { id = "109584690758881", aspect = Vector3.new(0.883, 1, 0.942) },
	icearch = { id = "84890548224023", aspect = Vector3.new(1, 0.527, 0.315) },
	icecluster = { id = "92583018886365", aspect = Vector3.new(0.867, 1, 0.837) },
	rib = { id = "120745124102628", aspect = Vector3.new(0.514, 1, 0.155) },
	drift = { id = "124161039400642", aspect = Vector3.new(1, 0.271, 0.6) },
}

local MeshLibrary = {}

function MeshLibrary.has(key: string): boolean
	return MESHES[key] ~= nil
end

function MeshLibrary.size(key: string, scale: number): Vector3
	return MESHES[key].aspect * scale
end

function MeshLibrary.apply(part: BasePart, key: string): SpecialMesh
	local def = MESHES[key]
	assert(def, `unknown mesh {key}`)
	local mesh = part:FindFirstChildOfClass("SpecialMesh") or Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = "rbxassetid://" .. def.id
	mesh.Scale = part.Size / UNIT
	mesh.Parent = part
	return mesh
end

MeshLibrary.UNIT = UNIT

return MeshLibrary
