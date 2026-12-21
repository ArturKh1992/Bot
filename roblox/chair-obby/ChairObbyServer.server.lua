-- ChairObbyServer: обычный Script в ServerScriptService
-- Обби на офисном кресле. Трассу, кресла, магазин, таблицу лидеров
-- и сохранение создаёт этот скрипт. Руками в Studio ничего строить не нужно.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local Workspace = game:GetService("Workspace")

----------------------------------------------------------------
-- НАСТРОЙКИ
----------------------------------------------------------------
local CONFIG = {
	TrackWidth = 16,               -- ширина трассы
	CheckpointReward = 5,          -- монеты за чекпоинт...
	CheckpointRewardPerStage = 1,  -- ...плюс столько за каждый номер этапа
	FinishReward = 200,            -- бонус за финиш
	FinishResetDelay = 4,          -- через сколько секунд после финиша вернуть на старт
	SeatBelowRoot = 1.4,           -- на сколько сиденье ниже центра персонажа: больше = сиденье ниже, меньше = выше
	SeatForward = 0,               -- сдвиг сиденья и спинки: больше = назад, меньше = вперёд
	AutosaveSeconds = 60,
	DataStoreName = "ChairObby_v1",
}

-- Кресла: скорость (WalkSpeed) и прыжок (JumpPower). Первое бесплатное.
local CHAIRS = {
	{ Id = "basic", Name = "Обычное кресло", Price = 0, Speed = 20, Jump = 50,
		Seat = Color3.fromRGB(45, 45, 50), Frame = Color3.fromRGB(130, 130, 135) },
	{ Id = "boss", Name = "Кресло босса", Price = 400, Speed = 23, Jump = 52,
		Seat = Color3.fromRGB(105, 60, 35), Frame = Color3.fromRGB(40, 40, 40),
		Arms = true, Headrest = true },
	{ Id = "gamer", Name = "Геймерское кресло", Price = 1500, Speed = 26, Jump = 55,
		Seat = Color3.fromRGB(25, 25, 28), Frame = Color3.fromRGB(25, 25, 28),
		Accent = Color3.fromRGB(230, 35, 45), Arms = true, Headrest = true },
	{ Id = "turbo", Name = "Турбо-кресло", Price = 5000, Speed = 30, Jump = 58,
		Seat = Color3.fromRGB(20, 35, 70), Frame = Color3.fromRGB(200, 200, 210),
		Accent = Color3.fromRGB(0, 210, 255), Neon = true, Glow = Color3.fromRGB(0, 210, 255), Arms = true },
	{ Id = "gold", Name = "Золотой трон", Price = 15000, Speed = 34, Jump = 62,
		Seat = Color3.fromRGB(150, 20, 35), Frame = Color3.fromRGB(255, 200, 50), FrameMaterial = Enum.Material.Foil,
		Accent = Color3.fromRGB(255, 200, 50), Neon = true, Glow = Color3.fromRGB(255, 200, 50),
		Arms = true, Headrest = true },
}
local CHAIR_BY_ID = {}
for i, c in ipairs(CHAIRS) do
	c.Order = i
	CHAIR_BY_ID[c.Id] = c
end

----------------------------------------------------------------
-- RemoteEvent'ы и данные магазина для клиента (руками НЕ создавать)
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
local chairRemote = newRemote("ChairAction")
local notifyRemote = newRemote("Notify")

local shopFolder = Instance.new("Folder")
shopFolder.Name = "ChairShop"
for _, c in ipairs(CHAIRS) do
	local cfg = Instance.new("Configuration")
	cfg.Name = c.Id
	cfg:SetAttribute("DisplayName", c.Name)
	cfg:SetAttribute("Price", c.Price)
	cfg:SetAttribute("Speed", c.Speed)
	cfg:SetAttribute("Jump", c.Jump)
	cfg:SetAttribute("Order", c.Order)
	cfg.Parent = shopFolder
end
shopFolder.Parent = ReplicatedStorage

