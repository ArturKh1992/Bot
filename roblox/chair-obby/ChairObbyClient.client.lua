-- ChairObbyClient: LocalScript в StarterPlayer > StarterPlayerScripts
-- Интерфейс, движение препятствий, падения и поза «сидя в кресле».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local chairRemote = remotes:WaitForChild("ChairAction")
local notifyRemote = remotes:WaitForChild("Notify")
local goLobbyRemote = remotes:WaitForChild("GoLobby")
local openShopRemote = remotes:WaitForChild("OpenShop")
local shopFolder = ReplicatedStorage:WaitForChild("ChairShop")
local course = Workspace:WaitForChild("Course")
local hazardsFolder = course:WaitForChild("Hazards")
local moversFolder = course:WaitForChild("Movers")
local checkpointsFolder = course:WaitForChild("Checkpoints")
local startPad = course:WaitForChild("StartPad")
local lobby = Workspace:WaitForChild("Lobby")
local lobbySpawn = lobby:WaitForChild("LobbySpawn")

local TOTAL = course:GetAttribute("TotalStages") or #checkpointsFolder:GetChildren()

local SETTINGS = {
	FallDepth = 30,     -- насколько ниже чекпоинта надо упасть, чтобы вернуться на него
	HitboxBottom = 0.5, -- нижний край «зоны поражения» над полом (колёсики не считаются)
	HitboxTop = 2.2,    -- верхний край относительно центра персонажа
}

----------------------------------------------------------------
-- Вспомогательное
----------------------------------------------------------------
local function fmt(n)
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

local function formatTime(t)
	return string.format("%d:%05.2f", math.floor(t / 60), t % 60)
end

local function currentStage()
	return player:GetAttribute("Stage") or 0
end

local function currentLocation()
	return player:GetAttribute("Location") or 0 -- 0 = лобби, 1 = Мир 1
end

local function respawnCFrame(loc, stage)
	if loc == 0 then
		local p = lobbySpawn.Position + Vector3.new(0, 4, 0)
		return CFrame.lookAt(p, p + Vector3.new(1, 0, 0))
	end
	local pad = (stage > 0 and checkpointsFolder:FindFirstChild("Checkpoint" .. stage)) or startPad
	local top = pad.Position + Vector3.new(0, pad.Size.Y / 2 + 3.5, 0)
	return CFrame.lookAt(top, top + Vector3.new(1, 0, 0))
end

----------------------------------------------------------------
-- Интерфейс (создаётся кодом, руками НЕ рисовать)
----------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ChairObbyUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- считаем от самого верха экрана, чтобы прогресс стоял у края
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

local WHITE = Color3.new(1, 1, 1)
local PANEL = Color3.fromRGB(25, 25, 35)

-- Прогресс сверху по центру
local progressBack = make("Frame", {
	Size = UDim2.fromOffset(420, 34),
	Position = UDim2.new(0.5, -210, 0, 14), -- на одной линии с кнопками меню Roblox
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.15,
	BorderSizePixel = 0,
}, gui)
corner(progressBack, 17)
local progressFill = make("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Color3.fromRGB(70, 210, 90),
	BorderSizePixel = 0,
}, progressBack)
corner(progressFill, 17)
local progressText = make("TextLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	TextSize = 20,
	TextColor3 = WHITE,
	TextStrokeTransparency = 0.3,
	Text = "",
	ZIndex = 2,
}, progressBack)

-- Таймер и рекорд под прогрессом
local timerLabel = make("TextLabel", {
	Size = UDim2.fromOffset(420, 24),
	Position = UDim2.new(0.5, -210, 0, 50),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	TextSize = 21,
	TextColor3 = WHITE,
	TextStrokeTransparency = 0.2,
	Text = "",
}, gui)
local bestLabel = make("TextLabel", {
	Size = UDim2.fromOffset(420, 18),
	Position = UDim2.new(0.5, -210, 0, 74),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextColor3 = Color3.fromRGB(255, 220, 90),
	TextStrokeTransparency = 0.3,
	Text = "",
}, gui)

