-- ChairObbyServer: обычный Script в ServerScriptService
-- Обби на офисном кресле. Лобби, трассу, кресла, магазин, доску рекордов
-- и сохранение создаёт этот скрипт. Руками в Studio ничего строить не нужно.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local Workspace = game:GetService("Workspace")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

----------------------------------------------------------------
-- НАСТРОЙКИ
----------------------------------------------------------------
local CONFIG = {
	TrackWidth = 48,               -- ширина трассы
	PadLength = 30,                -- длина площадки чекпоинта
	CourseVersion = 2,             -- поменял трассу? прибавь 1: старые рекорды и этапы обнулятся
	CheckpointReward = 5,          -- монеты за каждый чекпоинт
	FinishReward = 100,            -- монеты за финиш
	FirstFinishBonus = 300,        -- разовый бонус за самое первое прохождение
	FinishResetDelay = 4,          -- через сколько секунд после финиша вернуть в лобби
	SeatBelowRoot = 1.4,           -- на сколько сиденье ниже центра персонажа: больше = сиденье ниже, меньше = выше
	SeatForward = 0,               -- сдвиг сиденья и спинки: больше = назад, меньше = вперёд
	AutosaveSeconds = 60,
	BoardRefreshSeconds = 60,      -- как часто обновлять доску рекордов
	DataStoreName = "ChairObby_v1",
	RecordsStoreName = "ChairObby_BestTimes_W1_v2", -- трасса новая, поэтому и доска рекордов новая

	-- ЗВУК. ID берутся из Toolbox: вкладка Creator Store, категория Audio,
	-- правый клик по звуку -> Copy Asset ID. Вставь число вместо 0.
	MusicIds = { 0, 0, 0 },        -- фоновая музыка: до нескольких треков, играют по очереди
	RollSoundId = 0,               -- звук колёсиков; 0 = встроенный шорох Roblox
}

-- Ежедневная награда: 7 дней подряд, потом по кругу. Пропустил день — начинаешь с первого.
-- Coins = монеты, Skips = пропуски этапов.
local DAILY_REWARDS = {
	{ Coins = 25 },
	{ Coins = 50 },
	{ Coins = 75 },
	{ Skips = 1 },
	{ Coins = 100 },
	{ Coins = 150 },
	{ Coins = 300, Skips = 1 },
}

-- Подарки за время в игре: счётчик минут каждый день начинается заново.
local GIFTS = {
	{ Minutes = 1, Coins = 10 },
	{ Minutes = 3, Coins = 20 },
	{ Minutes = 6, Skips = 1 },
	{ Minutes = 10, Coins = 40 },
	{ Minutes = 15, Coins = 60 },
	{ Minutes = 25, Coins = 120 },
}

----------------------------------------------------------------
-- ТОВАРЫ ЗА ROBUX
-- 1. Опубликуй игру. 2. На create.roblox.com открой игру, раздел Monetization:
--    Kind = "pass"    создаётся в Passes (покупается один раз, навсегда),
--    Kind = "product" создаётся в Developer Products (можно покупать много раз).
-- 3. Скопируй ID товара (кнопка ⋯, Copy Asset ID) и впиши сюда вместо 0.
-- Price здесь только для показа, пока ID = 0. Настоящую цену игра сама спросит у Roblox.
-- Пока ID = 0: в Студии товар выдаётся бесплатно для проверки, а в настоящей игре он скрыт.
----------------------------------------------------------------
local ROBUX_SHOP: { any } = {
	{ Key = "x2coins", Kind = "pass", Id = 0, Price = 199, Name = "Монеты ×2",
		Text = "Навсегда вдвое больше монет за этапы и финиш" },
	{ Key = "comet", Kind = "pass", Id = 0, Price = 349, Name = "Кресло «Комета»", Chair = "comet",
		Text = "Эксклюзив: за монеты его не купить" },
	{ Key = "skip1", Kind = "product", Id = 0, Price = 15, Name = "1 пропуск", Skips = 1 },
	{ Key = "skip5", Kind = "product", Id = 0, Price = 59, Name = "5 пропусков", Skips = 5 },
	{ Key = "coins1", Kind = "product", Id = 0, Price = 49, Name = "Горсть монет", Coins = 1500 },
	{ Key = "coins2", Kind = "product", Id = 0, Price = 149, Name = "Мешок монет", Coins = 6000 },
	{ Key = "coins3", Kind = "product", Id = 0, Price = 499, Name = "Сундук монет", Coins = 25000 },
}

-- Миры: двери в лобби. Ready = true значит мир построен и открыт.
local WORLDS = {
	{ Name = "Офис", Color = Color3.fromRGB(60, 200, 90), Light = Color3.fromRGB(190, 245, 200), Icon = "office", Ready = true },
	{ Name = "Школа", Color = Color3.fromRGB(80, 150, 255), Light = Color3.fromRGB(195, 220, 255), Icon = "school" },
	{ Name = "Аэропорт", Color = Color3.fromRGB(255, 160, 40), Light = Color3.fromRGB(255, 225, 185), Icon = "airport" },
	{ Name = "Небоскрёб", Color = Color3.fromRGB(180, 90, 255), Light = Color3.fromRGB(230, 205, 255), Icon = "skyscraper" },
	{ Name = "Космос", Color = Color3.fromRGB(255, 70, 120), Light = Color3.fromRGB(255, 200, 215), Icon = "space" },
}

-- Кресла: скорость (WalkSpeed) и прыжок (JumpPower). Первое бесплатное.
local CHAIRS: { any } = {
	-- дешёвое: простое голубое кресло на пластиковой ножке
	{ Id = "basic", Name = "Обычное кресло", Price = 0, Speed = 20, Jump = 50,
		Seat = Color3.fromRGB(70, 150, 235), Frame = Color3.fromRGB(160, 160, 170),
		FrameMaterial = Enum.Material.SmoothPlastic },
	-- кожа, хромированная ножка, высокая спинка с золотой окантовкой
	{ Id = "boss", Name = "Кресло босса", Price = 600, Speed = 23, Jump = 52,
		Seat = Color3.fromRGB(125, 65, 30), Frame = Color3.fromRGB(215, 215, 225), FrameReflectance = 0.35,
		Trim = Color3.fromRGB(235, 185, 60), Arms = true, Headrest = true, TallBack = true },
	-- чёрно-красное с «крыльями», подушкой и светящимися полосами
	{ Id = "gamer", Name = "Геймерское кресло", Price = 6000, Speed = 26, Jump = 55,
		Seat = Color3.fromRGB(25, 25, 30), Frame = Color3.fromRGB(30, 30, 35),
		Accent = Color3.fromRGB(255, 40, 60), Neon = true, Wings = true, Pillow = Color3.fromRGB(255, 40, 60),
		WheelColor = Color3.fromRGB(255, 40, 60), Arms = true, Headrest = true, TallBack = true },
	-- бело-синее с неоновой подсветкой, спойлером и реактивными ускорителями
	{ Id = "turbo", Name = "Турбо-кресло", Price = 25000, Speed = 30, Jump = 58,
		Seat = Color3.fromRGB(240, 245, 255), Frame = Color3.fromRGB(40, 60, 130),
		Accent = Color3.fromRGB(0, 220, 255), Neon = true, Glow = Color3.fromRGB(0, 220, 255), Light = true,
		WheelColor = Color3.fromRGB(0, 220, 255), Boosters = true, Spoiler = true, Wings = true, Arms = true },
	-- золото, красный бархат, корона с камнями, сияние и искры
	{ Id = "gold", Name = "Золотой трон", Price = 100000, Speed = 34, Jump = 62,
		Seat = Color3.fromRGB(170, 15, 40), Frame = Color3.fromRGB(255, 200, 50),
		FrameMaterial = Enum.Material.Foil, FrameReflectance = 0.2, Trim = Color3.fromRGB(255, 215, 70),
		Accent = Color3.fromRGB(255, 215, 70), Neon = true, Glow = Color3.fromRGB(255, 200, 50), Light = true,
		WheelColor = Color3.fromRGB(255, 200, 50), Crown = true, Sparkle = true,
		Arms = true, Headrest = true, TallBack = true },
	-- эксклюзив за Robux: белая «Комета» с фиолетовым неоном, ускорителями и искрами
	{ Id = "comet", Name = "Кресло «Комета»", Price = 0, Pass = "comet", Speed = 32, Jump = 60,
		Seat = Color3.fromRGB(75, 35, 150), Frame = Color3.fromRGB(240, 240, 255),
		FrameMaterial = Enum.Material.SmoothPlastic, FrameReflectance = 0.1,
		Accent = Color3.fromRGB(255, 80, 220), Neon = true, Glow = Color3.fromRGB(190, 90, 255), Light = true,
		WheelColor = Color3.fromRGB(255, 80, 220), Boosters = true, Spoiler = true, Wings = true,
		Sparkle = true, Pillow = Color3.fromRGB(255, 80, 220), Arms = true, TallBack = true },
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
local goLobbyRemote = newRemote("GoLobby")
local openShopRemote = newRemote("OpenShop")
local rewardRemote = newRemote("ClaimReward") -- "daily" или "gift"
local skipRemote = newRemote("SkipStage")
local enterWorldRemote = newRemote("EnterWorld")
local testBuyRemote = newRemote("TestBuy") -- работает только в Студии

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
	cfg:SetAttribute("Pass", c.Pass or "")
	cfg.Parent = shopFolder
end
shopFolder.Parent = ReplicatedStorage

-- Награды и миры для окон интерфейса
local function publishList(name, list, fill)
	local folder = Instance.new("Folder")
	folder.Name = name
	for i, item in ipairs(list) do
		local cfg = Instance.new("Configuration")
		cfg.Name = tostring(i)
		fill(cfg, item)
		cfg.Parent = folder
	end
	folder.Parent = ReplicatedStorage
end
local IS_STUDIO = RunService:IsStudio()
local ITEM_BY_KEY, ITEM_BY_ID = {}, {}
publishList("RobuxShop", ROBUX_SHOP, function(cfg, item)
	ITEM_BY_KEY[item.Key] = item
	if item.Id > 0 then
		ITEM_BY_ID[item.Id] = item
	end
	cfg:SetAttribute("Key", item.Key)
	cfg:SetAttribute("Kind", item.Kind)
	cfg:SetAttribute("Id", item.Id)
	cfg:SetAttribute("Price", item.Price)
	cfg:SetAttribute("DisplayName", item.Name)
	cfg:SetAttribute("Text", item.Text or "")
	cfg:SetAttribute("Coins", item.Coins or 0)
	cfg:SetAttribute("Skips", item.Skips or 0)
	cfg:SetAttribute("Chair", item.Chair or "")
	cfg:SetAttribute("Test", item.Id == 0 and IS_STUDIO)
end)
publishList("DailyRewards", DAILY_REWARDS, function(cfg, r)
	cfg:SetAttribute("Coins", r.Coins or 0)
	cfg:SetAttribute("Skips", r.Skips or 0)
end)
publishList("Gifts", GIFTS, function(cfg, r)
	cfg:SetAttribute("Coins", r.Coins or 0)
	cfg:SetAttribute("Skips", r.Skips or 0)
	cfg:SetAttribute("Seconds", r.Minutes * 60)
end)
publishList("Worlds", WORLDS, function(cfg, w)
	cfg:SetAttribute("DisplayName", w.Name)
	cfg:SetAttribute("Icon", w.Icon)
	cfg:SetAttribute("Color", w.Color)
	cfg:SetAttribute("Ready", w.Ready == true)
end)

-- Звук для клиента
local musicList = {}
for _, id in ipairs(CONFIG.MusicIds) do
	if tonumber(id) and tonumber(id) > 0 then
		table.insert(musicList, tostring(id))
	end
end
ReplicatedStorage:SetAttribute("MusicIds", table.concat(musicList, ","))
ReplicatedStorage:SetAttribute("RollSoundId", tonumber(CONFIG.RollSoundId) or 0)

-- Свет и цвета: ярче и сочнее
local Lighting = game:GetService("Lighting")
Lighting.ClockTime = 13
Lighting.Brightness = 2.5
Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 165)
local colorFx = Lighting:FindFirstChild("ChairObbyColors") or Instance.new("ColorCorrectionEffect")
colorFx.Name = "ChairObbyColors"
colorFx.Saturation = 0.25
colorFx.Contrast = 0.08
colorFx.Brightness = 0.02
colorFx.Parent = Lighting
-- лёгкая голубая дымка: дальние части трассы мягко тают в небе
local air = Lighting:FindFirstChild("ChairObbyAir") or Instance.new("Atmosphere")
air.Name = "ChairObbyAir"
air.Density = 0.22
air.Offset = 0.1
air.Color = Color3.fromRGB(205, 228, 255)
air.Decay = Color3.fromRGB(130, 175, 235)
air.Glare = 0.2
air.Haze = 1
air.Parent = Lighting

----------------------------------------------------------------
-- Общие вещи
----------------------------------------------------------------
local lobbySpawn          -- точка появления в лобби
local startPad            -- площадка старта Мира 1
local checkpointPads = {} -- [номер этапа] = площадка чекпоинта
local TOTAL_STAGES = 0
local boardText           -- текст на доске рекордов