----------------------------------------------------------------
-- Общие вещи
----------------------------------------------------------------
local startPad            -- площадка старта (заполняется при постройке трассы)
local checkpointPads = {} -- [номер этапа] = площадка чекпоинта
local TOTAL_STAGES = 0

-- В неопубликованном плейсе GetDataStore выдаёт ошибку: тогда игра работает без сохранения
local storeOk, store = pcall(function()
	return DataStoreService:GetDataStore(CONFIG.DataStoreName)
end)
if not storeOk then
	warn("Сохранение недоступно: " .. tostring(store)
		.. ". Игра работает, но прогресс не запоминается. Опубликуйте игру (File > Publish to Roblox)"
		.. " и включите Game Settings > Security > Enable Studio Access to API Services.")
	store = nil
end
local DEFAULT = { Coins = 0, Wins = 0, Stage = 0, BestTime = 0 }

local profiles = {}  -- [player] = данные
local canSave = {}   -- [player] = true, если данные загрузились нормально
local runStart = {}  -- [player] = время старта забега

local function fmt(n)
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

local function formatTime(t)
	return string.format("%d:%05.2f", math.floor(t / 60), t % 60)
end

local function notify(player, text, kind)
	notifyRemote:FireClient(player, text, kind or "good")
end

local function ownedString(d)
	local list = {}
	for _, c in ipairs(CHAIRS) do
		if d.Owned[c.Id] then
			table.insert(list, c.Id)
		end
	end
	return table.concat(list, ",")
end

local function refresh(player)
	local d = profiles[player]
	if not d then return end
	player:SetAttribute("Coins", d.Coins)
	player:SetAttribute("Wins", d.Wins)
	player:SetAttribute("Stage", d.Stage)
	player:SetAttribute("BestTime", d.BestTime)
	player:SetAttribute("OwnedChairs", ownedString(d))
	player:SetAttribute("EquippedChair", d.Equipped)
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		ls["Этап"].Value = d.Stage
		ls["Кубки"].Value = d.Wins
	end
end

-- Где появляться на этапе (одинаково считается на сервере и на клиенте)
local function respawnCFrame(stage)
	local pad = (stage > 0 and checkpointPads[stage]) or startPad
	local top = pad.Position + Vector3.new(0, pad.Size.Y / 2 + 3.5, 0)
	return CFrame.lookAt(top, top + Vector3.new(1, 0, 0))
end

local function teleport(player, stage)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	char:PivotTo(respawnCFrame(stage))
	hrp.AssemblyLinearVelocity = Vector3.zero
end

