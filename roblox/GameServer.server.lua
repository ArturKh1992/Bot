-- GameServer: обычный Script в ServerScriptService
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local Workspace = game:GetService("Workspace")

local CONFIG = {
	BaseSpeed = 120,          -- скорость броска на 0 уровне силы
	SpeedPerPower = 0.12,     -- +12% скорости за уровень силы
	CoinsPerMultLevel = 0.25, -- +25% монет за уровень множителя
	MaxLevel = 50,
	ThrowAngle = math.rad(45),
	MinCharge = 0.1,
	CostBase = { Power = 25, Mult = 40 },
	CostGrowth = 1.25,        -- было 1.5: на поздних уровнях игрок застревал
	FloorSegments = 3,        -- было 50: максимум броска ~3600, дорожки до ~5100 хватает
	MarkersUpTo = 4000,
	StartLineX = 3,           -- откуда вылетает мяч (линия старта)
	AutosaveSeconds = 60,
}

----------------------------------------------------------------
-- RemoteEvent'ы (создаются здесь, руками НЕ создавать)
----------------------------------------------------------------
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
remotes.Parent = ReplicatedStorage

local function newRemote(name)
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = remotes
	return r
end

local throwRemote = newRemote("Throw")
local startedRemote = newRemote("ThrowStarted")
local landedRemote = newRemote("ThrowLanded")
local buyRemote = newRemote("BuyUpgrade")

----------------------------------------------------------------
-- Мир
----------------------------------------------------------------
for _, child in ipairs(Workspace:GetChildren()) do
	if child.Name == "Baseplate" or child:IsA("SpawnLocation") then
		child:Destroy()
	end
end

local world = Instance.new("Folder")
world.Name = "World"
world.Parent = Workspace

for i = 0, CONFIG.FloorSegments - 1 do
	local p = Instance.new("Part")
	p.Name = "Floor"
	p.Anchored = true
	p.Size = Vector3.new(2048, 4, 512)
	p.Position = Vector3.new(i * 2048, -2, 0)
	p.Material = Enum.Material.Grass
	p.Color = Color3.fromRGB(91, 154, 76)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = world
end

for d = 100, CONFIG.MarkersUpTo, 100 do
	local m = Instance.new("Part")
	m.Name = "Marker" .. d
	m.Anchored = true
	m.CanCollide = false
	m.Size = Vector3.new(1, 0.2, 40)
	m.Position = Vector3.new(CONFIG.StartLineX + d, 0.1, 0)
	m.Color = (d % 500 == 0) and Color3.fromRGB(255, 220, 60) or Color3.fromRGB(255, 255, 255)
	m.Material = Enum.Material.SmoothPlastic
	m.Parent = world
	if d % 500 == 0 then
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(120, 40)
		gui.StudsOffset = Vector3.new(0, 12, 20)
		gui.AlwaysOnTop = false
		gui.Parent = m
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.TextScaled = true
		t.Font = Enum.Font.GothamBold
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextStrokeTransparency = 0
		t.Text = d .. " m"
		t.Parent = gui
	end
end

-- Белая линия старта
local startLine = Instance.new("Part")
startLine.Name = "StartLine"
startLine.Anchored = true
startLine.CanCollide = false
startLine.Size = Vector3.new(1, 0.2, 40)
startLine.Position = Vector3.new(CONFIG.StartLineX, 0.1, 0)
startLine.Color = Color3.fromRGB(230, 70, 70)
startLine.Material = Enum.Material.SmoothPlastic
startLine.Parent = world

local spawnPoint = Instance.new("SpawnLocation")
spawnPoint.Name = "Spawn"
spawnPoint.Anchored = true
spawnPoint.Size = Vector3.new(12, 1, 12)
spawnPoint.CFrame = CFrame.new(-8, 0.5, 0) * CFrame.Angles(0, -math.pi / 2, 0) -- смотрит вдоль дорожки (+X)
spawnPoint.Neutral = true
spawnPoint.Duration = 0
spawnPoint.Parent = world

----------------------------------------------------------------
-- Данные игроков
----------------------------------------------------------------
-- В неопубликованном плейсе GetDataStore выдаёт ошибку: тогда игра работает без сохранения
local storeOk, store = pcall(function()
	return DataStoreService:GetDataStore("PlayerData_v1")
end)
if not storeOk then
	warn("Сохранение недоступно: " .. tostring(store)
		.. ". Опубликуйте игру и включите Game Settings > Security > Enable Studio Access to API Services.")
	store = nil
end
local DEFAULT = { Coins = 0, Power = 0, Mult = 0, Best = 0 }

local profiles = {}
local canSave = {}
local busy = {}

local function cost(kind, level)
	return math.floor(CONFIG.CostBase[kind] * CONFIG.CostGrowth ^ level)