-- Панель слева: монеты и кубки
local statsPanel = make("Frame", {
	Size = UDim2.fromOffset(200, 78),
	Position = UDim2.new(0, 12, 0.5, -162),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
}, gui)
corner(statsPanel, 16)
make("UIGradient", {
	Color = ColorSequence.new(Color3.fromRGB(70, 90, 190), Color3.fromRGB(35, 40, 105)),
	Rotation = 90,
}, statsPanel)
make("UIStroke", { Color = Color3.fromRGB(255, 205, 60), Thickness = 2.5 }, statsPanel)

-- одна строка: значок слева, число справа; UIScale нужен, чтобы строка «подпрыгивала»
local function statRow(y, valueColor)
	local row = make("Frame", {
		Size = UDim2.fromOffset(184, 32),
		Position = UDim2.fromOffset(8, y),
		BackgroundTransparency = 1,
	}, statsPanel)
	local scale = make("UIScale", { Scale = 1 }, row)
	local value = make("TextLabel", {
		Size = UDim2.fromOffset(136, 32),
		Position = UDim2.fromOffset(44, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextSize = 26,
		TextColor3 = valueColor,
		TextStrokeTransparency = 0.5,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "0",
	}, row)
	return row, value, scale
end

-- монета: золотой круг с ободком и светлой серединой
local coinRow, coinsValue, coinsScale = statRow(6, Color3.fromRGB(255, 225, 90))
local coinIcon = make("Frame", {
	Size = UDim2.fromOffset(30, 30),
	Position = UDim2.fromOffset(4, 1),
	BackgroundColor3 = Color3.fromRGB(255, 190, 30),
}, coinRow)
corner(coinIcon, 15)
make("UIStroke", { Color = Color3.fromRGB(190, 110, 0), Thickness = 2 }, coinIcon)
local coinInner = make("Frame", {
	Size = UDim2.fromOffset(16, 16),
	Position = UDim2.fromOffset(7, 7),
	BackgroundColor3 = Color3.fromRGB(255, 230, 120),
}, coinIcon)
corner(coinInner, 8)
make("UIStroke", { Color = Color3.fromRGB(220, 150, 0), Thickness = 1.5 }, coinInner)

-- кубок
local cupRow, cupsValue, cupsScale = statRow(40, WHITE)
make("TextLabel", {
	Size = UDim2.fromOffset(38, 32),
	BackgroundTransparency = 1,
	TextSize = 26,
	Text = "🏆",
}, cupRow)

-- Кнопки слева
local function sideButton(y, text, color)
	local b = make("TextButton", {
		Size = UDim2.fromOffset(200, 50),
		Position = UDim2.new(0, 12, 0.5, y),
		BackgroundColor3 = color,
		Font = Enum.Font.GothamBlack,
		TextSize = 20,
		TextColor3 = WHITE,
		Text = text,
	}, gui)
	corner(b)
	return b
end
local shopButton = sideButton(-76, "Кресла", Color3.fromRGB(60, 110, 220))
local MUSIC_COLOR = Color3.fromRGB(150, 80, 210)
local musicButton = sideButton(-18, "Музыка: вкл", MUSIC_COLOR)
local checkpointButton = sideButton(40, "К чекпоинту", Color3.fromRGB(120, 120, 135))
local lobbyButton = sideButton(98, "В лобби", Color3.fromRGB(200, 120, 40))

-- Сообщения (чекпоинт, финиш, покупка)
local noteLabel = make("TextLabel", {
	Size = UDim2.fromOffset(460, 56),
	Position = UDim2.new(0.5, -230, 0.26, 0),
	BackgroundColor3 = Color3.fromRGB(40, 150, 70),
	Font = Enum.Font.GothamBlack,
	TextSize = 22,
	TextColor3 = WHITE,
	TextWrapped = true,
	Text = "",
	Visible = false,
}, gui)
corner(noteLabel, 12)

-- Красная вспышка при падении
local flashFrame = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 40, 40),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 10,
}, gui)

