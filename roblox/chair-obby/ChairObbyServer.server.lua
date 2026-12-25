-- ChairObbyServer: обычный Script в ServerScriptService
-- Обби на офисном кресле. Лобби, трассу, кресла, магазин, доску рекордов
-- и сохранение создаёт этот скрипт. Руками в Studio ничего строить не нужно.
-- Мир 2 (зоны, этапы, украшения и вид кресел) лежит рядом, в ModuleScript с именем World2School.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local Workspace = game:GetService("Workspace")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")
local School = require(script.Parent:WaitForChild("World2School")) -- Мир 2

----------------------------------------------------------------
-- НАСТРОЙКИ
----------------------------------------------------------------
local CONFIG = {
	TrackWidth = 48,               -- ширина трассы
	PadLength = 24,                -- длина площадки чекпоинта
	Turns = true,                  -- трасса поворачивает; false = всё в одну линию (для проверок)
	ZoneLength = 10,               -- этапов в зоне; награды и ворота зон настраиваются в таблице ZONES
	CoinsPerStage = 8,             -- сколько монеток лежит на каждом этапе
	FinishResetDelay = 4,          -- через сколько секунд после финиша вернуть в лобби
	SeatBelowRoot = 1.4,           -- на сколько сиденье ниже центра персонажа: больше = сиденье ниже, меньше = выше
	SeatForward = 0,               -- сдвиг сиденья и спинки: больше = назад, меньше = вперёд
	AutosaveSeconds = 60,
	BoardRefreshSeconds = 60,      -- как часто обновлять доску рекордов
	DataStoreName = "ChairObby_v1",

	-- ЗВУК. ID берутся из Toolbox: вкладка Creator Store, категория Audio,
	-- правый клик по звуку -> Copy Asset ID. Вставь число вместо 0.
	MusicIds = { 1839746621, 114567203046131, 1837467464 }, -- фоновая музыка: до нескольких треков, играют по очереди
	RollSoundId = 0,               -- звук колёсиков; 0 = встроенный шорох Roblox
}

-- Ежедневная награда: 7 дней подряд, потом по кругу. Пропустил день — начинаешь с первого.
-- Coins = монеты для новичка, Skips = пропуски этапов. Монеты умножаются на Packs лучшего кресла игрока (таблица CHAIRS):
-- неделя наград — это примерно 3-4 прохождения своей зоны, то есть около одного следующего кресла. Кто играет, тот
-- зарабатывает столько же за один вечер, поэтому награда приятная, но игру не заменяет.
local DAILY_REWARDS = {
	{ Coins = 200 },
	{ Coins = 500 },
	{ Coins = 1000 },
	{ Skips = 1 },
	{ Coins = 2000 },
	{ Coins = 3000 },
	{ Coins = 8000, Skips = 2 },
}

-- Подарки за время в игре: счётчик минут каждый день начинается заново. Монеты тоже умножаются на Packs.
local GIFTS = {
	{ Minutes = 1, Coins = 50 },
	{ Minutes = 3, Coins = 150 },
	{ Minutes = 6, Skips = 1 },
	{ Minutes = 10, Coins = 500 },
	{ Minutes = 15, Coins = 1000 },
	{ Minutes = 25, Coins = 2500 },
}

----------------------------------------------------------------
-- ЯЗЫК. Все названия и надписи ниже написаны по-английски: их видит большинство игроков.
-- Русский перевод лежит в таблице RU в начале скрипта ChairObbyClient.
-- Поменял здесь название — поменяй его и там, иначе у русских игроков оно станет английским.
----------------------------------------------------------------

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
	{ Key = "x2coins", Kind = "pass", Id = 2129827820, Price = 199, Name = "Coins ×2",
		Text = "Double coins for stages and finishes, forever" },
	{ Key = "comet", Kind = "pass", Id = 2132299709, Price = 599, Name = "Comet Chair", Chair = "comet",
		Text = "" }, -- описание составляется само из умений кресла
	{ Key = "bus", Kind = "pass", Id = 2133209350, Price = 599, Name = "Rocket Bus", Chair = "bus", Text = "" },
	{ Key = "skip1", Kind = "product", Id = 3750608626, Price = 15, Name = "1 skip", Skips = 1 },
	{ Key = "skip5", Kind = "product", Id = 3750610963, Price = 59, Name = "5 skips", Skips = 5 },
	{ Key = "coins1", Kind = "product", Id = 3750611135, Price = 49, Name = "Handful of coins", Coins = 1500 },
	{ Key = "coins2", Kind = "product", Id = 3750611362, Price = 149, Name = "Bag of coins", Coins = 6000 },
	{ Key = "coins3", Kind = "product", Id = 3750612065, Price = 499, Name = "Chest of coins", Coins = 25000 },
}

-- Миры: двери в лобби. Ready = true значит мир построен.
-- Chair — какое кресло нужно, чтобы дверь открылась (кроме этого, надо хоть раз доехать до финиша прошлого мира;
--   у кого есть любое кресло этого мира, того пускаем сразу).
-- CoinRate — во сколько раз больше монет дают на трассе (кресла следующих миров тоже дороже).
-- Finish — монеты за финиш, FirstFinish — разовый бонус за самое первое прохождение (тоже умножаются на CoinRate).
-- CourseVersion — поменял трассу? прибавь 1: старые этапы и рекорды этого мира обнулятся; Records — имя доски рекордов.
local WORLDS: { any } = {
	{ Name = "Office", CoinRate = 1, Color = Color3.fromRGB(60, 200, 90), Light = Color3.fromRGB(190, 245, 200), Icon = "office", Ready = true,
		Finish = 3000, FirstFinish = 3000, CourseVersion = 4, Records = "ChairObby_BestTimes_W1_v4" },
	{ Name = "School", CoinRate = 3, Color = Color3.fromRGB(80, 150, 255), Light = Color3.fromRGB(195, 220, 255), Icon = "school", Ready = true,
		Chair = "gold", Finish = 8000, FirstFinish = 24000, CourseVersion = 1, Records = "ChairObby_BestTimes_W2_v1" },
	{ Name = "Airport", CoinRate = 10, Color = Color3.fromRGB(255, 160, 40), Light = Color3.fromRGB(255, 225, 185), Icon = "airport" },
	{ Name = "Skyscraper", CoinRate = 30, Color = Color3.fromRGB(180, 90, 255), Light = Color3.fromRGB(230, 205, 255), Icon = "skyscraper" },
	{ Name = "Space", CoinRate = 100, Color = Color3.fromRGB(255, 70, 120), Light = Color3.fromRGB(255, 200, 215), Icon = "space" },
}

-- Кресла. World — мир, в разделе которого кресло продаётся; Style — как выглядит (функция в CHAIR_STYLES).
-- Speed и Jump — скорость и прыжок, Coins — во сколько раз больше монет за этапы и финиш.
-- DoubleJump — второй прыжок в воздухе, Dash — рывок вперёд (DashCooldown — перезарядка в секундах, обычно 4),
-- Shield — сколько ударов щит прощает подряд (ShieldCooldown — за сколько секунд возвращается один заряд, обычно 30).
-- Умения кресел Мира 2: Triple — третий прыжок в воздухе, Ram — рывок пробивает стены, Glide — держишь прыжок и планируешь,
-- Magnet — монетки летят к игроку.
-- Packs — во сколько раз больше монет в наградах, подарках и наборах за Robux у хозяина этого кресла: чем дальше игрок,
-- тем дороже кресла, и без этого награды стали бы копейками. Считается по лучшему из купленных кресел.
-- Rank — сила кресла: ворота пускают кресло с таким же или большим числом. Поэтому «Комета» (6.5) сильнее первого
-- кресла Школы, но слабее второго.
local CHAIRS: { any } = {
	{ Id = "basic", World = 1, Rank = 1, Style = "basic", Name = "Basic Chair", Price = 0, Speed = 20, Jump = 50, Coins = 1, Packs = 1 },
	{ Id = "boss", World = 1, Rank = 2, Style = "boss", Name = "Boss Chair", Price = 600, Speed = 23, Jump = 53, Coins = 1.5, Packs = 1 },
	{ Id = "gamer", World = 1, Rank = 3, Style = "gamer", Name = "Gaming Chair", Price = 6000, Speed = 27, Jump = 56, Coins = 2, Packs = 2,
		DoubleJump = true },
	{ Id = "turbo", World = 1, Rank = 4, Style = "turbo", Name = "Turbo Chair", Price = 25000, Speed = 31, Jump = 59, Coins = 3, Packs = 6,
		DoubleJump = true, Dash = true },
	{ Id = "gold", World = 1, Rank = 5, Style = "gold", Name = "Golden Throne", Price = 100000, Speed = 35, Jump = 62, Coins = 4, Packs = 20,
		DoubleJump = true, Dash = true, Shield = 1 },
	-- за Robux: Best = true значит скорость, прыжок и монеты считаются сами, чуть выше лучшего кресла за монеты
	-- в ТОМ ЖЕ мире. В каждом мире своё сильнейшее кресло: в новом мире кресла могут быть лучше «Кометы»
	{ Id = "comet", World = 1, Rank = 6.5, Style = "comet", Name = "Comet Chair", Price = 0, Pass = "comet", Best = true, Packs = 40,
		DoubleJump = true, Dash = true, DashCooldown = 2, Shield = 2, ShieldCooldown = 20, Ram = true },
	-- Мир 2 · Школа
	{ Id = "desk", World = 2, Rank = 6, Style = "desk", Name = "School Desk", Price = 150000, Speed = 36, Jump = 63, Coins = 4.5, Packs = 45,
		DoubleJump = true, Dash = true, Shield = 1, Magnet = true, Ram = true },
	{ Id = "plane", World = 2, Rank = 7, Style = "plane", Name = "Paper Plane", Price = 600000, Speed = 38, Jump = 64, Coins = 6, Packs = 110,
		DoubleJump = true, Dash = true, DashCooldown = 3.5, Shield = 1, Magnet = true, Ram = true, Glide = true },
	{ Id = "hoop", World = 2, Rank = 8, Style = "hoop", Name = "Basketball Chair", Price = 2000000, Speed = 39, Jump = 65, Coins = 7, Packs = 220,
		DoubleJump = true, Triple = true, Dash = true, DashCooldown = 3.5, Shield = 1, Magnet = true, Ram = true, Glide = true },
	{ Id = "chem", World = 2, Rank = 9, Style = "chem", Name = "Chemist Chair", Price = 5000000, Speed = 40, Jump = 66, Coins = 8, Packs = 400,
		DoubleJump = true, Triple = true, Dash = true, DashCooldown = 3, Shield = 3, ShieldCooldown = 20, Magnet = true, Ram = true, Glide = true },
	{ Id = "throne", World = 2, Rank = 10, Style = "throne", Name = "Principal's Throne", Price = 15000000, Speed = 41, Jump = 67, Coins = 10, Packs = 500,
		DoubleJump = true, Triple = true, Dash = true, DashCooldown = 2.5, Shield = 3, ShieldCooldown = 15, Magnet = true, Ram = true, Glide = true },
	{ Id = "bus", World = 2, Rank = 11, Style = "bus", Name = "Rocket Bus", Price = 0, Pass = "bus", Best = true, Packs = 550,
		DoubleJump = true, Triple = true, Dash = true, DashCooldown = 1.5, Shield = 4, ShieldCooldown = 12, Magnet = true, Ram = true, Glide = true },
}
do
	for _, c in ipairs(CHAIRS) do
		if c.Best then
			local speed, jump, coins = 0, 0, 0
			for _, other in ipairs(CHAIRS) do
				if not other.Best and other.World == c.World then
					speed, jump, coins = math.max(speed, other.Speed), math.max(jump, other.Jump), math.max(coins, other.Coins)
				end
			end
			c.Speed, c.Jump, c.Coins = speed + 3, jump + 3, coins + 1
			for _, item in ipairs(ROBUX_SHOP) do
				if item.Chair == c.Id then
					item.Text = string.format(c.Triple and "Coins ×%s, triple jump, glide, wall smash, shield. The best chair in World %d!"
						or "Coins ×%s, double jump, dash, shield. The best chair in World %d!", tostring(c.Coins), c.World)
				end
			end
		end
	end
end
local CHAIR_BY_ID = {}
for i, c in ipairs(CHAIRS) do
	c.Order = i
	CHAIR_BY_ID[c.Id] = c
end

-- ЗОНЫ Мира 1, по ZoneLength этапов в каждой. Зоны Мира 2 — в модуле World2School.
-- Chair — кресло, без которого ворота в зону закрыты (подойдёт это или любое сильнее).
-- Reward — монеты за чекпоинт, Bonus — за пройденную зону, Coin — за монетку на трассе; всё умножается на кресло.
-- Баланс: зона 1 сразу даёт на «Босса», дальше зону надо пройти 2-3, 3-4 и 4-6 раз.
-- Pattern — рисунок пола, Themes — цвета пола (этапы чередуются).
local ZONES: { any } = {
	{ Name = "RECEPTION", Reward = 40, Bonus = 200, Coin = 5, Pattern = "checker", Color = Color3.fromRGB(60, 200, 90), Themes = {
		{ floor = Color3.fromRGB(120, 195, 255), trim = Color3.fromRGB(40, 115, 230) },  -- голубой
		{ floor = Color3.fromRGB(130, 230, 170), trim = Color3.fromRGB(30, 160, 95) },   -- мятный
	} },
	{ Name = "OPEN OFFICE", Chair = "boss", Reward = 95, Bonus = 380, Coin = 10, Pattern = "stripes", Color = Color3.fromRGB(255, 150, 40), Themes = {
		{ floor = Color3.fromRGB(255, 232, 125), trim = Color3.fromRGB(225, 160, 15) },  -- лимонный
		{ floor = Color3.fromRGB(255, 195, 145), trim = Color3.fromRGB(240, 115, 45) },  -- персиковый
	} },
	{ Name = "WAREHOUSE", Chair = "gamer", Reward = 200, Bonus = 750, Coin = 20, Pattern = "planks", Color = Color3.fromRGB(190, 110, 50), Themes = {
		{ floor = Color3.fromRGB(225, 180, 125), trim = Color3.fromRGB(150, 90, 40) },   -- картонный
		{ floor = Color3.fromRGB(170, 205, 215), trim = Color3.fromRGB(65, 120, 145) },  -- стальной
	} },
	{ Name = "SERVER ROOM", Chair = "turbo", Reward = 370, Bonus = 1430, Coin = 40, Pattern = "grid", Color = Color3.fromRGB(0, 170, 220), Themes = {
		{ floor = Color3.fromRGB(62, 72, 128), trim = Color3.fromRGB(0, 225, 255) },     -- тёмно-синий с неоном
		{ floor = Color3.fromRGB(84, 62, 138), trim = Color3.fromRGB(190, 100, 255) },   -- тёмно-фиолетовый с неоном
	} },
	{ Name = "ROOFTOP", Chair = "gold", Reward = 700, Bonus = 0, Coin = 75, Pattern = "dots", Color = Color3.fromRGB(235, 80, 150), Themes = {
		{ floor = Color3.fromRGB(255, 175, 210), trim = Color3.fromRGB(230, 75, 140) },  -- розовый закат
		{ floor = Color3.fromRGB(195, 170, 255), trim = Color3.fromRGB(120, 75, 220) },  -- лавандовый
	} },
}
-- Трассы миров: [мир] = всё, что нужно знать об одной трассе. Заполняется при постройке
local courses: { any } = {}
for world, zones in ipairs({ ZONES, School.Zones }) do
	courses[world] = {
		zones = zones,
		pads = {},      -- [номер этапа] = площадка чекпоинта
		coins = {},     -- [этап] = { места монеток }
		start = nil,    -- площадка старта
		total = 0,      -- сколько этапов
		board = nil,    -- текст на доске рекордов
		records = nil,  -- хранилище рекордов
	}