-- В неопубликованном плейсе DataStore выдаёт ошибку: тогда игра работает без сохранения
local storeOk, store = pcall(function()
	return DataStoreService:GetDataStore(CONFIG.DataStoreName)
end)
if not storeOk then
	warn("Сохранение недоступно: " .. tostring(store)
		.. ". Игра работает, но прогресс не запоминается. Опубликуйте игру (File > Publish to Roblox)"
		.. " и включите Game Settings > Security > Enable Studio Access to API Services.")
	store = nil
end
local recordsOk, recordsStore = pcall(function()
	return DataStoreService:GetOrderedDataStore(CONFIG.RecordsStoreName)
end)
if not recordsOk then
	recordsStore = nil
end

local DEFAULT = {
	Coins = 0, Wins = 0, Stage = 0, BestTime = 0,
	Skips = 1,                                    -- один пропуск этапа в подарок новичку
	DailyDay = 0, DailyLast = 0,                  -- сколько дней подряд забрал и в какой день последний раз
	GiftDay = 0, GiftSeconds = 0, GiftClaimed = 0, -- подарки за время в игре за сегодня
	CourseVersion = CONFIG.CourseVersion,
}

local profiles = {}  -- [player] = данные
local canSave = {}   -- [player] = true, если данные загрузились нормально
local runStart = {}  -- [player] = время старта забега
local location = {}  -- [player] = 0 (лобби) или номер мира
local lastDoorMsg = {} -- [player] = когда последний раз показали «мир закрыт»
local giftClock = {}   -- [player] = когда последний раз прибавляли время для подарков
local passes = {}      -- [player] = { [ключ товара] = true }: купленные навсегда товары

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

local function hasPass(player, key)
	return passes[player] ~= nil and passes[player][key] == true
end

-- Кресло за Robux принадлежит игроку, пока есть пропуск; остальные записаны в сохранении
local function ownsChair(player, d, def)
	if def.Pass then
		return hasPass(player, def.Pass)
	end
	return d.Owned[def.Id] == true
end

local function ownedString(player, d)
	local list = {}
	for _, c in ipairs(CHAIRS) do
		if ownsChair(player, d, c) then
			table.insert(list, c.Id)
		end
	end
	return table.concat(list, ",")
end

-- Монеты за игру: с пропуском «Монеты ×2» вдвое больше. Возвращает, сколько начислено
local function earn(player, d, amount)
	if hasPass(player, "x2coins") then
		amount *= 2
	end
	d.Coins += amount
	return amount
end

-- Номер сегодняшнего дня (по UTC) и начало следующего
local DAY = 86400
local function today()
	return os.time() // DAY
end

