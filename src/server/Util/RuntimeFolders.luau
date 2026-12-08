--!strict
-- Папки для объектов, создаваемых во время игры: workspace.Runtime.<name>.

local RuntimeFolders = {}

local function getOrCreate(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

function RuntimeFolders.get(name: string): Folder
	return getOrCreate(getOrCreate(workspace, "Runtime"), name)
end

return RuntimeFolders