-- Магазин кресел
local shopFrame = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.5, 0.75),
	BackgroundColor3 = PANEL,
	BackgroundTransparency = 0.05,
	Visible = false,
	ZIndex = 5,
}, gui)
corner(shopFrame, 14)
make("UISizeConstraint", { MinSize = Vector2.new(320, 240), MaxSize = Vector2.new(520, 440) }, shopFrame)
make("TextLabel", {
	Size = UDim2.new(1, -60, 0, 44),
	Position = UDim2.fromOffset(16, 6),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBlack,
	TextSize = 26,
	TextColor3 = WHITE,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Офисные кресла",
	ZIndex = 5,
}, shopFrame)
local closeButton = make("TextButton", {
	Size = UDim2.fromOffset(40, 40),
	Position = UDim2.new(1, -48, 0, 8),
	BackgroundColor3 = Color3.fromRGB(200, 60, 60),
	Font = Enum.Font.GothamBlack,
	TextSize = 22,
	TextColor3 = WHITE,
	Text = "X",
	ZIndex = 5,
}, shopFrame)
corner(closeButton, 8)
local list = make("ScrollingFrame", {
	Size = UDim2.new(1, -20, 1, -64),
	Position = UDim2.fromOffset(10, 56),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ZIndex = 5,
}, shopFrame)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)

local chairDefs = {}
for _, cfg in ipairs(shopFolder:GetChildren()) do
	table.insert(chairDefs, {
		Id = cfg.Name,
		Name = cfg:GetAttribute("DisplayName") or cfg.Name,
		Price = cfg:GetAttribute("Price") or 0,
		Speed = cfg:GetAttribute("Speed") or 0,
		Jump = cfg:GetAttribute("Jump") or 0,
		Order = cfg:GetAttribute("Order") or 0,
	})
end
table.sort(chairDefs, function(a, b)
	return a.Order < b.Order
end)

local function ownedSet()
	local set = {}
	for id in string.gmatch(player:GetAttribute("OwnedChairs") or "", "[^,]+") do
		set[id] = true
	end
	return set
end

local rowButtons = {}
for _, def in ipairs(chairDefs) do
	local row = make("Frame", {
		Size = UDim2.new(1, -10, 0, 66),
		BackgroundColor3 = Color3.fromRGB(45, 45, 60),
		BorderSizePixel = 0,
		LayoutOrder = def.Order,
		ZIndex = 5,
	}, list)
	corner(row, 8)
	make("TextLabel", {
		Size = UDim2.new(1, -150, 0, 28),
		Position = UDim2.fromOffset(12, 6),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 19,
		TextColor3 = WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = def.Name,
		ZIndex = 5,
	}, row)
	make("TextLabel", {
		Size = UDim2.new(1, -150, 0, 22),
		Position = UDim2.fromOffset(12, 36),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 15,
		TextColor3 = Color3.fromRGB(190, 190, 205),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = string.format("Скорость %d  ·  Прыжок %d", def.Speed, def.Jump),
		ZIndex = 5,
	}, row)
	local btn = make("TextButton", {
		Size = UDim2.fromOffset(128, 48),
		Position = UDim2.new(1, -138, 0.5, -24),
		Font = Enum.Font.GothamBlack,
		TextSize = 16,
		TextColor3 = WHITE,
		Text = "",
		ZIndex = 5,
	}, row)
	corner(btn, 8)
	btn.Activated:Connect(function()
		if ownedSet()[def.Id] then
			chairRemote:FireServer("equip", def.Id)
		else
			chairRemote:FireServer("buy", def.Id)
		end
	end)
	rowButtons[def.Id] = btn
end

local function updateShop()
	local owned = ownedSet()
	local equipped = player:GetAttribute("EquippedChair")
	local coins = player:GetAttribute("Coins") or 0
	for _, def in ipairs(chairDefs) do
		local btn = rowButtons[def.Id]
		if def.Id == equipped then
			btn.Text = "Выбрано"
			btn.BackgroundColor3 = Color3.fromRGB(90, 90, 100)
		elseif owned[def.Id] then
			btn.Text = "Выбрать"
			btn.BackgroundColor3 = Color3.fromRGB(60, 110, 220)
		else
			btn.Text = "Купить\n" .. fmt(def.Price)
			btn.BackgroundColor3 = coins >= def.Price and Color3.fromRGB(50, 170, 80) or Color3.fromRGB(110, 50, 50)
		end
	end