----------------------------------------------------------------
-- Кресло: собирается из деталей и приваривается к персонажу
----------------------------------------------------------------
local function buildChair(def, hum, hrp)
	local model = Instance.new("Model")
	model.Name = "Chair"

	-- точка на полу под персонажем
	local floorOffset = (hum.RigType == Enum.HumanoidRigType.R15) and (hum.HipHeight + hrp.Size.Y / 2) or 3
	local origin = hrp.CFrame * CFrame.new(0, -floorOffset, 0)
	-- сиденье ставится под таз персонажа, а ножка (газлифт) тянется до пола:
	-- так кресло подходит и обычным, и длинноногим аватарам
	local rootAboveFloor = floorOffset
	local seatTop = math.max(1.2, rootAboveFloor - CONFIG.SeatBelowRoot)
	local fz = CONFIG.SeatForward
	local frameMat = def.FrameMaterial or Enum.Material.Metal
	local seatMat = Enum.Material.Fabric

	local function piece(name, size, cf, color, material, shape)
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.Anchored = false
		p.CFrame = origin * cf
		local w = Instance.new("WeldConstraint")
		w.Part0 = hrp
		w.Part1 = p
		w.Parent = p
		p.Parent = model
		return p
	end

	-- крестовина из 5 лучей с колёсиками
	for k = 0, 4 do
		local rot = CFrame.Angles(0, math.rad(k * 72), 0)
		piece("Leg", Vector3.new(0.35, 0.25, 1.5), CFrame.new(0, 0.6, 0) * rot * CFrame.new(0, 0, -0.75), def.Frame, frameMat)
		piece("Wheel", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 0.25, 0) * rot * CFrame.new(0, 0, -1.45),
			Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	end

	-- газлифт (ножка)
	local poleBottom, poleTop = 0.6, seatTop - 0.4
	piece("Pole", Vector3.new(poleTop - poleBottom, 0.35, 0.35),
		CFrame.new(0, (poleBottom + poleTop) / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		def.Frame, frameMat, Enum.PartType.Cylinder)

	-- сиденье
	piece("Seat", Vector3.new(2.6, 0.5, 2.6), CFrame.new(0, seatTop - 0.25, 0.05 + fz), def.Seat, seatMat)

	-- спинка, слегка откинута назад
	local back = CFrame.new(0, seatTop, 0.75 + fz) * CFrame.Angles(math.rad(8), 0, 0)
	piece("Back", Vector3.new(2.5, 2.4, 0.4), back * CFrame.new(0, 1.3, 0), def.Seat, seatMat)

	if def.Arms then
		for _, s in ipairs({ -1, 1 }) do
			piece("ArmPost", Vector3.new(0.25, 0.9, 0.25), CFrame.new(s * 1.35, seatTop + 0.4, 0.3 + fz), def.Frame, frameMat)
			piece("ArmPad", Vector3.new(0.4, 0.2, 1.6), CFrame.new(s * 1.35, seatTop + 0.95, 0.1 + fz), def.Seat, seatMat)
		end
	end

	if def.Headrest then
		piece("Headrest", Vector3.new(1.6, 0.7, 0.4), back * CFrame.new(0, 2.9, 0), def.Seat, seatMat)
	end

	-- полоски на спинке сзади (их видно из-за спины игрока)
	if def.Accent then
		for _, s in ipairs({ -0.6, 0.6 }) do
			piece("Stripe", Vector3.new(0.35, 2.2, 0.06), back * CFrame.new(s, 1.3, 0.22), def.Accent,
				def.Neon and Enum.Material.Neon or Enum.Material.SmoothPlastic)
		end
	end

	-- подсветка снизу
	if def.Glow then
		piece("Glow", Vector3.new(2.2, 0.1, 2.2), CFrame.new(0, 0.45, 0), def.Glow, Enum.Material.Neon)
	end

	return model
end

local function applyChair(player)
	local d = profiles[player]
	local char = player.Character
	if not d or not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp then return end

	local def = CHAIR_BY_ID[d.Equipped] or CHAIRS[1]
	local old = char:FindFirstChild("Chair")
	if old then
		old:Destroy()
	end
	buildChair(def, hum, hrp).Parent = char

	hum.WalkSpeed = def.Speed
	hum.UseJumpPower = true
	hum.JumpPower = def.Jump
end

----------------------------------------------------------------
-- Чекпоинты, старт и финиш
----------------------------------------------------------------
local function playerFromHit(hit)
	local model = hit:FindFirstAncestorOfClass("Model")
	return model and Players:GetPlayerFromCharacter(model)
end

local function onStartGate(player)
	local d = profiles[player]
	if not d or d.Stage ~= 0 or runStart[player] then return end
	runStart[player] = Workspace:GetServerTimeNow()
	player:SetAttribute("RunStart", runStart[player])
end

local function onCheckpoint(player, i)
	local d = profiles[player]
	if not d or i ~= d.Stage + 1 then return end -- только следующий по порядку

	d.Stage = i
	local reward = CONFIG.CheckpointReward + CONFIG.CheckpointRewardPerStage * i
	d.Coins += reward

	if i < TOTAL_STAGES then
		refresh(player)
		notify(player, string.format("Чекпоинт %d/%d   +%d монет", i, TOTAL_STAGES, reward), "good")
		return
	end

	-- ФИНИШ
	d.Wins += 1
	d.Coins += CONFIG.FinishReward
	local total = reward + CONFIG.FinishReward
	local started = runStart[player]
	runStart[player] = nil
	player:SetAttribute("RunStart", nil)

	local msg
	if started then
		local t = Workspace:GetServerTimeNow() - started
		local isRecord = d.BestTime <= 0 or t < d.BestTime
		if isRecord then
			d.BestTime = t
		end
		msg = string.format("ФИНИШ! %s%s   +%s монет", formatTime(t), isRecord and " НОВЫЙ РЕКОРД!" or "", fmt(total))
	else
		msg = string.format("ФИНИШ!   +%s монет", fmt(total))
	end
	refresh(player)
	notify(player, msg, "finish")

	task.delay(CONFIG.FinishResetDelay, function()
		local prof = profiles[player]
		if prof and prof.Stage == TOTAL_STAGES then
			prof.Stage = 0
			refresh(player)
			teleport(player, 0)
		end
	end)
end

----------------------------------------------------------------
-- ПОСТРОЙКА ТРАССЫ
----------------------------------------------------------------
for _, child in ipairs(Workspace:GetChildren()) do
	if child.Name == "Baseplate" or child:IsA("SpawnLocation") then
		child:Destroy()
	end
end

local course = Instance.new("Folder")
course.Name = "Course"
local hazards = Instance.new("Folder")
hazards.Name = "Hazards"
hazards.Parent = course
local checkpointsFolder = Instance.new("Folder")
checkpointsFolder.Name = "Checkpoints"
checkpointsFolder.Parent = course
local decor = Instance.new("Folder")
decor.Name = "Decor"
decor.Parent = course

local W = CONFIG.TrackWidth
local COLORS = {
	carpetA = Color3.fromRGB(70, 95, 145),
	carpetB = Color3.fromRGB(90, 115, 165),
	desk = Color3.fromRGB(160, 110, 65),
	coffee = Color3.fromRGB(95, 55, 25),
	danger = Color3.fromRGB(240, 50, 50),
	metal = Color3.fromRGB(90, 90, 100),
	checkpoint = Color3.fromRGB(60, 200, 90),
	finish = Color3.fromRGB(255, 200, 40),
	lobby = Color3.fromRGB(200, 200, 205),
}

local function newPart(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent or course
	return p
end

local function hazard(props)
	local p = newPart(props, hazards)
	p.CanCollide = false
	return p
end

local function label(parent, text, color, offsetY)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(8, 2) -- размер в studs: вдали надпись становится меньше и не закрывает экран
	gui.StudsOffset = Vector3.new(0, offsetY or 7, 0)
	gui.MaxDistance = 120
	gui.Parent = parent
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.GothamBlack
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0
	t.Text = text
	t.Parent = gui
end

-- «курсор»: где начинается следующий кусок трассы и на какой высоте пол
local cx, cy = 0, 0
local buildingStage = 1

local function slab(len, opts)
	opts = opts or {}
	local p = newPart({
		Name = opts.name or "Floor",
		Size = Vector3.new(len, 2, opts.width or W),
		CFrame = CFrame.new(cx + len / 2, cy - 1, 0),
		Color = opts.color or (buildingStage % 2 == 1 and COLORS.carpetA or COLORS.carpetB),
		Material = opts.material or Enum.Material.Fabric,
	})
	cx += len
	return p
end

-- Прямой кусок
local function straight(len)
	slab(len)
end

-- Столы с промежутками: надо перепрыгивать
local function gaps(count, gap, deskLen)
	for _ = 1, count do
		cx += gap
		slab(deskLen, { name = "Desk", color = COLORS.desk, material = Enum.Material.Wood })
	end
	cx += gap
end

-- Лестница из столов вверх
local function stairs(count, gap, rise, deskLen)
	for _ = 1, count do
		cx += gap
		cy += rise
		slab(deskLen, { name = "Desk", color = COLORS.desk, material = Enum.Material.Wood })
	end
end

-- Узкая доска над пропастью
local function plank(len, width)
	slab(len, { name = "Plank", width = width, color = COLORS.desk, material = Enum.Material.WoodPlanks })
end

-- Лужи кофе: то слева, то справа, каждая третья на всю ширину
local function puddles(len, count)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	for i = 1, count do
		local full = (i % 3 == 0)
		local z = full and 0 or ((i % 2 == 0) and W / 4 or -W / 4)
		hazard({
			Name = "Coffee",
			Size = Vector3.new(5, 0.8, full and W or W / 2),
			CFrame = CFrame.new(startX + step * i, cy + 0.4, z),
			Color = COLORS.coffee,
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.1,
		})
	end
end

-- Вращающаяся палка: надо перепрыгнуть (speed в градусах в секунду)
local function spinner(len, speed, phase)
	local startX = cx
	slab(len)
	local center = Vector3.new(startX + len / 2, cy, 0)
	newPart({
		Name = "SpinnerPost",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(3, 1.4, 1.4),
		CFrame = CFrame.new(center + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = COLORS.metal,
		Material = Enum.Material.Metal,
	}, decor)
	local bar = hazard({
		Name = "Spinner",
		Size = Vector3.new(0.8, 0.8, W + 2),
		CFrame = CFrame.new(center + Vector3.new(0, 1.1, 0)),
		Color = COLORS.danger,
		Material = Enum.Material.Neon,
	})
	bar:SetAttribute("Kind", "Spinner")
	bar:SetAttribute("Speed", speed)
	bar:SetAttribute("Phase", phase or 0)
end

-- Ящики, которые ездят поперёк трассы (period в секундах)
local function sliders(len, count, period)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	for i = 1, count do
		local box = hazard({
			Name = "Slider",
			Size = Vector3.new(3, 3, 3),
			CFrame = CFrame.new(startX + step * i, cy + 1.5, 0),
			Color = COLORS.danger,
			Material = Enum.Material.SmoothPlastic,
		})
		box:SetAttribute("Kind", "Slider")
		box:SetAttribute("Amplitude", W / 2 - 1.5)
		box:SetAttribute("Period", period)
		box:SetAttribute("Phase", (i * 0.37) % 1)
	end
end

-- Лазерные стены, которые включаются и выключаются
local function lasers(len, count, period)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	for i = 1, count do
		local px = startX + step * i
		local beam = hazard({
			Name = "Laser",
			Size = Vector3.new(0.4, 14, W),
			CFrame = CFrame.new(px, cy + 7, 0),
			Color = COLORS.danger,
			Material = Enum.Material.Neon,
			Transparency = 0.25,
		})
		beam:SetAttribute("Kind", "Laser")
		beam:SetAttribute("Period", period)
		beam:SetAttribute("Phase", (i - 1) * 0.5 / count)
		beam:SetAttribute("OnFraction", 0.5)
		for _, s in ipairs({ -1, 1 }) do
			newPart({
				Name = "Emitter",
				Size = Vector3.new(1.2, 15, 1.2),
				CFrame = CFrame.new(px, cy + 7.5, s * (W / 2 + 0.6)),
				Color = COLORS.metal,
				Material = Enum.Material.Metal,
			}, decor)
		end
	end
end

-- Площадка чекпоинта (или финиша) с невидимым датчиком
local function checkpointPad(i, isFinish)
	local len = 12
	local pad = slab(len, {
		name = "Checkpoint" .. i,
		color = isFinish and COLORS.finish or COLORS.checkpoint,
		material = Enum.Material.SmoothPlastic,
	})
	pad.Parent = checkpointsFolder
	pad:SetAttribute("Stage", i)

	local trigger = newPart({
		Name = "Trigger",
		Size = Vector3.new(2, 24, W + 10),
		CFrame = CFrame.new(pad.Position.X - len / 2 + 1.5, cy + 10, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	}, pad)
	trigger.Touched:Connect(function(hit)
		local plr = playerFromHit(hit)
		if plr then
			onCheckpoint(plr, i)
		end
	end)

	-- флажок
	local poleZ = W / 2 - 1
	newPart({
		Name = "FlagPole",
		Size = Vector3.new(0.4, 8, 0.4),
		CFrame = CFrame.new(pad.Position.X, cy + 4, poleZ),
		Color = Color3.new(1, 1, 1),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	}, decor)
	local flag = newPart({
		Name = "Flag",
		Size = Vector3.new(0.1, 2, 3),
		CFrame = CFrame.new(pad.Position.X, cy + 7, poleZ - 1.5),
		Color = isFinish and COLORS.finish or COLORS.checkpoint,
		Material = Enum.Material.Neon,
		CanCollide = false,
	}, decor)

	-- надпись над флажком сбоку, чтобы не закрывала таймер посередине экрана
	label(flag, isFinish and "ФИНИШ" or ("Чекпоинт " .. i), isFinish and COLORS.finish or Color3.new(1, 1, 1), 3)
	return pad
end

-- Лобби и старт
startPad = newPart({
	Name = "StartPad",
	Size = Vector3.new(40, 2, 30),
	CFrame = CFrame.new(-20, -1, 0),
	Color = COLORS.lobby,
	Material = Enum.Material.SmoothPlastic,
})

local spawnPoint = Instance.new("SpawnLocation")
spawnPoint.Name = "Spawn"
spawnPoint.Anchored = true
spawnPoint.Size = Vector3.new(8, 1, 8)
spawnPoint.CFrame = CFrame.new(-28, 0.5, 0) * CFrame.Angles(0, -math.pi / 2, 0) -- лицом вдоль трассы
spawnPoint.Neutral = true
spawnPoint.Duration = 0
spawnPoint.Parent = course

-- арка «СТАРТ»
for _, s in ipairs({ -1, 1 }) do
	newPart({
		Name = "ArchPillar",
		Size = Vector3.new(2, 14, 2),
		CFrame = CFrame.new(0, 7, s * (W / 2 + 1)),
		Color = COLORS.checkpoint,
		Material = Enum.Material.SmoothPlastic,
	}, decor)
end
local archTop = newPart({
	Name = "ArchTop",
	Size = Vector3.new(2, 4, W + 4),
	CFrame = CFrame.new(0, 16, 0),
	Color = COLORS.checkpoint,
	Material = Enum.Material.SmoothPlastic,
}, decor)
local archGui = Instance.new("SurfaceGui")
archGui.Face = Enum.NormalId.Left -- смотрит на игрока в лобби
archGui.Parent = archTop
local archText = Instance.new("TextLabel")
archText.Size = UDim2.fromScale(1, 1)
archText.BackgroundTransparency = 1
archText.TextScaled = true
archText.Font = Enum.Font.GothamBlack
archText.TextColor3 = Color3.new(1, 1, 1)
archText.TextStrokeTransparency = 0
archText.Text = "МИР 1 · ОФИС"
archText.Parent = archGui

local startTrigger = newPart({
	Name = "StartTrigger",
	Size = Vector3.new(2, 24, W + 10),
	CFrame = CFrame.new(1, 10, 0),
	Transparency = 1,
	CanCollide = false,
	CanQuery = false,
})
startTrigger.Touched:Connect(function(hit)
	local plr = playerFromHit(hit)
	if plr then
		onStartGate(plr)
	end
end)

-- ЭТАПЫ. Каждая строка: что стоит на этапе; в конце каждого этапа ставится чекпоинт,
-- в конце последнего — финиш. Можно менять, добавлять и переставлять строки.
local STAGES = {
	function() straight(20); gaps(2, 4, 12) end,                          -- 1
	function() puddles(48, 3) end,                                         -- 2
	function() gaps(3, 5, 10) end,                                         -- 3
	function() spinner(30, 90, 0) end,                                     -- 4
	function() stairs(4, 3, 3, 10) end,                                    -- 5
	function() sliders(45, 2, 3) end,                                      -- 6
	function() lasers(40, 2, 2.4) end,                                     -- 7
	function() gaps(4, 5.5, 8) end,                                        -- 8
	function() spinner(30, 110, 0); spinner(30, -110, 90) end,             -- 9
	function() plank(40, 5) end,                                           -- 10
	function() sliders(55, 3, 2.6) end,                                    -- 11
	function() stairs(5, 4, 3.5, 8) end,                                   -- 12
	function() lasers(55, 3, 2.2) end,                                     -- 13
	function() puddles(60, 5) end,                                         -- 14
	function() gaps(5, 6, 7) end,                                          -- 15
	function() spinner(30, 130, 0); straight(6); spinner(30, 130, 45) end, -- 16
	function() plank(50, 4) end,                                           -- 17
	function() lasers(30, 1, 2); sliders(40, 2, 2.2) end,                  -- 18
	function() stairs(3, 4, 3, 7); gaps(3, 6, 7) end,                      -- 19
	function() spinner(30, 140, 0); lasers(30, 2, 2); gaps(2, 6, 8) end,   -- 20 (финиш)
}

for i, build in ipairs(STAGES) do
	buildingStage = i
	build()
	checkpointPads[i] = checkpointPad(i, i == #STAGES)
end
TOTAL_STAGES = #STAGES
course:SetAttribute("TotalStages", TOTAL_STAGES)
course.Parent = Workspace -- вся трасса появляется разом

----------------------------------------------------------------
-- Игроки: загрузка, сохранение, персонаж
----------------------------------------------------------------
local function onCharacterAdded(player, char)
	local hum = char:WaitForChild("Humanoid", 10)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	if not hum or not hrp then return end
	if not char:IsDescendantOf(Workspace) then
		char.AncestryChanged:Wait()
	end
	task.wait(0.1)
	if player.Character ~= char then return end

	local d = profiles[player]
	if d then
		applyChair(player)
		teleport(player, d.Stage)
	end

	-- рост персонажа может поменяться после загрузки внешности: пересобираем кресло
	hum:GetPropertyChangedSignal("HipHeight"):Connect(function()
		if player.Character == char and profiles[player] then
			applyChair(player)
		end
	end)
end

local function onJoin(player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local stageValue = Instance.new("IntValue")
	stageValue.Name = "Этап"
	stageValue.Parent = ls
	local winsValue = Instance.new("IntValue")
	winsValue.Name = "Кубки"
	winsValue.Parent = ls
	ls.Parent = player

	player.CharacterAdded:Connect(function(char)
		onCharacterAdded(player, char)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end

	local ok, result = false, nil
	if store then
		ok, result = pcall(function()
			return store:GetAsync("u_" .. player.UserId)
		end)
	end
	if player.Parent ~= Players then return end -- игрок ушёл, пока грузились данные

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
	if type(data.Owned) ~= "table" then
		data.Owned = {}
	end
	data.Owned.basic = true
	if type(data.Equipped) ~= "string" or not CHAIR_BY_ID[data.Equipped] or not data.Owned[data.Equipped] then
		data.Equipped = "basic"
	end
	data.Stage = math.clamp(math.floor(data.Stage), 0, TOTAL_STAGES)
	if data.Stage >= TOTAL_STAGES then
		data.Stage = 0
	end

	profiles[player] = data
	refresh(player)
	if player.Character then
		applyChair(player)
		teleport(player, data.Stage)
	end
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
	runStart[player] = nil
end)

game:BindToClose(function()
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
-- Магазин кресел
----------------------------------------------------------------
chairRemote.OnServerEvent:Connect(function(player, action, id)
	local d = profiles[player]
	if not d or type(id) ~= "string" then return end
	local def = CHAIR_BY_ID[id]
	if not def then return end

	if action == "buy" then
		if d.Owned[id] then return end
		if d.Coins < def.Price then
			notify(player, "Не хватает монет", "bad")
			return
		end
		d.Coins -= def.Price
		d.Owned[id] = true
		d.Equipped = id
		applyChair(player)
		refresh(player)
		notify(player, "Куплено: " .. def.Name, "good")
	elseif action == "equip" then
		if not d.Owned[id] or d.Equipped == id then return end
		d.Equipped = id
		applyChair(player)
		refresh(player)
	end
end)
