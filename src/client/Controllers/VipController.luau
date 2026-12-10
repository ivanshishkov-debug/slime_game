--!strict
--[[
	VipController — косметика покупок, видимая всем (GAMEPASSES.md). Только внешний вид, без игровых преимуществ.
	Сервер ставит атрибуты игрока (PurchaseService): VIP = true, Collector = true.
	  • титул над головой: «VIP» (золото) и/или «Collector» (розовый);
	  • VIP: мягкие золотые искры вокруг персонажа;
	  • тег в чате: [VIP] золотом, [Collector] розовым (TextChatService.OnIncomingMessage).
]]

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local VipController = {
	Name = "VipController",
}

local GOLD = Color3.fromHex("FFC83D")
local PINK = Color3.fromHex("FF7AC8")
local TAG = "SlimeWorldTitle"

local function titleText(player: Player): string?
	local parts = {}
	if player:GetAttribute("VIP") == true then
		table.insert(parts, `<font color="#{GOLD:ToHex()}">VIP</font>`)
	end
	if player:GetAttribute("Collector") == true then
		table.insert(parts, `<font color="#{PINK:ToHex()}">Collector</font>`)
	end
	return if #parts > 0 then table.concat(parts, "  ·  ") else nil
end

local function decorate(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if head == nil or root == nil then
		return
	end
	local text = titleText(player)
	local board = head:FindFirstChild(TAG) :: BillboardGui?
	if text == nil then
		if board then
			board:Destroy()
		end
	else
		if board == nil then
			local newBoard = Instance.new("BillboardGui")
			newBoard.Name = TAG
			newBoard.Size = UDim2.fromOffset(200, 26)
			newBoard.StudsOffset = Vector3.new(0, 2.6, 0)
			newBoard.MaxDistance = 80
			newBoard.AlwaysOnTop = false
			local label = Instance.new("TextLabel")
			label.Name = "Text"
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.RichText = true
			label.TextScaled = true
			label.FontFace = Font.new("rbxasset://fonts/families/FredokaOne.json")
			label.TextColor3 = Color3.new(1, 1, 1)
			label.TextStrokeTransparency = 0.35
			label.Parent = newBoard
			newBoard.Parent = head
			board = newBoard
		end
		local label = (board :: BillboardGui):FindFirstChild("Text") :: TextLabel
		label.Text = text
	end
	local aura = root:FindFirstChild("VipAura") :: ParticleEmitter?
	if player:GetAttribute("VIP") == true then
		if aura == nil then
			local emitter = Instance.new("ParticleEmitter")
			emitter.Name = "VipAura"
			emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			emitter.Color = ColorSequence.new(GOLD, Color3.fromHex("FFF3C4"))
			emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
			emitter.Transparency = NumberSequence.new(0.2, 1)
			emitter.Lifetime = NumberRange.new(0.8, 1.4)
			emitter.Rate = 6
			emitter.Speed = NumberRange.new(0.5, 1.2)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.LightEmission = 0.6
			emitter.Parent = root
		end
	elseif aura then
		aura:Destroy()
	end
end

local function watch(player: Player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		character:WaitForChild("HumanoidRootPart", 10)
		decorate(player)
	end)
	player:GetAttributeChangedSignal("VIP"):Connect(function()
		decorate(player)
	end)
	player:GetAttributeChangedSignal("Collector"):Connect(function()
		decorate(player)
	end)
	if player.Character then
		task.spawn(decorate, player)
	end
end

function VipController.Start(_self)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	-- Тег в чате. Обработчик один на клиент — других OnIncomingMessage в проекте нет.
	TextChatService.OnIncomingMessage = function(message: TextChatMessage)
		local properties = Instance.new("TextChatMessageProperties")
		local source = message.TextSource
		local player = source and Players:GetPlayerByUserId(source.UserId)
		if player then
			local tags = {}
			if player:GetAttribute("VIP") == true then
				table.insert(tags, `<font color="#{GOLD:ToHex()}">[VIP]</font>`)
			end
			if player:GetAttribute("Collector") == true then
				table.insert(tags, `<font color="#{PINK:ToHex()}">[Collector]</font>`)
			end
			if #tags > 0 then
				properties.PrefixText = `{table.concat(tags, " ")} {message.PrefixText}`
			end
		end
		return properties
	end
end

return VipController