end

local function refresh(player)
	local d = profiles[player]
	if not d then return end
	player:SetAttribute("Coins", d.Coins)
	player:SetAttribute("Best", d.Best)
	player:SetAttribute("Power", d.Power)
	player:SetAttribute("Mult", d.Mult)
	player:SetAttribute("PowerCost", d.Power >= CONFIG.MaxLevel and -1 or cost("Power", d.Power))
	player:SetAttribute("MultCost", d.Mult >= CONFIG.MaxLevel and -1 or cost("Mult", d.Mult))
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		ls.Coins.Value = d.Coins
		ls.Best.Value = d.Best
	end
end

local function onJoin(player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Parent = ls
	local best = Instance.new("IntValue")
	best.Name = "Best"
	best.Parent = ls
	ls.Parent = player

	local ok, result = false, nil
	if store then
		ok, result = pcall(function()
			return store:GetAsync("u_" .. player.UserId)
		end)
	end

	-- Игрок мог выйти, пока грузились данные
	if player.Parent ~= Players then return end

	local data = {}
	if ok then
		canSave[player] = true
		if type(result) == "table" then
			data = result
		end
	elseif store then
		warn("Не удалось загрузить данные " .. player.Name .. ": " .. tostring(result)
			.. ". Сохранение для этого игрока отключено, чтобы не затереть прогресс.")
	end
	for k, v in pairs(DEFAULT) do
		if type(data[k]) ~= "number" then
			data[k] = v
		end
	end
	profiles[player] = data
	refresh(player)
end

local function save(player)
	local d = profiles[player]
	if not d or not canSave[player] or not store then return end
	local ok, err = pcall(function()
		store:SetAsync("u_" .. player.UserId, d)
	end)
	if not ok then
		warn("Не удалось сохранить " .. player.Name .. ": " .. tostring(err))
	end
end

Players.PlayerAdded:Connect(onJoin)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onJoin, p)
end

Players.PlayerRemoving:Connect(function(player)
	save(player)
	profiles[player] = nil
	canSave[player] = nil
	busy[player] = nil
end)

game:BindToClose(function()
	-- сохраняем всех параллельно и ждём, пока закончат
	local pending = 0
	for _, p in ipairs(Players:GetPlayers()) do
		pending += 1
		task.spawn(function()
			save(p)
			pending -= 1
		end)
	end
	while pending > 0 do
		task.wait()
	end
end)

task.spawn(function()
	while true do
		task.wait(CONFIG.AutosaveSeconds)
		for _, p in ipairs(Players:GetPlayers()) do
			task.spawn(save, p)
		end
	end
end)

----------------------------------------------------------------
-- Бросок
----------------------------------------------------------------
throwRemote.OnServerEvent:Connect(function(player, charge)
	local d = profiles[player]
	if not d or busy[player] then return end
	if type(charge) ~= "number" or charge ~= charge then return end
	charge = math.clamp(charge, 0, 1)
	if charge < CONFIG.MinCharge then return end

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	busy[player] = true

	-- Мяч всегда вылетает с линии старта, поэтому метки на дорожке
	-- совпадают с дальностью, где бы ни стоял игрок
	local z = math.clamp(hrp.Position.Z, -200, 200)
	local origin = Vector3.new(CONFIG.StartLineX, 4, z)
	local maxSpeed = CONFIG.BaseSpeed * (1 + CONFIG.SpeedPerPower * d.Power)
	local speed = maxSpeed * (0.25 + 0.75 * charge)
	local velocity = Vector3.new(math.cos(CONFIG.ThrowAngle), math.sin(CONFIG.ThrowAngle), 0) * speed
	local g = Workspace.Gravity
	local t = (velocity.Y + math.sqrt(velocity.Y ^ 2 + 2 * g * origin.Y)) / g
	local distance = velocity.X * t

	startedRemote:FireAllClients(player, origin, velocity, g, t)

	task.delay(t, function()
		busy[player] = nil
		local prof = profiles[player]
		if not prof then return end
		local earned = math.floor(distance * (1 + CONFIG.CoinsPerMultLevel * prof.Mult))
		prof.Coins += earned
		prof.Best = math.max(prof.Best, math.floor(distance))
		refresh(player)
		landedRemote:FireClient(player, math.floor(distance), earned)
	end)
end)

----------------------------------------------------------------
-- Покупка улучшений
----------------------------------------------------------------
buyRemote.OnServerEvent:Connect(function(player, kind)
	local d = profiles[player]
	if not d then return end
	if kind ~= "Power" and kind ~= "Mult" then return end
	local level = d[kind]
	if level >= CONFIG.MaxLevel then return end
	local price = cost(kind, level)
	if d.Coins < price then return end
	d.Coins -= price
	d[kind] = level + 1
	refresh(player)
end)