end
player.AttributeChanged:Connect(updateShop)
updateShop()

shopButton.Activated:Connect(function()
	shopFrame.Visible = not shopFrame.Visible
end)
openShopRemote.OnClientEvent:Connect(function()
	shopFrame.Visible = true
end)
lobbyButton.Activated:Connect(function()
	goLobbyRemote:FireServer()
end)
closeButton.Activated:Connect(function()
	shopFrame.Visible = false
end)

-- Сообщения от сервера
local NOTE_COLORS = {
	good = Color3.fromRGB(40, 150, 70),
	bad = Color3.fromRGB(190, 50, 50),
	finish = Color3.fromRGB(215, 155, 20),
}
local noteToken = 0
notifyRemote.OnClientEvent:Connect(function(text, kind)
	local big = kind == "finish"
	-- обычные сообщения маленькие и слева под кнопками, чтобы не закрывать дорогу;
	-- крупная плашка посередине только на финише
	if big then
		noteLabel.Size = UDim2.fromOffset(460, 60)
		noteLabel.Position = UDim2.new(0.5, -230, 0.3, 0)
	else
		noteLabel.Size = UDim2.fromOffset(260, 44)
		-- под кнопкой «В лобби», но не ниже края маленького экрана
		local screenH = gui.AbsoluteSize.Y
		noteLabel.Position = UDim2.fromOffset(12, math.max(0, math.min(screenH / 2 + 156, screenH - 56)))
	end
	noteLabel.TextSize = big and 24 or 16
	noteLabel.BackgroundTransparency = big and 0 or 0.2
	noteLabel.Text = text
	noteLabel.BackgroundColor3 = NOTE_COLORS[kind] or NOTE_COLORS.good
	noteLabel.Visible = true
	noteToken += 1
	local my = noteToken
	task.delay(big and 4 or 1.5, function()
		if my == noteToken then
			noteLabel.Visible = false
		end
	end)
end)

-- Монеты и кубки: число подпрыгивает, когда растёт
local shownCoins, shownCups = nil, nil
local POP = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local function pop(scale)
	scale.Scale = 1.3
	TweenService:Create(scale, POP, { Scale = 1 }):Play()
end
local function updateStats()
	local coins = player:GetAttribute("Coins") or 0
	local cups = player:GetAttribute("Wins") or 0
	if coins ~= shownCoins then
		if shownCoins and coins > shownCoins then pop(coinsScale) end
		shownCoins = coins
		coinsValue.Text = fmt(coins)
	end
	if cups ~= shownCups then
		if shownCups and cups > shownCups then pop(cupsScale) end
		shownCups = cups
		cupsValue.Text = fmt(cups)
	end
end

-- Обновление надписей каждый кадр
RunService.Heartbeat:Connect(function()
	local stage = currentStage()
	local inLobby = currentLocation() == 0
	local pct = TOTAL > 0 and math.clamp(stage / TOTAL, 0, 1) or 0
	progressFill.Size = UDim2.fromScale(pct, 1)
	progressText.Text = string.format("Мир 1 · Этап %d / %d · %d%%", stage, TOTAL, math.floor(pct * 100))
	checkpointButton.Visible = not inLobby
	lobbyButton.Visible = not inLobby

	local started = player:GetAttribute("RunStart")
	if inLobby then
		timerLabel.Text = "Лобби · выбери мир"
	elseif started then
		timerLabel.Text = formatTime(Workspace:GetServerTimeNow() - started)
	elseif stage == 0 then
		timerLabel.Text = "0:00.00"
	else
		timerLabel.Text = "--:--"
	end

	local best = player:GetAttribute("BestTime") or 0
	bestLabel.Text = best > 0 and ("Рекорд: " .. formatTime(best)) or "Рекорд: пока нет"

	updateStats()
end)

----------------------------------------------------------------
-- Движение препятствий (у всех игроков одинаково, по времени сервера)
----------------------------------------------------------------
local movers = {}
local hazardActive = {} -- [деталь] = false, когда лазер выключен

