-- ClientMain: LocalScript в StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local throwRemote = remotes:WaitForChild("Throw")
local startedRemote = remotes:WaitForChild("ThrowStarted")
local landedRemote = remotes:WaitForChild("ThrowLanded")
local buyRemote = remotes:WaitForChild("BuyUpgrade")

local function getCamera()
	return Workspace.CurrentCamera
end

----------------------------------------------------------------
-- Интерфейс (создаётся кодом, руками НЕ рисовать)
----------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "GameUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function corner(parent, radius)
	make("UICorner", { CornerRadius = UDim.new(0, radius or 10) }, parent)
end

-- Монеты и рекорд: по центру сверху (слева сверху чат, справа список игроков)
local infoLabel = make("TextLabel", {
	Size = UDim2.fromOffset(260, 70),
	Position = UDim2.new(0.5, -130, 0, 12),
	BackgroundColor3 = Color3.fromRGB(20, 20, 30),
	BackgroundTransparency = 0.25,
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 20,
	Text = "",
}, gui)
corner(infoLabel)

-- Результат броска: под монетами
local resultLabel = make("TextLabel", {
	Size = UDim2.fromOffset(360, 60),
	Position = UDim2.new(0.5, -180, 0, 100),
	BackgroundColor3 = Color3.fromRGB(30, 140, 60),
	BackgroundTransparency = 0.1,
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 24,
	Text = "",
	Visible = false,
}, gui)
corner(resultLabel)

-- Шкала силы
local barBack = make("Frame", {
	Size = UDim2.fromOffset(300, 24),
	Position = UDim2.new(0.5, -150, 1, -150),
	BackgroundColor3 = Color3.fromRGB(30, 30, 40),
	BorderSizePixel = 0,
}, gui)
corner(barBack, 12)
local barFill = make("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.fromRGB(255, 190, 40),
	BorderSizePixel = 0,
}, barBack)
corner(barFill, 12)

-- Кнопка броска
local throwButton = make("TextButton", {
	Size = UDim2.fromOffset(300, 80),
	Position = UDim2.new(0.5, -150, 1, -110),
	BackgroundColor3 = Color3.fromRGB(230, 70, 70),
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBlack,
	TextSize = 26,
	Text = "ЗАЖМИ И ОТПУСТИ",
	AutoButtonColor = true,
}, gui)
corner(throwButton, 16)

-- Кнопки улучшений: слева по центру экрана
local function upgradeButton(y, kind)
	local b = make("TextButton", {
		Size = UDim2.fromOffset(240, 60),
		Position = UDim2.new(0, 12, 0.5, y),
		BackgroundColor3 = Color3.fromRGB(60, 110, 220),
		TextColor3 = Color3.new(1, 1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 18,
		Text = "",
	}, gui)
	corner(b)
	b.Activated:Connect(function()
		buyRemote:FireServer(kind)
	end)
	return b
end
local powerButton = upgradeButton(-70, "Power")
local multButton = upgradeButton(0, "Mult")

----------------------------------------------------------------
-- Вспомогательное
----------------------------------------------------------------
local function fmt(n)
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

local function costText(c)
	if c < 0 then return "МАКС" end
	return fmt(c) .. " монет"
end

----------------------------------------------------------------
-- Зарядка и бросок
----------------------------------------------------------------
local charging = false
local chargeStart = 0
local flying = false
local activeInput = nil -- палец (или мышь), которым зажали кнопку

local function currentCharge()
	local p = ((os.clock() - chargeStart) / 1.0) % 2
	return p <= 1 and p or 2 - p
end

throwButton.InputBegan:Connect(function(input)
	if flying or charging then return end
	local t = input.UserInputType
	if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
		charging = true
		activeInput = input
		chargeStart = os.clock()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if not charging or not activeInput then return end
	-- реагируем только на тот же палец / ту же кнопку мыши
	if input.UserInputType ~= activeInput.UserInputType then return end
	if input.UserInputType == Enum.UserInputType.Touch and input ~= activeInput then return end
	charging = false
	activeInput = nil
	local c = currentCharge()
	barFill.Size = UDim2.fromScale(0, 1)
	throwRemote:FireServer(c)
end)

RunService.Heartbeat:Connect(function()
	infoLabel.Text = string.format(
		"Монеты: %s\nРекорд: %s м",
		fmt(player:GetAttribute("Coins") or 0),
		fmt(player:GetAttribute("Best") or 0)
	)
	powerButton.Text = string.format(
		"Сила ур. %d\n%s",
		player:GetAttribute("Power") or 0,
		costText(player:GetAttribute("PowerCost") or 0)
	)
	multButton.Text = string.format(
		"Монеты x ур. %d\n%s",
		player:GetAttribute("Mult") or 0,
		costText(player:GetAttribute("MultCost") or 0)
	)
	if charging then
		barFill.Size = UDim2.fromScale(currentCharge(), 1)
	end
end)

----------------------------------------------------------------
-- Полёт мяча (видят все игроки)
----------------------------------------------------------------
startedRemote.OnClientEvent:Connect(function(thrower, origin, velocity, g, duration)
	local ball = make("Part", {
		Name = "Ball",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3, 3, 3),
		Color = Color3.fromRGB(255, 140, 30),
		Material = Enum.Material.SmoothPlastic,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Position = origin,
	}, Workspace)

	if thrower == player then
		flying = true
		getCamera().CameraSubject = ball
	end

	local t0 = os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local e = math.min(os.clock() - t0, duration)
		ball.Position = origin + velocity * e - Vector3.new(0, 0.5 * g * e * e, 0)
		if e >= duration then
			conn:Disconnect()
			task.delay(1, function()
				ball:Destroy()
			end)
		end
	end)
end)

local resultToken = 0
landedRemote.OnClientEvent:Connect(function(distance, earned)
	flying = false
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		getCamera().CameraSubject = hum
	end
	resultLabel.Text = string.format("%s м   +%s монет", fmt(distance), fmt(earned))
	resultLabel.Visible = true
	resultToken += 1
	local my = resultToken
	task.delay(3, function()
		if my == resultToken then
			resultLabel.Visible = false
		end
	end)
end)

player.CharacterAdded:Connect(function(char)
	local hum = char:WaitForChild("Humanoid")
	if not flying then
		getCamera().CameraSubject = hum
	end
end)