end
-- в какой зоне этап (зон в каждом мире поровну)
local function zoneOf(stage)
	return math.clamp((stage - 1) // CONFIG.ZoneLength + 1, 1, #ZONES)
end
-- какое кресло нужно, чтобы ехать по этой зоне
local function zoneChair(world, zone)
	return CHAIR_BY_ID[courses[world].zones[zone].Chair or "basic"]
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
local languageRemote = newRemote("SetLanguage") -- "ru" или "en", выбор в настройках
local coinRemote = newRemote("TakeCoin")       -- монетка на трассе: номер этапа и номер монетки
local replayRemote = newRemote("ReplayZone")   -- пройти последнюю зону ещё раз ради монет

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
	cfg:SetAttribute("Rank", c.Rank)
	cfg:SetAttribute("Pass", c.Pass or "")
	cfg:SetAttribute("World", c.World)
	cfg:SetAttribute("Coins", c.Coins)
	cfg:SetAttribute("DoubleJump", c.DoubleJump == true)
	cfg:SetAttribute("Dash", c.Dash == true)
	cfg:SetAttribute("DashCooldown", c.DashCooldown or 4)
	cfg:SetAttribute("Shield", c.Shield or 0)
	cfg:SetAttribute("ShieldCooldown", c.ShieldCooldown or 30)
	for _, perk in ipairs({ "Triple", "Ram", "Glide", "Magnet" }) do
		cfg:SetAttribute(perk, c[perk] == true)
	end
	for zone, z in ipairs(courses[c.World].zones) do
		if z.Chair == c.Id then
			cfg:SetAttribute("OpensZone", zone)
		end
	end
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
do
	local all = {}
	for world, course in ipairs(courses) do
		for zone, z in ipairs(course.zones) do
			table.insert(all, { World = world, Zone = zone, Chair = z.Chair or "basic" })
		end
	end
	publishList("Zones", all, function(cfg, z)
		cfg:SetAttribute("World", z.World)
		cfg:SetAttribute("Zone", z.Zone)
		cfg:SetAttribute("Chair", z.Chair)
	end)
end
publishList("Worlds", WORLDS, function(cfg, w)
	cfg:SetAttribute("DisplayName", w.Name)
	cfg:SetAttribute("Icon", w.Icon)
	cfg:SetAttribute("Color", w.Color)
	cfg:SetAttribute("Ready", w.Ready == true)
	cfg:SetAttribute("CoinRate", w.CoinRate)
	cfg:SetAttribute("Chair", w.Chair or "basic")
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

-- В неопубликованном плейсе DataStore выдаёт ошибку: тогда игра работает без сохранения
local storeOk, store = pcall(function()
	return DataStoreService:GetDataStore(CONFIG.DataStoreName)
end)
if not storeOk then
	warn("Сохранение недоступно: " .. tostring(store)
		.. ". Игра работает, но прогресс не запоминается. Опубликуйте игру (File > Publish)"
		.. " и включите File > Experience Settings > Security > Enable Studio Access to API Services.")
	store = nil
end
for world, course in ipairs(courses) do
	local ok, records = pcall(function()
		return DataStoreService:GetOrderedDataStore(WORLDS[world].Records)
	end)
	course.records = ok and records or nil
end

local DEFAULT = {
	Coins = 0, Wins = 0, Stage = 0, BestTime = 0, -- этап, финиши и рекорд Мира 1; у остальных миров свои, в W2, W3…
	Skips = 1,                                    -- один пропуск этапа в подарок новичку
	DailyDay = 0, DailyLast = 0,                  -- сколько дней подряд забрал и в какой день последний раз
	GiftDay = 0, GiftSeconds = 0, GiftClaimed = 0, -- подарки за время в игре за сегодня
	World = 1,                                    -- в каком мире играл последний раз
}

local profiles = {}  -- [player] = данные
local canSave = {}   -- [player] = true, если данные загрузились нормально
local runStart = {}  -- [player] = время старта забега
local location = {}  -- [player] = 0 (лобби) или номер мира
local lastDoorMsg = {} -- [player] = когда последний раз показали «мир закрыт»
local giftClock = {}   -- [player] = когда последний раз прибавляли время для подарков
local passes = {}      -- [player] = { [ключ товара] = true }: купленные навсегда товары
local picked = {}      -- [player] = { [номер монетки] = true }: что уже собрано на этом этапе

-- Этап, рекорд и финиши игрока в этом мире. У Мира 1 они лежат прямо в сохранении, у остальных в своих таблицах
local function progress(d, world)
	return world == 1 and d or d["W" .. world]
end
-- Мир, в котором игрок сейчас; в лобби — тот, где он играл последним
local function activeWorld(player, d)
	local loc = location[player] or 0
	return loc ~= 0 and loc or d.World
end

local function fmt(n)
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

local function formatTime(t)
	return string.format("%d:%05.2f", math.floor(t / 60), t % 60)
end

-- Сообщение игроку: готовая фраза или { "фраза с %d и %s", значения... }.
-- Пишем по-английски, на русский переводит клиент (таблица RU в начале ChairObbyClient)
local function notify(player, message, kind)
	notifyRemote:FireClient(player, message, kind or "good")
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

-- Открыт ли игроку мир. Второе значение — что ещё нужно, чтобы открылся
local function worldOpen(player, d, world)
	local w = WORLDS[world]
	if not w or not w.Ready then return false, nil end
	if world == 1 then return true end
	for _, c in ipairs(CHAIRS) do
		if c.World >= world and ownsChair(player, d, c) then return true end
	end
	if progress(d, world - 1).Wins < 1 then
		return false, { "Finish World %d first: then «%s» opens!", world - 1, w.Name }
	end
	for _, c in ipairs(CHAIRS) do
		if c.Rank >= CHAIR_BY_ID[w.Chair].Rank and ownsChair(player, d, c) then return true end
	end
	return false, { "You need the %s or better", CHAIR_BY_ID[w.Chair].Name }
end
-- сколько миров открыто подряд, начиная с первого
local function worldsOpen(player, d)
	local count = 1
	while worldOpen(player, d, count + 1) do
		count += 1
	end
	return count
end

-- во сколько раз больше монет в наградах и наборах: по лучшему из своих кресел
local function packScale(player, d)
	local scale = 1
	for _, c in ipairs(CHAIRS) do
		if c.Packs > scale and ownsChair(player, d, c) then scale = c.Packs end
	end
	return scale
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

-- На каком кресле игрок едет сейчас
local function currentChair(player, d)
	local def = CHAIR_BY_ID[d.Equipped]
	return def and ownsChair(player, d, def) and def or CHAIRS[1]
end

-- Монеты за игру: умножаются на кресло, мир и пропуск «Монеты ×2». Возвращает, сколько начислено
local function earn(player, d, amount)
	local world = WORLDS[location[player] or 0]
	amount *= currentChair(player, d).Coins * (world and world.CoinRate or 1)
	if hasPass(player, "x2coins") then
		amount *= 2
	end
	amount = math.floor(amount + 0.5)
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
	local world = activeWorld(player, d)
	local here, wins = progress(d, world), 0
	for w in ipairs(courses) do
		wins += progress(d, w).Wins
	end
	player:SetAttribute("Wins", wins)
	player:SetAttribute("World", world)
	player:SetAttribute("WorldsOpen", worldsOpen(player, d))
	player:SetAttribute("PackScale", packScale(player, d))
	player:SetAttribute("Stage", here.Stage)
	player:SetAttribute("BestTime", here.BestTime)
	player:SetAttribute("OwnedChairs", ownedString(player, d))
	player:SetAttribute("HasX2", hasPass(player, "x2coins"))
	player:SetAttribute("Language", d.Language) -- nil, пока игрок не выбирал язык сам
	player:SetAttribute("EquippedChair", currentChair(player, d).Id)
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		ls["Stage"].Value = here.Stage
		ls["Wins"].Value = wins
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
	local pad = (stage > 0 and courses[loc].pads[stage]) or courses[loc].start
	local top = pad.Position + Vector3.new(0, pad.Size.Y / 2 + 3.5, 0)
	-- Exit — куда от этой площадки идёт трасса (в градусах)
	return CFrame.lookAt(top, top + CFrame.Angles(0, math.rad(pad:GetAttribute("Exit") or 0), 0) * Vector3.new(1, 0, 0))
end

local function teleport(player)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local d, loc = profiles[player], location[player] or 0
	char:PivotTo(respawnCFrame(loc, d and loc ~= 0 and progress(d, loc).Stage or 0))
	hrp.AssemblyLinearVelocity = Vector3.zero
end

----------------------------------------------------------------
-- КРЕСЛА: каждое собирается из скруглённых деталей (валики, трубки, шары, эллипсоиды).
-- Вперёд смотрит -Z, спинка со стороны +Z. seatTop — высота сиденья над полом.
-- Для нового кресла: строка в CHAIRS (поле Style) и функция с тем же именем в CHAIR_STYLES.
----------------------------------------------------------------
local V = Vector3.new
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local PLASTIC, NEON, METAL = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Metal
local LEATHER, FOIL = Enum.Material.Leather, Enum.Material.Foil
local CHROME = rgb(215, 215, 225)

-- Набор инструментов для сборки одного кресла
local function chairKit(origin, seatTop, weldTo)
	local kit = { model = Instance.new("Model"), top = seatTop, fz = CONFIG.SeatForward }
	kit.model.Name = "Chair"

	function kit.piece(name, size, cf, color, material, shape, reflectance, movable)
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = size
		p.Color = color
		p.Material = material or PLASTIC
		p.Reflectance = reflectance or 0
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = math.min(size.X, size.Y, size.Z) > 0.4
		p.CFrame = origin * cf
		if weldTo then
			p.Anchored = false
			p.Massless = true
			local w = Instance.new(movable and "Weld" or "WeldConstraint")
			w.Part0 = weldTo
			w.Part1 = p
			if movable then
				w.C0 = weldTo.CFrame:Inverse() * p.CFrame
			end
			w.Parent = p
		else
			p.Anchored = true
		end
		p.Parent = kit.model
		return p
	end
	function kit.ball(pos, d, color, material)
		return kit.piece("Ball", V(d, d, d), CFrame.new(pos), color, material, Enum.PartType.Ball)
	end
	-- вытянутый шар: мягкие подушки и обтекаемые корпуса
	function kit.egg(size, cf, color, material, reflectance)
		local p = kit.piece("Egg", size, cf, color, material, nil, reflectance)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end
	-- круглый диск высотой h
	function kit.disc(pos, d, h, color, material)
		return kit.piece("Disc", V(h, d, d), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), color, material, Enum.PartType.Cylinder)
	end
	-- трубка от точки a до точки b
	function kit.tube(a, b, r, color, material, reflectance)
		local dir = b - a
		local up = math.abs(dir.Unit.Y) > 0.95 and Vector3.xAxis or Vector3.yAxis
		return kit.piece("Tube", V(dir.Magnitude, r * 2, r * 2),
			CFrame.lookAt((a + b) / 2, b, up) * CFrame.Angles(0, math.rad(90), 0), color, material, Enum.PartType.Cylinder, reflectance)
	end
	-- гнутая трубка через все точки, без острых углов
	function kit.chain(points, r, color, material, closed)
		for i, p in ipairs(points) do
			kit.ball(p, r * 2, color, material)
			local nextPoint = points[i + 1] or (closed and points[1])
			if nextPoint then
				kit.tube(p, nextPoint, r, color, material)
			end
		end
	end
	-- мягкий валик поперёк кресла; frame — система координат спинки
	function kit.roll(frame, width, y, z, r, color, material)
		local half = math.max(0.05, width / 2 - r)
		kit.chain({ frame * V(-half, y, z), frame * V(half, y, z) }, r, color, material)
	end
	-- сиденье из пяти валиков, спереди скруглено вниз
	function kit.softSeat(width, r, color, material)
		for i, drop in ipairs({ 0.16, 0.02, 0, 0, 0 }) do
			kit.roll(CFrame.new(0, seatTop, kit.fz), width - drop * 2, -r - drop, -1.05 + (i - 1) * 0.55, r, color, material)
		end
	end
	-- система координат спинки: начало у сиденья, слегка откинута назад
	function kit.backFrame(tilt, z)
		return CFrame.new(0, seatTop, (z or 0.9) + kit.fz) * CFrame.Angles(math.rad(tilt or 8), 0, 0)
	end
	-- крестовина: пять гнутых ножек с колёсами
	function kit.wheels(color, material, wheelColor, wheelMaterial, hubColor)
		kit.tube(V(0, 0.6, 0), V(0, seatTop - 0.45, 0), 0.2, color, material)
		kit.disc(V(0, 0.72, 0), 0.8, 0.34, hubColor or color, material)
		for k = 0, 4 do
			local rot = CFrame.Angles(0, math.rad(k * 72), 0)
			kit.chain({ rot * V(0, 0.76, -0.25), rot * V(0, 0.7, -0.85), rot * V(0, 0.48, -1.4) }, 0.15, color, material)
			kit.ball(rot * V(0, 0.27, -1.45), 0.54, wheelColor, wheelMaterial)
		end
	end
	-- вместо колёс светящаяся подушка: кресло парит
	function kit.hover(bodyColor, glowColor, glowColor2)
		kit.tube(V(0, 0.6, 0), V(0, seatTop - 0.5, 0), 0.3, bodyColor, PLASTIC)
		kit.egg(V(2.7, 0.75, 2.7), CFrame.new(0, 0.62, 0), bodyColor)
		kit.disc(V(0, 0.52, 0), 3.0, 0.14, glowColor, NEON)
		kit.disc(V(0, 0.36, 0), 2.2, 0.12, glowColor2 or glowColor, NEON)
		kit.disc(V(0, 0.22, 0), 1.3, 0.1, glowColor, NEON)
	end
	-- реактивный двигатель, сопло смотрит назад
	function kit.engine(pos, r, bodyColor, ringColor)
		kit.tube(pos + V(0, 0, -0.8), pos + V(0, 0, 0.8), r, bodyColor, PLASTIC)
		kit.egg(V(r * 2, r * 2, r * 3), CFrame.new(pos + V(0, 0, -0.8)), bodyColor)
		kit.tube(pos + V(0, 0, 0.45), pos + V(0, 0, 0.65), r * 1.14, ringColor, NEON)
		local nozzle = kit.tube(pos + V(0, 0, 0.8), pos + V(0, 0, 0.95), r * 0.75, rgb(255, 170, 60), NEON)
		local fire = Instance.new("ParticleEmitter")
		fire.EmissionDirection = Enum.NormalId.Right -- ось X трубки сопла смотрит назад
		fire.Color = ColorSequence.new(rgb(255, 240, 130), ringColor)
		fire.Size = NumberSequence.new(r * 2, 0)
		fire.Lifetime = NumberRange.new(0.15, 0.32)
		fire.Rate = 55
		fire.Speed = NumberRange.new(9, 13)
		fire.SpreadAngle = Vector2.new(7, 7)
		fire.LightEmission = 1
		fire.Parent = nozzle
	end
	-- светящийся след за креслом
	function kit.trail(colors, width, lifetime, y)
		local holder = kit.piece("TrailHolder", V(0.2, 0.2, 0.2), CFrame.new(0, 0, 1.2), Color3.new(1, 1, 1), PLASTIC)
		holder.Transparency = 1
		for i, color in ipairs(colors) do
			local x = (i - (#colors + 1) / 2) * width
			local a, b = Instance.new("Attachment"), Instance.new("Attachment")
			a.Position = V(x - width / 2, y or 0.6, 0)
			b.Position = V(x + width / 2, y or 0.6, 0)
			a.Parent = holder
			b.Parent = holder
			local trail = Instance.new("Trail")
			trail.Attachment0 = a
			trail.Attachment1 = b
			trail.Color = ColorSequence.new(color)
			trail.Transparency = NumberSequence.new(0.25, 1)
			trail.WidthScale = NumberSequence.new(1, 0.3)
			trail.Lifetime = lifetime
			trail.LightEmission = 0.6
			trail.FaceCamera = false
			trail.Parent = holder
		end
	end
	function kit.light(color, range)
		local holder = kit.piece("LightHolder", V(0.2, 0.2, 0.2), CFrame.new(0, 0.8, 0), color, PLASTIC)
		holder.Transparency = 1
		local light = Instance.new("PointLight")
		light.Color = color
		light.Brightness = 2
		light.Range = range
		light.Parent = holder
	end
	-- пятиконечная звезда в плоскости XY
	function kit.star(frame, radius, color, coreColor)
		local points = {}
		for i = 0, 9 do
			local a = math.rad(90 + i * 36)
			local rr = (i % 2 == 0) and radius or radius * 0.48
			points[i + 1] = frame * V(math.cos(a) * rr, math.sin(a) * rr, 0)
		end
		kit.chain(points, radius * 0.13, color, NEON, true)
		for i = 1, 9, 2 do
			kit.tube(frame.Position, points[i], radius * 0.17, coreColor, NEON)
		end
		kit.egg(V(radius * 1.05, radius * 1.05, radius * 0.42), frame, color, PLASTIC)
	end
	return kit
end

local CHAIR_STYLES = {}

-- Обычное: круглое сиденье и спинка-облачко с улыбкой
function CHAIR_STYLES.basic(k)
	local blue, light, white = rgb(70, 160, 245), rgb(130, 200, 255), rgb(245, 248, 255)
	k.wheels(white, PLASTIC, rgb(70, 80, 105), PLASTIC)
	k.disc(V(0, k.top - 0.4, k.fz), 2.7, 0.3, rgb(45, 115, 205))
	k.egg(V(2.75, 0.8, 2.75), CFrame.new(0, k.top - 0.35, k.fz), blue)
	local f = k.backFrame(7, 0.95)
	k.chain({ V(0, k.top - 0.5, 0.6), V(0, k.top - 0.35, 1.25), f * V(0, 0.2, 0.42), f * V(0, 0.55, 0.2) }, 0.15, white)
	k.egg(V(2.5, 2.1, 0.75), f * CFrame.new(0, 1.35, 0), blue)
	k.egg(V(1.9, 1.5, 0.5), f * CFrame.new(0, 1.38, -0.18), light)
	-- улыбка сзади: её видит тот, кто едет
	for _, s in ipairs({ -1, 1 }) do
		k.egg(V(0.28, 0.46, 0.2), f * CFrame.new(s * 0.42, 1.75, 0.33), white)
	end
	k.chain({ f * V(-0.55, 1.3, 0.35), f * V(-0.3, 1.08, 0.36), f * V(0, 1.0, 0.36), f * V(0.3, 1.08, 0.36), f * V(0.55, 1.3, 0.35) }, 0.08, white)
end

-- Кресло босса: пухлая кожа валиками, «уши», хромированные дуги, золотые пуговицы
function CHAIR_STYLES.boss(k)
	local brown, dark, gold = rgb(150, 80, 38), rgb(112, 56, 25), rgb(245, 195, 70)
	k.wheels(CHROME, METAL, rgb(45, 35, 35), PLASTIC, gold)
	k.softSeat(2.9, 0.36, brown, LEATHER)
	local f = k.backFrame(9, 0.98)
	local widths = { 2.3, 2.55, 2.75, 2.85, 2.8, 2.6 }
	for i, w in ipairs(widths) do
		k.roll(f, w, 0.35 + (i - 1) * 0.5, (i <= 2) and -0.08 or 0, 0.36, (i % 2 == 0) and dark or brown, LEATHER)
	end
	k.roll(f, 2.05, 3.5, -0.1, 0.44, brown, LEATHER)
	for _, s in ipairs({ -1, 1 }) do
		-- «уши» по бокам
		k.chain({ f * V(s * 1.38, 1.7, -0.1), f * V(s * 1.45, 2.4, -0.34), f * V(s * 1.22, 3.05, -0.3) }, 0.27, dark, LEATHER)
		-- дуга подлокотника и мягкая накладка
		k.chain({ V(s * 1.45, k.top - 0.5, 0.75), V(s * 1.72, k.top + 0.2, 0.75), V(s * 1.68, k.top + 0.85, 0.5), V(s * 1.68, k.top + 0.85, -0.7),
			V(s * 1.72, k.top + 0.2, -0.95), V(s * 1.45, k.top - 0.5, -0.75) }, 0.1, CHROME, METAL)
		k.chain({ V(s * 1.68, k.top + 1.0, 0.5), V(s * 1.68, k.top + 1.0, -0.75) }, 0.2, dark, LEATHER)
	end
	for _, y in ipairs({ 1.1, 2.1 }) do
		for _, x in ipairs({ -0.75, 0, 0.75 }) do
			k.ball(f * V(x, y, 0.34), 0.2, gold, METAL)
			k.ball(f * V(x, y, -0.34), 0.18, gold, METAL)
		end
	end
	-- табличка на спинке
	local plate = k.piece("Plate", V(1.5, 0.5, 0.1), f * CFrame.new(0, 2.6, 0.42), gold, METAL)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 120
	gui.Parent = plate
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Font = Enum.Font.GothamBlack
	text.TextColor3 = rgb(90, 45, 15)
	text.Text = "BOSS"
	text.Parent = gui
end

-- Геймерское: гоночный «ковш», неоновый контур и кошачьи ушки
function CHAIR_STYLES.gamer(k)
	local black, red, pink = rgb(32, 32, 42), rgb(255, 45, 75), rgb(255, 110, 190)
	k.wheels(rgb(45, 45, 58), PLASTIC, red, NEON, red)
	k.softSeat(2.1, 0.34, black, PLASTIC)
	local f = k.backFrame(8, 0.98)
	for i = 1, 6 do
		k.roll(f, (i == 5) and 2.1 or 1.8, 0.3 + (i - 1) * 0.5, (i <= 2) and -0.06 or 0.04, 0.34, black)
	end
	for _, s in ipairs({ -1, 1 }) do
		-- красный борт одной линией: от колена через бок до плеча
		k.chain({ V(s * 1.16, k.top - 0.28, -1.15), V(s * 1.28, k.top + 0.02, -0.3), V(s * 1.28, k.top + 0.05, 0.6) }, 0.3, red)
		k.chain({ f * V(s * 1.2, 0.35, -0.12), f * V(s * 1.1, 1.3, -0.2), f * V(s * 1.42, 2.2, -0.25), f * V(s * 1.25, 2.85, -0.1), f * V(s * 0.72, 3.4, 0) }, 0.3, red)
		k.chain({ f * V(s * 1.42, 0.4, 0.12), f * V(s * 1.33, 1.3, 0.08), f * V(s * 1.68, 2.2, 0.02), f * V(s * 1.48, 2.98, 0.08), f * V(s * 0.8, 3.66, 0.08) }, 0.07, pink, NEON)
		-- ушки
		k.chain({ f * V(s * 0.42, 3.62, 0), f * V(s * 0.98, 4.4, 0), f * V(s * 1.2, 3.4, 0) }, 0.15, black)
		k.chain({ f * V(s * 0.6, 3.66, 0), f * V(s * 0.95, 4.1, 0), f * V(s * 1.05, 3.55, 0) }, 0.1, pink, NEON)
		-- подлокотник
		k.tube(V(s * 1.62, k.top - 0.3, 0.1), V(s * 1.62, k.top + 0.75, 0.1), 0.12, rgb(60, 60, 75))
		k.chain({ V(s * 1.62, k.top + 0.85, 0.5), V(s * 1.62, k.top + 0.85, -0.6) }, 0.19, black)
	end
	k.chain({ f * V(-0.72, 3.4, 0), f * V(0.72, 3.4, 0) }, 0.3, red)
	k.roll(f, 1.35, 2.95, -0.36, 0.24, red)
	k.roll(f, 1.5, 0.75, -0.42, 0.22, red)
	-- молния сзади
	k.chain({ f * V(0.35, 2.5, 0.42), f * V(-0.3, 1.65, 0.42), f * V(0.3, 1.65, 0.42), f * V(-0.35, 0.8, 0.42) }, 0.1, pink, NEON)
	k.trail({ red }, 1.6, 0.35)
	k.light(red, 8)
end

-- Турбо: белая капсула, парит на неоне, два реактивных двигателя
function CHAIR_STYLES.turbo(k)
	local white, navy, cyan = rgb(245, 250, 255), rgb(35, 50, 115), rgb(0, 225, 255)
	k.hover(white, cyan, rgb(120, 245, 255))
	k.egg(V(3.2, 1.5, 3.3), CFrame.new(0, k.top - 0.62, 0.1 + k.fz), white, PLASTIC, 0.05)
	k.egg(V(2.5, 0.7, 2.7), CFrame.new(0, k.top - 0.22, k.fz), navy)
	local f = k.backFrame(10, 1.05)
	k.egg(V(3.0, 3.9, 1.15), f * CFrame.new(0, 1.65, 0.1), white, PLASTIC, 0.05)
	k.egg(V(2.2, 3.1, 0.7), f * CFrame.new(0, 1.6, -0.28), navy)
	k.egg(V(1.35, 0.6, 0.5), f * CFrame.new(0, 2.85, -0.42), cyan)
	-- светящийся контур спинки
	local rim = {}
	for i = 0, 13 do
		local a = math.rad(i * 360 / 14)
		rim[i + 1] = f * V(math.cos(a) * 1.52, 1.65 + math.sin(a) * 1.95, 0.05)
	end
	k.chain(rim, 0.075, cyan, NEON, true)
	for _, s in ipairs({ -1, 1 }) do
		k.engine(V(s * 1.78, k.top + 0.45, 1.05 + k.fz), 0.44, white, cyan)
		k.tube(V(s * 1.2, k.top + 0.1, 0.9 + k.fz), V(s * 1.7, k.top + 0.4, 1.0 + k.fz), 0.2, navy)
		-- стойка и боковина антикрыла
		k.chain({ f * V(s * 0.85, 3.0, 0.4), f * V(s * 0.95, 3.75, 0.85) }, 0.13, navy)
		k.egg(V(0.26, 0.95, 1.5), f * CFrame.new(s * 2.2, 3.85, 0.95), navy)
		k.chain({ V(s * 1.62, k.top + 0.78, 0.3), V(s * 1.62, k.top + 0.78, -0.75) }, 0.2, white)
	end
	-- антикрыло
	for _, wing in ipairs({ { 0.75, 0.2, white }, { 0.98, 0.17, cyan }, { 1.2, 0.13, white } }) do
		k.chain({ f * V(-2.2, 3.72, wing[1]), f * V(-1.1, 3.86, wing[1]), f * V(1.1, 3.86, wing[1]), f * V(2.2, 3.72, wing[1]) }, wing[2], wing[3])
	end
	-- шевроны сзади
	for i = 0, 2 do
		local y = 1.0 + i * 0.55
		k.chain({ f * V(-0.55, y, 0.66), f * V(0, y + 0.38, 0.72), f * V(0.55, y, 0.66) }, 0.09, cyan, NEON)
	end
	k.trail({ cyan, rgb(90, 140, 255) }, 1.0, 0.5)
	k.light(cyan, 11)
end

-- Золотой трон: бархат в золотой арке, корона, завитки и солнце за спинкой
function CHAIR_STYLES.gold(k)
	local gold, bright, velvet, deep = rgb(255, 196, 45), rgb(255, 226, 120), rgb(195, 20, 50), rgb(150, 10, 40)
	k.wheels(gold, FOIL, gold, FOIL, rgb(255, 40, 75))
	k.softSeat(2.7, 0.36, velvet, Enum.Material.Fabric)
	k.chain({ V(-1.45, k.top - 0.5, -1.25), V(0, k.top - 0.62, -1.42), V(1.45, k.top - 0.5, -1.25), V(1.5, k.top - 0.5, 1.2), V(-1.5, k.top - 0.5, 1.2) }, 0.2, gold, FOIL, true)
	local f = k.backFrame(7, 1.0)
	for i = 1, 7 do
		k.roll(f, ({ 2.4, 2.4, 2.4, 2.4, 2.3, 2.0, 1.4 })[i], 0.35 + (i - 1) * 0.5, 0, 0.35, (i % 2 == 0) and deep or velvet, Enum.Material.Fabric)
	end
	-- золотая арка вокруг спинки
	k.chain({ f * V(-1.4, 0, 0), f * V(-1.45, 1.3, 0), f * V(-1.5, 2.5, 0), f * V(-1.2, 3.25, 0), f * V(-0.6, 3.75, 0), f * V(0, 3.95, 0),
		f * V(0.6, 3.75, 0), f * V(1.2, 3.25, 0), f * V(1.5, 2.5, 0), f * V(1.45, 1.3, 0), f * V(1.4, 0, 0) }, 0.2, gold, FOIL)
	for _, s in ipairs({ -1, 1 }) do
		k.ball(f * V(s * 1.5, 2.6, 0), 0.62, bright, FOIL)
		-- подлокотник заканчивается завитком
		local curl = { V(s * 1.62, k.top - 0.4, 0.9), V(s * 1.66, k.top + 0.6, 0.85), V(s * 1.66, k.top + 0.95, 0.2), V(s * 1.66, k.top + 0.98, -0.7) }
		for i = 0, 5 do
			local a, r = math.rad(90 + i * 62), 0.44 - i * 0.055
			table.insert(curl, V(s * 1.66, k.top + 0.54 + math.sin(a) * r, -0.9 + math.cos(a) * r))
		end
		k.chain(curl, 0.15, gold, FOIL)
		k.ball(V(s * 1.8, k.top + 0.54, -0.9), 0.3, rgb(255, 40, 75), NEON)
	end
	-- корона стоит прямо на арке
	local c = f * CFrame.new(0, 4.2, 0)
	local band = {}
	for i = 0, 9 do
		local a = math.rad(i * 36)
		band[i + 1] = c * V(math.cos(a) * 0.8, 0, math.sin(a) * 0.6)
		local high = (i % 2 == 0) and 0.62 or 0.34
		local tip = c * V(math.cos(a) * 0.92, high, math.sin(a) * 0.7)
		k.tube(band[i + 1], tip, 0.17, gold, FOIL)
		if i % 2 == 0 then
			k.ball(tip + V(0, 0.08, 0), 0.34, (i % 4 == 0) and rgb(70, 140, 255) or rgb(255, 40, 75), NEON)
		else
			k.ball(tip, 0.34, gold, FOIL)
		end
	end
	k.chain(band, 0.22, gold, FOIL, true)
	k.egg(V(1.3, 0.9, 1.0), c * CFrame.new(0, 0.12, 0), deep)
	-- солнце за спинкой: видно и спереди, и сзади
	local sun = f * CFrame.new(0, 2.3, 0.4)
	for i = 0, 10 do
		local a = math.rad(-20 + i * 22)
		local long = (i % 2 == 0) and 2.75 or 2.25
		k.tube(sun * V(math.cos(a) * 1.5, math.sin(a) * 1.5, 0), sun * V(math.cos(a) * long, math.sin(a) * long, 0.1), 0.09, bright, NEON)
	end
	k.egg(V(1.5, 1.5, 0.5), sun * CFrame.new(0, -0.3, 0), gold, FOIL)
	k.ball(sun * V(0, -0.3, 0.02), 0.8, rgb(255, 40, 75), NEON)
	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = bright
	sparkles.Parent = k.model:FindFirstChildWhichIsA("BasePart")
	k.trail({ bright, gold, bright }, 0.8, 0.6)
	k.light(rgb(255, 205, 80), 13)
end

-- «Комета» за Robux: светящиеся крылья, звезда, двигатели, радужный хвост и звёзды на орбите
function CHAIR_STYLES.comet(k)
	local space, violet, pink, cyan, star = rgb(48, 28, 120), rgb(150, 80, 255), rgb(255, 90, 215), rgb(80, 225, 255), rgb(255, 235, 110)
	k.hover(space, pink, cyan)
	k.egg(V(3.3, 1.6, 3.4), CFrame.new(0, k.top - 0.66, 0.1 + k.fz), space, PLASTIC, 0.08)
	k.egg(V(2.6, 0.72, 2.8), CFrame.new(0, k.top - 0.22, k.fz), violet)
	local f = k.backFrame(10, 1.05)
	k.egg(V(3.0, 4.1, 1.15), f * CFrame.new(0, 1.75, 0.1), space, PLASTIC, 0.08)
	k.egg(V(2.2, 3.2, 0.7), f * CFrame.new(0, 1.65, -0.28), violet)
	k.egg(V(1.4, 0.62, 0.5), f * CFrame.new(0, 2.95, -0.42), pink)
	local rim = {}
	for i = 0, 13 do
		local a = math.rad(i * 360 / 14)
		rim[i + 1] = f * V(math.cos(a) * 1.52, 1.75 + math.sin(a) * 2.05, 0.05)
	end
	k.chain(rim, 0.09, pink, NEON, true)
	-- крылья: пять перьев с каждой стороны, от розового к голубому
	local feather = { pink, rgb(225, 95, 240), violet, rgb(110, 140, 255), cyan }
	for _, s in ipairs({ -1, 1 }) do
		for i, color in ipairs(feather) do
			local a = math.rad(72 - (i - 1) * 24)
			local long = 2.7 - math.abs(i - 2) * 0.32
			local root = f * V(s * 1.25, 2.3 - i * 0.2, 0.45)
			local last = root
			for j = 1, 4 do
				local t = j / 4
				local point = root + V(s * math.cos(a) * long * t, math.sin(a) * long * t + math.sin(t * math.pi) * 0.22, 0.6 * t)
				k.tube(last, point, 0.24 - j * 0.035, color, NEON)
				k.ball(point, 0.48 - j * 0.07, color, NEON)
				last = point
			end
		end
		k.engine(V(s * 1.72, k.top + 0.3, 1.0 + k.fz), 0.4, space, pink)
		k.chain({ V(s * 1.62, k.top + 0.78, 0.3), V(s * 1.62, k.top + 0.78, -0.75) }, 0.2, violet)
	end
	k.star(f * CFrame.new(0, 1.9, 0.78), 0.85, star, rgb(255, 250, 200))
	k.star(f * CFrame.new(0, 4.35, 0.05), 0.62, star, rgb(255, 250, 200))
	-- звёздочки на орбите: их крутит клиент
	for i = 0, 3 do
		local a = math.rad(i * 90)
		local orb = k.piece("Orbit", V(0.4, 0.4, 0.4), CFrame.new(math.cos(a) * 2.7, k.top + 1.2, math.sin(a) * 2.7),
			({ star, pink, cyan, violet })[i + 1], NEON, Enum.PartType.Ball, 0, true)
		orb:SetAttribute("OrbitAngle", i * 90)
		orb:SetAttribute("OrbitRadius", 2.7)
	end
	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = pink
	sparkles.Parent = k.model:FindFirstChildWhichIsA("BasePart")
	k.trail({ rgb(255, 80, 120), rgb(255, 190, 70), rgb(110, 255, 140), cyan, violet }, 0.75, 1.1)
	k.light(violet, 15)
end

School.Styles(CHAIR_STYLES) -- кресла Мира 2

local function buildChairModel(def, origin, seatTop, weldTo)
	local kit = chairKit(origin, seatTop, weldTo)
	CHAIR_STYLES[def.Style](kit)
	return kit.model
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

	local def = currentChair(player, d)
	local old = char:FindFirstChild("Chair")
	if old then
		old:Destroy()
	end
	buildChair(def, hum, hrp).Parent = char

	hum.WalkSpeed = def.Speed
	hum.UseJumpPower = true
	hum.JumpPower = def.Jump
end

-- Открыта ли игроку зона: есть ли у него нужное кресло или любое сильнее
local function zoneOpen(player, d, world, zone)
	local need = zoneChair(world, zone)
	for _, c in ipairs(CHAIRS) do
		if c.Rank >= need.Rank and ownsChair(player, d, c) then
			return true
		end
	end
	return false
end

-- Если игрок едет на кресле слабее, чем нужно зоне, а сильное у него есть, пересаживаем
local function matchChair(player, d)
	local world = activeWorld(player, d)
	local need = zoneChair(world, zoneOf(progress(d, world).Stage + 1))
	if currentChair(player, d).Rank >= need.Rank then return end
	local best = nil
	for _, c in ipairs(CHAIRS) do
		if ownsChair(player, d, c) and c.Rank >= need.Rank and (not best or c.Rank > best.Rank) then
			best = c
		end
	end
	if best then
		d.Equipped = best.Id
		applyChair(player)
		notify(player, { "You are on the %s now: this zone needs it", best.Name }, "good")
	end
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
	return "Player " .. userId
end

local function refreshBoard(world)
	local boardText, recordsStore = courses[world].board, courses[world].records
	if not boardText then return end
	if not recordsStore then
		boardText.Text = "Records will appear once the game is published"
		return
	end
	local ok, pages = pcall(function()
		return recordsStore:GetSortedAsync(true, 10) -- true: меньшее время выше
	end)
	if not ok then
		boardText.Text = "Could not load the records, trying again soon"
		return
	end
	local lines = {}
	for rank, entry in ipairs(pages:GetCurrentPage()) do
		local userId = tonumber(entry.key)
		local name = userId and nameOf(userId) or "?"
		table.insert(lines, string.format("%d.  %s  —  %s", rank, name, formatTime(entry.value / 100)))
	end
	boardText.Text = #lines > 0 and table.concat(lines, "\n") or "Nobody has finished yet. Be the first!"
end

local function submitRecord(player, world, t)
	local recordsStore = courses[world].records
	if not recordsStore then return end
	task.spawn(function()
		local ok, err = pcall(function()
			recordsStore:SetAsync(tostring(player.UserId), math.floor(t * 100))
		end)
		if not ok then
			warn("Не удалось записать рекорд: " .. tostring(err))
		end
		refreshBoard(world)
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
	local isOpen, reason = worldOpen(player, d, worldId)
	if not isOpen then
		local now = os.clock()
		if not lastDoorMsg[player] or now - lastDoorMsg[player] > 3 then
			lastDoorMsg[player] = now
			notify(player, reason or { "World %d «%s» opens soon!", worldId, world.Name }, "bad")
		end
		return
	end
	d.World = worldId
	picked[player] = nil
	setLocation(player, worldId)
	matchChair(player, d)
	refresh(player)
	teleport(player)
	local stage = progress(d, worldId).Stage
	if stage > 0 then
		notify(player, { "Continuing from checkpoint %d", stage }, "good")
	end
end

-- Выдать награду и вернуть сообщение вида «+50 coins». У кого кресло лучше, тому монет больше (Packs)
local function giveReward(player, d, reward)
	local parts: { any } = {}
	if (reward.Coins or 0) > 0 then
		local coins = reward.Coins * packScale(player, d)
		d.Coins += coins
		table.insert(parts, { "+%s coins", fmt(coins) })
	end
	if (reward.Skips or 0) > 0 then
		d.Skips += reward.Skips
		table.insert(parts, { reward.Skips == 1 and "+%d skip" or "+%d skips", reward.Skips })
	end
	return #parts == 2 and { "%s  and  %s", parts[1], parts[2] } or parts[1] or ""
end

local function claimDaily(player)
	local d = profiles[player]
	if not d or not updateDaily(d) then return end
	d.DailyDay += 1
	d.DailyLast = today()
	local text = giveReward(player, d, DAILY_REWARDS[d.DailyDay])
	refresh(player)
	notify(player, { "Day %d:  %s", d.DailyDay, text }, "good")
end

local function claimGift(player)
	local d = profiles[player]
	if not d then return end
	updateGifts(player, d)
	local gift = GIFTS[d.GiftClaimed + 1]
	if not gift or d.GiftSeconds < gift.Minutes * 60 then return end
	d.GiftClaimed += 1
	local text = giveReward(player, d, gift)
	refresh(player)
	notify(player, { "Gift:  %s", text }, "good")
end

-- Пропуск этапа: переносит на следующий чекпоинт без монет и без зачёта времени
local function skipStage(player)
	local d, world = profiles[player], location[player] or 0
	if not d then return end
	if world == 0 then
		notify(player, "Skips only work on the track", "bad")
		return
	end
	local here = progress(d, world)
	local zone = zoneOf(here.Stage + 1)
	if here.Stage >= courses[world].total - 1 then
		notify(player, "You have to beat the last stage yourself!", "bad")
	elseif not zoneOpen(player, d, world, zone) then
		notify(player, { "This zone needs the %s or better", zoneChair(world, zone).Name }, "bad")
	elseif d.Skips <= 0 then
		notify(player, "You are out of skips", "bad")
	else
		d.Skips -= 1
		here.Stage += 1
		picked[player] = nil
		matchChair(player, d)
		runStart[player] = nil
		player:SetAttribute("RunStart", nil)
		refresh(player)
		teleport(player)
		notify(player, { "Stage %d skipped. This run is not timed", here.Stage }, "good")
	end
end

-- Пройти последнюю зону ещё раз: чекпоинты и монетки снова дают монеты
local function replayZone(player)
	local d, world = profiles[player], location[player] or 0
	if not d or world == 0 then return end
	local here = progress(d, world)
	if here.Stage < 1 then return end
	local zone = zoneOf(here.Stage)
	here.Stage = (zone - 1) * CONFIG.ZoneLength
	picked[player] = nil
	runStart[player] = nil
	player:SetAttribute("RunStart", nil)
	refresh(player)
	teleport(player)
	notify(player, { "Zone %d again: collect more coins!", zone }, "good")
end

-- Монетка на трассе. Проверяем, что игрок на этом этапе, рядом с ней и ещё её не брал
local function takeCoin(player, stage, index)
	local d, world = profiles[player], location[player] or 0
	if not d or world == 0 or stage ~= progress(d, world).Stage + 1 or type(index) ~= "number" then return end
	local spots = courses[world].coins[stage]
	local spot = spots and spots[index]
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not spot or not hrp or (hrp.Position - spot).Magnitude > 45 then return end
	picked[player] = picked[player] or {}
	if picked[player][index] then return end
	picked[player][index] = true
	earn(player, d, courses[world].zones[zoneOf(stage)].Coin)
	player:SetAttribute("Coins", d.Coins)
end

local function onStartGate(player, world)
	local d = profiles[player]
	if not d or location[player] ~= world or progress(d, world).Stage ~= 0 or runStart[player] then return end
	runStart[player] = Workspace:GetServerTimeNow()
	player:SetAttribute("RunStart", runStart[player])
end

local function onCheckpoint(player, world, i)
	local d = profiles[player]
	if not d or location[player] ~= world then return end
	local here, total = progress(d, world), courses[world].total
	if i ~= here.Stage + 1 then return end -- только следующий по порядку
	local zone = courses[world].zones[zoneOf(i)]
	if not zoneOpen(player, d, world, zoneOf(i)) then return end -- мимо закрытых ворот не считается

	here.Stage = i
	picked[player] = nil
	local reward = earn(player, d, zone.Reward)

	if i < total and i % CONFIG.ZoneLength == 0 then
		reward += earn(player, d, zone.Bonus)
		matchChair(player, d)
		refresh(player)
		notify(player, { "Zone %d complete!   +%s coins", i // CONFIG.ZoneLength, fmt(reward) }, "good")
		return
	elseif i < total then
		refresh(player)
		notify(player, { "Checkpoint %d/%d   +%s coins", i, total, fmt(reward) }, "good")
		return
	end

	-- ФИНИШ
	here.Wins += 1
	local isFirst = here.Wins == 1
	reward += earn(player, d, WORLDS[world].Finish + (isFirst and WORLDS[world].FirstFinish or 0))
	local praise = isFirst and "FIRST TIME!  " or ""
	local started = runStart[player]
	runStart[player] = nil
	player:SetAttribute("RunStart", nil)

	local msg
	if started then
		local t = Workspace:GetServerTimeNow() - started
		local isRecord = here.BestTime <= 0 or t < here.BestTime
		if isRecord then
			here.BestTime = t
			submitRecord(player, world, t)
		end
		if isRecord and not isFirst then
			praise = "NEW RECORD!  "
		end
		msg = { "FINISH! %s\n%s+%s coins", formatTime(t), praise, fmt(reward) }
	else
		msg = { "FINISH!\n%s+%s coins", praise, fmt(reward) }
	end
	refresh(player)
	notify(player, msg, "finish")

	task.delay(CONFIG.FinishResetDelay, function()
		if profiles[player] == d and here.Stage == total then
			here.Stage = 0
			if location[player] == world then
				picked[player] = nil
				goLobby(player)
			end
			refresh(player)
			local nextWorld = WORLDS[world + 1]
			if isFirst and nextWorld and worldOpen(player, d, world + 1) then
				notify(player, { "World %d «%s» is open! Go through the door", world + 1, nextWorld.Name }, "good")
			end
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
-- Папки трассы, которая строится сейчас: у каждого мира свой набор
local buildWorld = 0
local course, hazards, checkpointsFolder, decor
local movers      -- то, что двигается или исчезает, но само не опасно (мигающие плитки, конвейеры, тросы)
local coinsFolder -- монетки на трассе
local function startCourse(world)
	local function folder(name, parent)
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = parent
		return f
	end
	buildWorld = world
	course = folder(world == 1 and "Course" or "Course" .. world, nil)
	hazards = folder("Hazards", course)
	checkpointsFolder = folder("Checkpoints", course)
	decor = folder("Decor", course)
	movers = folder("Movers", course)
	coinsFolder = folder("Coins", course)
	courses[world].folder = course
end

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

-- Этап строится вдоль оси X от нуля, а потом все его детали разом ставятся на своё место в трассе.
-- parts — детали этапа, pivots — центры моделей, coins — монетки, after — что достроить уже на месте
local building: any = nil
local function newPart(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	if props.CastShadow == nil and p.CanCollide == false and math.min(p.Size.X, p.Size.Y, p.Size.Z) < 1.2 then
		p.CastShadow = false -- тонкие украшения без тени: телефону легче
	end
	p.Parent = parent or course
	if building then
		table.insert(building.parts, p)
	end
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
	-- у построенных миров замок висит, пока игрок не открыл мир: прячет замок и пускает внутрь клиент
	local locked = i > 1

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
	doorText.Text = world.Ready and string.format("WORLD %d\n%s", i, string.upper(world.Name))
		or string.format("WORLD %d\n%s\nSOON", i, string.upper(world.Name))
	doorText.Parent = doorGui

	if locked then
		-- большой навесной замок на двери
		local lockModel = Instance.new("Model")
		lockModel.Name = "Lock"
		lockModel.Parent = door
		door:SetAttribute("World", i)
		local lx = DOOR_X - 0.6
		newPart({ Name = "LockBody", Size = Vector3.new(0.8, 2.6, 3.2), CFrame = CFrame.new(lx, 4, z),
			Color = COLORS.gold, Material = Enum.Material.Metal }, lockModel)
		for _, s in ipairs({ -1, 1 }) do
			newPart({ Name = "Shackle", Size = Vector3.new(0.5, 1.6, 0.5), CFrame = CFrame.new(lx, 6, z + s * 1.05),
				Color = COLORS.metal, Material = Enum.Material.Metal }, lockModel)
		end
		newPart({ Name = "ShackleTop", Size = Vector3.new(0.5, 0.5, 2.6), CFrame = CFrame.new(lx, 6.8, z),
			Color = COLORS.metal, Material = Enum.Material.Metal }, lockModel)
		newPart({ Name = "Keyhole", Size = Vector3.new(0.2, 0.8, 0.4), CFrame = CFrame.new(lx - 0.45, 3.7, z),
			Color = COLORS.dark }, lockModel)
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
sign(titleSign, Enum.NormalId.Left, "OFFICE CHAIR OBBY", Color3.fromRGB(255, 220, 60))

-- Зелёная дорожка от точки появления к двери Мира 1
newPart({
	Name = "Path",
	Size = Vector3.new(DOOR_X - (LOBBY_X1 + 15) - 2, 0.1, 8),
	CFrame = CFrame.new(((LOBBY_X1 + 15) + DOOR_X) / 2 - 1, 0.08, 0),
	Color = COLORS.checkpoint,
	Material = Enum.Material.SmoothPlastic,
	CanCollide = false,
}, lobby)

-- Витрины кресел: Офис вдоль левой стены, Школа напротив неё, лицом друг к другу
local TIER_COLORS = {
	Color3.fromRGB(150, 200, 255),
	Color3.fromRGB(160, 100, 55),
	Color3.fromRGB(230, 40, 60),
	Color3.fromRGB(0, 200, 240),
	Color3.fromRGB(255, 200, 50),
	Color3.fromRGB(190, 90, 255),
}
for world, spot in ipairs({
	{ z = LOBBY_Z1 + 12, face = 1, color = Color3.fromRGB(130, 80, 220), title = "CHAIR SHOP" },
	{ z = 58, face = -1, color = Color3.fromRGB(50, 120, 230), title = "SCHOOL CHAIRS" },
}) do
	local list = {}
	for _, def in ipairs(CHAIRS) do
		if def.World == world then
			table.insert(list, def)
		end
	end
	newPart({
		Name = "ShowroomCarpet",
		Size = Vector3.new(16 * #list + 8, 0.1, 16),
		CFrame = CFrame.new(lobbyCX, 0.06, spot.z),
		Color = spot.color,
		Material = Enum.Material.Fabric,
		CanCollide = false,
	}, lobby)
	local shopSign = newPart({
		Name = "ShopSign",
		Size = Vector3.new(60, 6, 1),
		CFrame = CFrame.new(lobbyCX, 13, spot.z - spot.face * 10),
		Color = spot.color,
		Material = Enum.Material.SmoothPlastic,
	}, lobby)
	sign(shopSign, spot.face == 1 and Enum.NormalId.Back or Enum.NormalId.Front, spot.title, COLORS.gold)
	for _, sx in ipairs({ -1, 1 }) do
		newPart({ Name = "SignPost", Size = Vector3.new(1, 10, 1), CFrame = CFrame.new(lobbyCX + sx * 27, 5, spot.z - spot.face * 10), Color = spot.color }, lobby)
	end

	for i, def in ipairs(list) do
		local x = lobbyCX + (i - (#list + 1) / 2) * 16 * spot.face
		local tierColor = TIER_COLORS[i] or COLORS.dark
		local pedestal = newPart({
			Name = "Pedestal",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, 7, 7),
			CFrame = CFrame.new(x, 0.5, spot.z) * VERTICAL,
			Color = tierColor,
			Material = Enum.Material.SmoothPlastic,
		}, lobby)
		newPart({
			Name = "PedestalRing",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 7.6, 7.6),
			CFrame = CFrame.new(x, 0.9, spot.z) * VERTICAL,
			Color = tierColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
		}, lobby)
		-- кресло смотрит в центр лобби
		local origin = CFrame.new(x, 1, spot.z) * CFrame.Angles(0, spot.face == 1 and math.pi or 0, 0)
		local chair = buildChairModel(def, origin, 1.8, nil)
		chair.Name = "Display_" .. def.Id
		chair.Parent = lobby

		local priceText = def.Pass and "Exclusive" or def.Price == 0 and "Free" or (fmt(def.Price) .. " coins")
		label(pedestal, string.format("%s\n%s\nCoins ×%s", def.Name, priceText, tostring(def.Coins)),
			(def.Price == 0 and not def.Pass) and WHITE or COLORS.gold, 10.5, 9, 3.5)

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Open shop"
		prompt.ObjectText = def.Name
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = pedestal
		prompt.Triggered:Connect(function(plr)
			openShopRemote:FireClient(plr, world)
		end)
	end
end

-- Доски рекордов: Мир 1 в левом переднем углу, Мир 2 у правой стены
for world, at in ipairs({
	CFrame.new(LOBBY_X2 - 3, 9.5, LOBBY_Z1 + 30),
	CFrame.new(-120, 9.5, LOBBY_Z2 - 3) * CFrame.Angles(0, math.rad(-90), 0),
}) do
	local board = newPart({
		Name = "RecordsBoard",
		Size = Vector3.new(1, 15, 28),
		CFrame = at,
		Color = Color3.fromRGB(30, 40, 90),
		Material = Enum.Material.SmoothPlastic,
	}, lobby)
	newPart({
		Name = "BoardFrame",
		Size = Vector3.new(0.8, 16, 29),
		CFrame = at * CFrame.new(0.3, 0, 0),
		Color = COLORS.gold,
		Material = Enum.Material.Neon,
	}, lobby)
	local gui = surfaceGui(board, Enum.NormalId.Left, 450) -- смотрит на игроков в лобби
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 0.17)
	title.BackgroundTransparency = 1
	title.TextScaled = true
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = COLORS.gold
	title.Text = "BEST TIME · WORLD " .. world
	title.Parent = gui
	local boardText = Instance.new("TextLabel")
	boardText.Size = UDim2.fromScale(0.9, 0.78)
	boardText.Position = UDim2.fromScale(0.05, 0.2)
	boardText.BackgroundTransparency = 1
	boardText.TextScaled = true
	boardText.Font = Enum.Font.GothamBold
	boardText.TextColor3 = WHITE
	boardText.TextXAlignment = Enum.TextXAlignment.Left
	boardText.TextYAlignment = Enum.TextYAlignment.Top
	boardText.AutoLocalize = false -- здесь имена игроков, их переводить нельзя
	boardText.Text = "Loading..."
	boardText.Parent = gui
	courses[world].board = boardText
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
	t.Text = "TODAY'S TASK:\nroll to the finish\non a chair!"
	t.Parent = gui
end

-- расстановка у правой и задней стены
-- столы вдоль правой стены: мониторы светят в лобби, кресла стоят перед ними
desk(Vector3.new(-200, 0, 91), math.pi)
desk(Vector3.new(-186, 0, 91), math.pi)
desk(Vector3.new(-172, 0, 91), math.pi)
whiteboard(Vector3.new(-152, 0, 97))
cooler(Vector3.new(-226, 0, 35))
coffeeStation(Vector3.new(-226, 0, -25))
printer(Vector3.new(-226, 0, 55))
cabinet(Vector3.new(-226, 0, 68))
cabinet(Vector3.new(-226, 0, 71))
plant(Vector3.new(LOBBY_X1 + 5, 0, LOBBY_Z1 + 5))
plant(Vector3.new(LOBBY_X1 + 5, 0, LOBBY_Z2 - 5))
plant(Vector3.new(-141, 0, 95))
plant(Vector3.new(-105, 0, -55))

----------------------------------------------------------------
-- ДЕТАЛИ ТРАССЫ: из них собираются этапы обоих миров
----------------------------------------------------------------
startCourse(1)
-- «курсор»: где начинается следующий кусок трассы и на какой высоте пол
local cx, cy = 0, 0
local buildingStage = 1

local function stageTheme()
	local zone = courses[buildWorld].zones[zoneOf(buildingStage)]
	return zone.Themes[(buildingStage - 1) % #zone.Themes + 1]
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
		-- обычный пол: рисунок зоны (по нему видно скорость), яркие полосы по краям и бортик снизу
		local pattern = courses[buildWorld].zones[zoneOf(buildingStage)].Pattern
		local light = theme.floor:Lerp(Color3.new(1, 1, 1), theme.floor.G < 0.4 and 0.12 or 0.38)
		local function tile(x, z, sizeX, sizeZ, color, material)
			newPart({
				Name = "FloorTile", Size = Vector3.new(sizeX, 0.04, sizeZ), CFrame = CFrame.new(cx + x, cy, z), Color = color or light,
				Material = material or Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false,
			}, decor)
		end
		local rows = math.max(1, math.floor(len / 8 + 0.5))
		local step = len / rows
		if type(pattern) == "function" then -- свой рисунок мира
			pattern(tile, len, width, theme, light)
		elseif pattern == "stripes" then -- ковровые полосы поперёк
			for row = 1, rows, 2 do
				tile((row - 0.5) * step, 0, step * 0.6, width - 6)
			end
		elseif pattern == "planks" then -- доски вдоль дороги
			for k = -2, 2 do
				tile(len / 2, k * width / 5.4, len, width / 5.4 - 1.2, k % 2 == 0 and light or theme.floor:Lerp(theme.trim, 0.18))
			end
		elseif pattern == "grid" then -- светящаяся сетка
			for row = 1, rows do
				tile((row - 0.5) * step, 0, 0.35, width - 2, theme.trim, Enum.Material.Neon)
			end
			for k = -1, 1 do
				tile(len / 2, k * width / 4, len, 0.35, theme.trim, Enum.Material.Neon)
			end
		elseif pattern == "dots" then -- круги
			for row = 1, rows do
				for k = -1, 1 do
					newPart({
						Name = "FloorTile", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.05, 6, 6),
						CFrame = CFrame.new(cx + (row - 0.5) * step, cy, (k + (row % 2 == 0 and 0.25 or -0.25)) * width / 3.4) * CFrame.Angles(0, 0, math.rad(90)),
						Color = light, Material = Enum.Material.SmoothPlastic, CanCollide = false, CastShadow = false,
					}, decor)
				end
			end
		else -- клетка
			local cols = math.max(1, math.floor(width / 8 + 0.5))
			for row = 1, rows do
				for c = 1, cols do
					if (row + c) % 2 == 0 then
						tile((row - 0.5) * step, (c - 0.5) * width / cols - width / 2, step, width / cols)
					end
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
-- каждая третья разлита на всю ширину, её надо перепрыгнуть (easy = true убирает такие)
local function puddles(len, count, easy)
	local startX = cx
	slab(len)
	local step = len / (count + 1)
	local spacing = 13
	for i = 1, count do
		local px = startX + step * i
		if i % 3 == 0 and not easy then
			hazard({
				Name = "Coffee",
				Size = Vector3.new(4.5, 0.6, W),
				CFrame = CFrame.new(px, cy + 0.3, 0),
				Color = COLORS.coffee,
				Material = Enum.Material.SmoothPlastic,
				Transparency = 0.1,
			})
		else
			local n = (i % 2 == 1) and 3 or 2
			if not easy then
				n = (i % 3 == 1) and 4 or 3
			end
			for k = 1, n do
				hazard({
					Name = "Coffee",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(0.6, 9, 9),
					CFrame = CFrame.new(px, cy + 0.3, (k - (n + 1) / 2) * (easy and 17 or spacing)) * VERTICAL,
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

-- Стеклянные перегородки: в каждой один проход, искать его надо то слева, то справа
local function maze(rows, opening)
	local startX = cx
	slab(rows * 17 + 6)
	local spots = { -13, 13, 0, 15, -15 }
	for r = 1, rows do
		local px = startX + r * 17 - 6
		local z = spots[(r - 1) % #spots + 1]
		local function wall(z0, z1)
			if z1 - z0 < 1 then return end
			newPart({
				Name = "Partition",
				Size = Vector3.new(1.2, 8, z1 - z0),
				CFrame = CFrame.new(px, cy + 4, (z0 + z1) / 2),
				Color = COLORS.glass,
				Material = Enum.Material.Glass,
				Transparency = 0.35, -- сквозь стекло видно, и камера в него не упирается
			})
			for _, y in ipairs({ 0.3, 8.2 }) do
				newPart({
					Name = "PartitionFrame",
					Size = Vector3.new(1.5, 0.5, z1 - z0),
					CFrame = CFrame.new(px, cy + y, (z0 + z1) / 2),
					Color = stageTheme().trim,
					CanCollide = false,
				}, decor)
			end
		end
		wall(-W / 2, z - opening / 2)
		wall(z + opening / 2, W / 2)
		-- колонны по краям прохода видно издалека
		for _, side in ipairs({ -1, 1 }) do
			newPart({
				Name = "DoorPost",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(9.2, 1.4, 1.4),
				CFrame = CFrame.new(px, cy + 4.6, z + side * opening / 2) * VERTICAL,
				Color = COLORS.checkpoint,
				Material = Enum.Material.Neon,
				CanCollide = false,
			}, decor)
		end
	end
end

-- Низкие барьеры на всю ширину: перепрыгнуть
local function hurdles(len, count)
	local startX = cx
	slab(len)
	local step = len / (count + 0.5)
	for i = 1, count do
		local px = startX + step * (i - 0.2)
		hazard({
			Name = "Hurdle",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(W, 1.5, 1.5),
			CFrame = CFrame.new(px, cy + 0.75, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = COLORS.danger,
			Material = Enum.Material.SmoothPlastic,
		})
		for z = -20, 20, 8 do
			newPart({
				Name = "HurdleStripe",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(3, 1.6, 1.6),
				CFrame = CFrame.new(px, cy + 0.75, z) * CFrame.Angles(0, math.rad(90), 0),
				Color = Color3.new(1, 1, 1),
				CanCollide = false,
			}, decor)
		end
	end
end

-- Горки: просто прокатиться
local function hills(count)
	for _ = 1, count do
		local startX = cx
		slab(34)
		local function slope(x, angle)
			local w = Instance.new("WedgePart")
			w.Name = "Hill"
			w.Anchored = true
			w.TopSurface = Enum.SurfaceType.Smooth
			w.BottomSurface = Enum.SurfaceType.Smooth
			w.Size = Vector3.new(W - 6, 3.5, 11)
			w.CFrame = CFrame.new(x, cy + 1.75, 0) * CFrame.Angles(0, math.rad(angle), 0)
			w.Color = stageTheme().trim
			w.Material = Enum.Material.SmoothPlastic
			w.Parent = course
			table.insert(building.parts, w)
		end
		slope(startX + 9.5, 90)
		newPart({
			Name = "Hill",
			Size = Vector3.new(6, 3.5, W - 6),
			CFrame = CFrame.new(startX + 18, cy + 1.75, 0),
			Color = stageTheme().trim,
			Material = Enum.Material.SmoothPlastic,
		})
		slope(startX + 26.5, -90)
	end
end

-- Батуты: наехал и взлетел на площадку выше
local function bouncers(count, rise)
	for _ = 1, count do
		local startX = cx
		slab(18)
		for lane = -1, 1 do
			local z = lane * W / 3
			newPart({
				Name = "BouncerRing",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.5, 12, 12),
				CFrame = CFrame.new(startX + 11.5, cy + 0.2, z) * VERTICAL,
				Color = Color3.new(1, 1, 1),
				CanCollide = false,
			}, decor)
			local pad = newPart({
				Name = "Bouncer",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.6, 10.5, 10.5),
				CFrame = CFrame.new(startX + 11.5, cy + 0.3, z) * VERTICAL,
				Color = Color3.fromRGB(255, 90, 200),
				Material = Enum.Material.Neon,
				CanCollide = false,
			}, movers)
			pad:SetAttribute("Kind", "Bouncer")
			pad:SetAttribute("Power", math.sqrt(2 * 196.2 * (rise + 5))) -- хватает подняться на 5 выше площадки
		end
		cx += 4
		cy += rise
		deskLegs(slab(26, { name = "Desk", color = COLORS.desk, material = Enum.Material.Wood }))
	end
end

-- Рулоны бумаги катятся навстречу по трём дорожкам, по очереди (period: за сколько секунд проезжают этап)
local function rollers(len, period)
	local startX = cx
	slab(len)
	local travel = len - 8
	local perLane = math.max(1, math.floor(travel / 30 + 0.5))
	for lane = -1, 1 do
		for k = 1, perLane do
			local base = CFrame.new(startX + len - 3, cy + 2.1, lane * W / 3) * CFrame.Angles(0, math.rad(90), 0)
			local roll = hazard({
				Name = "Roller",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(10.5, 4.2, 4.2),
				CFrame = base,
				Color = COLORS.danger,
				Material = Enum.Material.SmoothPlastic,
			})
			local core = newPart({
				Name = "RollerCore",
				Size = Vector3.new(11, 2.2, 2.2),
				CFrame = base,
				Color = Color3.new(1, 1, 1),
				CanCollide = false,
			}, movers)
			for _, part in ipairs({ roll, core }) do
				part:SetAttribute("Kind", "Roller")
				part:SetAttribute("Dist", travel)
				part:SetAttribute("Period", period)
				part:SetAttribute("Phase", (k - 1) / perLane + (lane + 1) / 3 / perLane)
			end
		end
	end
	-- «принтер», из которого выезжают рулоны
	for _, side in ipairs({ -1, 1 }) do
		newPart({ Name = "PrinterPost", Size = Vector3.new(3, 9, 2), CFrame = CFrame.new(startX + len - 2, cy + 4.5, side * (W / 2 + 1)),
			Color = Color3.fromRGB(235, 238, 245), CanCollide = false }, decor)
	end
	newPart({ Name = "PrinterTop", Size = Vector3.new(4, 3, W + 4), CFrame = CFrame.new(startX + len - 2, cy + 9.5, 0),
		Color = Color3.fromRGB(235, 238, 245), CanCollide = false }, decor)
	newPart({ Name = "PrinterLight", Size = Vector3.new(0.2, 0.5, W - 4), CFrame = CFrame.new(startX + len - 4.1, cy + 8.7, 0),
		Color = Color3.fromRGB(90, 230, 120), Material = Enum.Material.Neon, CanCollide = false }, decor)
end

-- Платформы ездят поперёк трассы и везут с собой
local function ferry(count, amplitude, period)
	for k = 1, count do
		cx += 4
		local plate = newPart({
			Name = "Ferry",
			Size = Vector3.new(12, 1.6, 18),
			CFrame = CFrame.new(cx + 6, cy - 0.8, 0),
			Color = Color3.fromRGB(255, 205, 60),
			Material = Enum.Material.SmoothPlastic,
		}, movers)
		plate:SetAttribute("Kind", "Ferry")
		plate:SetAttribute("Amplitude", amplitude)
		plate:SetAttribute("Period", period)
		plate:SetAttribute("Phase", k * 0.3)
		-- рельс показывает, докуда доедет платформа
		newPart({ Name = "FerryRail", Size = Vector3.new(1.2, 0.8, 2 * amplitude + 18), CFrame = CFrame.new(cx + 6, cy - 2.4, 0),
			Color = COLORS.metal, Material = Enum.Material.Metal, CanCollide = false }, decor)
		cx += 12
	end
	cx += 4
end

----------------------------------------------------------------
-- НОВЫЕ ЛОВУШКИ. Так же, как старые, строятся от «курсора» cx, cy вдоль оси X.
-- Детали внутри движущейся детали (rider) ездят вместе с ней.
----------------------------------------------------------------
local make = {}
do
	local G = 196.2 -- сила тяжести в Roblox
	local function desk(len, opts)
		opts = opts or {}
		local part = slab(len, { name = "Desk", width = opts.width, color = opts.color or COLORS.desk, material = opts.material or Enum.Material.Wood })
		if not opts.bare then
			deskLegs(part)
		end
		return part
	end
	local function kind(part, name, attributes)
		part:SetAttribute("Kind", name)
		for k, v in pairs(attributes or {}) do
			part:SetAttribute(k, v)
		end
		return part
	end
	-- стрелка-уголок на полу или на горке; c — место, остриём вдоль +X
	local function chevron(c, size, color)
		for _, side in ipairs({ -1, 1 }) do
			newPart({ Name = "Arrow", Size = Vector3.new(size, 0.08, size * 0.28), Color = color, Material = Enum.Material.Neon, CanCollide = false,
				CFrame = c * CFrame.new(0, 0, side * size * 0.33) * CFrame.Angles(0, math.rad(45) * side, 0) }, decor)
		end
	end
	make.chevron = chevron

	-- Монетка на трассе; y — высота центра
	function make.coin(x, y, z)
		local stageCoins = building.coins
		if #stageCoins >= CONFIG.CoinsPerStage then return end
		local c = newPart({ Name = "Coin", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 3.4, 3.4), CFrame = CFrame.new(x, y, z),
			Color = Color3.fromRGB(255, 200, 40), Material = Enum.Material.SmoothPlastic, CanCollide = false, CanTouch = false, CanQuery = false,
			CastShadow = false }, coinsFolder)
		newPart({ Name = "CoinInner", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.75, 2.2, 2.2), CFrame = CFrame.new(x, y, z),
			Color = Color3.fromRGB(255, 238, 120), Material = Enum.Material.Neon, CanCollide = false, CanTouch = false, CanQuery = false,
			CastShadow = false }, c)
		table.insert(stageCoins, c)
		c:SetAttribute("Stage", buildingStage)
		c:SetAttribute("Index", #stageCoins)
	end
	-- дорожка из монеток по дуге прыжка
	local function coinArc(x, y, z, length, height, count)
		for k = 1, count do
			local t = k / (count + 1)
			make.coin(x + length * t, y + 2.6 + height * 4 * t * (1 - t), z)
		end
	end

	-- Табличка над началом этапа: коротко, что здесь делать
	function make.hint(text)
		local x = cx + 3
		for _, sz in ipairs({ -1, 1 }) do
			newPart({ Name = "HintPost", Size = Vector3.new(1.2, 20, 1.2), CFrame = CFrame.new(x, cy + 10, sz * (W / 2 + 1)), Color = COLORS.metal,
				Material = Enum.Material.Metal, CanCollide = false }, decor)
		end
		newPart({ Name = "HintBeam", Size = Vector3.new(1, 1, W + 3), CFrame = CFrame.new(x, cy + 20, 0), Color = COLORS.metal,
			Material = Enum.Material.Metal, CanCollide = false }, decor)
		local board = newPart({ Name = "HintBoard", Size = Vector3.new(0.6, 5, 28), CFrame = CFrame.new(x - 0.8, cy + 17.2, 0),
			Color = COLORS.dark, CanCollide = false }, decor)
		newPart({ Name = "HintFrame", Size = Vector3.new(0.5, 5.8, 28.8), CFrame = CFrame.new(x - 0.6, cy + 17.2, 0),
			Color = stageTheme().trim, Material = Enum.Material.Neon, CanCollide = false }, decor)
		sign(board, Enum.NormalId.Left, text, Color3.fromRGB(255, 235, 120))
	end

	-- Угадай дверь: в каждой стене три двери, открывается только одна
	function make.doors(rows)
		local startX = cx
		slab(rows * 24 + 8)
		local colors = { Color3.fromRGB(255, 95, 120), Color3.fromRGB(70, 150, 255), Color3.fromRGB(255, 190, 40) }
		for r = 1, rows do
			local px = startX + r * 24 - 8
			local good = math.random(-1, 1)
			for _, wall in ipairs({ { -W / 2, -21 }, { -11, -5 }, { 5, 11 }, { 21, W / 2 } }) do
				newPart({ Name = "DoorWall", Size = Vector3.new(1.6, 9, wall[2] - wall[1]), CFrame = CFrame.new(px, cy + 4.5, (wall[1] + wall[2]) / 2),
					Color = Color3.fromRGB(245, 245, 250) })
			end
			newPart({ Name = "DoorWall", Size = Vector3.new(1.6, 4, W), CFrame = CFrame.new(px, cy + 11, 0), Color = Color3.fromRGB(245, 245, 250) })
			newPart({ Name = "DoorTrim", Size = Vector3.new(2.2, 0.8, W + 0.6), CFrame = CFrame.new(px, cy + 13.3, 0), Color = stageTheme().trim, CanCollide = false }, decor)
			for k = -1, 1 do
				local door = kind(newPart({ Name = "Door", Size = Vector3.new(0.9, 9, 10), CFrame = CFrame.new(px, cy + 4.5, k * 16),
					Color = colors[(r + k) % 3 + 1] }, movers), "Door", { Real = k == good })
				newPart({ Name = "DoorPanel", Size = Vector3.new(1.1, 6.6, 7), CFrame = CFrame.new(px, cy + 4.8, k * 16),
					Color = colors[(r + k) % 3 + 1]:Lerp(Color3.new(1, 1, 1), 0.35), CanCollide = false }, door)
				newPart({ Name = "DoorKnob", Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2), CFrame = CFrame.new(px - 0.8, cy + 4.3, k * 16 + 3.8),
					Color = Color3.fromRGB(255, 225, 120), CanCollide = false }, door)
			end
		end
	end

	-- Огромная клавиатура: клавиша проваливается через hold секунд после того, как на неё наехали.
	-- holes = true убирает часть клавиш
	function make.keys(rows, hold, holes)
		local size, step = 10.4, 12.2
		local colors = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 170, 190), Color3.fromRGB(150, 215, 255), Color3.fromRGB(255, 225, 130) }
		for row = 1, rows do
			cx += step - size
			for k = 1, 4 do
				if not (holes and (row * 3 + k * 5) % 4 == 0) then
					local at = CFrame.new(cx + size / 2, cy - 0.9, (k - 2.5) * step)
					local color = colors[(row * 2 + k) % #colors + 1]
					local key = kind(newPart({ Name = "FallTile", Size = Vector3.new(size, 1.8, size), CFrame = at,
						Color = color:Lerp(COLORS.dark, 0.25) }, movers), "FallTile", { Hold = hold })
					newPart({ Name = "KeyCap", Size = Vector3.new(size - 2, 0.3, size - 2), CFrame = at * CFrame.new(0, 0.85, 0), Color = color,
						CanCollide = false }, key)
				end
			end
			cx += size
		end
		cx += step - size
	end

	-- Погоня: огромный рулон катится следом; build строит препятствия по дороге.
	-- speed — скорость рулона, delay — фора в секундах
	function make.chase(speed, delay, build)
		local startX, startY = cx, cy
		slab(22)
		chevron(CFrame.new(startX + 14, cy + 0.06, 0), 6, Color3.fromRGB(255, 70, 70))
		build()
		local at = CFrame.new(startX + 3, startY + 22, 0) * CFrame.Angles(0, math.rad(90), 0)
		local roll = kind(hazard({ Name = "Chaser", Shape = Enum.PartType.Cylinder, Size = Vector3.new(W - 4, 12, 12), CFrame = at,
			Color = Color3.fromRGB(248, 244, 232), Material = Enum.Material.SmoothPlastic }), "Chaser",
			{ Speed = speed, Delay = delay, Drop = 16, Trigger = 12, Dist = cx - startX - 9 })
		for k = 0, 3 do -- полосы, чтобы было видно, как он катится
			newPart({ Name = "ChaserStripe", Size = Vector3.new(W - 3.6, 0.6, 1.6), CFrame = at * CFrame.Angles(math.rad(k * 90), 0, 0) * CFrame.new(0, 5.8, 0),
				Color = COLORS.danger, CanCollide = false }, roll)
		end
		for _, side in ipairs({ -1, 1 }) do
			newPart({ Name = "ChaserCap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 5, 5), CFrame = at * CFrame.new(side * (W / 2 - 1.9), 0, 0),
				Color = Color3.fromRGB(150, 105, 65), CanCollide = false }, roll)
			newPart({ Name = "ChaserPost", Size = Vector3.new(2, 30, 2), CFrame = CFrame.new(startX + 3, startY + 14, side * (W / 2 + 1.5)),
				Color = COLORS.metal, Material = Enum.Material.Metal, CanCollide = false }, decor)
		end
		newPart({ Name = "ChaserBeam", Size = Vector3.new(2, 2, W + 5), CFrame = CFrame.new(startX + 3, startY + 29.5, 0),
			Color = COLORS.danger, CanCollide = false }, decor)
	end

	-- Пушка: наехал на круг и полетел через пропасть dist, на rise выше
	function make.cannon(dist, rise, lanes)
		local startX, startY = cx, cy
		slab(24)
		local apex = 17
		local up = math.sqrt(2 * G * (rise + apex))
		local flight = up / G + math.sqrt(2 * apex / G)
		local forward = (6 + dist + 15) / flight
		for _, lane in ipairs(lanes or { -1, 0, 1 }) do
			local z = lane * W / 3
			newPart({ Name = "CannonRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 13, 13), CFrame = CFrame.new(startX + 18, cy + 0.2, z) * VERTICAL,
				Color = Color3.new(1, 1, 1), CanCollide = false }, decor)
			kind(newPart({ Name = "Cannon", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 11.5, 11.5), CFrame = CFrame.new(startX + 18, cy + 0.3, z) * VERTICAL,
				Color = Color3.fromRGB(60, 220, 255), Material = Enum.Material.Neon, CanCollide = false }, movers), "Cannon",
				{ Power = up, Forward = forward, Time = flight })
			chevron(CFrame.new(startX + 17, cy + 0.68, z), 4, Color3.new(1, 1, 1))
			chevron(CFrame.new(startX + 20, cy + 0.68, z), 4, Color3.new(1, 1, 1))
		end
		for k = 1, 4 do
			local t = flight * k / 5
			make.coin(startX + 18 + forward * t, startY + 3 + up * t - G / 2 * t * t, 0)
		end
		cx += dist
		cy += rise
		desk(30)
	end

	-- Трюк: полоса ускорения, а в конце одна пушка посередине
	function make.stunt(dist)
		local startX = cx
		slab(30)
		kind(newPart({ Name = "Boost", Size = Vector3.new(16, 0.2, W - 8), CFrame = CFrame.new(startX + 14, cy + 0.1, 0), Color = Color3.fromRGB(70, 235, 130),
			Material = Enum.Material.Neon, Transparency = 0.25, CanCollide = false }, movers), "Boost", { Mult = 2.1, Time = 1 })
		for k = 0, 2 do
			for _, z in ipairs({ -14, 0, 14 }) do
				chevron(CFrame.new(startX + 9 + k * 5, cy + 0.26, z), 5, Color3.new(1, 1, 1))
			end
		end
		make.cannon(dist, 0, { 0 })
	end

	-- Горка: катишься вниз с разгоном push и объезжаешь столбы. drop — на сколько спускаемся
	function make.slide(len, drop, push, rows)
		slab(12)
		local long, tilt = math.sqrt(len * len + drop * drop), math.atan2(drop, len)
		local width = W - 6
		local mid = CFrame.new(cx + len / 2, cy - drop / 2, 0) * CFrame.Angles(0, 0, -tilt)
		local belt = newPart({ Name = "Slide", Size = Vector3.new(long + 1.2, 2, width), CFrame = mid * CFrame.new(0, -1, 0), Color = stageTheme().floor }, movers)
		kind(belt, "Conveyor", { Push = Vector3.new(math.cos(tilt), -math.sin(tilt), 0) * push })
		for _, side in ipairs({ -1, 1 }) do
			newPart({ Name = "Rail", Size = Vector3.new(long, 3.4, 1.4), CFrame = mid * CFrame.new(0, 0.7, side * width / 2), Color = stageTheme().trim })
		end
		for x = -long / 2 + 6, long / 2 - 4, 12 do
			for _, z in ipairs({ -11, 11 }) do
				chevron(mid * CFrame.new(x, 0.05, z), 6, stageTheme().trim)
			end
		end
		local lanes = { { -13, 0 }, { 0, 13 }, { -13, 13 }, { -7, 7 } }
		for row = 1, rows do
			local x = -long / 2 + long * row / (rows + 0.8)
			for _, z in ipairs(lanes[(row - 1) % #lanes + 1]) do
				local at = mid * CFrame.new(x, 0, z)
				hazard({ Name = "Pole", Shape = Enum.PartType.Cylinder, Size = Vector3.new(7, 3.6, 3.6), CFrame = CFrame.new(at.Position + Vector3.new(0, 3, 0)) * VERTICAL,
					Color = COLORS.danger, Material = Enum.Material.SmoothPlastic })
				newPart({ Name = "PoleStripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 3.7, 3.7), CFrame = CFrame.new(at.Position + Vector3.new(0, 4, 0)) * VERTICAL,
					Color = Color3.new(1, 1, 1), CanCollide = false }, decor)
			end
			local free = ({ 13, -13, 0, 0 })[(row - 1) % 4 + 1]
			local spot = (mid * CFrame.new(x, 0, free)).Position
			make.coin(spot.X, spot.Y + 2.8, spot.Z)
		end
		cx += len
		cy -= drop
		slab(16)
	end

	-- Вентиляция: поток воздуха держит в воздухе, перелетаешь от одного к другому
	function make.vents(count, spacing, rise)
		slab(16)
		for k = 1, count do
			local x = cx + spacing * (k - 0.5) + 1
			local z = ({ 0, 6, 0, -6 })[(k - 1) % 4 + 1] -- потоки стоят почти вплотную: в промежутке падаешь
			local top, bottom = cy + rise * k + 2, cy - 16
			local vent = kind(newPart({ Name = "Vent", Shape = Enum.PartType.Cylinder, Size = Vector3.new(top - bottom, 17, 17),
				CFrame = CFrame.new(x, (top + bottom) / 2, z) * VERTICAL, Color = Color3.fromRGB(190, 240, 255), Material = Enum.Material.SmoothPlastic,
				Transparency = 0.82, CanCollide = false, CastShadow = false }, movers), "Vent")
			local wind = Instance.new("ParticleEmitter")
			wind.Rate = 9
			wind.Lifetime = NumberRange.new(1, 1.4)
			wind.Speed = NumberRange.new(16, 22)
			wind.EmissionDirection = Enum.NormalId.Right
			wind.Size = NumberSequence.new(0.7)
			wind.Transparency = NumberSequence.new(0.3, 1)
			wind.Parent = vent
			newPart({ Name = "FanRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.4, 19, 19), CFrame = CFrame.new(x, bottom - 1.4, z) * VERTICAL,
				Color = stageTheme().trim, CanCollide = false }, decor)
			newPart({ Name = "FanHole", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.5, 16, 16), CFrame = CFrame.new(x, bottom - 1.3, z) * VERTICAL,
				Color = COLORS.dark, CanCollide = false }, decor)
			local fan = Instance.new("Model")
			fan.Name = "Fan"
			for b = 0, 2 do
				newPart({ Name = "FanBlade", Size = Vector3.new(14, 0.3, 2.6), CFrame = CFrame.new(x, bottom + 0.1, z) * CFrame.Angles(0, math.rad(b * 60), 0),
					Color = Color3.fromRGB(225, 235, 245), CanCollide = false }, fan)
			end
			fan.WorldPivot = CFrame.new(x, bottom, z)
			fan:SetAttribute("SpinSpeed", 420)
			fan.Parent = decor
			building.pivots[fan] = fan.WorldPivot
			make.coin(x, top + 0.5, z)
			make.coin(x, top - 5, z)
		end
		cx += count * spacing + 3
		cy += count * rise
		slab(18)
	end

	-- Винтовая лестница вокруг огромной кружки: полтора оборота
	function make.spiral(rise, dir)
		slab(10)
		local steps, radius = 19, 19
		local center = cx + radius + 8
		local top = (steps - 1) * rise
		newPart({ Name = "MugBody", Shape = Enum.PartType.Cylinder, Size = Vector3.new(top + 22, 20, 20), CFrame = CFrame.new(center, cy + top / 2 - 5, 0) * VERTICAL,
			Color = Color3.fromRGB(255, 255, 255), CanCollide = false }, decor)
		for k = 0, 2 do
			newPart({ Name = "MugStripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(3.4, 20.3, 20.3), CFrame = CFrame.new(center, cy + top * k / 2, 0) * VERTICAL,
				Color = PASTEL[k + 1], CanCollide = false }, decor)
		end
		newPart({ Name = "Coffee", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 18, 18), CFrame = CFrame.new(center, cy + top + 6.1 - 0.05, 0) * VERTICAL,
			Color = COLORS.coffee, CanCollide = false }, decor)
		for k = 0, steps - 1 do
			local around = CFrame.new(center, cy + k * rise, 0) * CFrame.Angles(0, math.pi + dir * math.rad(30) * k, 0)
			newPart({ Name = "Step", Size = Vector3.new(14, 1.6, 7.4), CFrame = around * CFrame.new(radius, -0.8, 0), Color = PASTEL[k % #PASTEL + 1] })
			newPart({ Name = "StepEdge", Size = Vector3.new(14.4, 0.6, 7.8), CFrame = around * CFrame.new(radius, -1.8, 0), Color = Color3.new(1, 1, 1), CanCollide = false }, decor)
			if k % 3 == 1 then
				local p = (around * CFrame.new(radius, 0, 0)).Position
				make.coin(p.X, p.Y + 3, p.Z)
			end
		end
		cx = center + radius + 8
		cy += top
	end

	-- Грузовые лифты: по два рядом, ходят по очереди
	function make.lift(count, rise)
		for _ = 1, count do
			cx += 2
			for side = 0, 1 do
				local at = CFrame.new(cx + 9, cy - 0.8, side == 0 and -12.5 or 12.5)
				local plate = kind(newPart({ Name = "Lift", Size = Vector3.new(18, 1.6, 21), CFrame = at, Color = Color3.fromRGB(255, 205, 60),
					Material = Enum.Material.DiamondPlate }, movers), "Lift", { Rise = rise, Period = 7, Phase = side * 0.5 })
				newPart({ Name = "LiftEdge", Size = Vector3.new(18.4, 0.7, 21.4), CFrame = at * CFrame.new(0, -0.6, 0), Color = COLORS.dark, CanCollide = false }, plate)
				newPart({ Name = "LiftRail", Size = Vector3.new(1.4, rise + 14, 1.4), CFrame = at * CFrame.new(0, rise / 2 - 5, (side == 0 and -1 or 1) * 11.4),
					Color = COLORS.metal, Material = Enum.Material.Metal, CanCollide = false }, decor)
			end
			make.coin(cx + 9, cy + rise + 3, -12.5)
			make.coin(cx + 9, cy + rise + 3, 12.5)
			cx += 20
			cy += rise
			slab(20)
		end
	end

	local function crate(c, size, colorIndex)
		local colors = { Color3.fromRGB(215, 165, 105), Color3.fromRGB(200, 145, 85), Color3.fromRGB(228, 182, 125) }
		newPart({ Name = "Crate", Size = size, CFrame = c, Color = colors[colorIndex % 3 + 1], Material = Enum.Material.WoodPlanks })
		newPart({ Name = "CrateTape", Size = Vector3.new(size.X + 0.2, size.Y + 0.06, size.Z * 0.22), CFrame = c, Color = Color3.fromRGB(245, 225, 175), CanCollide = false }, decor)
	end

	-- Стены из коробок высотой height: одним прыжком не запрыгнуть
	function make.boxes(count, height)
		local startX = cx
		slab(count * 27 + 8)
		for row = 1, count do
			local px = startX + row * 27 - 8
			for k = 1, 4 do
				crate(CFrame.new(px, cy + height / 2, (k - 2.5) * 12), Vector3.new(10, height, 11.8), row + k)
			end
			coinArc(px - 11, cy + height * 0.5, (row % 3 - 1) * 12, 20, height * 0.5, 2)
		end
	end

	-- Широкие пропасти (для двойного прыжка или рывка): монетки показывают дугу полёта
	function make.wideGaps(count, gap, deskLen)
		slab(14)
		for k = 1, count do
			coinArc(cx - 2, cy, ({ 0, -10, 10 })[(k - 1) % 3 + 1], gap + 4, 7, 3)
			cx += gap
			desk(deskLen, { color = COLORS.desk:Lerp(stageTheme().trim, 0.35) })
		end
	end

	-- Башни из коробок разной высоты
	function make.towers(count, gap, size)
		local heights = { 3, 10, 5, 13, 6, 14, 4 }
		for k = 1, count do
			cx += gap
			for side = -1, 1, 2 do
				local h = heights[(k + (side == 1 and 0 or 0) - 1) % #heights + 1] - (side == 1 and 1.5 or 0)
				crate(CFrame.new(cx + size / 2, cy + h / 2 - 5, side * 9), Vector3.new(size, h + 10, size), k + side)
			end
			local h = heights[(k - 1) % #heights + 1]
			make.coin(cx + size / 2, cy + h + 2.8, (k % 2 == 0) and -9 or 9)
			cx += size
		end
		cx += gap
	end

	-- Потоп: кофе поднимается, надо успеть забраться по полкам наверх. speed — studs в секунду
	function make.flood(levels, rise, gap, len, speed)
		local startX, startY = cx, cy
		slab(20)
		for k = 1, levels do
			cx += gap
			cy += rise
			desk(len, { width = 34, color = PASTEL[k % #PASTEL + 1], material = Enum.Material.SmoothPlastic })
			make.coin(cx - len / 2, cy + 2.8, (k % 2 == 0) and -9 or 9)
		end
		local long, base = cx - startX + 8, startY - 16
		local top = cy - 3
		local flood = kind(hazard({ Name = "Flood", Size = Vector3.new(long, 8, W + 26), CFrame = CFrame.new(startX + long / 2, base - 4, 0),
			Color = COLORS.coffee, Material = Enum.Material.SmoothPlastic, Transparency = 0.12 }), "Flood",
			{ Rise = top - base, Speed = speed, Trigger = 16 - long / 2 })
		newPart({ Name = "FloodFoam", Size = Vector3.new(long, 0.4, W + 26), CFrame = CFrame.new(startX + long / 2, base + 0.1, 0),
			Color = Color3.fromRGB(205, 165, 120), CanCollide = false, Transparency = 0.1 }, flood)
	end

	-- Ворота с таймером: жёлтая полоса открывает их на open секунд, потом они закрываются
	function make.shutters(count, run, open)
		for _ = 1, count do
			local startX = cx
			slab(run + 18)
			local doorX = startX + 8 + run
			newPart({ Name = "Plate", Size = Vector3.new(5, 0.3, W - 2), CFrame = CFrame.new(startX + 8, cy + 0.15, 0), Color = Color3.fromRGB(255, 210, 0),
				Material = Enum.Material.Neon, CanCollide = false }, decor)
			for x = startX + 18, doorX - 8, 9 do
				chevron(CFrame.new(x, cy + 0.06, 0), 7, Color3.fromRGB(255, 210, 0))
			end
			local side = (W - 22) / 2
			for _, sz in ipairs({ -1, 1 }) do
				newPart({ Name = "ShutterWall", Size = Vector3.new(2.4, 26, side), CFrame = CFrame.new(doorX, cy + 13, sz * (11 + side / 2)), Color = stageTheme().floor:Lerp(COLORS.dark, 0.4) })
				newPart({ Name = "ShutterPost", Size = Vector3.new(3, 26, 1.4), CFrame = CFrame.new(doorX, cy + 13, sz * 11.4), Color = Color3.fromRGB(255, 210, 0),
					Material = Enum.Material.Neon, CanCollide = false }, decor)
			end
			newPart({ Name = "ShutterWall", Size = Vector3.new(2.4, 14, 22), CFrame = CFrame.new(doorX, cy + 19, 0), Color = stageTheme().floor:Lerp(COLORS.dark, 0.4) })
			local at = CFrame.new(doorX, cy + 6, 0)
			local shutter = kind(newPart({ Name = "Shutter", Size = Vector3.new(1.2, 12, 22), CFrame = at, Color = Color3.fromRGB(200, 205, 215),
				Material = Enum.Material.Metal }, movers), "Shutter", { Lead = run, Open = open, Rise = 12 })
			for y = -4.5, 4.5, 3 do
				newPart({ Name = "ShutterLine", Size = Vector3.new(1.4, 0.5, 22), CFrame = at * CFrame.new(0, y, 0), Color = COLORS.danger, CanCollide = false }, shutter)
			end
			make.coin(startX + 8 + run * 0.4, cy + 2.8, 0)
			make.coin(startX + 8 + run * 0.75, cy + 2.8, 0)
		end
	end

	-- Секретный код: на пару секунд загорается безопасный путь, неверные плитки проваливаются
	function make.memory(rows)
		slab(12)
		local column = math.random(-1, 1)
		for row = 1, rows do
			cx += 1.6
			for k = -1, 1 do
				local at = CFrame.new(cx + 6, cy - 0.8, k * 13.6)
				local tile = kind(newPart({ Name = "Memory", Size = Vector3.new(12, 1.6, 12), CFrame = at, Color = Color3.fromRGB(70, 110, 210) }, movers),
					"Memory", { Good = k == column, Period = 5.5 })
				newPart({ Name = "TileFrame", Size = Vector3.new(12.4, 0.6, 12.4), CFrame = at * CFrame.new(0, -0.7, 0), Color = Color3.fromRGB(0, 225, 255),
					Material = Enum.Material.Neon, CanCollide = false }, tile)
			end
			if row % 2 == 1 then
				make.coin(cx + 6, cy + 2.8, column * 13.6)
			end
			cx += 12
			local nextColumn = column + (row % 2 == 1 and 1 or -1) * (math.random(2) == 1 and 1 or -1)
			column = math.clamp(nextColumn, -1, 1)
		end
		cx += 1.6
	end

	-- Лазерная стена: пройти её можно только со щитом. Синий круг перед ней заряжает щит
	function make.curtain(count)
		for _ = 1, count do
			local startX = cx
			slab(46)
			newPart({ Name = "ChargerRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 15, 15), CFrame = CFrame.new(startX + 11, cy + 0.2, 0) * VERTICAL,
				Color = Color3.new(1, 1, 1), CanCollide = false }, decor)
			kind(newPart({ Name = "Charger", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 13, 13), CFrame = CFrame.new(startX + 11, cy + 0.3, 0) * VERTICAL,
				Color = Color3.fromRGB(70, 150, 255), Material = Enum.Material.Neon, CanCollide = false }, movers), "Charger")
			local wallX = startX + 28
			local wide, deep = W + 56, 32 -- стена шире дороги и уходит вниз, чтобы её нельзя было облететь
			hazard({ Name = "Curtain", Size = Vector3.new(0.6, 27 + deep, wide), CFrame = CFrame.new(wallX, cy + (27 - deep) / 2, 0), Color = Color3.fromRGB(255, 50, 150),
				Material = Enum.Material.Neon, Transparency = 0.45 })
			for y = 1.5 - 7 * 4, 26, 3.5 do
				newPart({ Name = "CurtainBeam", Size = Vector3.new(0.8, 0.5, wide), CFrame = CFrame.new(wallX, cy + y, 0), Color = Color3.fromRGB(255, 190, 225),
					Material = Enum.Material.Neon, CanCollide = false }, decor)
			end
			for _, sz in ipairs({ -1, 1 }) do
				newPart({ Name = "CurtainPost", Size = Vector3.new(2.4, 28 + deep, 2.4), CFrame = CFrame.new(wallX, cy + (28 - deep) / 2, sz * (wide / 2 + 1)), Color = COLORS.dark, CanCollide = false }, decor)
			end
		end
	end

	-- Монетки, которые не расставили ловушки: на полу, подальше от опасного
	function make.fillCoins(x0)
		local need = CONFIG.CoinsPerStage - #building.coins
		local zs = { -12, 0, 12, 0, 6, -6 }
		local function floorAt(x, z)
			local top = nil
			for _, p in ipairs(building.parts) do
				local walkable = p.Parent == course or p.Name == "Ferry" or p.Name == "Blinker" or p.Name == "Conveyor" or p.Name == "FallTile"
					or p.Name == "Page" or p.Name == "Disco"
				if walkable and p:IsA("Part") and p.CanCollide and p.CFrame.LookVector.Z < -0.99 and p.Shape ~= Enum.PartType.Cylinder
					and math.abs(x - p.Position.X) < p.Size.X / 2 - 1.2 and math.abs(z - p.Position.Z) < p.Size.Z / 2 - 1.2 then
					top = math.max(top or -math.huge, p.Position.Y + p.Size.Y / 2)
				end
			end
			return top
		end
		local function danger(x, z)
			for _, p in ipairs(building.parts) do
				if p.Parent == hazards and not p:GetAttribute("Kind") and p.Name ~= "Curtain" and p.Name ~= "Hurdle" then
					if math.abs(x - p.Position.X) < p.Size.Y / 2 + 2.5 and math.abs(z - p.Position.Z) < p.Size.Z / 2 + 2.5 then
						return true
					end
				end
			end
			return false
		end
		for k = 1, need do
			local x = x0 + (cx - x0) * (k - 0.5) / need
			local placed = false
			for _, shift in ipairs({ 0, 4, -4, 7, -7 }) do
				for i = 1, #zs do
					local z = zs[(k + i - 2) % #zs + 1]
					local top = floorAt(x + shift, z)
					if not placed and top and not danger(x + shift, z) then
						placed = true
						make.coin(x + shift, top + 2.8, z)
					end
				end
			end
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

-- Площадка чекпоинта (или финиша) с невидимым датчиком. turn — куда поворачивает трасса после неё
local function checkpointPad(i, isFinish, turn)
	local world = buildWorld
	local zone = courses[world].zones[i // CONFIG.ZoneLength + 1]
	local zoneEnd = not isFinish and i % CONFIG.ZoneLength == 0 and zone ~= nil
	-- на повороте и перед воротами зоны площадка квадратная
	local len = (zoneEnd or turn ~= 0) and W or CONFIG.PadLength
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
		local finishGate, radius = gate(px, cy, Color3.fromRGB(240, 70, 110), "FINISH", Color3.fromRGB(255, 235, 120))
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

	if turn ~= 0 then
		-- большие стрелки в сторону поворота
		local toward = CFrame.new(px, cy + 0.2, 0) * CFrame.Angles(0, math.rad(turn), 0)
		for k = 0, 2 do
			make.chevron(toward * CFrame.new(4 + k * 6, 0, 0), 9, Color3.new(1, 1, 1))
		end
	end
	if zoneEnd then
		-- Ворота зоны: закрыты, пока у игрока нет нужного кресла (открывает их клиент, проверяет сервер)
		local gateX = px + len / 2 - 3
		local need = zoneChair(world, i // CONFIG.ZoneLength + 1)
		local _, radius = gate(gateX, cy, zone.Color, string.format("ZONE %d · %s", i // CONFIG.ZoneLength + 1, zone.Name), Color3.new(1, 1, 1))
		local inner = 2 * radius - 2.4
		for _, side in ipairs({ -1, 1 }) do
			local wing = W / 2 + 2 - radius - 1.2
			newPart({ Name = "GateWing", Size = Vector3.new(1.6, 11, wing), CFrame = CFrame.new(gateX, cy + 5.5, side * (radius + 1.2 + wing / 2)),
				Color = zone.Color:Lerp(Color3.new(1, 1, 1), 0.35) })
		end
		local zoneDoor = newPart({ Name = "ZoneDoor", Size = Vector3.new(1, ARCH_Y, inner), CFrame = CFrame.new(gateX, cy + ARCH_Y / 2, 0),
			Color = zone.Color:Lerp(COLORS.dark, 0.35), Transparency = 0.12 }, movers)
		-- невидимая стена, чтобы ворота нельзя было перепрыгнуть
		local block = newPart({ Name = "ZoneBlock", Size = Vector3.new(1, 90, W + 40), CFrame = CFrame.new(gateX, cy + 45, 0), Transparency = 1, CanQuery = false }, movers)
		for _, p in ipairs({ zoneDoor, block }) do
			p:SetAttribute("Kind", "ZoneDoor")
			p:SetAttribute("Zone", i // CONFIG.ZoneLength + 1)
		end
		for y = 1, ARCH_Y - 1, 2.6 do
			newPart({ Name = "DoorStripe", Size = Vector3.new(1.2, 0.4, inner), CFrame = CFrame.new(gateX, cy + y, 0), Color = zone.Color,
				Material = Enum.Material.Neon, CanCollide = false }, zoneDoor)
		end
		local text = newPart({ Name = "DoorText", Size = Vector3.new(0.4, ARCH_Y - 2, inner - 4), CFrame = CFrame.new(gateX - 1, cy + ARCH_Y / 2, 0),
			Transparency = 1, CanCollide = false, CanQuery = false }, zoneDoor)
		sign(text, Enum.NormalId.Left, string.format("YOU NEED:\n%s\n%s coins", need.Name, fmt(need.Price)), Color3.fromRGB(255, 240, 130))
		-- нужное кресло крутится на подставке рядом
		local standY = cy
		table.insert(building.after, function(frame)
			local at = frame * CFrame.new(gateX - 9, standY, W / 2 - 6)
			newPart({ Name = "GatePedestal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 8, 8), CFrame = at * CFrame.new(0, 0.7, 0) * VERTICAL,
				Color = zone.Color }, decor)
			local chair = buildChairModel(need, at * CFrame.new(0, 1.4, 0) * CFrame.Angles(0, math.rad(90), 0), 1.8, nil)
			chair.Name = "GateChair"
			chair.WorldPivot = at * CFrame.new(0, 1.4, 0)
			chair:SetAttribute("SpinSpeed", 40)
			chair.Parent = decor
		end)
	end

	-- высокий, чтобы двойной прыжок и рывок не перенесли игрока через чекпоинт
	local trigger = newPart({
		Name = "Trigger",
		Size = Vector3.new(6, 70, W + 10),
		CFrame = CFrame.new(px - len / 2 + 3.5, cy + 33, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	}, pad)
	trigger.Touched:Connect(function(hit)
		local plr = playerFromHit(hit)
		if plr then
			onCheckpoint(plr, world, i)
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
			sign(flag, face, isFinish and "FINISH" or tostring(i), Color3.new(1, 1, 1))
		end
	end
	return pad
end

-- Площадка старта с воротами и невидимым датчиком
local function startLine(world)
	courses[world].start = newPart({
		Name = "StartPad",
		Size = Vector3.new(40, 2, W + 12),
		CFrame = CFrame.new(-20, -1, 0),
		Color = COLORS.lobby,
		Material = Enum.Material.SmoothPlastic,
	})
	gate(0, 0, world == 1 and COLORS.checkpoint or WORLDS[world].Color,
		string.format("WORLD %d · %s · START", world, string.upper(WORLDS[world].Name)), Color3.new(1, 1, 1))
	newPart({
		Name = "StartTrigger",
		Size = Vector3.new(2, 24, W + 10),
		CFrame = CFrame.new(1, 10, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	}).Touched:Connect(function(hit)
		local plr = playerFromHit(hit)
		if plr then
			onStartGate(plr, world)
		end
	end)
end

-- ЭТАПЫ МИРА 1. Каждая строка: { что стоит на этапе, поворот после него }. В конце каждого этапа ставится чекпоинт,
-- в конце последнего — финиш. Можно менять, добавлять и переставлять строки; этап 10, 20, 30 и 40 — последний в зоне,
-- после него стоят ворота, поэтому поворота там нет.
-- Старые ловушки: straight(длина), gaps(сколько столов, промежуток, длина стола), stairs(сколько, промежуток, подъём, длина),
-- puddles(длина, рядов, без сплошных луж?), planks(длина, ширина доски), zigzag(сколько, длина, ширина, сдвиг),
-- stones(рядов, промежуток, размер), maze(перегородок, ширина прохода), hurdles(длина, барьеров), hills(горок),
-- bouncers(батутов, подъём), conveyor(сколько полос, скорость), ferry(платформ, размах, период),
-- spinner(длина, скорость, сдвиг, крест?), sliders(длина, рядов, период), lasers(длина, рядов, период),
-- crushers(длина, рядов, период), pendulums(длина, рядов, период), rollers(длина, период),
-- blinkers(сколько плиток, период, сколько секунд плитка стоит).
-- Новые описаны выше, над функциями make.…; make.hint("ТЕКСТ") — табличка над началом этапа
local LEFT, RIGHT = 90, -90
local STAGES: { any } = {
	-- ЗОНА 1 · РЕСЕПШН (обычное кресло): каждый этап — новая игрушка
	{ function() straight(16); gaps(2, 4, 18) end },                                                  -- 1  первые прыжки
	{ function() puddles(56, 4, true) end, RIGHT },                                                   -- 2  объехать лужи
	{ function() make.hint("PICK A DOOR!"); make.doors(2) end, LEFT },                                -- 3  угадай дверь
	{ function() hurdles(54, 3) end },                                                                -- 4  барьеры
	{ function() make.hint("FULL SPEED!"); make.stunt(44) end },                                      -- 5  разгон и полёт
	{ function() make.slide(100, 26, 20, 3) end, LEFT },                                              -- 6  первая горка
	{ function() sliders(48, 2, 4.5) end, RIGHT },                                                    -- 7  медленные ящики
	{ function() bouncers(2, 10) end },                                                               -- 8  батуты
	{ function() make.hint("DON'T STOP!"); make.keys(5, 0.9) end, RIGHT },                            -- 9  клавиатура проваливается
	{ function() spinner(34, 60, 0) end },                                                            -- 10 вертушки
	-- ЗОНА 2 · ОПЕНСПЕЙС (кресло босса)
	{ function() make.hint("RUN!"); make.chase(17.5, 0.9, function() hurdles(46, 2); gaps(2, 5, 16); puddles(40, 3, true) end) end, LEFT }, -- 11 погоня
	{ function() maze(3, 16) end, LEFT },                                                             -- 12 стеклянный лабиринт
	{ function() make.spiral(1.8, 1) end },                                                           -- 13 вокруг кружки
	{ function() pendulums(44, 2, 3.8) end, RIGHT },                                                  -- 14 качающиеся шары
	{ function() make.hint("FLY!"); make.vents(4, 20, 3) end },                                       -- 15 полёт на вентиляторах
	{ function() crushers(40, 2, 3.6) end, RIGHT },                                                   -- 16 прессы
	{ function() ferry(3, 6, 5) end, LEFT },                                                          -- 17 ездящие платформы
	{ function() make.cannon(46, 0); make.cannon(40, 12) end },                                       -- 18 две пушки
	{ function() conveyor(3, 8) end, LEFT },                                                          -- 19 конвейеры
	{ function() blinkers(6, 4.2, 2.8) end },                                                         -- 20 мигающие плитки
	-- ЗОНА 3 · СКЛАД (геймерское кресло: двойной прыжок)
	{ function() make.hint("DOUBLE JUMP!"); make.boxes(3, 11) end, RIGHT },                           -- 21 стены из коробок
	{ function() make.wideGaps(3, 19, 16) end },                                                      -- 22 широкие пропасти
	{ function() rollers(66, 5) end, RIGHT },                                                         -- 23 рулоны навстречу
	{ function() make.lift(2, 14) end },                                                              -- 24 грузовые лифты
	{ function() make.slide(150, 42, 26, 5) end, LEFT },                                              -- 25 большая горка
	{ function() make.towers(6, 9, 11) end, LEFT },                                                   -- 26 башни из коробок
	{ function() sliders(56, 3, 3.2); hurdles(30, 1) end, RIGHT },                                    -- 27 погрузчики
	{ function() make.hint("CLIMB UP!"); make.flood(6, 8, 5, 15, 3.6) end },                          -- 28 потоп
	{ function() zigzag(4, 16, 10, 12) end, RIGHT },                                                  -- 29 доски змейкой
	{ function() crushers(40, 2, 2.8); make.wideGaps(1, 20, 14); pendulums(36, 2, 3.0) end },         -- 30 всё вместе
	-- ЗОНА 4 · СЕРВЕРНАЯ (турбо-кресло: рывок)
	{ function() make.hint("DASH IN THE AIR!"); make.wideGaps(2, 41, 24) end, LEFT },                 -- 31 пропасти для рывка
	{ function() lasers(60, 3, 2.8) end },                                                            -- 32 лазеры
	{ function() make.hint("DASH TO THE GATE!"); make.shutters(2, 46, 1.3) end, LEFT },               -- 33 ворота с таймером
	{ function() make.hint("REMEMBER THE CODE!"); make.memory(6) end, RIGHT },                        -- 34 секретный код
	{ function() conveyor(4, 14) end },                                                               -- 35 быстрые конвейеры
	{ function() spinner(34, 105, 0, true); spinner(34, -105, 45, true) end, RIGHT },                 -- 36 вертушки крестом
	{ function() make.stunt(70); make.cannon(56, 14) end, LEFT },                                     -- 37 большой полёт
	{ function() make.hint("RUN!"); make.chase(24, 0.8, function() hurdles(44, 2); make.wideGaps(1, 22, 16); hurdles(40, 2) end) end, LEFT }, -- 38 вторая погоня
	{ function() blinkers(9, 3.1, 2.0) end },                                                         -- 39 быстрые плитки
	{ function() rollers(62, 4.2); make.wideGaps(1, 42, 20) end },                                    -- 40 рулоны и рывок
	-- ЗОНА 5 · КРЫША (золотой трон: щит)
	{ function() make.hint("SHIELD ON!"); make.curtain(2) end, RIGHT },                               -- 41 лазерные стены
	{ function() zigzag(5, 14, 8, 13) end },                                                          -- 42 узкие балки
	{ function() make.vents(6, 21, 4) end, RIGHT },                                                   -- 43 высокий полёт
	{ function() crushers(56, 4, 2.4) end, LEFT },                                                    -- 44 быстрые прессы
	{ function() make.keys(8, 0.45, true) end, LEFT },                                                -- 45 клавиатура с дырками
	{ function() ferry(5, 10, 4.2) end, RIGHT },                                                      -- 46 быстрые платформы
	{ function() make.slide(210, 60, 32, 7) end },                                                    -- 47 огромная горка
	{ function() make.flood(8, 9, 6, 13, 5.2) end, RIGHT },                                           -- 48 большой потоп
	{ function() lasers(48, 3, 2.3); make.curtain(1) end, LEFT },                                     -- 49 лазеры и стена
	{ function() make.hint("LAST STAGE!"); make.chase(27, 0.8, function()
		spinner(34, 120, 0, true); make.wideGaps(1, 24, 18); hurdles(44, 3); make.wideGaps(1, 26, 18); puddles(44, 3)
	end) end },                                                                                       -- 50 последняя погоня и финиш
}

----------------------------------------------------------------
-- Украшения вокруг трассы Мира 1: у каждой зоны свои. Большие вещи (GIANTS) медленно крутятся,
-- мелкие (PROPS) стоят вдоль дороги на площадках
----------------------------------------------------------------
local stageDecor, rgbPart
local decorSets: { any } = {} -- [мир] = { Giants, Props, ZoneGiants, City }
do
	function rgbPart(m, name, size, c, r, g, b, extra)
		local props: { [string]: any } = { Name = name, Size = size, CFrame = c, Color = Color3.fromRGB(r, g, b), CanCollide = false }
		for k, v in pairs(extra or {}) do
			props[k] = v
		end
		return newPart(props, m)
	end
	local GLOW = { Material = Enum.Material.Neon }
	local STEEL = { Material = Enum.Material.Metal }
	local CYLINDER = { Shape = Enum.PartType.Cylinder }
	local BALL = { Shape = Enum.PartType.Ball }
	local GIANTS: { any } = {}

	-- карандаш
	function GIANTS.pencil(m, c)
		local body = c * CFrame.Angles(0, 0, math.rad(25))
		rgbPart(m, "PencilBody", Vector3.new(12, 2, 2), body, 255, 200, 40, CYLINDER)
		rgbPart(m, "PencilBand", Vector3.new(0.8, 2.15, 2.15), body * CFrame.new(6.4, 0, 0), 190, 190, 200, CYLINDER)
		rgbPart(m, "PencilEraser", Vector3.new(1.6, 2, 2), body * CFrame.new(7.6, 0, 0), 255, 140, 170, CYLINDER)
		rgbPart(m, "PencilWood", Vector3.new(1.6, 1.4, 1.4), body * CFrame.new(-6.8, 0, 0), 235, 195, 145, CYLINDER)
		rgbPart(m, "PencilLead", Vector3.new(0.8, 0.8, 0.8), body * CFrame.new(-7.8, 0, 0), 35, 35, 45, BALL)
	end
	-- кружка кофе
	function GIANTS.mug(m, c)
		rgbPart(m, "MugBody", Vector3.new(7, 6, 6), c * VERTICAL, 255, 255, 255, CYLINDER)
		rgbPart(m, "MugStripe", Vector3.new(1.2, 6.1, 6.1), c * CFrame.new(0, 1, 0) * VERTICAL, 255, 90, 120, CYLINDER)
		rgbPart(m, "Coffee", Vector3.new(0.2, 5.4, 5.4), c * CFrame.new(0, 3.45, 0) * VERTICAL, 95, 55, 25, CYLINDER)
		for _, hy in ipairs({ -1.8, 1.8 }) do
			rgbPart(m, "Handle", Vector3.new(2, 0.8, 0.8), c * CFrame.new(3.6, hy, 0), 255, 255, 255)
		end
		rgbPart(m, "Handle", Vector3.new(0.8, 4.4, 0.8), c * CFrame.new(4.6, 0, 0), 255, 255, 255)
	end
	-- стикеры с надписями
	local NOTE_TEXTS = { "DON'T FALL!", "GO GO GO!", "YOU CAN DO IT!", "ALMOST THERE!" }
	local noteCount = 0
	function GIANTS.notes(m, c)
		noteCount += 1
		local colors = { Color3.fromRGB(255, 240, 110), Color3.fromRGB(255, 165, 205), Color3.fromRGB(140, 225, 255) }
		for k, col in ipairs(colors) do
			local note = newPart({ Name = "StickyNote", Size = Vector3.new(0.2, 6, 6),
				CFrame = c * CFrame.new((k - 2) * 0.25, 0, 0) * CFrame.Angles(math.rad((k - 2) * 12), 0, 0), Color = col, CanCollide = false }, m)
			if k == #colors then
				for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
					sign(note, face, NOTE_TEXTS[(noteCount - 1) % #NOTE_TEXTS + 1], Color3.fromRGB(60, 70, 160))
				end
			end
		end
	end
	-- линейка
	function GIANTS.ruler(m, c)
		local body = c * CFrame.Angles(math.rad(20), 0, 0)
		rgbPart(m, "Ruler", Vector3.new(18, 0.5, 3), body, 255, 220, 90)
		for k = 0, 16, 2 do
			rgbPart(m, "Tick", Vector3.new(0.15, 0.1, (k % 4 == 0) and 1.4 or 0.7), body * CFrame.new(-8 + k, 0.3, -1.5 + ((k % 4 == 0) and 0.7 or 0.35)), 35, 35, 45)
		end
	end
	-- степлер
	function GIANTS.stapler(m, c)
		rgbPart(m, "StaplerBase", Vector3.new(9, 1, 3), c * CFrame.new(0, -1, 0), 35, 35, 45)
		rgbPart(m, "StaplerTop", Vector3.new(8.5, 1.4, 2.6), c * CFrame.new(0.3, 0.4, 0) * CFrame.Angles(0, 0, math.rad(-6)), 230, 50, 70)
		rgbPart(m, "StaplerHinge", Vector3.new(2.8, 1.4, 1.4), c * CFrame.new(4.2, -0.2, 0) * CFrame.Angles(0, math.rad(90), 0), 190, 190, 200, CYLINDER)
	end
	-- монитор с улыбкой
	function GIANTS.monitor(m, c)
		rgbPart(m, "Screen", Vector3.new(1, 7, 11), c * CFrame.new(0, 1.5, 0), 35, 35, 50)
		rgbPart(m, "ScreenGlow", Vector3.new(1.2, 6, 10), c * CFrame.new(0, 1.5, 0), 80, 200, 255, GLOW)
		for _, side in ipairs({ -1, 1 }) do
			rgbPart(m, "Eye", Vector3.new(1.4, 1.6, 1.2), c * CFrame.new(0, 2.6, side * 2), 255, 255, 255)
			rgbPart(m, "Smile", Vector3.new(1.4, 0.7, 2), c * CFrame.new(0, 0.2, side * 0.9) * CFrame.Angles(math.rad(side * -20), 0, 0), 255, 255, 255)
		end
		rgbPart(m, "Stand", Vector3.new(1, 3, 1.6), c * CFrame.new(0, -3.2, 0), 120, 125, 140)
		rgbPart(m, "Base", Vector3.new(4, 0.6, 6), c * CFrame.new(0, -4.8, 0), 120, 125, 140)
	end
	-- компьютерная мышь
	function GIANTS.mouse(m, c)
		rgbPart(m, "MouseBody", Vector3.new(5, 4.4, 4.4), c * CFrame.new(0.5, 0, 0), 245, 245, 250, CYLINDER)
		rgbPart(m, "MouseBack", Vector3.new(4.4, 4.4, 4.4), c * CFrame.new(3, 0, 0), 245, 245, 250, BALL)
		rgbPart(m, "MouseFront", Vector3.new(4.4, 4.4, 4.4), c * CFrame.new(-2, 0, 0), 255, 120, 150, BALL)
		rgbPart(m, "Wheel", Vector3.new(1.8, 1, 0.8), c * CFrame.new(-2, 2, 0), 35, 35, 45)
		rgbPart(m, "Cable", Vector3.new(9, 0.5, 0.5), c * CFrame.new(-8, -0.6, 0), 35, 35, 45, CYLINDER)
	end
	-- картонная коробка
	function GIANTS.box(m, c)
		rgbPart(m, "Box", Vector3.new(7, 6, 7), c, 215, 165, 105)
		rgbPart(m, "Tape", Vector3.new(7.2, 6.1, 1.6), c, 245, 225, 175)
		for _, side in ipairs({ -1, 1 }) do
			rgbPart(m, "Flap", Vector3.new(7, 0.4, 3.4), c * CFrame.new(0, 3.6, side * 4.4) * CFrame.Angles(math.rad(side * 35), 0, 0), 228, 182, 125)
		end
	end
	-- рулон скотча
	function GIANTS.tape(m, c)
		rgbPart(m, "TapeRoll", Vector3.new(3, 8, 8), c, 255, 205, 80, CYLINDER)
		rgbPart(m, "TapeCore", Vector3.new(3.2, 5, 5), c, 240, 240, 245, CYLINDER)
		rgbPart(m, "TapeHole", Vector3.new(3.3, 3.8, 3.8), c, 90, 70, 60, CYLINDER)
	end
	-- погрузчик
	function GIANTS.forklift(m, c)
		rgbPart(m, "Body", Vector3.new(7, 3, 5), c * CFrame.new(1, 0, 0), 255, 180, 30)
		rgbPart(m, "Cabin", Vector3.new(4, 0.6, 5), c * CFrame.new(1, 5.4, 0), 40, 40, 50)
		for _, x in ipairs({ -0.7, 2.7 }) do
			for _, z in ipairs({ -2.2, 2.2 }) do
				rgbPart(m, "Bar", Vector3.new(0.4, 4, 0.4), c * CFrame.new(x, 3.4, z), 40, 40, 50)
				rgbPart(m, "Wheel", Vector3.new(1, 2.4, 2.4), c * CFrame.new(x * 1.6, -1.6, z) * CFrame.Angles(0, math.rad(90), 0), 35, 35, 45, CYLINDER)
			end
		end
		rgbPart(m, "Mast", Vector3.new(0.6, 8, 4), c * CFrame.new(-3, 2.2, 0), 120, 125, 140)
		for _, z in ipairs({ -1.3, 1.3 }) do
			rgbPart(m, "Fork", Vector3.new(4, 0.4, 0.8), c * CFrame.new(-5.2, -1, z), 190, 195, 205)
		end
	end
	-- стойка серверов
	function GIANTS.rack(m, c)
		rgbPart(m, "Rack", Vector3.new(5, 12, 7), c, 30, 32, 60)
		for k = 0, 4 do
			for _, side in ipairs({ -1, 1 }) do
				rgbPart(m, "Light", Vector3.new(0.3, 0.7, 5), c * CFrame.new(side * 2.5, -4.4 + k * 2.2, 0), k % 2 == 0 and 0 or 190, k % 2 == 0 and 225 or 100, 255, GLOW)
			end
		end
	end
	-- флешка
	function GIANTS.usb(m, c)
		rgbPart(m, "UsbBody", Vector3.new(8, 2, 4), c, 190, 100, 255)
		rgbPart(m, "UsbPlug", Vector3.new(4, 1.4, 3), c * CFrame.new(-6, 0, 0), 205, 210, 220, STEEL)
		rgbPart(m, "UsbLight", Vector3.new(1, 2.2, 1), c * CFrame.new(2.4, 0, 0), 0, 255, 170, GLOW)
	end
	-- спутниковая тарелка
	function GIANTS.dish(m, c)
		rgbPart(m, "Dish", Vector3.new(1, 11, 11), c * CFrame.Angles(0, 0, math.rad(25)), 235, 240, 250, CYLINDER)
		rgbPart(m, "DishInner", Vector3.new(1.2, 8, 8), c * CFrame.Angles(0, 0, math.rad(25)), 205, 215, 235, CYLINDER)
		rgbPart(m, "Rod", Vector3.new(6, 0.5, 0.5), c * CFrame.Angles(0, 0, math.rad(25)) * CFrame.new(-3, 0, 0), 120, 125, 140)
		rgbPart(m, "Tip", Vector3.new(1.4, 1.4, 1.4), c * CFrame.Angles(0, 0, math.rad(25)) * CFrame.new(-6, 0, 0), 255, 70, 90, { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon })
		rgbPart(m, "Leg", Vector3.new(1, 7, 1), c * CFrame.new(1, -5, 0), 120, 125, 140)
	end
	-- вертолёт
	function GIANTS.helicopter(m, c)
		rgbPart(m, "Body", Vector3.new(6.4, 6.4, 6.4), c, 255, 90, 130, BALL)
		rgbPart(m, "Glass", Vector3.new(5, 5, 5), c * CFrame.new(-1.4, 0.4, 0), 140, 220, 255, BALL)
		rgbPart(m, "Tail", Vector3.new(9, 1.4, 1.4), c * CFrame.new(6, 0.8, 0), 255, 90, 130, CYLINDER)
		rgbPart(m, "Fin", Vector3.new(1.6, 3.4, 0.4), c * CFrame.new(10, 1.8, 0), 255, 255, 255)
		rgbPart(m, "Mast", Vector3.new(0.6, 1.6, 0.6), c * CFrame.new(0, 3.8, 0), 60, 60, 70)
		rgbPart(m, "Blade", Vector3.new(17, 0.3, 1), c * CFrame.new(0, 4.6, 0), 60, 60, 70)
		rgbPart(m, "Blade", Vector3.new(1, 0.3, 17), c * CFrame.new(0, 4.6, 0), 60, 60, 70)
		for _, z in ipairs({ -2.4, 2.4 }) do
			rgbPart(m, "Ski", Vector3.new(7, 0.4, 0.5), c * CFrame.new(0, -4, z), 60, 60, 70)
		end
	end

	-- мелочи вдоль дороги; c стоит на площадке и смотрит на трассу
	local PROPS: { any } = {
		function(c) -- пальма в горшке
			rgbPart(decor, "Pot", Vector3.new(3, 3.6, 3.6), c * CFrame.new(0, 1.5, 0) * VERTICAL, 255, 255, 255, CYLINDER)
			for k = 0, 4 do
				rgbPart(decor, "Leaf", Vector3.new(1.2, 6, 0.5), c * CFrame.new(0, 4, 0) * CFrame.Angles(0, math.rad(k * 72), 0) * CFrame.Angles(0, 0, math.rad(32)) * CFrame.new(0, 2.6, 0), 60, 180, 90)
			end
		end,
		function(c) -- рабочий стол с монитором
			rgbPart(decor, "TableTop", Vector3.new(5, 0.5, 9), c * CFrame.new(0, 3.4, 0), 200, 150, 100)
			for _, z in ipairs({ -3.8, 3.8 }) do
				rgbPart(decor, "TableLeg", Vector3.new(4, 3.2, 0.5), c * CFrame.new(0, 1.6, z), 240, 240, 245)
			end
			rgbPart(decor, "Monitor", Vector3.new(0.5, 3.4, 5), c * CFrame.new(0.8, 6, 0), 40, 40, 55)
			rgbPart(decor, "MonitorGlow", Vector3.new(0.6, 2.8, 4.4), c * CFrame.new(0.8, 6, 0), 110, 235, 160, GLOW)
		end,
		function(c) -- стеллаж с коробками
			for y = 0, 2 do
				rgbPart(decor, "Shelf", Vector3.new(5, 0.5, 11), c * CFrame.new(0, 0.5 + y * 4, 0), 60, 110, 190)
				for k = -1, 1 do
					if (y + k) % 3 ~= 0 then
						rgbPart(decor, "ShelfBox", Vector3.new(3.4, 2.8, 2.8), c * CFrame.new(0, 2.2 + y * 4, k * 3.5), 215, 165, 105)
					end
				end
			end
			for _, z in ipairs({ -5.4, 5.4 }) do
				rgbPart(decor, "ShelfPost", Vector3.new(5, 12, 0.5), c * CFrame.new(0, 6, z), 60, 110, 190)
			end
		end,
		function(c) -- серверный шкаф
			rgbPart(decor, "Server", Vector3.new(5, 14, 8), c * CFrame.new(0, 7, 0), 30, 32, 60)
			for k = 0, 4 do
				rgbPart(decor, "ServerLight", Vector3.new(0.3, 0.7, 6), c * CFrame.new(-2.5, 2.4 + k * 2.4, 0), k % 2 == 0 and 0 or 190, k % 2 == 0 and 225 or 100, 255, GLOW)
			end
		end,
		function(c) -- вентиляция на крыше
			rgbPart(decor, "AirUnit", Vector3.new(7, 5, 9), c * CFrame.new(0, 2.5, 0), 225, 230, 240)
			rgbPart(decor, "AirFan", Vector3.new(0.4, 4.4, 4.4), c * CFrame.new(-3.5, 2.6, 0), 60, 65, 85, CYLINDER)
			rgbPart(decor, "Pipe", Vector3.new(6, 1.6, 1.6), c * CFrame.new(0, 7.6, 2.4) * VERTICAL, 190, 195, 205, CYLINDER)
		end,
	}
	local zoneGiants = {
		{ "pencil", "mug", "notes", "ruler" },
		{ "monitor", "mouse", "stapler", "notes" },
		{ "box", "forklift", "tape", "notes" },
		{ "rack", "usb", "monitor" },
		{ "helicopter", "dish", "notes", "mug" },
	}
	decorSets[1] = { Giants = GIANTS, Props = PROPS, ZoneGiants = zoneGiants, City = true }

	local function cloud(pos, size)
		for _, b in ipairs({
			{ Vector3.new(0, 0, 0), 1 },
			{ Vector3.new(0.7, -0.15, 0.2), 0.75 },
			{ Vector3.new(-0.7, -0.2, -0.1), 0.7 },
			{ Vector3.new(0.2, 0.25, -0.5), 0.6 },
		}) do
			newPart({ Name = "Puff", Shape = Enum.PartType.Ball, Size = Vector3.new(size * b[2], size * b[2], size * b[2]), CFrame = CFrame.new(pos + b[1] * size),
				Color = Color3.new(1, 1, 1), CanCollide = false, CastShadow = false }, decor)
		end
	end
	-- небоскрёб под крышей: светящиеся окна полосами
	local function tower(pos, width, color)
		newPart({ Name = "Tower", Size = Vector3.new(width, 130, width), CFrame = CFrame.new(pos - Vector3.new(0, 65, 0)), Color = color, CanCollide = false }, decor)
		for k = 1, 5 do
			newPart({ Name = "Windows", Size = Vector3.new(width + 0.4, 3, width + 0.4), CFrame = CFrame.new(pos - Vector3.new(0, k * 11, 0)),
				Color = Color3.fromRGB(255, 225, 150), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false }, decor)
		end
	end

	-- украсить этап i, который тянется от 0 до cx
	function stageDecor(i, startY)
		local zone = zoneOf(i)
		local side = (i % 2 == 0) and 1 or -1
		local set = decorSets[buildWorld]
		local list = set.ZoneGiants[zone]
		local giant = Instance.new("Model")
		giant.Name = "Giant"
		local center = CFrame.new(cx / 2, (startY + cy) / 2 + 7, side * (W / 2 + 19))
		set.Giants[list[(i - 1) % #list + 1]](giant, center)
		giant.WorldPivot = center
		giant:ScaleTo(1.7)
		giant:SetAttribute("SpinSpeed", side * 18)
		giant.Parent = decor
		building.pivots[giant] = center
		-- площадки с мелочами на другой стороне, у начала и у конца этапа
		for _, spot in ipairs({ { 9, startY }, { cx - 9, cy } }) do
			local c = CFrame.new(spot[1], spot[2] - 1, -side * (W / 2 + 9)) * CFrame.Angles(0, math.rad(side * 90), 0)
			newPart({ Name = "PropFloor", Size = Vector3.new(10, 1, 13), CFrame = c * CFrame.new(0, -0.5, 0), Color = stageTheme().trim, CanCollide = false }, decor)
			set.Props[zone](c)
		end
		if zone == #ZONES and set.City then
			tower(Vector3.new(cx * 0.3, startY - 22, side * (W / 2 + 34)), 34, Color3.fromRGB(110, 95, 170))
			tower(Vector3.new(cx * 0.8, startY - 34, -side * (W / 2 + 40)), 40, Color3.fromRGB(85, 110, 180))
		else
			cloud(Vector3.new(cx * 0.3, startY - 16, -side * (W / 2 + 30)), 18)
			cloud(Vector3.new(cx * 0.85, startY - 8, side * (W / 2 + 52)), 24)
		end
	end
end

-- Ставит построенный этап на место: frame — где он начинается и куда смотрит
local function placeStage(frame, heading)
	local floor = math.huge
	for _, p in ipairs(building.parts) do
		p.CFrame = frame * p.CFrame
		if p:GetAttribute("Kind") then
			p:SetAttribute("Turn", heading) -- в какую сторону повёрнут этап: нужно тем, кто двигается
			p:SetAttribute("Stage", buildingStage)
			local pivot, push = p:GetAttribute("Pivot"), p:GetAttribute("Push")
			if pivot then
				p:SetAttribute("Pivot", frame * pivot)
			end
			if push then
				p:SetAttribute("Push", frame:VectorToWorldSpace(push))
				p.AssemblyLinearVelocity = frame:VectorToWorldSpace(push)
			end
		end
		if p.CanCollide and p.Parent ~= decor then
			floor = math.min(floor, p.Position.Y)
		end
	end
	for model, pivot in pairs(building.pivots) do
		model.WorldPivot = frame * pivot
	end
	local after = building.after
	building = nil
	for _, build in ipairs(after) do
		build(frame)
	end
	return floor
end

-- Построить трассу мира: list — этапы, origin — где она начинается
local function buildCourse(world, list, origin)
	local data = courses[world]
	local function newBuilding()
		return { parts = {}, pivots = {}, coins = {}, after = {} }
	end
	building = newBuilding()
	startLine(world)
	placeStage(origin, 0)
	local place, heading = origin, 0
	local before = data.start
	for i, stage in ipairs(list) do
		buildingStage = i
		building = newBuilding()
		cx, cy = 0, 0
		stage[1]()
		make.fillCoins(0)
		stageDecor(i, 0)
		local coins = building.coins
		local turn = CONFIG.Turns and stage[2] or 0
		local pad = checkpointPad(i, i == #list, stage[2] or 0)
		local frame = place * CFrame.Angles(0, math.rad(heading), 0)
		local floor = placeStage(frame, heading)
		-- откуда начинается этап, куда смотрит и ниже какой высоты игрок считается упавшим
		before:SetAttribute("Exit", heading)
		before:SetAttribute("FallY", floor - 26)
		data.pads[i] = pad
		data.coins[i] = {}
		for index, coin in ipairs(coins) do
			data.coins[i][index] = coin.Position
		end
		-- следующий этап: прямо или от боковой стороны площадки
		heading += turn
		if turn == 0 then
			place = CFrame.new(frame * Vector3.new(cx, cy, 0))
		else
			place = CFrame.new(frame * Vector3.new(cx - W / 2, cy, 0)) * CFrame.new(CFrame.Angles(0, math.rad(heading), 0) * Vector3.new(W / 2, 0, 0))
		end
		before = pad
	end
	before:SetAttribute("Exit", heading)
	before:SetAttribute("FallY", before.Position.Y - 40)
	data.total = #list
	course:SetAttribute("TotalStages", #list)
	course:SetAttribute("ZoneLength", CONFIG.ZoneLength)
end
buildCourse(1, STAGES, CFrame.new())

----------------------------------------------------------------
-- МИР 2: ШКОЛА. Этапы, новые ловушки и украшения — в модуле World2School, отсюда он берёт инструменты.
-- Трасса стоит далеко в стороне от Мира 1; клиент показывает только тот мир, где едет игрок
----------------------------------------------------------------
do
	startCourse(2)
	decorSets[2] = School.Build({
		W = W, COLORS = COLORS, PASTEL = PASTEL, VERTICAL = VERTICAL, LEFT = LEFT, RIGHT = RIGHT, make = make,
		newPart = newPart, rgbPart = rgbPart, hazard = hazard, sign = sign, slab = slab, deskLegs = deskLegs, theme = stageTheme,
		at = function() -- где сейчас «курсор»
			return cx, cy
		end,
		move = function(dx, dy)
			cx += dx
			cy += dy or 0
		end,
		folders = function()
			return movers, decor, course
		end,
		pivot = function(model, at)
			building.pivots[model] = at
		end,
		straight = straight, gaps = gaps, stairs = stairs, planks = planks, puddles = puddles, spinner = spinner, sliders = sliders,
		lasers = lasers, blinkers = blinkers, crushers = crushers, pendulums = pendulums, conveyor = conveyor, stones = stones,
		zigzag = zigzag, maze = maze, hurdles = hurdles, hills = hills, bouncers = bouncers, rollers = rollers, ferry = ferry,
	})
	buildCourse(2, decorSets[2].Stages, CFrame.new(0, 0, 6000))
end

-- всё появляется разом
lobby.Parent = Workspace
for _, data in ipairs(courses) do
	data.folder.Parent = Workspace
end

task.spawn(function()
	while true do
		for world in ipairs(courses) do
			refreshBoard(world)
		end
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
	stageValue.Name = "Stage"
	stageValue.Parent = ls
	local winsValue = Instance.new("IntValue")
	winsValue.Name = "Wins"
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

	if type(data.Receipts) ~= "table" then
		data.Receipts = {} -- номера уже выданных покупок
	end
	if data.Language ~= "ru" and data.Language ~= "en" then
		data.Language = nil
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
	for world, course_ in ipairs(courses) do
		if world > 1 and type(data["W" .. world]) ~= "table" then
			data["W" .. world] = {}
		end
		local here = progress(data, world)
		for _, k in ipairs({ "Stage", "BestTime", "Wins" }) do
			if type(here[k]) ~= "number" then
				here[k] = 0
			end
		end
		if here.CourseVersion ~= WORLDS[world].CourseVersion then
			-- трасса поменялась: старый этап и рекорд к ней не подходят
			here.CourseVersion = WORLDS[world].CourseVersion
			here.Stage = 0
			here.BestTime = 0
		end
		here.Stage = math.max(0, math.floor(here.Stage))
		if here.Stage >= course_.total then
			here.Stage = 0
		end
	end
	if not courses[data.World] then
		data.World = 1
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
	picked[player] = nil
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
replayRemote.OnServerEvent:Connect(replayZone)
coinRemote.OnServerEvent:Connect(takeCoin)

languageRemote.OnServerEvent:Connect(function(player, language)
	local d = profiles[player]
	if d and (language == "ru" or language == "en") then
		d.Language = language
		player:SetAttribute("Language", language)
	end
end)

enterWorldRemote.OnServerEvent:Connect(function(player, worldId)
	if type(worldId) ~= "number" or not WORLDS[worldId] then return end
	if profiles[player] and location[player] == worldId then
		notify(player, "You are already in this world", "bad")
	elseif (location[player] or 0) == 0 then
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
	notify(player, { "Purchased:  %s", item.Name }, "good")
end

local function grantProduct(player, item)
	local text = giveReward(player, profiles[player], item)
	refresh(player)
	notify(player, { "Purchased:  %s", text }, "good")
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
			notify(player, { "Not enough coins:  %s more", fmt(def.Price - d.Coins) }, "bad")
			return
		end
		d.Coins -= def.Price
		d.Owned[id] = true
		d.Equipped = id
		applyChair(player)
		refresh(player)
		notify(player, { "Purchased:  %s", def.Name }, "good")
	elseif action == "equip" then
		if not ownsChair(player, d, def) or d.Equipped == id then return end
		local world = location[player] or 0
		if world ~= 0 then
			local zone = zoneOf(progress(d, world).Stage + 1)
			local need = zoneChair(world, zone)
			if def.Rank < need.Rank and zoneOpen(player, d, world, zone) then
				notify(player, { "This zone needs the %s or better", need.Name }, "bad")
				return
			end
		end
		d.Equipped = id
		applyChair(player)
		refresh(player)
	end
end)
