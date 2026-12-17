--!strict
--[[
	CodesController — окно Redeem Code.
	  0) первый раз за вход — просьба о лайке (askLike). Roblox не сообщает игре, кто поставил лайк, поэтому это
	     просьба, а не проверка: поле открывается после любого ответа, награды за лайк нет;
	  1) карточка сообщества — только когда оно создано (Config/Community.GROUP_ID): статус, Join, Check again;
	  2) поле кода и Redeem; 3) итог: награды картинками или причина отказа.
	Членство, код и награды проверяет только сервер (CommunityService, ProfileService). Здесь — показ ответа.
]]

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Community = require(Shared:WaitForChild("Config"):WaitForChild("Community"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Icons = require(UI:WaitForChild("Icons"))
local Theme = require(UI:WaitForChild("Theme"))
local Widgets = require(UI:WaitForChild("Widgets"))
local AudioManager = require(script.Parent.Parent:WaitForChild("Audio"):WaitForChild("AudioManager"))
local AimController = require(script.Parent.AimController)

local C = Theme.COLORS
local UNLOCK_REASON = "Codes"
local REWARD_ICONS = { sparks = "spark", skin = "skins", capsule = "capsule", backpack = "tab_backpacks", relic = "relic" }

local CodesController = {
	Name = "CodesController",
}

local window: Frame
local box: TextBox
local boxStroke: UIStroke
local status: TextLabel
local submit: TextButton
local rewardRow: Frame
local card: Frame
local cardStroke: UIStroke
local cardText: TextLabel
local join: TextButton
local likePanel: Frame
local likeAsked = false
local busy = false
local membership = "unknown"

local CARD = {
	unknown = { text = "Checking your membership...", button = nil, color = C.gray },
	member = { text = "You are a member. Codes are open for you!", button = nil, color = C.green },
	guest = { text = "Codes are for members. Joining is free.", button = "Join", color = C.yellow },
	again = { text = "Joined already? Roblox may need a minute to notice.", button = "Check again", color = C.yellow },
	pending = { text = "Your join request is waiting for approval.", button = "Check again", color = C.yellow },
	error = { text = "Roblox did not answer. Try once more.", button = "Check again", color = C.red },
	unset = { text = "Codes are our thank-you to everyone who plays. New ones come with updates.", button = nil, color = C.green },
}

local function renderCard(state: string)
	membership = state
	local look = (CARD :: any)[state] or CARD.error
	cardText.Text = look.text
	cardStroke.Color = look.color
	card.BackgroundColor3 = Theme.tint(look.color, 0.8)
	join.Visible = look.button ~= nil
	if look.button then
		Theme.setButton(join, look.button, if state == "guest" then C.green else C.blue)
	end
end

-- Ответ сервера; asked — игрок сам нажал проверку.
local function checkMembership(asked: boolean)
	renderCard("unknown")
	local result = Net.invokeServer("CommunityCheck")
	local state = if type(result) == "table" and type(result.status) == "string" then result.status else "error"
	renderCard(if state == "guest" and asked then "again" else state)
	if asked and state == "member" then
		AudioManager.play("ui_tab", nil, 1.2)
		Theme.pop(card, 1.04)
	end
end

local function onJoin()
	if busy then
		return
	end
	busy = true
	if membership == "guest" and Community.GROUP_ID > 0 then
		local ok, result = pcall(function()
			return GroupService:PromptJoinAsync(Community.GROUP_ID)
		end)
		if ok and result == Enum.GroupMembershipStatus.JoinRequestPending then
			renderCard("pending")
			busy = false
			return
		end
	end
	checkMembership(true)
	busy = false
end

local function setStatus(text: string, color: Color3)
	status.Text = text
	status.TextColor3 = Theme.deep(color)
	boxStroke.Color = color
end

local function clearRewards()
	for _, child in rewardRow:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function showRewards(rewards: { any })
	clearRewards()
	for index, reward in rewards do
		local chip = Theme.panel(rewardRow, C.card, { LayoutOrder = index, Size = UDim2.fromOffset(0, 44), AutomaticSize = Enum.AutomaticSize.X })
		local icon = Theme.itemIcon(chip, REWARD_ICONS[reward.kind] or reward.id, C.yellow, 34)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 6, 0.5, 0)
		local label = Theme.label(chip, reward.text, 15, { FontFace = Theme.FONT_BODY_HEAVY, Position = UDim2.fromOffset(46, 0), Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })
		local pad = Instance.new("UIPadding")
		pad.PaddingRight = UDim.new(0, 12)
		pad.Parent = label
		task.delay((index - 1) * 0.12, function()
			if chip.Parent then
				Theme.pop(chip, 0.6)
			end
		end)
	end
end

local function redeem()
	if busy then
		return
	end
	local code = box.Text
	clearRewards()
	if #string.gsub(code, "%s", "") < 3 then
		setStatus("Type a code first", C.red)
		AudioManager.play("ui_error")
		Theme.shake(box)
		return
	end
	busy = true
	Theme.setButton(submit, "...", C.gray)
	local spinner = Widgets.loading(rewardRow.Parent :: Frame)
	spinner.Position = UDim2.new(0.5, 0, 1, -30)
	setStatus("Checking...", C.gray)
	local result = Net.invokeServer("RedeemCode", string.sub(code, 1, 32))
	spinner:Destroy()
	busy = false
	Theme.setButton(submit, "Redeem", C.green)
	if type(result) == "table" and result.ok then
		renderCard(if Community.GROUP_ID > 0 then "member" else "unset")
		setStatus("Redeemed! It is already yours:", C.green)
		showRewards(result.rewards or {})
		AudioManager.sting("code_ok")
		Theme.pop(window, 1.03)
		box.Text = ""
		return
	end
	setStatus(if type(result) == "table" and result.reason then result.reason else "Try again in a moment", C.red)
	AudioManager.play("ui_error")
	if type(result) == "table" and result.membership then
		renderCard(result.membership)
		Theme.shake(card)
	end
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Codes"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	Theme.autoScale(gui)
	local body: Frame
	window, body = Theme.window(gui, "Redeem Code", Color3.fromHex("7FE0C8"), function()
		CodesController:Close()
	end)
	local limit = window:FindFirstChildOfClass("UISizeConstraint")
	if limit then
		limit.MaxSize = Vector2.new(560, 430)
	end

	-- 1. Сообщество.
	card = Theme.panel(body, C.card, { Name = "Community", Size = UDim2.new(1, 0, 0, 74) })
	cardStroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
	local art = Theme.itemIcon(card, "guide_button", C.yellow, 58)
	art.AnchorPoint = Vector2.new(0, 0.5)
	art.Position = UDim2.new(0, 8, 0.5, 0)
	Theme.label(card, if Community.GROUP_ID > 0 then `{Community.NAME} community` else "A gift from Button", 17, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(74, 8), Size = UDim2.new(1, -220, 0, 22), TextXAlignment = Enum.TextXAlignment.Left })
	cardText = Theme.label(card, "", 15, { Position = UDim2.fromOffset(74, 30), Size = UDim2.new(1, -220, 0, 38), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, TextColor3 = C.muted })
	join = Theme.button(card, "Join", C.green, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(124, 42), Visible = false })
	join.Activated:Connect(onJoin)

	-- 2. Код.
	local field = Theme.panel(body, C.slot, { Name = "Field", Position = UDim2.fromOffset(0, 88), Size = UDim2.new(1, -150, 0, 52) })
	boxStroke = field:FindFirstChildOfClass("UIStroke") :: UIStroke
	box = Instance.new("TextBox")
	box.BackgroundTransparency = 1
	box.Size = UDim2.new(1, -24, 1, 0)
	box.Position = UDim2.fromOffset(12, 0)
	box.PlaceholderText = "Type a code"
	box.PlaceholderColor3 = C.gray
	box.Text = ""
	box.ClearTextOnFocus = false
	box.FontFace = Theme.FONT_HEAVY
	box.TextSize = 24
	box.TextColor3 = C.ink
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = field
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if #box.Text > 32 then
			box.Text = string.sub(box.Text, 1, 32)
		end
	end)
	box.FocusLost:Connect(function(enter)
		if enter then
			redeem()
		end
	end)
	submit = Theme.button(body, "Redeem", C.green, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 88), Size = UDim2.fromOffset(138, 52) })
	submit.Activated:Connect(redeem)

	-- 3. Итог.
	status = Theme.label(body, "", 16, { Name = "Status", Position = UDim2.fromOffset(0, 150), Size = UDim2.new(1, 0, 0, 24), FontFace = Theme.FONT_BODY_HEAVY, TextWrapped = true })
	local results = Instance.new("Frame")
	results.Name = "Results"
	results.BackgroundTransparency = 1
	results.Position = UDim2.fromOffset(0, 178)
	results.Size = UDim2.new(1, 0, 1, -178 - 58)
	results.Parent = body
	rewardRow = Instance.new("Frame")
	rewardRow.Name = "Rewards"
	rewardRow.BackgroundTransparency = 1
	rewardRow.Size = UDim2.fromScale(1, 1)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Wraps = true
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = rewardRow
	rewardRow.Parent = results

	-- 4. Оценка игры: просьба, не условие.
	local rate = Theme.panel(body, C.card, { Name = "Rate", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 48) })
	local rateText = Theme.label(rate, "Having fun? A like helps other ranchers find us.", 14, { Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -150, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, TextColor3 = C.muted })
	local rateButton = Theme.button(rate, "Rate the game", C.pink, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(126, 34) })
	rateButton.Activated:Connect(function()
		-- Открыть страницу игры из самой игры Roblox не позволяет: говорим, где кнопка.
		rateText.Text = "Press the thumbs-up on our game page after you play. No reward, just our thanks!"
	end)

	-- 0. Просьба о лайке поверх окна.
	likePanel = Instance.new("Frame")
	likePanel.Name = "Like"
	likePanel.BackgroundColor3 = C.panel
	likePanel.BorderSizePixel = 0
	likePanel.Position = UDim2.fromOffset(-8, -8)
	likePanel.Size = UDim2.new(1, 16, 1, 16)
	likePanel.ZIndex = 30
	likePanel.Active = true
	likePanel.Visible = false
	Theme.corner(likePanel, 14)
	local thumb = Instance.new("Frame")
	thumb.Name = "Thumb"
	thumb.BackgroundTransparency = 1
	thumb.AnchorPoint = Vector2.new(0.5, 0)
	thumb.Position = UDim2.new(0.5, 0, 0, 6)
	thumb.Size = UDim2.fromOffset(104, 104)
	thumb.ZIndex = 31
	Icons.draw(thumb, "like")
	thumb.Parent = likePanel
	Theme.label(likePanel, "Enjoying SlimeWorld?", 26, { FontFace = Theme.FONT_HEAVY, Position = UDim2.fromOffset(0, 118), Size = UDim2.new(1, 0, 0, 32), ZIndex = 31 })
	Theme.label(likePanel, "Give us a like! Press the thumbs-up on the game page. It helps other ranchers find us, and it keeps Button dancing.", 17, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 154),
		Size = UDim2.new(0.86, 0, 0, 66),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = C.muted,
		ZIndex = 31,
	})
	local function answered(thanks: string?)
		likeAsked = true
		likePanel.Visible = false
		if thanks then
			setStatus(thanks, C.green)
			AudioManager.play("guide_cheer")
		end
	end
	local yes = Theme.button(likePanel, "I left a like!", C.green, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(0.5, -6, 1, -14), Size = UDim2.fromOffset(190, 50), ZIndex = 32 })
	yes.Activated:Connect(function()
		answered("Thank you! Now, about those codes...")
	end)
	local later = Theme.button(likePanel, "Maybe later", C.panelDark, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.5, 6, 1, -14), Size = UDim2.fromOffset(190, 50), ZIndex = 32 })
	later.Activated:Connect(function()
		answered(nil)
	end)
	likePanel.Parent = body
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function CodesController.Open(_self)
	status.Text = ""
	boxStroke.Color = C.ink
	clearRewards()
	likePanel.Visible = not likeAsked
	Widgets.openWindow(window)
	AimController:PushCursorUnlock(UNLOCK_REASON)
	if membership ~= "member" then
		task.spawn(checkMembership, false)
	end
end

function CodesController.IsOpen(_self): boolean
	return window ~= nil and window.Visible
end

function CodesController.Close(_self)
	Widgets.closeWindow(window)
	AimController:PopCursorUnlock(UNLOCK_REASON)
end

function CodesController.Start(_self)
	build()
	renderCard("unknown")
	-- Studio: открыть окно и ввести код без мыши (dev-команда «codesui KEEPERS»).
	if RunService:IsStudio() then
		Players.LocalPlayer:GetAttributeChangedSignal("DevOpenCodes"):Connect(function()
			local code = Players.LocalPlayer:GetAttribute("DevOpenCodes")
			if code == "" then
				CodesController:Close()
				return
			end
			membership = "unknown"
			CodesController:Open()
			if type(code) == "string" and code ~= "open" then
				task.wait(1.2)
				likeAsked = true
				likePanel.Visible = false
				box.Text = code
				redeem()
			end
		end)
	end
end

return CodesController