local function registerMover(p)
	if not p:IsA("BasePart") then return end
	local kind = p:GetAttribute("Kind")
	if not kind then return end
	if kind == "Conveyor" then
		-- конвейер просто толкает, двигать его не нужно
		p.AssemblyLinearVelocity = p:GetAttribute("Push") or Vector3.zero
		return
	end
	table.insert(movers, {
		part = p,
		base = p.CFrame,
		kind = kind,
		speed = p:GetAttribute("Speed") or 0,
		phase = p:GetAttribute("Phase") or 0,
		period = p:GetAttribute("Period") or 2,
		amp = p:GetAttribute("Amplitude") or 0,
		onFrac = p:GetAttribute("OnFraction") or 0.5,
		pivot = p:GetAttribute("Pivot"),
		dist = p:GetAttribute("Dist") or 0,
		color = p.Color,
	})
end
for _, folder in ipairs({ hazardsFolder, moversFolder }) do
	for _, p in ipairs(folder:GetDescendants()) do
		registerMover(p)
	end
	folder.DescendantAdded:Connect(registerMover)
end

-- пресс: долго наверху, резко вниз, немного внизу, медленно вверх (0 — верх, 1 — низ)
local function crusherDrop(u)
	if u < 0.4 then
		return 0
	elseif u < 0.5 then
		return (u - 0.4) / 0.1
	elseif u < 0.7 then
		return 1
	end
	return 1 - (u - 0.7) / 0.3
end

local BLINK_WARN = Color3.fromRGB(255, 90, 90)

RunService.RenderStepped:Connect(function()
	local now = Workspace:GetServerTimeNow()
	for _, m in ipairs(movers) do
		local u = (now / m.period + m.phase) % 1 -- где мы в цикле, от 0 до 1
		if m.kind == "Spinner" then
			local angle = (m.speed * now + m.phase) % 360
			m.part.CFrame = m.base * CFrame.Angles(0, math.rad(angle), 0)
		elseif m.kind == "Slider" then
			m.part.CFrame = m.base + Vector3.new(0, 0, m.amp * math.sin(2 * math.pi * u))
		elseif m.kind == "Laser" then
			local on = u < m.onFrac
			hazardActive[m.part] = on
			m.part.Transparency = on and 0.25 or 0.9
		elseif m.kind == "Crusher" then
			m.part.CFrame = m.base - Vector3.new(0, m.amp * crusherDrop(u), 0)
		elseif m.kind == "Pendulum" and m.pivot then
			local angle = math.rad(m.amp) * math.sin(2 * math.pi * u)
			m.part.CFrame = CFrame.new(m.pivot) * CFrame.Angles(angle, 0, 0) * CFrame.new(0, -m.dist, 0)
		elseif m.kind == "Blinker" then
			-- плитка есть, пока u < onFrac; последние полсекунды мигает красным
			local on = u < m.onFrac
			local warn = on and (m.onFrac - u) * m.period < 0.5
			m.part.CanCollide = on
			if not on then
				m.part.Transparency = 0.85
				m.part.Color = m.color
			elseif warn then
				local flick = math.floor(now * 10) % 2 == 0
				m.part.Transparency = flick and 0.15 or 0.5
				m.part.Color = BLINK_WARN
			else
				m.part.Transparency = 0
				m.part.Color = m.color
			end
		end
	end
end)

----------------------------------------------------------------
-- Падения и столкновения
----------------------------------------------------------------
local hitbox = nil
local respawning = false
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
overlap.FilterDescendantsInstances = { hazardsFolder }

local function flash()
	flashFrame.Visible = true
	flashFrame.BackgroundTransparency = 0.45
	local tween = TweenService:Create(flashFrame, TweenInfo.new(0.4), { BackgroundTransparency = 1 })
	tween.Completed:Connect(function()
		flashFrame.Visible = false
	end)
	tween:Play()
end

local function respawn()
	if respawning then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	respawning = true
	char:PivotTo(respawnCFrame(currentLocation(), currentStage()))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	flash()
	task.delay(0.4, function()
		respawning = false
	end)