-- Ежедневная награда: сбрасывает серию, если день пропущен или прошли все 7 дней
local function updateDaily(d)
	local now = today()
	if d.DailyLast < now - 1 or (d.DailyDay >= #DAILY_REWARDS and d.DailyLast < now) then
		d.DailyDay = 0
	end
	return d.DailyLast < now -- true: можно забирать
end

-- Подарки: прибавляет прошедшее время, в новый день начинает заново
local function updateGifts(player, d)
	local now = os.clock()
	d.GiftSeconds += now - (giftClock[player] or now)
	giftClock[player] = now
	if d.GiftDay ~= today() then
		d.GiftDay = today()
		d.GiftSeconds = 0
		d.GiftClaimed = 0
	end
end

local function refresh(player)
	local d = profiles[player]
	if not d then return end
	local dailyReady = updateDaily(d)
	updateGifts(player, d)
	player:SetAttribute("Skips", d.Skips)
	player:SetAttribute("DailyDay", d.DailyDay)
	player:SetAttribute("DailyReady", dailyReady)
	player:SetAttribute("DailyNextAt", (today() + 1) * DAY)
	player:SetAttribute("GiftClaimed", d.GiftClaimed)
	-- клиент сам досчитывает секунды от этой отметки
	player:SetAttribute("GiftStartedAt", Workspace:GetServerTimeNow() - d.GiftSeconds)
	player:SetAttribute("Coins", d.Coins)
	player:SetAttribute("Wins", d.Wins)
	player:SetAttribute("Stage", d.Stage)
	player:SetAttribute("BestTime", d.BestTime)
	player:SetAttribute("OwnedChairs", ownedString(player, d))
	player:SetAttribute("HasX2", hasPass(player, "x2coins"))
	local equipped = CHAIR_BY_ID[d.Equipped]
	player:SetAttribute("EquippedChair", equipped and ownsChair(player, d, equipped) and d.Equipped or "basic")
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		ls["Этап"].Value = d.Stage
		ls["Кубки"].Value = d.Wins
	end
end

local function setLocation(player, loc)
	location[player] = loc
	player:SetAttribute("Location", loc)
end

-- Где появляться (одинаково считается на сервере и на клиенте)
local function respawnCFrame(loc, stage)
	if loc == 0 then
		local p = lobbySpawn.Position + Vector3.new(0, 4, 0)
		return CFrame.lookAt(p, p + Vector3.new(1, 0, 0))
	end
	local pad = (stage > 0 and checkpointPads[stage]) or startPad
	local top = pad.Position + Vector3.new(0, pad.Size.Y / 2 + 3.5, 0)
	return CFrame.lookAt(top, top + Vector3.new(1, 0, 0))
end

local function teleport(player)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local d = profiles[player]
	char:PivotTo(respawnCFrame(location[player] or 0, d and d.Stage or 0))
	hrp.AssemblyLinearVelocity = Vector3.zero
end

----------------------------------------------------------------
-- Кресло: собирается из деталей. На персонаже приваривается к нему,
-- на витрине в лобби просто стоит.
----------------------------------------------------------------
local function buildChairModel(def, origin, seatTop, weldTo)
	local model = Instance.new("Model")
	model.Name = "Chair"
	local fz = CONFIG.SeatForward
	local frameMat = def.FrameMaterial or Enum.Material.Metal
	local seatMat = Enum.Material.Fabric
	local backH = def.TallBack and 3.0 or 2.2

	local function piece(name, size, cf, color, material, shape, reflectance)
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.Reflectance = reflectance or 0
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = true
		p.CFrame = origin * cf
		if weldTo then
			p.Anchored = false
			p.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = weldTo
			w.Part1 = p
			w.Parent = p
		else
			p.Anchored = true
		end
		p.Parent = model
		return p
	end
	local function framePiece(name, size, cf, shape)
		return piece(name, size, cf, def.Frame, frameMat, shape, def.FrameReflectance)
	end
	local accentMat = def.Neon and Enum.Material.Neon or Enum.Material.SmoothPlastic

	-- крестовина из 5 лучей с колёсиками
	for k = 0, 4 do
		local rot = CFrame.Angles(0, math.rad(k * 72), 0)
		framePiece("Leg", Vector3.new(0.35, 0.25, 1.5), CFrame.new(0, 0.6, 0) * rot * CFrame.new(0, 0, -0.75))
		piece("Wheel", Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 0.25, 0) * rot * CFrame.new(0, 0, -1.45),
			def.WheelColor or Color3.fromRGB(20, 20, 20), def.WheelColor and accentMat or Enum.Material.SmoothPlastic,
			Enum.PartType.Ball)
	end

	-- газлифт (ножка)
	local poleBottom, poleTop = 0.6, seatTop - 0.4
	framePiece("Pole", Vector3.new(poleTop - poleBottom, 0.35, 0.35),
		CFrame.new(0, (poleBottom + poleTop) / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)

	-- сиденье
	local seat = piece("Seat", Vector3.new(2.6, 0.5, 2.6), CFrame.new(0, seatTop - 0.25, 0.05 + fz), def.Seat, seatMat)
	if def.Wings then
		-- боковые валики на сиденье
		for _, s in ipairs({ -1, 1 }) do
			piece("SeatBolster", Vector3.new(0.35, 0.35, 2.4), CFrame.new(s * 1.2, seatTop + 0.1, 0.05 + fz),
				def.Accent or def.Seat, accentMat)
		end
	end

	-- спинка, слегка откинута назад
	local back = CFrame.new(0, seatTop, 0.75 + fz) * CFrame.Angles(math.rad(8), 0, 0)
	piece("Back", Vector3.new(2.5, backH, 0.4), back * CFrame.new(0, backH / 2 + 0.1, 0), def.Seat, seatMat)

	if def.Trim then
		-- окантовка спинки
		for _, s in ipairs({ -1, 1 }) do
			piece("Trim", Vector3.new(0.12, backH, 0.45), back * CFrame.new(s * 1.25, backH / 2 + 0.1, 0), def.Trim, Enum.Material.Metal)
		end
		piece("TrimTop", Vector3.new(2.62, 0.12, 0.45), back * CFrame.new(0, backH + 0.1, 0), def.Trim, Enum.Material.Metal)
	end

	if def.Wings then
		-- «крылья» по бокам спинки, как у гоночного сиденья
		for _, s in ipairs({ -1, 1 }) do
			piece("Wing", Vector3.new(0.4, backH * 0.75, 0.8), back * CFrame.new(s * 1.35, backH * 0.45, -0.15),
				def.Accent or def.Seat, Enum.Material.SmoothPlastic)
		end
	end

	if def.Arms then
		for _, s in ipairs({ -1, 1 }) do
			framePiece("ArmPost", Vector3.new(0.25, 0.9, 0.25), CFrame.new(s * 1.35, seatTop + 0.4, 0.3 + fz))
			piece("ArmPad", Vector3.new(0.4, 0.2, 1.6), CFrame.new(s * 1.35, seatTop + 0.95, 0.1 + fz),
				def.Trim or def.Seat, def.Trim and Enum.Material.Metal or seatMat)
		end
	end

	if def.Headrest then
		piece("Headrest", Vector3.new(1.6, 0.7, 0.4), back * CFrame.new(0, backH + 0.55, 0), def.Seat, seatMat)
	end
	if def.Pillow then
		piece("Pillow", Vector3.new(1.4, 0.55, 0.3), back * CFrame.new(0, backH - 0.4, -0.3), def.Pillow, Enum.Material.Fabric)
	end

	-- полоски на спинке сзади (их видно из-за спины игрока)
	if def.Accent then
		for _, s in ipairs({ -0.6, 0.6 }) do
			piece("Stripe", Vector3.new(0.3, backH - 0.3, 0.06), back * CFrame.new(s, backH / 2 + 0.1, 0.22), def.Accent, accentMat)
		end
	end

	-- спойлер над спинкой
	if def.Spoiler then
		for _, s in ipairs({ -0.9, 0.9 }) do
			framePiece("SpoilerPost", Vector3.new(0.2, 0.6, 0.2), back * CFrame.new(s, backH + 0.35, 0.25))
		end
		piece("Spoiler", Vector3.new(3.4, 0.18, 0.9), back * CFrame.new(0, backH + 0.7, 0.35), def.Frame, Enum.Material.SmoothPlastic)
		piece("SpoilerEdge", Vector3.new(3.4, 0.1, 0.12), back * CFrame.new(0, backH + 0.82, 0.8), def.Accent or def.Frame, accentMat)
	end

	-- реактивные ускорители за спинкой с огнём
	if def.Boosters then
		for _, s in ipairs({ -0.75, 0.75 }) do
			local by = seatTop + 0.9
			piece("Booster", Vector3.new(1.8, 0.8, 0.8), CFrame.new(s, by, 1.65 + fz) * CFrame.Angles(0, math.rad(90), 0),
				def.Frame, Enum.Material.Metal, Enum.PartType.Cylinder, 0.2)
			local nozzle = piece("Nozzle", Vector3.new(0.6, 0.6, 0.15), CFrame.new(s, by, 2.6 + fz),
				Color3.fromRGB(255, 150, 40), Enum.Material.Neon)
			local fire = Instance.new("ParticleEmitter")
			fire.EmissionDirection = Enum.NormalId.Back
			fire.Color = ColorSequence.new(Color3.fromRGB(255, 240, 120), Color3.fromRGB(255, 80, 20))
			fire.Size = NumberSequence.new(0.7, 0)
			fire.Lifetime = NumberRange.new(0.15, 0.3)
			fire.Rate = 60
			fire.Speed = NumberRange.new(8, 12)
			fire.SpreadAngle = Vector2.new(8, 8)
			fire.LightEmission = 1
			fire.Parent = nozzle
		end
	end

	-- корона с камнями
	if def.Crown then
		local cb = back * CFrame.new(0, backH + 0.4, 0)
		piece("CrownBand", Vector3.new(1.9, 0.5, 0.5), cb, def.Frame, Enum.Material.Foil, nil, 0.2)
		for _, s in ipairs({ -0.7, 0, 0.7 }) do
			piece("CrownSpike", Vector3.new(0.35, s == 0 and 0.9 or 0.7, 0.35), cb * CFrame.new(s, s == 0 and 0.65 or 0.55, 0),
				def.Frame, Enum.Material.Foil, nil, 0.2)
			piece("Gem", Vector3.new(0.3, 0.3, 0.3), cb * CFrame.new(s, 0, -0.27),
				s == 0 and Color3.fromRGB(60, 120, 255) or Color3.fromRGB(255, 30, 60), Enum.Material.Neon, Enum.PartType.Ball)
		end
	end

	-- подсветка снизу
	if def.Glow then
		local glow = piece("Glow", Vector3.new(2.2, 0.1, 2.2), CFrame.new(0, 0.45, 0), def.Glow, Enum.Material.Neon)
		if def.Light then
			local light = Instance.new("PointLight")
			light.Color = def.Glow
			light.Brightness = 2
			light.Range = 10
			light.Parent = glow
		end
	end

	if def.Sparkle then
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = def.Glow or def.Frame
		sparkles.Parent = seat
	end

	return model
end

-- Кресло на персонаже: сиденье под тазом, ножка тянется до пола,
-- поэтому кресло подходит и обычным, и длинноногим аватарам
local function buildChair(def, hum, hrp)
	local floorOffset = (hum.RigType == Enum.HumanoidRigType.R15) and (hum.HipHeight + hrp.Size.Y / 2) or 3
	local origin = hrp.CFrame * CFrame.new(0, -floorOffset, 0)
	local seatTop = math.max(1.2, floorOffset - CONFIG.SeatBelowRoot)
	return buildChairModel(def, origin, seatTop, hrp)
end

local function applyChair(player)
	local d = profiles[player]
	local char = player.Character
	if not d or not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp then return end

	local def = CHAIR_BY_ID[d.Equipped]
	if not def or not ownsChair(player, d, def) then
		def = CHAIRS[1]
	end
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
-- Доска рекордов (общая для всех серверов, работает после публикации)
----------------------------------------------------------------
local nameCache = {}
local function nameOf(userId)
	if nameCache[userId] then
		return nameCache[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	if ok and name then
		nameCache[userId] = name
		return name
	end
	return "Игрок " .. userId
end

local function refreshBoard()
	if not boardText then return end
	if not recordsStore then
		boardText.Text = "Рекорды появятся после публикации игры"
		return
	end
	local ok, pages = pcall(function()
		return recordsStore:GetSortedAsync(true, 10) -- true: меньшее время выше
	end)
	if not ok then
		boardText.Text = "Не удалось загрузить рекорды, попробуем позже"
		return
	end
	local lines = {}
	for rank, entry in ipairs(pages:GetCurrentPage()) do
		local userId = tonumber(entry.key)
		local name = userId and nameOf(userId) or "?"
		table.insert(lines, string.format("%d.  %s  —  %s", rank, name, formatTime(entry.value / 100)))
	end
	boardText.Text = #lines > 0 and table.concat(lines, "\n") or "Пока никто не доехал до финиша. Будь первым!"
end

local function submitRecord(player, t)
	if not recordsStore then return end
	task.spawn(function()
		local ok, err = pcall(function()
			recordsStore:SetAsync(tostring(player.UserId), math.floor(t * 100))
		end)
		if not ok then
			warn("Не удалось записать рекорд: " .. tostring(err))
		end
		refreshBoard()
	end)
end

----------------------------------------------------------------
-- Лобби, миры, чекпоинты, финиш
----------------------------------------------------------------
local function playerFromHit(hit)
	local model = hit:FindFirstAncestorOfClass("Model")
	return model and Players:GetPlayerFromCharacter(model)
end

local function goLobby(player)
	setLocation(player, 0)
	runStart[player] = nil -- вышел из мира: время этого забега не считается
	player:SetAttribute("RunStart", nil)
	teleport(player)
end

local function enterWorld(player, worldId)
	local d = profiles[player]
	if not d or location[player] ~= 0 then return end
	local world = WORLDS[worldId]
	if not world.Ready then
		local now = os.clock()
		if not lastDoorMsg[player] or now - lastDoorMsg[player] > 3 then
			lastDoorMsg[player] = now
			notify(player, string.format("Мир %d «%s» скоро откроется!", worldId, world.Name), "bad")
		end
		return
	end
	setLocation(player, worldId)
	teleport(player)
	if d.Stage > 0 then
		notify(player, string.format("Продолжаем с чекпоинта %d", d.Stage), "good")
	end
end

-- Выдать награду и вернуть текст вида «+50 монет»
local function giveReward(d, reward)
	local parts = {}
	if (reward.Coins or 0) > 0 then
		d.Coins += reward.Coins
		table.insert(parts, "+" .. fmt(reward.Coins) .. " монет")
	end
	if (reward.Skips or 0) > 0 then
		d.Skips += reward.Skips
		local n = reward.Skips -- склонение: 1 пропуск, 2 пропуска, 5 пропусков
		local word = "пропусков"
		if n % 10 == 1 and n % 100 ~= 11 then
			word = "пропуск"
		elseif n % 10 >= 2 and n % 10 <= 4 and (n % 100 < 12 or n % 100 > 14) then
			word = "пропуска"
		end
		table.insert(parts, "+" .. n .. " " .. word)
	end
	return table.concat(parts, "  и  ")
end

local function claimDaily(player)
	local d = profiles[player]
	if not d or not updateDaily(d) then return end
	d.DailyDay += 1
	d.DailyLast = today()
	local text = giveReward(d, DAILY_REWARDS[d.DailyDay])
	refresh(player)
	notify(player, string.format("День %d:  %s", d.DailyDay, text), "good")
end

local function claimGift(player)
	local d = profiles[player]
	if not d then return end
	updateGifts(player, d)
	local gift = GIFTS[d.GiftClaimed + 1]
	if not gift or d.GiftSeconds < gift.Minutes * 60 then return end
	d.GiftClaimed += 1
	local text = giveReward(d, gift)
	refresh(player)
	notify(player, "Подарок:  " .. text, "good")
end

-- Пропуск этапа: переносит на следующий чекпоинт без монет и без зачёта времени
local function skipStage(player)
	local d = profiles[player]
	if not d then return end
	if (location[player] or 0) == 0 then
		notify(player, "Пропуск работает только на трассе", "bad")
	elseif d.Stage >= TOTAL_STAGES - 1 then
		notify(player, "Последний этап надо пройти самому!", "bad")
	elseif d.Skips <= 0 then
		notify(player, "Пропуски закончились", "bad")
	else
		d.Skips -= 1
		d.Stage += 1
		runStart[player] = nil
		player:SetAttribute("RunStart", nil)
		refresh(player)
		teleport(player)
		notify(player, string.format("Этап %d пропущен. Время не в зачёт", d.Stage), "good")
	end
end

local function onStartGate(player)
	local d = profiles[player]
	if not d or location[player] ~= 1 or d.Stage ~= 0 or runStart[player] then return end
	runStart[player] = Workspace:GetServerTimeNow()
	player:SetAttribute("RunStart", runStart[player])
end

local function onCheckpoint(player, i)
	local d = profiles[player]
	if not d or location[player] ~= 1 or i ~= d.Stage + 1 then return end -- только следующий по порядку

	d.Stage = i
	local reward = earn(player, d, CONFIG.CheckpointReward)

	if i < TOTAL_STAGES then
		refresh(player)
		notify(player, string.format("Чекпоинт %d/%d   +%d монет", i, TOTAL_STAGES, reward), "good")
		return
	end

	-- ФИНИШ
	d.Wins += 1
	local isFirst = d.Wins == 1
	local total = reward + earn(player, d, CONFIG.FinishReward + (isFirst and CONFIG.FirstFinishBonus or 0))
	local praise = isFirst and "ПЕРВОЕ ПРОХОЖДЕНИЕ!  " or ""
	local started = runStart[player]
	runStart[player] = nil
	player:SetAttribute("RunStart", nil)

	local msg
	if started then
		local t = Workspace:GetServerTimeNow() - started
		local isRecord = d.BestTime <= 0 or t < d.BestTime
		if isRecord then
			d.BestTime = t
			submitRecord(player, t)
		end
		if isRecord and not isFirst then
			praise = "НОВЫЙ РЕКОРД!  "
		end
		msg = string.format("ФИНИШ! %s\n%s+%s монет", formatTime(t), praise, fmt(total))
	else
		msg = string.format("ФИНИШ!\n%s+%s монет", praise, fmt(total))
	end
	refresh(player)
	notify(player, msg, "finish")

	task.delay(CONFIG.FinishResetDelay, function()
		local prof = profiles[player]
		if prof and prof.Stage == TOTAL_STAGES then
			prof.Stage = 0
			refresh(player)
			goLobby(player)
		end
	end)
end

----------------------------------------------------------------
-- ПОСТРОЙКА МИРА
----------------------------------------------------------------
for _, child in ipairs(Workspace:GetChildren()) do
	if child.Name == "Baseplate" or child:IsA("SpawnLocation") then
		child:Destroy()
	end
end

local lobby = Instance.new("Folder")
lobby.Name = "Lobby"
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
-- то, что двигается или исчезает, но само не опасно (мигающие плитки, конвейеры, тросы)
local movers = Instance.new("Folder")
movers.Name = "Movers"
movers.Parent = course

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
	lobbyFloor = Color3.fromRGB(225, 225, 230),
	glass = Color3.fromRGB(170, 210, 255),
	gold = Color3.fromRGB(255, 200, 50),
	dark = Color3.fromRGB(35, 35, 45),
	plant = Color3.fromRGB(60, 160, 70),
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

-- Надпись над деталью; размер в studs, поэтому вдали она уменьшается
local function label(parent, text, color, offsetY, width, height)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(width or 8, height or 2)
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
	return t
end

-- Ширина и высота грани детали в studs
local function faceSize(part, face)
	local size = part.Size
	if face == Enum.NormalId.Left or face == Enum.NormalId.Right then
		return size.Z, size.Y
	elseif face == Enum.NormalId.Top or face == Enum.NormalId.Bottom then
		return size.X, size.Z
	end
	return size.X, size.Y
end

-- Холст надписи подгоняется под грань: буквы не растягиваются и не мельчают.
-- canvasHeight — сколько точек по высоте (крупный текст в Roblox не больше 100 точек)
local function surfaceGui(part, face, canvasHeight)
	local _, h = faceSize(part, face)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = (canvasHeight or 150) / h
	gui.Parent = part
	return gui
end

-- Надпись на грани детали (вывеска)
local function sign(part, face, text, color)
	local gui = surfaceGui(part, face)
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.GothamBlack
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0
	t.Text = text
	t.Parent = gui
	return t
end

----------------------------------------------------------------
-- ЛОББИ: двери в миры, витрина кресел, доска рекордов
----------------------------------------------------------------
-- Лобби стоит отдельно от трассы: из него в мир можно попасть только через дверь
local LOBBY_X1, LOBBY_X2 = -230, -90   -- от задней стены до стены с дверями
local LOBBY_Z1, LOBBY_Z2 = -60, 100    -- от витрины кресел до правого края
local lobbyCX, lobbyCZ = (LOBBY_X1 + LOBBY_X2) / 2, (LOBBY_Z1 + LOBBY_Z2) / 2
local lobbyLX, lobbyLZ = LOBBY_X2 - LOBBY_X1, LOBBY_Z2 - LOBBY_Z1

local PASTEL = {
	Color3.fromRGB(255, 214, 102), -- жёлтый
	Color3.fromRGB(140, 210, 255), -- голубой
	Color3.fromRGB(255, 150, 190), -- розовый
	Color3.fromRGB(150, 230, 160), -- мятный
	Color3.fromRGB(200, 170, 255), -- лавандовый
}
local WHITE = Color3.new(1, 1, 1)
local VERTICAL = CFrame.Angles(0, 0, math.rad(90)) -- цилиндр стоймя

-- Пол из цветной плитки 20×20
local TILE = 20
for ix = 0, lobbyLX / TILE - 1 do
	for iz = 0, lobbyLZ / TILE - 1 do
		local color = ((ix + iz) % 2 == 0) and Color3.fromRGB(248, 248, 252)
			or PASTEL[(((ix + iz) // 2) % #PASTEL) + 1]
		newPart({
			Name = "LobbyTile",
			Size = Vector3.new(TILE, 2, TILE),
			CFrame = CFrame.new(LOBBY_X1 + ix * TILE + TILE / 2, -1, LOBBY_Z1 + iz * TILE + TILE / 2),
			Color = color,
			Material = Enum.Material.SmoothPlastic,
		}, lobby)
	end
end

-- Стеклянное ограждение с розовым поручнем, чтобы никто не упал
local RAIL_H = 9
for _, r in ipairs({
	{ Vector3.new(1, RAIL_H, lobbyLZ), Vector3.new(LOBBY_X1, RAIL_H / 2, lobbyCZ) },
	{ Vector3.new(1, RAIL_H, lobbyLZ), Vector3.new(LOBBY_X2, RAIL_H / 2, lobbyCZ) },
	{ Vector3.new(lobbyLX, RAIL_H, 1), Vector3.new(lobbyCX, RAIL_H / 2, LOBBY_Z1) },
	{ Vector3.new(lobbyLX, RAIL_H, 1), Vector3.new(lobbyCX, RAIL_H / 2, LOBBY_Z2) },
}) do
	newPart({
		Name = "Railing",
		Size = r[1],
		CFrame = CFrame.new(r[2]),
		Color = COLORS.glass,
		Material = Enum.Material.Glass,
		Transparency = 0.7,
	}, lobby)
	newPart({
		Name = "Handrail",
		Size = r[1] * Vector3.new(1, 0, 1) + Vector3.new(0.6, 0.6, 0.6),
		CFrame = CFrame.new(r[2].X, RAIL_H + 0.3, r[2].Z),
		Color = Color3.fromRGB(255, 90, 160),
		Material = Enum.Material.SmoothPlastic,
	}, lobby)
end

lobbySpawn = Instance.new("SpawnLocation")
lobbySpawn.Name = "LobbySpawn"
lobbySpawn.Anchored = true
lobbySpawn.Size = Vector3.new(10, 1, 10)
lobbySpawn.CFrame = CFrame.new(LOBBY_X1 + 15, 0.5, 0) * CFrame.Angles(0, -math.pi / 2, 0) -- лицом к дверям
lobbySpawn.Neutral = true
lobbySpawn.Duration = 0
lobbySpawn.Color = Color3.fromRGB(255, 200, 40)
lobbySpawn.Parent = lobby
newPart({
	Name = "SpawnCircle",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.2, 18, 18),
	CFrame = CFrame.new(LOBBY_X1 + 15, 0.1, 0) * VERTICAL,
	Color = Color3.fromRGB(255, 120, 60),
	Material = Enum.Material.SmoothPlastic,
	CanCollide = false,
}, lobby)

----------------------------------------------------------------
-- Значки миров над дверями (медленно крутятся на клиенте)
----------------------------------------------------------------
local ICONS = {}

-- Мир 1: монитор
ICONS.office = function(m, c, color)
	newPart({ Name = "Frame", Size = Vector3.new(0.4, 2.6, 3.6), CFrame = c * CFrame.new(0, 0.5, 0), Color = COLORS.dark }, m)
	newPart({ Name = "Screen", Size = Vector3.new(0.5, 2.1, 3.1), CFrame = c * CFrame.new(0, 0.5, 0),
		Color = Color3.fromRGB(120, 220, 255), Material = Enum.Material.Neon }, m)
	newPart({ Name = "Stand", Size = Vector3.new(0.3, 1.1, 0.3), CFrame = c * CFrame.new(0, -1.3, 0), Color = COLORS.dark }, m)
	newPart({ Name = "Foot", Size = Vector3.new(1.3, 0.2, 1.8), CFrame = c * CFrame.new(0, -1.9, 0), Color = color }, m)
end

-- Мир 2: стопка учебников и яблоко
ICONS.school = function(m, c, color)
	local bookColors = { Color3.fromRGB(230, 60, 60), color, Color3.fromRGB(250, 200, 50) }
	for k, bc in ipairs(bookColors) do
		newPart({ Name = "Book", Size = Vector3.new(2.4, 0.6, 3.2),
			CFrame = c * CFrame.new(0, -1.6 + k * 0.62, 0) * CFrame.Angles(0, math.rad(k * 12 - 24), 0), Color = bc }, m)
	end
	newPart({ Name = "Apple", Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2),
		CFrame = c * CFrame.new(0, 1.15, 0), Color = Color3.fromRGB(220, 30, 40) }, m)
	newPart({ Name = "Stem", Size = Vector3.new(0.15, 0.4, 0.15), CFrame = c * CFrame.new(0, 1.85, 0),
		Color = Color3.fromRGB(90, 60, 30) }, m)
end

-- Мир 3: самолёт
ICONS.airport = function(m, c, color)
	newPart({ Name = "Body", Shape = Enum.PartType.Cylinder, Size = Vector3.new(4.6, 1, 1),
		CFrame = c * CFrame.Angles(0, math.rad(90), 0), Color = WHITE }, m)
	newPart({ Name = "Nose", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = c * CFrame.new(0, 0, -2.3), Color = WHITE }, m)
	newPart({ Name = "Wings", Size = Vector3.new(5, 0.15, 1.2), CFrame = c * CFrame.new(0, -0.1, -0.2), Color = color }, m)
	newPart({ Name = "TailWings", Size = Vector3.new(2, 0.12, 0.6), CFrame = c * CFrame.new(0, 0.1, 2), Color = color }, m)
	newPart({ Name = "Fin", Size = Vector3.new(0.12, 1.1, 0.8), CFrame = c * CFrame.new(0, 0.6, 2), Color = color }, m)
end

-- Мир 4: небоскрёб со светящимися окнами
ICONS.skyscraper = function(m, c, color)
	newPart({ Name = "Tower", Size = Vector3.new(1.8, 4.6, 1.8), CFrame = c, Color = Color3.fromRGB(70, 90, 140),
		Material = Enum.Material.Glass, Reflectance = 0.2 }, m)
	for k = 0, 4 do
		newPart({ Name = "Windows", Size = Vector3.new(1.9, 0.25, 1.9), CFrame = c * CFrame.new(0, -1.8 + k * 0.9, 0),
			Color = Color3.fromRGB(255, 230, 120), Material = Enum.Material.Neon }, m)
	end
	newPart({ Name = "Roof", Size = Vector3.new(2, 0.3, 2), CFrame = c * CFrame.new(0, 2.45, 0), Color = color }, m)
	newPart({ Name = "Antenna", Size = Vector3.new(0.12, 1.4, 0.12), CFrame = c * CFrame.new(0, 3.3, 0), Color = WHITE }, m)
end

-- Мир 5: планета с кольцом
ICONS.space = function(m, c, color)
	newPart({ Name = "Planet", Shape = Enum.PartType.Ball, Size = Vector3.new(3, 3, 3), CFrame = c, Color = color }, m)
	newPart({ Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 5, 5),
		CFrame = c * CFrame.Angles(0, 0, math.rad(70)), Color = Color3.fromRGB(255, 230, 120), Material = Enum.Material.Neon }, m)
	for k, off in ipairs({ Vector3.new(0, 2.2, 1.8), Vector3.new(0, -1.6, -2.2), Vector3.new(0, 1.8, -2) }) do
		newPart({ Name = "Star" .. k, Shape = Enum.PartType.Ball, Size = Vector3.new(0.4, 0.4, 0.4),
			CFrame = c * CFrame.new(off), Color = WHITE, Material = Enum.Material.Neon }, m)
	end
end

----------------------------------------------------------------
-- Двери в миры: арки на круглых колоннах
----------------------------------------------------------------
local DOOR_X = LOBBY_X2 - 6
local DOOR_SPACING = 22
local ARCH_R = 6.5     -- радиус арки
local ARCH_Y = 12      -- высота, где начинается арка
local ARCH_SEGMENTS = 12

-- полукруглая арка из коротких брусков; x, z — центр двери, baseY — уровень пола
local function arch(model, x, z, radius, thickness, depth, color, material, baseY)
	local step = math.pi / ARCH_SEGMENTS
	local segLen = 2 * radius * math.sin(step / 2) * 1.15
	for k = 1, ARCH_SEGMENTS do
		local th = (k - 0.5) * step
		local pos = Vector3.new(x, (baseY or 0) + ARCH_Y + radius * math.sin(th), z + radius * math.cos(th))
		newPart({
			Name = "Arch",
			Size = Vector3.new(depth, thickness, segLen),
			CFrame = CFrame.new(pos) * CFrame.Angles(math.pi / 2 - th, 0, 0),
			Color = color,
			Material = material,
		}, model)
	end
end

for i, world in ipairs(WORLDS) do
	local z = (i - 1) * DOOR_SPACING
	local col = world.Color
	local door = Instance.new("Model")
	door.Name = "WorldDoor" .. i
	door.Parent = lobby

	-- круглая площадка перед дверью
	newPart({
		Name = "DoorStep",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 19, 19),
		CFrame = CFrame.new(DOOR_X - 2, 0.15, z) * VERTICAL,
		Color = world.Light,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	}, door)

	-- колонны
	for _, s in ipairs({ -1, 1 }) do
		local cz = z + s * ARCH_R
		newPart({ Name = "ColumnBase", Size = Vector3.new(3.2, 1, 3.2), CFrame = CFrame.new(DOOR_X, 0.5, cz), Color = WHITE }, door)
		newPart({ Name = "Column", Shape = Enum.PartType.Cylinder, Size = Vector3.new(ARCH_Y, 2.4, 2.4),
			CFrame = CFrame.new(DOOR_X, ARCH_Y / 2, cz) * VERTICAL, Color = col }, door)
		for _, ry in ipairs({ 3, 7.5 }) do
			newPart({ Name = "ColumnRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 2.8, 2.8),
				CFrame = CFrame.new(DOOR_X, ry, cz) * VERTICAL, Color = WHITE, Material = Enum.Material.Neon }, door)
		end
		newPart({ Name = "ColumnCap", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6),
			CFrame = CFrame.new(DOOR_X - 1.4, ARCH_Y + 0.3, cz), Color = WHITE, Material = Enum.Material.Neon }, door)
	end

	-- арка: внешняя цветная и внутренняя светящаяся
	arch(door, DOOR_X, z, ARCH_R, 2.2, 2.4, col, Enum.Material.SmoothPlastic)
	arch(door, DOOR_X, z, ARCH_R - 1.25, 0.4, 2.6, world.Ready and WHITE or world.Light, Enum.Material.Neon)

	-- сам проход: прямоугольник снизу и полукруг сверху
	local portalMat = world.Ready and Enum.Material.Neon or Enum.Material.SmoothPlastic
	local portalTr = world.Ready and 0.35 or 0.1
	local portal = newPart({
		Name = "Portal",
		Size = Vector3.new(0.6, ARCH_Y, 2 * ARCH_R - 2.4),
		CFrame = CFrame.new(DOOR_X, ARCH_Y / 2, z),
		Color = world.Ready and col or world.Light,
		Material = portalMat,
		Transparency = portalTr,
		CanCollide = not world.Ready, -- закрытая дверь твёрдая
	}, door)
	local portalTop = newPart({
		Name = "PortalTop",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 2 * ARCH_R - 2.4, 2 * ARCH_R - 2.4),
		CFrame = CFrame.new(DOOR_X, ARCH_Y, z),
		Color = world.Ready and col or world.Light,
		Material = portalMat,
		Transparency = portalTr,
		CanCollide = not world.Ready,
	}, door)
	for _, p in ipairs({ portal, portalTop }) do
		p.Touched:Connect(function(hit)
			local plr = playerFromHit(hit)
			if plr then
				enterWorld(plr, i)
			end
		end)
	end

	-- надпись прямо на проходе
	local doorGui = surfaceGui(portal, Enum.NormalId.Left, 420)
	local doorText = Instance.new("TextLabel")
	doorText.Size = UDim2.fromScale(1, 0.38)
	doorText.Position = UDim2.fromScale(0, 0.04)
	doorText.BackgroundTransparency = 1
	doorText.TextScaled = true
	doorText.Font = Enum.Font.GothamBlack
	doorText.TextColor3 = WHITE
	doorText.TextStrokeTransparency = 0
	doorText.Text = world.Ready and string.format("МИР %d\n%s", i, string.upper(world.Name))
		or string.format("МИР %d\n%s\nСКОРО", i, string.upper(world.Name))
	doorText.Parent = doorGui

	if not world.Ready then
		-- большой навесной замок на двери
		local lx = DOOR_X - 0.6
		newPart({ Name = "LockBody", Size = Vector3.new(0.8, 2.6, 3.2), CFrame = CFrame.new(lx, 4, z),
			Color = COLORS.gold, Material = Enum.Material.Metal }, door)
		for _, s in ipairs({ -1, 1 }) do
			newPart({ Name = "Shackle", Size = Vector3.new(0.5, 1.6, 0.5), CFrame = CFrame.new(lx, 6, z + s * 1.05),
				Color = COLORS.metal, Material = Enum.Material.Metal }, door)
		end
		newPart({ Name = "ShackleTop", Size = Vector3.new(0.5, 0.5, 2.6), CFrame = CFrame.new(lx, 6.8, z),
			Color = COLORS.metal, Material = Enum.Material.Metal }, door)
		newPart({ Name = "Keyhole", Size = Vector3.new(0.2, 0.8, 0.4), CFrame = CFrame.new(lx - 0.45, 3.7, z),
			Color = COLORS.dark }, door)
	end

	-- вращающийся значок мира над аркой
	local icon = Instance.new("Model")
	icon.Name = "Icon"
	local iconCenter = CFrame.new(DOOR_X - 0.5, ARCH_Y + ARCH_R + 4.5, z)
	local build = ICONS[world.Icon]
	if build then
		build(icon, iconCenter, col)
	end
	icon.WorldPivot = iconCenter
	icon:SetAttribute("SpinSpeed", 40)
	icon.Parent = door
