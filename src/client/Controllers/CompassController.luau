--!strict
--[[
	CompassController — лента-компас по центру верхней полосы (между кнопками Roblox).
	  • Центр ленты — куда смотрит камера. Север — −Z, как в подсказках Атласа (Logic/Bearing).
	  • Метки: цель (жёлтый ромб), маршрут из Атласа, ранчо, рынок, врата и стражи этой земли.
	    Цель и маршрут за краем ленты прижимаются к краю со стрелкой: видно, куда повернуться.
	  • Под лентой — имя и расстояние метки, на которую смотришь, иначе — цели.
	Поворот сглажен по кратчайшей дуге. Надписи двигаются, только когда угол изменился.
	Прячется в главном меню, в бою с боссом и настройкой Settings → Interface → Compass.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bearing = require(Shared:WaitForChild("Logic"):WaitForChild("Bearing"))
local Bosses = require(Shared:WaitForChild("Config"):WaitForChild("Bosses"))
local WorldAreas = require(Shared:WaitForChild("Config"):WaitForChild("WorldAreas"))

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local ClientSettings = require(UI:WaitForChild("ClientSettings"))
local DataController = require(script.Parent.DataController)
local GuideController = require(script.Parent.GuideController)
local ExplorationController = require(script.Parent.ExplorationController)
local AmbienceController = require(script.Parent.AmbienceController)

local C = Theme.COLORS
local WIDTH, WIDTH_MIN = 420, 170
local HEIGHT = 30
local HALF_VIEW = 80 -- градусов от центра до края
local EDGE = 16 -- отступ меток от края
local SMOOTH = 14 -- скорость доворота
local FOCUS = 7 -- градусов: метка считается «на прицеле»
local REFRESH = 0.25

local CompassController = {
	Name = "CompassController",
}

type Marker = { id: string, position: Vector3, text: string, color: Color3, icon: string?, sticky: boolean?, priority: number }
type View = { frame: Frame, arrow: TextLabel, marker: Marker }
type Mark = { bearing: number, gui: GuiObject, letter: boolean }

local player = Players.LocalPlayer
local gui: ScreenGui
local uiScale: UIScale
local holder: Frame
local strip: Frame
local caption: TextLabel
local marks: { Mark } = {}
local views: { [string]: View } = {}
local heading = 0
local drawnHeading = -1
local width = WIDTH
local dirty = true

local LETTERS = { [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }
local GATES = {
	{ name = "GloomwoodGate", text = "Gloomwood", color = Color3.fromHex("A98BFF"), zones = { mossmeadow = true, gloomwood = true } },
	{ name = "FrostveilGate", text = "Frostveil", color = Color3.fromHex("6CC4F0"), zones = { mossmeadow = true, frostveil = true } },
	{ name = "EmberGate", text = "Ember Reach", color = Color3.fromHex("FF8A4C"), zones = { mossmeadow = true, ember = true } },
	{ name = "EverwinterGate", text = "Everwinter", color = Color3.fromHex("6F7BE0"), zones = { frostveil = true, everwinter = true } },
}

local function layout()
	local viewport = workspace.CurrentCamera.ViewportSize
	local scale = math.clamp(math.min(viewport.X, viewport.Y) / 680, 0.82, 1.2) * Theme.userScale
	uiScale.Scale = scale
	-- Свободная часть полосы несимметрична (слева кнопки Roblox): берём меньшую половину, чтобы центр совпал с прицелом.
	local free = GuiService.TopbarInset
	local half = viewport.X / 2
	if free.Width > 0 then
		half = math.min(half - free.Min.X, free.Max.X - half) - 12
	end
	width = math.clamp(half * 2 / scale, WIDTH_MIN, WIDTH)
	holder.Size = UDim2.fromOffset(width, HEIGHT)
	dirty = true
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "Compass"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 2
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	uiScale = Instance.new("UIScale")
	uiScale.Parent = gui

	holder = Theme.panel(gui, C.panel, {
		Name = "Strip",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 7),
	})
	local round = holder:FindFirstChildOfClass("UICorner") :: UICorner
	round.CornerRadius = UDim.new(0.5, 0)
	strip = Instance.new("Frame")
	strip.Name = "Tape"
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.fromScale(1, 1)
	strip.Parent = holder

	for degrees = 0, 345, 15 do
		local letter = LETTERS[degrees]
		local item: GuiObject
		if letter then
			local main = #letter == 1
			item = Theme.label(strip, letter, if main then 19 else 13, {
				Size = UDim2.fromOffset(30, HEIGHT),
				FontFace = Theme.FONT_HEAVY,
				TextColor3 = if letter == "N" then Theme.deep(C.red) elseif main then C.ink else C.muted,
			})
		else
			local tick = Instance.new("Frame")
			tick.BorderSizePixel = 0
			tick.BackgroundColor3 = C.muted
			tick.Size = UDim2.fromOffset(2, 8)
			Theme.corner(tick, 1)
			tick.Parent = strip
			item = tick
		end
		item.AnchorPoint = Vector2.new(0.5, 0.5)
		table.insert(marks, { bearing = degrees, gui = item, letter = letter ~= nil })
	end
	-- Указатель взгляда: клинышек сверху.
	local pointer = Instance.new("Frame")
	pointer.Name = "Pointer"
	pointer.AnchorPoint = Vector2.new(0.5, 0.5)
	pointer.Position = UDim2.fromScale(0.5, 0)
	pointer.Size = UDim2.fromOffset(11, 11)
	pointer.Rotation = 45
	pointer.BackgroundColor3 = C.yellow
	pointer.BorderSizePixel = 0
	pointer.ZIndex = 9
	Theme.corner(pointer, 3)
	Theme.stroke(pointer, 2.5)
	pointer.Parent = holder
	caption = Theme.outlinedLabel(holder, "", 14, {
		Name = "Caption",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 2),
		Size = UDim2.fromOffset(300, 17),
		FontFace = Theme.FONT_BODY_HEAVY,
	})
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(layout)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	gui.Parent = player:WaitForChild("PlayerGui")
	layout()
end

local function makeView(marker: Marker): View
	local frame = Instance.new("Frame")
	frame.Name = marker.id
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.BorderSizePixel = 0
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(24, 24)
	frame.ZIndex = 3 + marker.priority
	if marker.icon then
		local art = Theme.itemIcon(frame, marker.icon, marker.color, 26)
		art.AnchorPoint = Vector2.new(0.5, 0.5)
		art.Position = UDim2.fromScale(0.5, 0.5)
		art.ZIndex = 3 + marker.priority
	else
		local pin = Instance.new("Frame")
		pin.Name = "Pin"
		pin.AnchorPoint = Vector2.new(0.5, 0.5)
		pin.Position = UDim2.fromScale(0.5, 0.5)
		pin.Size = UDim2.fromOffset(14, 14)
		pin.Rotation = 45
		pin.BackgroundColor3 = marker.color
		pin.BorderSizePixel = 0
		pin.ZIndex = 3 + marker.priority
		Theme.corner(pin, if marker.sticky then 3 else 7)
		Theme.stroke(pin, 2.5)
		pin.Parent = frame
	end
	local arrow = Theme.label(frame, ">", 20, { Name = "Arrow", FontFace = Theme.FONT_HEAVY, Visible = false, Size = UDim2.fromOffset(14, 24), ZIndex = 4 + marker.priority })
	frame.Parent = strip
	return { frame = frame, arrow = arrow, marker = marker }
end

-- Что показывать сейчас.
local function collect(): { Marker }
	local list: { Marker } = {}
	local world = workspace:FindFirstChild("World")
	local goal = GuideController:GetTarget()
	if goal then
		table.insert(list, { id = "goal", position = goal.position, text = goal.text, color = C.yellow, sticky = true, priority = 4 })
	end
	local route = ExplorationController:GetWaypoint()
	if route then
		table.insert(list, { id = "route", position = route.position, text = route.text, color = route.color, sticky = true, priority = 3 })
	end
	local home = GuideController:PlacePosition("corral")
	if home then
		table.insert(list, { id = "home", position = home, text = "Your ranch", color = C.blue, icon = "home", priority = 2 })
	end
	local market = GuideController:PlacePosition("market")
	if market then
		table.insert(list, { id = "market", position = market, text = "Market", color = C.pink, icon = "store", priority = 2 })
	end
	local zone = AmbienceController:GetZone()
	if zone == "meadow" or zone == "" then
		zone = "mossmeadow"
	end
	for _, gate in GATES do
		local part = world and world:FindFirstChild(gate.name) :: BasePart?
		if part and gate.zones[zone] then
			table.insert(list, { id = gate.name, position = part.Position, text = gate.text, color = gate.color, priority = 1 })
		end
	end
	for _, boss in Bosses.list do
		local area = WorldAreas.byId[boss.area]
		if boss.zone == zone and area then
			table.insert(list, { id = boss.id, position = area.center, text = boss.displayName, color = C.red, priority = 1 })
		end
	end
	return list
end

local function refresh()
	local keep = {}
	for _, marker in collect() do
		keep[marker.id] = true
		local view = views[marker.id]
		if view == nil or view.marker.color ~= marker.color then
			if view then
				view.frame:Destroy()
			end
			view = makeView(marker)
			views[marker.id] = view
		end
		view.marker = marker
	end
	for id, view in views do
		if not keep[id] then
			view.frame:Destroy()
			views[id] = nil
		end
	end
	dirty = true
end

local function place(item: GuiObject, offset: number, fadeFrom: number)
	local x = offset / HALF_VIEW * (width / 2)
	local edge = width / 2 - EDGE
	item.Visible = math.abs(x) <= edge
	item.Position = UDim2.new(0.5, x, 0.5, 0)
	local fade = math.clamp((math.abs(x) - fadeFrom * edge) / ((1 - fadeFrom) * edge), 0, 1)
	if item:IsA("TextLabel") then
		item.TextTransparency = fade
	else
		item.BackgroundTransparency = 0.35 + fade * 0.65
	end
end

local function draw(origin: Vector3)
	for _, mark in marks do
		place(mark.gui, Bearing.delta(heading, mark.bearing), 0.7)
	end
	local edge = width / 2 - EDGE
	local focus: View? = nil
	local focusAngle = FOCUS
	for _, view in views do
		local marker = view.marker
		local away = (marker.position - origin) * Vector3.new(1, 0, 1)
		if away.Magnitude < 8 then
			view.frame.Visible = false
			continue
		end
		local offset = Bearing.delta(heading, Bearing.of(away))
		local x = offset / HALF_VIEW * (width / 2)
		local outside = math.abs(x) > edge
		view.frame.Visible = not outside or marker.sticky == true
		view.frame.Position = UDim2.new(0.5, math.clamp(x, -edge, edge), 0.5, 0)
		view.arrow.Visible = outside and marker.sticky == true
		if view.arrow.Visible then
			view.arrow.Text = if x > 0 then ">" else "<"
			view.arrow.Position = UDim2.fromOffset(if x > 0 then -14 else 24, 0)
		end
		if not outside then
			-- Буква под меткой не читается — прячем её.
			for _, mark in marks do
				if mark.letter and mark.gui.Visible and math.abs(mark.gui.Position.X.Offset - x) < 17 then
					mark.gui.Visible = false
				end
			end
			if math.abs(offset) < focusAngle or (focus and math.abs(offset) < FOCUS and marker.priority > focus.marker.priority) then
				focus, focusAngle = view, math.abs(offset)
			end
		end
	end
	local shown = focus or views.route or views.goal
	if shown then
		local distance = ((shown.marker.position - origin) * Vector3.new(1, 0, 1)).Magnitude
		caption.Text = `{shown.marker.text} · {math.floor(distance)} m`
	else
		caption.Text = ""
	end
end

function CompassController.Start(_self)
	build()
	local elapsed = REFRESH
	local lastOrigin = Vector3.zero
	RunService.RenderStepped:Connect(function(dt)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local on = root ~= nil
			and DataController:Get() ~= nil
			and ClientSettings.get("compass") ~= false
			and player:GetAttribute("MenuOpen") ~= true
			and player:GetAttribute("InCombat") ~= true
			and player:GetAttribute("DevPhoto") ~= true
		if gui.Enabled ~= on then
			gui.Enabled = on
		end
		if not on then
			return
		end
		elapsed += dt
		if elapsed >= REFRESH then
			elapsed = 0
			refresh()
		end
		local look = workspace.CurrentCamera.CFrame.LookVector
		-- Камера смотрит почти отвесно: направление не определено, оставляем прежнее.
		if Vector2.new(look.X, look.Z).Magnitude > 0.05 then
			heading = Bearing.approach(heading, Bearing.of(look), 1 - math.exp(-SMOOTH * dt))
		end
		local origin = (root :: BasePart).Position
		if dirty or math.abs(Bearing.delta(drawnHeading, heading)) > 0.05 or (origin - lastOrigin).Magnitude > 0.3 then
			dirty = false
			drawnHeading = heading
			lastOrigin = origin
			draw(origin)
		end
	end)
end

return CompassController