end

checkpointButton.Activated:Connect(respawn)

RunService.Heartbeat:Connect(function()
	if respawning then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	-- упал вниз (проверяем, что именно падает, а не стоит после телепорта)
	local cp = respawnCFrame(currentLocation(), currentStage())
	if hrp.Position.Y < cp.Position.Y - SETTINGS.FallDepth and hrp.AssemblyLinearVelocity.Y < -5 then
		respawn()
		return
	end

	-- задел препятствие
	if hitbox and hitbox.Parent then
		for _, p in ipairs(Workspace:GetPartsInPart(hitbox, overlap)) do
			if hazardActive[p] ~= false then
				respawn()
				return
			end
		end
	end
end)

----------------------------------------------------------------
-- Персонаж: зона поражения и поза «сидя»
----------------------------------------------------------------
local function buildHitbox(char, hum, hrp)
	if hitbox then
		hitbox:Destroy()
	end
	local floorOffset = (hum.RigType == Enum.HumanoidRigType.R15) and (hum.HipHeight + hrp.Size.Y / 2) or 3
	local bottom = -floorOffset + SETTINGS.HitboxBottom
	local top = SETTINGS.HitboxTop
	local hb = Instance.new("Part")
	hb.Name = "Hitbox"
	hb.Size = Vector3.new(2, top - bottom, 2)
	hb.Transparency = 1
	hb.CanCollide = false
	hb.CanTouch = false
	hb.CanQuery = false
	hb.Massless = true
	hb.CFrame = hrp.CFrame * CFrame.new(0, (top + bottom) / 2, 0)
	local w = Instance.new("WeldConstraint")
	w.Part0 = hrp
	w.Part1 = hb
	w.Parent = hb
	hb.Parent = char
	hitbox = hb
end

local function playSit(char, hum)
	local animator = hum:WaitForChild("Animator", 10)
	if not animator then return end
	-- берём стандартную анимацию сидения из скрипта Animate персонажа
	local animate = char:WaitForChild("Animate", 5)
	local sitValue = animate and animate:FindFirstChild("sit")
	local source = sitValue and sitValue:FindFirstChildOfClass("Animation")
	local id
	if source and source.AnimationId ~= "" then
		id = source.AnimationId
	elseif hum.RigType == Enum.HumanoidRigType.R15 then
		id = "rbxassetid://2506281703"
	else
		id = "rbxassetid://178130996"
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local track = animator:LoadAnimation(anim)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = true
	track:Play(0.1)
end

local function setupCharacter(char)
	local hum = char:WaitForChild("Humanoid")
	local hrp = char:WaitForChild("HumanoidRootPart")
	buildHitbox(char, hum, hrp)
	hum:GetPropertyChangedSignal("HipHeight"):Connect(function()
		if player.Character == char then
			buildHitbox(char, hum, hrp)
		end
	end)
	playSit(char, hum)
end

player.CharacterAdded:Connect(setupCharacter)
if player.Character then
	task.spawn(setupCharacter, player.Character)
end

----------------------------------------------------------------
-- ЗВУК: фоновая музыка, шорох колёсиков вместо шагов
----------------------------------------------------------------
local MUSIC_VOLUME = 0.35
local ROLL_VOLUME = 0.6

local musicIds = {}
for id in string.gmatch(ReplicatedStorage:GetAttribute("MusicIds") or "", "[^,]+") do
	table.insert(musicIds, id)
end

local music = Instance.new("Sound")
music.Name = "BackgroundMusic"
music.Volume = MUSIC_VOLUME
music.Looped = #musicIds == 1
music.Parent = SoundService
local musicIndex = 0
local musicOn = true
local trackStarted = 0

local function playNextTrack()
	if #musicIds == 0 or not musicOn then return end
	musicIndex = musicIndex % #musicIds + 1
	music.SoundId = "rbxassetid://" .. musicIds[musicIndex]
	music.TimePosition = 0
	music:Play()
	trackStarted = os.clock()
end
music.Ended:Connect(playNextTrack)
playNextTrack()