end

-- Название игры над дверями: буквы без фона
local titleSign = newPart({
	Name = "TitleSign",
	Size = Vector3.new(1, 11, 104),
	CFrame = CFrame.new(LOBBY_X2 + 4, 36, (#WORLDS - 1) * DOOR_SPACING / 2),
	Transparency = 1,
	CanCollide = false,
}, lobby)
sign(titleSign, Enum.NormalId.Left, "ОББИ НА ОФИСНОМ КРЕСЛЕ", Color3.fromRGB(255, 220, 60))

-- Зелёная дорожка от точки появления к двери Мира 1
newPart({
	Name = "Path",
	Size = Vector3.new(DOOR_X - (LOBBY_X1 + 15) - 2, 0.1, 8),
	CFrame = CFrame.new(((LOBBY_X1 + 15) + DOOR_X) / 2 - 1, 0.08, 0),
	Color = COLORS.checkpoint,
	Material = Enum.Material.SmoothPlastic,
	CanCollide = false,
}, lobby)

-- Витрина кресел вдоль левой стены
local SHOWROOM_Z = LOBBY_Z1 + 12
local TIER_COLORS = {
	Color3.fromRGB(150, 200, 255),
	Color3.fromRGB(160, 100, 55),
	Color3.fromRGB(230, 40, 60),
	Color3.fromRGB(0, 200, 240),
	Color3.fromRGB(255, 200, 50),
	Color3.fromRGB(190, 90, 255),
}
newPart({
	Name = "ShowroomCarpet",
	Size = Vector3.new(16 * #CHAIRS + 8, 0.1, 16),
	CFrame = CFrame.new(lobbyCX, 0.06, SHOWROOM_Z),
	Color = Color3.fromRGB(130, 80, 220),
	Material = Enum.Material.Fabric,
	CanCollide = false,
}, lobby)
local shopSign = newPart({
	Name = "ShopSign",
	Size = Vector3.new(60, 6, 1),
	CFrame = CFrame.new(lobbyCX, 13, LOBBY_Z1 + 2),
	Color = Color3.fromRGB(130, 80, 220),
	Material = Enum.Material.SmoothPlastic,
}, lobby)
sign(shopSign, Enum.NormalId.Back, "МАГАЗИН КРЕСЕЛ", COLORS.gold)

for i, def in ipairs(CHAIRS) do
	local x = lobbyCX + (i - (#CHAIRS + 1) / 2) * 16
	local tierColor = TIER_COLORS[i] or COLORS.dark
	local pedestal = newPart({
		Name = "Pedestal",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 7, 7),
		CFrame = CFrame.new(x, 0.5, SHOWROOM_Z) * VERTICAL,
		Color = tierColor,
		Material = Enum.Material.SmoothPlastic,
	}, lobby)
	newPart({
		Name = "PedestalRing",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 7.6, 7.6),
		CFrame = CFrame.new(x, 0.9, SHOWROOM_Z) * VERTICAL,
		Color = tierColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
	}, lobby)
	-- кресло смотрит в центр лобби
	local origin = CFrame.new(x, 1, SHOWROOM_Z) * CFrame.Angles(0, math.pi, 0)
	local chair = buildChairModel(def, origin, 1.8, nil)
	chair.Name = "Display_" .. def.Id
	chair.Parent = lobby

	local priceText = def.Pass and "Эксклюзив" or def.Price == 0 and "Бесплатно" or (fmt(def.Price) .. " монет")
	label(pedestal, string.format("%s\n%s\nСкорость %d · Прыжок %d", def.Name, priceText, def.Speed, def.Jump),
		(def.Price == 0 and not def.Pass) and WHITE or COLORS.gold, 9, 9, 3.5)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Открыть магазин"
	prompt.ObjectText = def.Name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = pedestal
	prompt.Triggered:Connect(function(plr)
		openShopRemote:FireClient(plr)
	end)
end

-- Доска рекордов в левом переднем углу
local board = newPart({
	Name = "RecordsBoard",
	Size = Vector3.new(1, 15, 28),
	CFrame = CFrame.new(LOBBY_X2 - 3, 9.5, LOBBY_Z1 + 30),
	Color = Color3.fromRGB(30, 40, 90),
	Material = Enum.Material.SmoothPlastic,
}, lobby)
newPart({
	Name = "BoardFrame",
	Size = Vector3.new(0.8, 16, 29),
	CFrame = CFrame.new(LOBBY_X2 - 2.7, 9.5, LOBBY_Z1 + 30),
	Color = COLORS.gold,
	Material = Enum.Material.Neon,
}, lobby)
do
	local gui = surfaceGui(board, Enum.NormalId.Left, 450) -- смотрит на игроков в лобби
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.17)
	title.BackgroundTransparency = 1
	title.TextScaled = true
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = COLORS.gold
	title.Text = "ЛУЧШЕЕ ВРЕМЯ · МИР 1"
	title.Parent = gui
	boardText = Instance.new("TextLabel")
	boardText.Size = UDim2.fromScale(0.9, 0.78)
	boardText.Position = UDim2.fromScale(0.05, 0.2)
	boardText.BackgroundTransparency = 1
	boardText.TextScaled = true
	boardText.Font = Enum.Font.GothamBold
	boardText.TextColor3 = WHITE
	boardText.TextXAlignment = Enum.TextXAlignment.Left
	boardText.TextYAlignment = Enum.TextYAlignment.Top
	boardText.Text = "Загрузка..."
	boardText.Parent = gui
end

----------------------------------------------------------------
-- Офисная обстановка
----------------------------------------------------------------
local office = Instance.new("Model")
office.Name = "OfficeDecor"
office.Parent = lobby
local WOOD = Color3.fromRGB(175, 125, 75)
local GREY = Color3.fromRGB(170, 175, 185)

local function plant(pos)
	newPart({ Name = "Pot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3, 3, 3),
		CFrame = CFrame.new(pos + Vector3.new(0, 1.5, 0)) * VERTICAL, Color = Color3.fromRGB(255, 120, 60) }, office)
	newPart({ Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.new(5, 5, 5),
		CFrame = CFrame.new(pos + Vector3.new(0, 5, 0)), Color = COLORS.plant, Material = Enum.Material.Grass }, office)
end

-- стол с монитором, клавиатурой, кружкой и креслом; rot поворачивает весь набор
local function desk(pos, rot)
	local c = CFrame.new(pos) * CFrame.Angles(0, rot, 0)
	newPart({ Name = "DeskTop", Size = Vector3.new(7, 0.4, 3.5), CFrame = c * CFrame.new(0, 3.3, 0), Color = WOOD,
		Material = Enum.Material.Wood }, office)
	for _, sx in ipairs({ -3.2, 3.2 }) do
		newPart({ Name = "DeskSide", Size = Vector3.new(0.4, 3.1, 3.3), CFrame = c * CFrame.new(sx, 1.55, 0), Color = GREY }, office)
	end
	newPart({ Name = "MonitorStand", Size = Vector3.new(0.3, 0.8, 0.3), CFrame = c * CFrame.new(0, 3.9, -1), Color = COLORS.dark }, office)
	newPart({ Name = "Monitor", Size = Vector3.new(3, 1.8, 0.25), CFrame = c * CFrame.new(0, 5.1, -1), Color = COLORS.dark }, office)
	newPart({ Name = "Screen", Size = Vector3.new(2.7, 1.5, 0.1), CFrame = c * CFrame.new(0, 5.1, -0.85),
		Color = Color3.fromRGB(120, 220, 255), Material = Enum.Material.Neon }, office)
	newPart({ Name = "Keyboard", Size = Vector3.new(2.2, 0.12, 0.7), CFrame = c * CFrame.new(0, 3.56, 0.4), Color = COLORS.dark }, office)
	newPart({ Name = "Mug", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 0.5, 0.5),
		CFrame = c * CFrame.new(2.2, 3.8, 0.3) * VERTICAL, Color = Color3.fromRGB(230, 60, 60) }, office)
	-- кресло у стола
	local chairDef = CHAIRS[1]
	local chair = buildChairModel(chairDef, c * CFrame.new(0, 0, 2.6), 1.8, nil)
	chair.Name = "DeskChair"
	chair.Parent = office
end

-- кулер с водой
local function cooler(pos)
	newPart({ Name = "CoolerBody", Size = Vector3.new(1.8, 3.4, 1.8), CFrame = CFrame.new(pos + Vector3.new(0, 1.7, 0)), Color = WHITE }, office)
	newPart({ Name = "Bottle", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.2, 1.6, 1.6),
		CFrame = CFrame.new(pos + Vector3.new(0, 4.5, 0)) * VERTICAL, Color = Color3.fromRGB(90, 170, 255),
		Material = Enum.Material.Glass, Transparency = 0.3 }, office)
	newPart({ Name = "Tap", Size = Vector3.new(0.3, 0.3, 0.3), CFrame = CFrame.new(pos + Vector3.new(0.95, 2.6, 0)),
		Color = Color3.fromRGB(60, 120, 255) }, office)
end

-- принтер на тумбе
local function printer(pos)
	newPart({ Name = "Cabinet", Size = Vector3.new(3, 2.6, 2.4), CFrame = CFrame.new(pos + Vector3.new(0, 1.3, 0)), Color = GREY }, office)
	newPart({ Name = "Printer", Size = Vector3.new(2.6, 1.2, 2), CFrame = CFrame.new(pos + Vector3.new(0, 3.2, 0)),
		Color = Color3.fromRGB(235, 235, 240) }, office)
	newPart({ Name = "Paper", Size = Vector3.new(1.6, 0.05, 1.1), CFrame = CFrame.new(pos + Vector3.new(0, 3.83, 0)), Color = WHITE }, office)
	newPart({ Name = "Button", Size = Vector3.new(0.25, 0.1, 0.25), CFrame = CFrame.new(pos + Vector3.new(1, 3.83, 0.6)),
		Color = Color3.fromRGB(80, 220, 90), Material = Enum.Material.Neon }, office)
end

-- шкаф для документов
local function cabinet(pos)
	newPart({ Name = "FileCabinet", Size = Vector3.new(2.4, 5, 2.4), CFrame = CFrame.new(pos + Vector3.new(0, 2.5, 0)), Color = GREY,
		Material = Enum.Material.Metal }, office)
	for k = 0, 2 do
		newPart({ Name = "Handle", Size = Vector3.new(0.2, 0.15, 0.8), CFrame = CFrame.new(pos + Vector3.new(1.25, 1 + k * 1.5, 0)),
			Color = COLORS.dark }, office)
	end
end

-- кофемашина на стойке
local function coffeeStation(pos)
	newPart({ Name = "Counter", Size = Vector3.new(3, 3.2, 5), CFrame = CFrame.new(pos + Vector3.new(0, 1.6, 0)), Color = WOOD,
		Material = Enum.Material.Wood }, office)
	newPart({ Name = "CoffeeMachine", Size = Vector3.new(1.6, 2, 1.6), CFrame = CFrame.new(pos + Vector3.new(0, 4.2, -1)),
		Color = Color3.fromRGB(60, 60, 70), Material = Enum.Material.Metal }, office)
	newPart({ Name = "CoffeeLight", Size = Vector3.new(0.1, 0.3, 0.6), CFrame = CFrame.new(pos + Vector3.new(0.85, 4.6, -1)),
		Color = Color3.fromRGB(255, 140, 40), Material = Enum.Material.Neon }, office)
	for k = 0, 2 do
		newPart({ Name = "Cup", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 0.5, 0.5),
			CFrame = CFrame.new(pos + Vector3.new(0, 3.5, 0.6 + k * 0.7)) * VERTICAL, Color = PASTEL[k + 1] }, office)
	end
end

-- доска с заданием дня
local function whiteboard(pos)
	newPart({ Name = "BoardLegs", Size = Vector3.new(10, 0.3, 0.3), CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)), Color = GREY }, office)
	for _, sx in ipairs({ -4.5, 4.5 }) do
		newPart({ Name = "BoardPost", Size = Vector3.new(0.3, 7, 0.3), CFrame = CFrame.new(pos + Vector3.new(sx, 3.5, 0)), Color = GREY }, office)
	end
	local wb = newPart({ Name = "Whiteboard", Size = Vector3.new(9, 4.5, 0.2), CFrame = CFrame.new(pos + Vector3.new(0, 4.5, 0)),
		Color = WHITE }, office)
	local gui = surfaceGui(wb, Enum.NormalId.Front, 220) -- смотрит в центр лобби (-Z)
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(0.9, 0.9)
	t.Position = UDim2.fromScale(0.05, 0.05)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.fromRGB(40, 80, 200)
	t.Text = "ЗАДАЧА НА СЕГОДНЯ:\nдоехать до финиша\nна кресле!"
	t.Parent = gui
end

-- расстановка у правой и задней стены
-- столы вдоль правой стены: мониторы светят в лобби, кресла стоят перед ними
desk(Vector3.new(-200, 0, 91), math.pi)
desk(Vector3.new(-186, 0, 91), math.pi)
desk(Vector3.new(-172, 0, 91), math.pi)
whiteboard(Vector3.new(-150, 0, 97))
cooler(Vector3.new(-226, 0, 35))
coffeeStation(Vector3.new(-226, 0, -25))
printer(Vector3.new(-226, 0, 55))
cabinet(Vector3.new(-226, 0, 68))
cabinet(Vector3.new(-226, 0, 71))
plant(Vector3.new(LOBBY_X1 + 5, 0, LOBBY_Z1 + 5))
plant(Vector3.new(LOBBY_X1 + 5, 0, LOBBY_Z2 - 5))
plant(Vector3.new(-130, 0, 95))
plant(Vector3.new(-105, 0, -55))

----------------------------------------------------------------
-- МИР 1: ОФИС
----------------------------------------------------------------
-- «курсор»: где начинается следующий кусок трассы и на какой высоте пол
local cx, cy = 0, 0
local buildingStage = 1