-- Запасная проверка раз в секунду: событие «трек закончился» иногда не приходит,
-- тогда сами ставим следующий трек
task.spawn(function()
	while true do
		task.wait(1)
		if musicOn and #musicIds > 1 and os.clock() - trackStarted > 3 then
			local finished = not music.IsPlaying and not music.IsPaused
			local atEnd = music.TimeLength > 0 and music.TimePosition >= music.TimeLength - 0.2
			if finished or atEnd then
				playNextTrack()
			end
		end
	end
end)

local function updateMusicButton()
	if #musicIds == 0 then
		musicButton.Text = "Музыка: нет"
	else
		musicButton.Text = musicOn and "Музыка: вкл" or "Музыка: выкл"
	end
	musicButton.BackgroundColor3 = (musicOn and #musicIds > 0) and MUSIC_COLOR or Color3.fromRGB(110, 110, 125)
end
updateMusicButton()

musicButton.Activated:Connect(function()
	if #musicIds == 0 then return end
	musicOn = not musicOn
	updateMusicButton()
	if musicOn then
		if music.IsPaused then
			music:Resume()
			trackStarted = os.clock()
		else
			playNextTrack()
		end
	else
		music:Pause()
	end
end)

-- Шорох колёсиков: свой у каждого игрока, громче на скорости, тихо в прыжке
local rollId = ReplicatedStorage:GetAttribute("RollSoundId") or 0
local ROLL_SOUND = rollId > 0 and ("rbxassetid://" .. rollId) or "rbxasset://sounds/action_falling.mp3"
local ROLL_PITCH = rollId > 0 and 1 or 0.45 -- встроенный звук ветра опускаем пониже, получается гул колёс
local rollers = {}

local function muteFootsteps(sound)
	if sound:IsA("Sound") and sound.Name == "Running" then
		sound.Volume = 0
		sound:GetPropertyChangedSignal("Volume"):Connect(function()
			if sound.Volume ~= 0 then
				sound.Volume = 0
			end
		end)
	end
end

local function setupRolling(char)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hrp or not hum then return end
	for _, child in ipairs(hrp:GetChildren()) do
		muteFootsteps(child)
	end
	hrp.ChildAdded:Connect(muteFootsteps)

	local roll = Instance.new("Sound")
	roll.Name = "ChairRoll"
	roll.SoundId = ROLL_SOUND
	roll.Looped = true
	roll.Volume = 0
	roll.RollOffMaxDistance = 80
	roll.Parent = hrp
	roll:Play()
	rollers[char] = { sound = roll, hrp = hrp, hum = hum }
	char.AncestryChanged:Connect(function()
		if not char.Parent then
			rollers[char] = nil
		end
	end)
end

local function watchPlayer(p)
	p.CharacterAdded:Connect(setupRolling)
	if p.Character then
		task.spawn(setupRolling, p.Character)
	end
end
Players.PlayerAdded:Connect(watchPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	watchPlayer(p)
end

RunService.Heartbeat:Connect(function(dt)
	for char, r in pairs(rollers) do
		local v = r.hrp.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local onGround = r.hum.FloorMaterial ~= Enum.Material.Air
		local k = math.clamp(speed / 30, 0, 1)
		local target = onGround and k * ROLL_VOLUME or 0
		local s = r.sound
		s.Volume += (target - s.Volume) * math.min(1, dt * 10)
		s.PlaybackSpeed = ROLL_PITCH * (0.8 + 0.5 * k)
	end
end)

----------------------------------------------------------------
-- Значки миров над дверями и большие офисные вещи у трассы медленно крутятся
----------------------------------------------------------------
local spinners = {}
for _, folder in ipairs({ lobby, course:WaitForChild("Decor") }) do
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("SpinSpeed") then
			table.insert(spinners, { model = d, pivot = d:GetPivot(), speed = math.rad(d:GetAttribute("SpinSpeed")) })
		end
	end
end
RunService.RenderStepped:Connect(function()
	local t = Workspace:GetServerTimeNow()
	for _, sp in ipairs(spinners) do
		sp.model:PivotTo(sp.pivot * CFrame.Angles(0, t * sp.speed, 0))
	end
end)