-- У каждого этапа свой цвет пола и краёв, цвета идут по кругу
local STAGE_THEMES = {
	{ floor = Color3.fromRGB(120, 195, 255), trim = Color3.fromRGB(40, 115, 230) },  -- голубой
	{ floor = Color3.fromRGB(130, 230, 170), trim = Color3.fromRGB(30, 160, 95) },   -- мятный
	{ floor = Color3.fromRGB(195, 170, 255), trim = Color3.fromRGB(120, 75, 220) },  -- лавандовый
	{ floor = Color3.fromRGB(255, 195, 145), trim = Color3.fromRGB(240, 115, 45) },  -- персиковый
	{ floor = Color3.fromRGB(255, 232, 125), trim = Color3.fromRGB(225, 160, 15) },  -- лимонный
	{ floor = Color3.fromRGB(255, 175, 210), trim = Color3.fromRGB(230, 75, 140) },  -- розовый
}
local function stageTheme()
	return STAGE_THEMES[(buildingStage - 1) % #STAGE_THEMES + 1]
end

local function slab(len, opts)
	opts = opts or {}
	local width = opts.width or W
	local theme = stageTheme()
	local p = newPart({
		Name = opts.name or "Floor",
		Size = Vector3.new(len, 2, width),
		CFrame = CFrame.new(cx + len / 2, cy - 1, 0),
		Color = opts.color or theme.floor,
		Material = opts.material or Enum.Material.SmoothPlastic,
	})
	if not opts.name then
		-- обычный пол: светлая клетка (по ней видно скорость), яркие полосы по краям и бортик снизу
		local rows = math.max(1, math.floor(len / 8 + 0.5))
		local cols = math.max(1, math.floor(width / 8 + 0.5))
		for r = 1, rows do
			for c = 1, cols do
				if (r + c) % 2 == 0 then
					newPart({
						Name = "FloorTile",
						Size = Vector3.new(len / rows, 0.04, width / cols),
						CFrame = CFrame.new(cx + (r - 0.5) * len / rows, cy, (c - 0.5) * width / cols - width / 2),
						Color = theme.floor:Lerp(Color3.new(1, 1, 1), 0.38),
						Material = Enum.Material.SmoothPlastic,
						CanCollide = false,
						CastShadow = false,
					}, decor)
				end
			end
		end
		for _, sz in ipairs({ -1, 1 }) do
			newPart({
				Name = "EdgeLine",
				Size = Vector3.new(len, 0.1, 0.8),
				CFrame = CFrame.new(cx + len / 2, cy + 0.05, sz * (width / 2 - 0.4)),
				Color = theme.trim,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
			}, decor)
		end
		newPart({
			Name = "Underside",
			Size = Vector3.new(len, 0.8, width + 0.8),
			CFrame = CFrame.new(cx + len / 2, cy - 2.4, 0),
			Color = theme.trim,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
		}, decor)
	end
	cx += len
	return p
end

-- Ножки под столом, чтобы он был похож на стол
local function deskLegs(desk)
	local pos, size = desk.Position, desk.Size
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			newPart({
				Name = "DeskLeg",
				Size = Vector3.new(0.8, 5, 0.8),
				CFrame = CFrame.new(pos.X + sx * (size.X / 2 - 1), pos.Y - size.Y / 2 - 2.5, sz * (size.Z / 2 - 1.5)),
				Color = COLORS.metal,
				Material = Enum.Material.Metal,
				CanCollide = false,
			}, decor)
		end
	end
end

-- Прямой кусок
local function straight(len)
	slab(len)
end

-- Столы с промежутками: надо перепрыгивать
local function gaps(count, gap, deskLen)
	for _ = 1, count do
		cx += gap
		deskLegs(slab(deskLen, { name = "Desk", color = COLORS.desk, material = Enum.Material.Wood }))
	end
	cx += gap
end

-- Лестница из столов вверх
local function stairs(count, gap, rise, deskLen)
	for _ = 1, count do
		cx += gap
		cy += rise
		deskLegs(slab(deskLen, { name = "Desk", color = COLORS.desk, material = Enum.Material.Wood }))
	end
end

-- Три узкие доски над пропастью: выбирай любую
local function planks(len, width)
	for lane = -1, 1 do
		newPart({
			Name = "Plank",
			Size = Vector3.new(len, 2, width),
			CFrame = CFrame.new(cx + len / 2, cy - 1, lane * W / 3),
			Color = COLORS.desk,
			Material = Enum.Material.WoodPlanks,
		})
	end
	cx += len
end

-- Лужи кофе: ряды круглых луж в шахматном порядке, их можно объехать;
-- каждая третья разлита на всю ширину, её надо перепрыгнуть
local function puddles(len, count)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	local spacing = 13
	for i = 1, count do
		local px = startX + step * i
		if i % 3 == 0 then
			hazard({
				Name = "Coffee",
				Size = Vector3.new(4.5, 0.6, W),
				CFrame = CFrame.new(px, cy + 0.3, 0),
				Color = COLORS.coffee,
				Material = Enum.Material.SmoothPlastic,
				Transparency = 0.1,
			})
		else
			local n = (i % 3 == 1) and 4 or 3
			for k = 1, n do
				hazard({
					Name = "Coffee",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(0.6, 9, 9),
					CFrame = CFrame.new(px, cy + 0.3, (k - (n + 1) / 2) * spacing) * VERTICAL,
					Color = COLORS.coffee,
					Material = Enum.Material.SmoothPlastic,
					Transparency = 0.1,
				})
			end
		end
	end
end

-- Две вертушки рядом, крутятся навстречу друг другу, как шестерёнки (speed в градусах в секунду).
-- Палку надо перепрыгнуть; cross = true добавляет вторую палку крестом
local function spinner(len, speed, phase, cross)
	local startX = cx
	slab(len)
	for _, side in ipairs({ -1, 1 }) do
		local center = Vector3.new(startX + len / 2, cy, side * W / 4)
		newPart({
			Name = "SpinnerPost",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(3, 2, 2),
			CFrame = CFrame.new(center + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = COLORS.metal,
			Material = Enum.Material.Metal,
		}, decor)
		for bar = 1, cross and 2 or 1 do
			local part = hazard({
				Name = "Spinner",
				Size = Vector3.new(0.9, 0.9, W / 2),
				CFrame = CFrame.new(center + Vector3.new(0, 1.1, 0)),
				Color = COLORS.danger,
				Material = Enum.Material.Neon,
			})
			part:SetAttribute("Kind", "Spinner")
			part:SetAttribute("Speed", side * speed)
			part:SetAttribute("Phase", side * (phase or 0) + (bar - 1) * 90)
		end
	end
end

-- Ящики, которые ездят поперёк трассы: по три в ряд, между ними всегда есть проезд (period в секундах)
local function sliders(len, count, period)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	for i = 1, count do
		for lane = -1, 1 do
			local box = hazard({
				Name = "Slider",
				Size = Vector3.new(4, 4, 5),
				CFrame = CFrame.new(startX + step * i, cy + 2, lane * W / 3),
				Color = COLORS.danger,
				Material = Enum.Material.SmoothPlastic,
			})
			box:SetAttribute("Kind", "Slider")
			box:SetAttribute("Amplitude", W / 6 - 2.5)
			box:SetAttribute("Period", period)
			box:SetAttribute("Phase", (i * 0.37) % 1)
		end
	end
end

-- Лазерные ворота: в каждом ряду три прохода, они открываются по очереди
local function lasers(len, count, period)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	for i = 1, count do
		local px = startX + step * i
		for lane = -1, 1 do
			local beam = hazard({
				Name = "Laser",
				Size = Vector3.new(0.4, 12, W / 3 - 1.2),
				CFrame = CFrame.new(px, cy + 6, lane * W / 3),
				Color = COLORS.danger,
				Material = Enum.Material.Neon,
				Transparency = 0.25,
			})
			beam:SetAttribute("Kind", "Laser")
			beam:SetAttribute("Period", period)
			beam:SetAttribute("Phase", (i - 1) * 0.5 / count + (lane + 1) / 3)
			beam:SetAttribute("OnFraction", 0.58)
		end
		for post = 0, 3 do
			newPart({
				Name = "Emitter",
				Size = Vector3.new(1.2, 13, 1.2),
				CFrame = CFrame.new(px, cy + 6.5, (post / 3 - 0.5) * W),
				Color = COLORS.metal,
				Material = Enum.Material.Metal,
			}, decor)
		end
	end
end

-- Мигающие плитки: появляются и исчезают волной, надо ехать вместе с волной.
-- period — полный цикл одной плитки, onTime — сколько секунд плитка стоит.
-- Волна идёт примерно со скоростью самого дешёвого кресла: кто едет вместе с ней,
-- успевает на все плитки, а запас по времени — onTime минус полсекунды
local BLINK_WAVE_DELAY = 0.6 -- через сколько секунд включается следующая плитка
local function blinkers(count, period, onTime)
	local gap, tileLen = 3, 8
	for k = 1, count do
		cx += gap
		local tile = newPart({
			Name = "Blinker",
			Size = Vector3.new(tileLen, 1.2, 28),
			CFrame = CFrame.new(cx + tileLen / 2, cy - 0.6, 0),
			Color = Color3.fromRGB(80, 200, 255),
			Material = Enum.Material.SmoothPlastic,
		}, movers)
		tile:SetAttribute("Kind", "Blinker")
		tile:SetAttribute("Period", period)
		tile:SetAttribute("Phase", -(k - 1) * BLINK_WAVE_DELAY / period)
		tile:SetAttribute("OnFraction", onTime / period)
		cx += tileLen
	end
	cx += gap
end

-- Прессы: в каждом ряду три плиты, падают по очереди. Проезжать надо под той, что вверху
local function crushers(len, count, period)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	for k = 1, count do
		local px = startX + step * k
		-- жёлто-чёрная разметка на полу, где плиты падают
		for n = -4, 4 do
			newPart({
				Name = "Warning",
				Size = Vector3.new(5, 0.05, W / 9),
				CFrame = CFrame.new(px, cy + 0.04, n * W / 9),
				Color = (n % 2 == 0) and Color3.fromRGB(255, 210, 0) or COLORS.dark,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
			}, decor)
		end
		for _, sz in ipairs({ -1, 1 }) do
			newPart({
				Name = "PressPost",
				Size = Vector3.new(1.8, 16, 1.8),
				CFrame = CFrame.new(px, cy + 8, sz * (W / 2 + 1)),
				Color = COLORS.metal,
				Material = Enum.Material.Metal,
			}, decor)
		end
		newPart({
			Name = "PressBeam",
			Size = Vector3.new(2.4, 1.8, W + 4),
			CFrame = CFrame.new(px, cy + 16.5, 0),
			Color = COLORS.metal,
			Material = Enum.Material.Metal,
		}, decor)
		for lane = -1, 1 do
			local head = hazard({
				Name = "Crusher",
				Size = Vector3.new(5, 3, W / 3 - 0.8),
				CFrame = CFrame.new(px, cy + 11.5, lane * W / 3), -- верхнее положение
				Color = COLORS.danger,
				Material = Enum.Material.SmoothPlastic,
			})
			head:SetAttribute("Kind", "Crusher")
			head:SetAttribute("Amplitude", 10)
			head:SetAttribute("Period", period)
			head:SetAttribute("Phase", (k - 1) * 0.4 + (lane + 1) * 0.33)
		end
	end
end

-- Качающиеся шары на тросах: по два больших шара в ряд
local function pendulums(len, count, period)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	local ropeLen = 13
	for k = 1, count do
		local px = startX + step * k
		for _, sz in ipairs({ -1, 0, 1 }) do
			newPart({
				Name = "SwingPost",
				Size = Vector3.new(1.2, 17, 1.2),
				CFrame = CFrame.new(px, cy + 8.5, sz * (W / 2 + 2)),
				Color = COLORS.metal,
				Material = Enum.Material.Metal,
			}, decor)
		end
		newPart({
			Name = "SwingBeam",
			Size = Vector3.new(1.2, 1.2, W + 5.2),
			CFrame = CFrame.new(px, cy + 16.6, 0),
			Color = COLORS.metal,
			Material = Enum.Material.Metal,
		}, decor)
		for side = -1, 1, 2 do
			local pivot = Vector3.new(px, cy + 16, side * W / 4)
			local rope = newPart({
				Name = "Rope",
				Size = Vector3.new(0.4, ropeLen, 0.4),
				CFrame = CFrame.new(pivot - Vector3.new(0, ropeLen / 2, 0)),
				Color = COLORS.dark,
				CanCollide = false,
			}, movers)
			local ball = hazard({
				Name = "Pendulum",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(6, 6, 6),
				CFrame = CFrame.new(pivot - Vector3.new(0, ropeLen, 0)),
				Color = COLORS.danger,
				Material = Enum.Material.SmoothPlastic,
			})
			for _, part in ipairs({ rope, ball }) do
				part:SetAttribute("Kind", "Pendulum")
				part:SetAttribute("Pivot", pivot)
				part:SetAttribute("Dist", part == rope and ropeLen / 2 or ropeLen)
				part:SetAttribute("Amplitude", 38) -- градусов в каждую сторону
				part:SetAttribute("Period", period)
				-- шары рядом качаются навстречу друг другу
				part:SetAttribute("Phase", (k - 1) * 0.5 / count + (side == 1 and 0.5 or 0))
			end
		end
	end
end

-- Конвейеры: полосы сносят то влево, то вправо, а посреди каждой стоят шредеры
local function conveyor(sections, speed)
	local sectionLen = 16
	for n = 1, sections do
		local dir = (n % 2 == 1) and 1 or -1
		local startX = cx
		local belt = slab(sectionLen, { name = "Conveyor", color = Color3.fromRGB(70, 70, 85), material = Enum.Material.DiamondPlate })
		belt.Parent = movers
		local push = Vector3.new(0, 0, dir * speed)
		belt.AssemblyLinearVelocity = push
		belt:SetAttribute("Kind", "Conveyor")
		belt:SetAttribute("Push", push)
		-- жёлтые стрелки показывают, куда сносит
		for ax = startX + 3, cx - 3, 10 do
			for az = -18, 18, 9 do
				for _, side in ipairs({ -1, 1 }) do
					newPart({
						Name = "Arrow",
						Size = Vector3.new(2.6, 0.06, 0.45),
						CFrame = CFrame.new(ax + side * 0.85, cy + 0.04, az + dir * 0.5)
							* CFrame.Angles(0, math.rad(45) * side * dir, 0),
						Color = Color3.fromRGB(255, 210, 0),
						Material = Enum.Material.Neon,
						CanCollide = false,
					}, decor)
				end
			end
		end
		-- шредеры в шахматном порядке, между ними широкие проезды
		local count = (n % 2 == 1) and 3 or 4
		for k = 1, count do
			local z = (k - (count + 1) / 2) * 13
			hazard({
				Name = "Shredder",
				Size = Vector3.new(3, 3.5, 4.5),
				CFrame = CFrame.new(startX + sectionLen / 2, cy + 1.75, z),
				Color = COLORS.danger,
				Material = Enum.Material.SmoothPlastic,
			})
			newPart({
				Name = "ShredderSlot",
				Size = Vector3.new(0.6, 0.1, 3.6),
				CFrame = CFrame.new(startX + sectionLen / 2, cy + 3.55, z),
				Color = COLORS.dark,
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
			}, decor)
		end
	end
end

-- Стопки бумаги: целое поле столбиков разной высоты, маршрут выбираешь сам
local function stones(rows, gap, size)
	local rises = { 0, 1, 2, 1, 0, 2 }
	for r = 1, rows do
		cx += gap
		local count = (r % 2 == 1) and 3 or 2
		for k = 1, count do
			local z = (k - (count + 1) / 2) * W / 3
			local rise = rises[(r + k * 2 - 1) % #rises + 1]
			newPart({
				Name = "PaperStack",
				Size = Vector3.new(size, 2 + rise, size),
				CFrame = CFrame.new(cx + size / 2, cy - 1 + rise / 2, z),
				Color = Color3.fromRGB(250, 250, 245),
				Material = Enum.Material.SmoothPlastic,
			})
			newPart({
				Name = "Folder",
				Size = Vector3.new(size - 0.6, 0.2, size - 0.6),
				CFrame = CFrame.new(cx + size / 2, cy + rise + 0.1, z),
				Color = PASTEL[(r + k - 1) % #PASTEL + 1],
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
			}, decor)
		end
		cx += size
	end
	cx += gap
end

-- Узкие доски змейкой: вдоль, поперёк, вдоль в другую сторону
local function zigzag(count, segLen, width, offset)
	for k = 1, count do
		local z = (k % 2 == 1) and offset or -offset
		newPart({
			Name = "Plank",
			Size = Vector3.new(segLen, 2, width),
			CFrame = CFrame.new(cx + segLen / 2, cy - 1, z),
			Color = COLORS.desk,
			Material = Enum.Material.WoodPlanks,
		})
		cx += segLen
		if k < count then
			newPart({
				Name = "Plank",
				Size = Vector3.new(width, 2, 2 * offset + width),
				CFrame = CFrame.new(cx + width / 2, cy - 1, 0),
				Color = COLORS.desk,
				Material = Enum.Material.WoodPlanks,
			})
			cx += width
		end
	end
end

-- Круглые ворота над трассой (старт и финиш): колонны с кольцами, арка и надпись
local function gate(x, baseY, color, text, textColor)
	local model = Instance.new("Model")
	model.Name = "Gate"
	local radius = math.min(W / 2 + 1.5, 17) -- выше ворота не поместились бы на экран
	for _, sz in ipairs({ -1, 1 }) do
		newPart({ Name = "GateColumn", Shape = Enum.PartType.Cylinder, Size = Vector3.new(ARCH_Y, 2.6, 2.6),
			CFrame = CFrame.new(x, baseY + ARCH_Y / 2, sz * radius) * VERTICAL, Color = color }, model)
		for _, ry in ipairs({ 3, 7.5 }) do
			newPart({ Name = "GateRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 3, 3),
				CFrame = CFrame.new(x, baseY + ry, sz * radius) * VERTICAL, Color = Color3.new(1, 1, 1),
				Material = Enum.Material.Neon }, model)
		end
	end
	arch(model, x, 0, radius, 2.4, 2.6, color, Enum.Material.SmoothPlastic, baseY)
	arch(model, x, 0, radius - 1.3, 0.4, 2.8, Color3.new(1, 1, 1), Enum.Material.Neon, baseY)
	local board = newPart({
		Name = "GateText",
		Size = Vector3.new(0.5, 4.5, 2 * radius - 8),
		CFrame = CFrame.new(x - 1.6, baseY + ARCH_Y + 4.5, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	}, model)
	sign(board, Enum.NormalId.Left, text, textColor)
	model.Parent = decor
	return model, radius
end

-- Площадка чекпоинта (или финиша) с невидимым датчиком
local function checkpointPad(i, isFinish)
	local len = CONFIG.PadLength -- внутри площадки круг-мишень
	local pad = slab(len, {
		name = "Checkpoint" .. i,
		color = isFinish and COLORS.finish or COLORS.checkpoint,
		material = Enum.Material.SmoothPlastic,
	})
	pad.Parent = checkpointsFolder
	pad:SetAttribute("Stage", i)

	-- светящийся круг на площадке
	local px = pad.Position.X
	local ringSize = math.min(len, W) - 1
	newPart({ Name = "PadRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, ringSize, ringSize),
		CFrame = CFrame.new(px, cy + 0.04, 0) * VERTICAL,
		Color = isFinish and Color3.fromRGB(255, 240, 140) or Color3.fromRGB(200, 255, 210),
		Material = Enum.Material.Neon, CanCollide = false }, decor)
	newPart({ Name = "PadDisc", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, ringSize - 1.6, ringSize - 1.6),
		CFrame = CFrame.new(px, cy + 0.07, 0) * VERTICAL,
		Color = isFinish and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(125, 230, 145),
		Material = Enum.Material.SmoothPlastic, CanCollide = false }, decor)

	if isFinish then
		-- круглая шахматная клетка, как на гонках
		local inner = (ringSize - 1.6) / 2
		for gx = -inner + 1, inner - 1, 2 do
			for gz = -inner + 1, inner - 1, 2 do
				if math.sqrt(gx * gx + gz * gz) + 1.45 <= inner then
					local cell = math.floor((gx + inner) / 2) + math.floor((gz + inner) / 2)
					newPart({
						Name = "FinishTile",
						Size = Vector3.new(2, 0.06, 2),
						CFrame = CFrame.new(px + gx, cy + 0.1, gz),
						Color = (cell % 2 == 0) and Color3.new(1, 1, 1) or COLORS.dark,
						Material = Enum.Material.SmoothPlastic,
						CanCollide = false,
					}, decor)
				end
			end
		end
		-- круглые ворота «ФИНИШ» с конфетти
		local finishGate, radius = gate(px, cy, Color3.fromRGB(240, 70, 110), "ФИНИШ", Color3.fromRGB(255, 235, 120))
		local confettiSource = newPart({
			Name = "ConfettiSource",
			Size = Vector3.new(1, 1, 2 * radius),
			CFrame = CFrame.new(px, cy + ARCH_Y + radius, 0),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
		}, finishGate)
		local confetti = Instance.new("ParticleEmitter")
		confetti.Rate = 25
		confetti.Lifetime = NumberRange.new(2, 3)
		confetti.Speed = NumberRange.new(8, 14)
		confetti.SpreadAngle = Vector2.new(70, 70)
		confetti.Acceleration = Vector3.new(0, -12, 0)
		confetti.Size = NumberSequence.new(0.5)
		confetti.Color = ColorSequence.new(Color3.fromRGB(255, 90, 160), Color3.fromRGB(90, 200, 255))
		confetti.Parent = confettiSource
	end

	local trigger = newPart({
		Name = "Trigger",
		Size = Vector3.new(2, 24, W + 10),
		CFrame = CFrame.new(px - len / 2 + 1.5, cy + 10, 0),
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

	-- флажки в дальних углах площадки, за кругом
	local poleX = px + len / 2 - 1.2
	for _, side in ipairs({ -1, 1 }) do
		local poleZ = side * (W / 2 - 1.2)
		newPart({
			Name = "FlagPole",
			Size = Vector3.new(0.5, 11, 0.5),
			CFrame = CFrame.new(poleX, cy + 5.5, poleZ),
			Color = Color3.new(1, 1, 1),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
		}, decor)
		local flag = newPart({
			Name = "Flag",
			Size = Vector3.new(0.1, 4.5, 6.75),
			CFrame = CFrame.new(poleX, cy + 8.6, poleZ - side * 3.4),
			Color = isFinish and COLORS.finish or COLORS.checkpoint,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
		}, decor)
		-- номер напечатан прямо на флажке с обеих сторон: ничего не висит в воздухе посреди экрана
		for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
			sign(flag, face, isFinish and "ФИНИШ" or tostring(i), Color3.new(1, 1, 1))
		end
	end
	return pad
end

-- Старт Мира 1
startPad = newPart({
	Name = "StartPad",
	Size = Vector3.new(40, 2, W + 12),
	CFrame = CFrame.new(-20, -1, 0),
	Color = COLORS.lobby,
	Material = Enum.Material.SmoothPlastic,
})

-- круглые ворота «СТАРТ»
gate(0, 0, COLORS.checkpoint, "МИР 1 · ОФИС · СТАРТ", Color3.new(1, 1, 1))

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
-- gaps(сколько столов, промежуток, длина стола), stairs(сколько, промежуток, подъём, длина),
-- spinner(длина, скорость, сдвиг, крест?), sliders(длина, рядов, период), lasers(длина, рядов, период),
-- puddles(длина, рядов), planks(длина, ширина доски), straight(длина),
-- blinkers(сколько плиток, период, сколько секунд плитка стоит), crushers(длина, рядов, период), pendulums(длина, рядов, период),
-- conveyor(сколько полос, скорость), stones(рядов, промежуток, размер), zigzag(сколько, длина, ширина, сдвиг)
local STAGES = {
	function() straight(20); gaps(3, 6, 12) end,                           -- 1  разминка
	function() puddles(70, 6) end,                                         -- 2  лужи кофе
	function() stones(6, 4, 8) end,                                        -- 3  поле из стопок бумаги
	function() spinner(32, 110, 0) end,                                    -- 4  две вертушки
	function() blinkers(5, 3.4, 2.1) end,                                  -- 5  мигающие плитки
	function() stairs(4, 5, 3.5, 10) end,                                  -- 6  лестница из столов
	function() sliders(60, 4, 2.4) end,                                    -- 7  ящики
	function() conveyor(3, 11) end,                                        -- 8  конвейеры и шредеры
	function() crushers(48, 3, 2.8) end,                                   -- 9  прессы
	function() pendulums(48, 3, 3.0) end,                                  -- 10 качающиеся шары
	function() planks(18, 6); lasers(52, 3, 2.4) end,                      -- 11 доски и лазеры
	function() zigzag(4, 16, 9, 12) end,                                   -- 12 доски змейкой
	function() spinner(34, 130, 0, true) end,                              -- 13 вертушки-кресты
	function() blinkers(7, 3.0, 1.8) end,                                  -- 14 плиток больше
	function() stones(8, 5, 6.5) end,                                      -- 15 стопки меньше и дальше
	function() crushers(56, 4, 2.3) end,                                   -- 16 прессы чаще
	function() zigzag(5, 14, 7, 14) end,                                   -- 17 змейка уже
	function() conveyor(4, 15); sliders(44, 3, 2.0) end,                   -- 18 конвейеры и ящики
	function() pendulums(44, 3, 2.4); blinkers(4, 2.8, 1.7) end,           -- 19 шары и плитки
	function() spinner(34, 150, 0, true); lasers(36, 2, 2.0); crushers(32, 2, 2.0); gaps(2, 8, 8) end, -- 20 финиш
}

----------------------------------------------------------------
-- Украшения вокруг трассы: облака и огромные офисные вещи, которые медленно крутятся
----------------------------------------------------------------
local GIANTS = {}

-- карандаш
GIANTS[1] = function(m, c)
	local body = c * CFrame.Angles(0, 0, math.rad(25))
	newPart({ Name = "PencilBody", Shape = Enum.PartType.Cylinder, Size = Vector3.new(12, 2, 2), CFrame = body,
		Color = Color3.fromRGB(255, 200, 40) }, m)
	newPart({ Name = "PencilBand", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.8, 2.15, 2.15), CFrame = body * CFrame.new(6.4, 0, 0),
		Color = Color3.fromRGB(190, 190, 200), Material = Enum.Material.Metal }, m)
	newPart({ Name = "PencilEraser", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 2, 2), CFrame = body * CFrame.new(7.6, 0, 0),
		Color = Color3.fromRGB(255, 140, 170) }, m)
	newPart({ Name = "PencilWood", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 1.4, 1.4), CFrame = body * CFrame.new(-6.8, 0, 0),
		Color = Color3.fromRGB(235, 195, 145) }, m)
	newPart({ Name = "PencilLead", Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8), CFrame = body * CFrame.new(-7.8, 0, 0),
		Color = COLORS.dark }, m)
end

-- кружка кофе
GIANTS[2] = function(m, c)
	newPart({ Name = "MugBody", Shape = Enum.PartType.Cylinder, Size = Vector3.new(7, 6, 6), CFrame = c * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 255, 255) }, m)
	newPart({ Name = "MugStripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 6.1, 6.1),
		CFrame = c * CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(255, 90, 120) }, m)
	newPart({ Name = "Coffee", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 5.4, 5.4),
		CFrame = c * CFrame.new(0, 3.45, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = COLORS.coffee }, m)
	for _, hy in ipairs({ -1.8, 1.8 }) do
		newPart({ Name = "Handle", Size = Vector3.new(2, 0.8, 0.8), CFrame = c * CFrame.new(3.6, hy, 0), Color = Color3.fromRGB(255, 255, 255) }, m)
	end
	newPart({ Name = "Handle", Size = Vector3.new(0.8, 4.4, 0.8), CFrame = c * CFrame.new(4.6, 0, 0), Color = Color3.fromRGB(255, 255, 255) }, m)
end

-- стикеры с надписями
local NOTE_TEXTS = { "НЕ ПАДАЙ!", "ВПЕРЁД!", "ТЫ СМОЖЕШЬ!", "ПОЧТИ!" }
local noteCount = 0
GIANTS[3] = function(m, c)
	noteCount += 1
	local colors = { Color3.fromRGB(255, 240, 110), Color3.fromRGB(255, 165, 205), Color3.fromRGB(140, 225, 255) }
	for k, col in ipairs(colors) do
		local note = newPart({ Name = "StickyNote", Size = Vector3.new(0.2, 6, 6),
			CFrame = c * CFrame.new((k - 2) * 0.25, 0, 0) * CFrame.Angles(math.rad((k - 2) * 12), 0, 0), Color = col }, m)
		if k == #colors then
			for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
				sign(note, face, NOTE_TEXTS[(noteCount - 1) % #NOTE_TEXTS + 1], Color3.fromRGB(60, 70, 160))
			end
		end
	end
end

-- линейка
GIANTS[4] = function(m, c)
	local body = c * CFrame.Angles(math.rad(20), 0, 0)
	newPart({ Name = "Ruler", Size = Vector3.new(18, 0.5, 3), CFrame = body, Color = Color3.fromRGB(255, 220, 90) }, m)
	for k = 0, 16 do
		newPart({ Name = "Tick", Size = Vector3.new(0.15, 0.1, (k % 4 == 0) and 1.4 or 0.7),
			CFrame = body * CFrame.new(-8 + k, 0.3, -1.5 + ((k % 4 == 0) and 0.7 or 0.35)), Color = COLORS.dark }, m)
	end
end

-- степлер
GIANTS[5] = function(m, c)
	newPart({ Name = "StaplerBase", Size = Vector3.new(9, 1, 3), CFrame = c * CFrame.new(0, -1, 0), Color = COLORS.dark }, m)
	newPart({ Name = "StaplerTop", Size = Vector3.new(8.5, 1.4, 2.6), CFrame = c * CFrame.new(0.3, 0.4, 0) * CFrame.Angles(0, 0, math.rad(-6)),
		Color = Color3.fromRGB(230, 50, 70) }, m)
	newPart({ Name = "StaplerHinge", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.8, 1.4, 1.4),
		CFrame = c * CFrame.new(4.2, -0.2, 0) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(190, 190, 200), Material = Enum.Material.Metal }, m)
end

local function cloud(pos, size)
	local m = Instance.new("Model")
	m.Name = "Cloud"
	for _, b in ipairs({
		{ Vector3.new(0, 0, 0), 1 },
		{ Vector3.new(0.7, -0.15, 0.2), 0.75 },
		{ Vector3.new(-0.7, -0.2, -0.1), 0.7 },
		{ Vector3.new(0.2, 0.25, -0.5), 0.6 },
	}) do
		newPart({
			Name = "Puff",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(size * b[2], size * b[2], size * b[2]),
			CFrame = CFrame.new(pos + b[1] * size),
			Color = Color3.new(1, 1, 1),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
		}, m)
	end
	m.Parent = decor
end

local function stageDecor(i, x0, x1)
	local side = (i % 2 == 0) and 1 or -1
	local giant = Instance.new("Model")
	giant.Name = "Giant"
	local center = CFrame.new((x0 + x1) / 2, cy + 7, side * (W / 2 + 18))
	GIANTS[(i - 1) % #GIANTS + 1](giant, center)
	giant.WorldPivot = center
	giant:ScaleTo(1.7)
	giant:SetAttribute("SpinSpeed", side * 18)
	giant.Parent = decor
	cloud(Vector3.new(x0 + (x1 - x0) * 0.3, cy - 14, -side * (W / 2 + 30)), 18)
	cloud(Vector3.new(x0 + (x1 - x0) * 0.85, cy - 6, side * (W / 2 + 55)), 24)
end

for i, build in ipairs(STAGES) do
	buildingStage = i
	local x0 = cx
	build()
	stageDecor(i, x0, cx)
	checkpointPads[i] = checkpointPad(i, i == #STAGES)
end
TOTAL_STAGES = #STAGES
course:SetAttribute("TotalStages", TOTAL_STAGES)

-- всё появляется разом
lobby.Parent = Workspace
course.Parent = Workspace

task.spawn(function()
	while true do
		refreshBoard()
		task.wait(CONFIG.BoardRefreshSeconds)
	end
end)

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

	if profiles[player] then
		applyChair(player)
		if (location[player] or 0) ~= 0 then
			teleport(player) -- в мире: обратно на чекпоинт; в лобби появится на точке появления
		end
	end

	-- рост персонажа может поменяться после загрузки внешности: пересобираем кресло
	hum:GetPropertyChangedSignal("HipHeight"):Connect(function()
		if player.Character == char and profiles[player] then
			applyChair(player)
		end
	end)
end

-- Какие пропуски (passes) уже куплены: спрашиваем у Roblox, при сбое пробуем ещё
local function loadPasses(player)
	for _, item in ipairs(ROBUX_SHOP) do
		if item.Kind == "pass" and item.Id > 0 then
			for attempt = 1, 3 do
				local ok, owns = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, item.Id)
				end)
				if not player.Parent then return end
				if ok then
					if owns then
						passes[player] = passes[player] or {}
						passes[player][item.Key] = true
					end
					break
				end
				task.wait(attempt * 2)
			end
		end
	end
	if passes[player] then
		refresh(player)
		applyChair(player)
	end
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

	setLocation(player, 0) -- каждый вход начинается в лобби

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

	if data.CourseVersion ~= CONFIG.CourseVersion then
		-- трасса поменялась: старый этап и рекорд к ней не подходят
		data.CourseVersion = CONFIG.CourseVersion
		data.Stage = 0
		data.BestTime = 0
	end
	if type(data.Receipts) ~= "table" then
		data.Receipts = {} -- номера уже выданных покупок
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
	local equipped = type(data.Equipped) == "string" and CHAIR_BY_ID[data.Equipped]
	if not equipped or not (equipped.Pass or data.Owned[data.Equipped]) then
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
	end
	task.spawn(loadPasses, player)
end

-- Возвращает true, если данные точно записались
local function save(player)
	local d = profiles[player]
	if not d or not canSave[player] or not store then return false end
	updateGifts(player, d) -- дописать время, набранное с прошлого сохранения
	local ok, err = pcall(function()
		store:SetAsync("u_" .. player.UserId, d)
	end)
	if not ok then
		warn("Не удалось сохранить " .. player.Name .. ": " .. tostring(err))
	end
	return ok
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
	location[player] = nil
	lastDoorMsg[player] = nil
	giftClock[player] = nil
	passes[player] = nil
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

-- Наступил новый день, пока игрок в игре: снова открыть награду и подарки
task.spawn(function()
	local day = today()
	while true do
		task.wait(5)
		if today() ~= day then
			day = today()
			for _, p in ipairs(Players:GetPlayers()) do
				refresh(p)
			end
		end
	end
end)

----------------------------------------------------------------
-- Кнопки интерфейса: лобби, миры, пропуск, награды, магазин кресел
----------------------------------------------------------------
rewardRemote.OnServerEvent:Connect(function(player, kind)
	if kind == "daily" then
		claimDaily(player)
	elseif kind == "gift" then
		claimGift(player)
	end
end)

skipRemote.OnServerEvent:Connect(skipStage)

enterWorldRemote.OnServerEvent:Connect(function(player, worldId)
	if type(worldId) ~= "number" or not WORLDS[worldId] then return end
	if profiles[player] and location[player] == worldId then
		notify(player, "Ты уже в этом мире", "bad")
	elseif WORLDS[worldId].Ready and (location[player] or 0) == 0 then
		enterWorld(player, worldId)
	end
end)

goLobbyRemote.OnServerEvent:Connect(function(player)
	if profiles[player] and (location[player] or 0) ~= 0 then
		goLobby(player)
	end
end)

----------------------------------------------------------------
-- ПОКУПКИ ЗА ROBUX
-- Окно оплаты показывает сам Roblox, здесь только выдача купленного
----------------------------------------------------------------
local MAX_RECEIPTS = 100

local function grantPass(player, item)
	passes[player] = passes[player] or {}
	if passes[player][item.Key] then return end
	passes[player][item.Key] = true
	local d = profiles[player]
	if not d then return end
	if item.Chair then
		d.Equipped = item.Chair
		applyChair(player)
	end
	refresh(player)
	notify(player, "Куплено:  " .. item.Name, "good")
end

local function grantProduct(player, item)
	local text = giveReward(profiles[player], item)
	refresh(player)
	notify(player, "Куплено:  " .. text, "good")
end

-- Roblox вызывает эту функцию после оплаты и повторяет, пока не ответим «выдано».
-- «Выдано» отвечаем только после записи в сохранение: так оплаченное не пропадёт
-- и не выдастся дважды (номера покупок хранятся в d.Receipts).
MarketplaceService.ProcessReceipt = function(info)
	local NOT_YET = Enum.ProductPurchaseDecision.NotProcessedYet
	local GRANTED = Enum.ProductPurchaseDecision.PurchaseGranted
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local item = ITEM_BY_ID[info.ProductId]
	if not item or item.Kind ~= "product" then
		warn("Оплачен товар, которого нет в ROBUX_SHOP: " .. tostring(info.ProductId))
		return NOT_YET
	end
	-- покупка могла прийти раньше, чем загрузились данные игрока
	local deadline = os.clock() + 20
	while player and player.Parent and not profiles[player] and os.clock() < deadline do
		task.wait(0.5)
	end
	if not player or not profiles[player] then return NOT_YET end
	if not canSave[player] and not IS_STUDIO then return NOT_YET end

	local receipts = profiles[player].Receipts
	if not table.find(receipts, info.PurchaseId) then
		table.insert(receipts, info.PurchaseId)
		if #receipts > MAX_RECEIPTS then
			table.remove(receipts, 1)
		end
		grantProduct(player, item)
	end
	if IS_STUDIO and not canSave[player] then return GRANTED end -- проверка в Студии без сохранений
	return save(player) and GRANTED or NOT_YET
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
	local item = ITEM_BY_ID[passId]
	if wasPurchased and item and item.Kind == "pass" then
		grantPass(player, item)
	end
end)

-- Проверка без оплаты: только в Студии и только пока у товара нет настоящего ID
testBuyRemote.OnServerEvent:Connect(function(player, key)
	local item = ITEM_BY_KEY[key]
	if not IS_STUDIO or not item or item.Id > 0 or not profiles[player] then return end
	if item.Kind == "pass" then
		grantPass(player, item)
	else
		grantProduct(player, item)
	end
end)

chairRemote.OnServerEvent:Connect(function(player, action, id)
	local d = profiles[player]
	if not d or type(id) ~= "string" then return end
	local def = CHAIR_BY_ID[id]
	if not def then return end

	if action == "buy" then
		if def.Pass or d.Owned[id] then return end
		if d.Coins < def.Price then
			notify(player, "Не хватает монет:  ещё " .. fmt(def.Price - d.Coins), "bad")
			return
		end
		d.Coins -= def.Price
		d.Owned[id] = true
		d.Equipped = id
		applyChair(player)
		refresh(player)
		notify(player, "Куплено: " .. def.Name, "good")
	elseif action == "equip" then
		if not ownsChair(player, d, def) or d.Equipped == id then return end
		d.Equipped = id
		applyChair(player)
		refresh(player)
	end
end)
