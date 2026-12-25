-- ChairObbyClient: LocalScript в StarterPlayer > StarterPlayerScripts
-- Интерфейс, движение препятствий, падения и поза «сидя в кресле».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")
local Workspace = game:GetService("Workspace")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local net = {} -- связь с сервером
for _, name in ipairs({ "ChairAction", "Notify", "GoLobby", "OpenShop", "ClaimReward", "SkipStage", "EnterWorld", "TestBuy", "SetLanguage",
	"TakeCoin", "ReplayZone" }) do
	net[name] = remotes:WaitForChild(name)
end
local shopFolder = ReplicatedStorage:WaitForChild("ChairShop")
local lobby = Workspace:WaitForChild("Lobby")
local lobbySpawn = lobby:WaitForChild("LobbySpawn")

-- Трассы построенных миров: [номер мира] = { папки этой трассы }
local worlds: { any } = {}
for i = 1, #ReplicatedStorage:WaitForChild("Worlds"):GetChildren() do
	local cfg = ReplicatedStorage.Worlds:WaitForChild(tostring(i))
	if cfg:GetAttribute("Ready") then
		local course = Workspace:WaitForChild(i == 1 and "Course" or "Course" .. i)
		worlds[i] = {
			folder = course, hazards = course:WaitForChild("Hazards"), movers = course:WaitForChild("Movers"),
			checkpoints = course:WaitForChild("Checkpoints"), coins = course:WaitForChild("Coins"), decor = course:WaitForChild("Decor"),
			start = course:WaitForChild("StartPad"), total = course:GetAttribute("TotalStages") or 1,
		}
	end
end
local ZONE_LENGTH = worlds[1].folder:GetAttribute("ZoneLength") or 10

local SETTINGS = {
	HitboxBottom = 0.5, -- нижний край «зоны поражения» над полом (колёсики не считаются)
	HitboxTop = 2.2,    -- верхний край относительно центра персонажа
}

----------------------------------------------------------------
-- ЯЗЫК
-- Все надписи в обоих скриптах написаны по-английски, а здесь их русский перевод.
-- Новая надпись: пишешь её в коде по-английски и добавляешь сюда строку ["English"] = "Русский".
-- Чего здесь нет, то останется английским. %s и %d — места для чисел и названий.
-- У кого Roblox на русском, видит русский; остальные — английский. Сменить можно в настройках игры.
----------------------------------------------------------------
local function skipsInRussian(n) -- склонение: 1 пропуск, 2 пропуска, 5 пропусков
	local word = "пропусков"
	if n % 10 == 1 and n % 100 ~= 11 then
		word = "пропуск"
	elseif n % 10 >= 2 and n % 10 <= 4 and (n % 100 < 12 or n % 100 > 14) then
		word = "пропуска"
	end
	return string.format("+%d %s", n, word)
end
local RU: { [string]: any } = {
	-- Кнопки и окна
	["Skip"] = "Пропустить",
	["Daily"] = "Ежедневно",
	["Gifts"] = "Подарки",
	["Settings"] = "Настройки",
	["Shop"] = "Магазин",
	["Chairs"] = "Кресла",
	["My Chairs"] = "Мои кресла",
	["Worlds"] = "Миры",
	["Music"] = "Музыка",
	["No tracks"] = "Нет треков",
	["Checkpoint"] = "Чекпоинт",
	["Lobby"] = "В лобби",
	["Menu"] = "Меню",
	["Coins"] = "Монеты",
	["Robux Shop"] = "Донат",
	["Language"] = "Язык",
	["English"] = "Русский",
	["Rolling sound"] = "Звук колёсиков",
	["Player list"] = "Список игроков",

	-- Кресла и магазин
	["Basic Chair"] = "Обычное кресло",
	["Boss Chair"] = "Кресло босса",
	["Gaming Chair"] = "Геймерское кресло",
	["Turbo Chair"] = "Турбо-кресло",
	["Golden Throne"] = "Золотой трон",
	["Comet Chair"] = "Кресло «Комета»",
	["School Desk"] = "Школьная парта",
	["Paper Plane"] = "Бумажный самолётик",
	["Basketball Chair"] = "Кресло-мяч",
	["Chemist Chair"] = "Кресло химика",
	["Principal's Throne"] = "Трон директора",
	["Rocket Bus"] = "Ракетный автобус",
	["Speed"] = "Скорость",
	["Double jump"] = "Двойной прыжок",
	["Dash"] = "Рывок",
	["Shield"] = "Щит",
	["Blocks a hit"] = "Щит от удара",
	["Triple jump"] = "Тройной прыжок",
	["Glides"] = "Парит в воздухе",
	["Smashes walls"] = "Таран стен",
	["Coin magnet"] = "Магнит монет",
	["No abilities"] = "Без умений",
	["Equipped"] = "Выбрано",
	["Equip"] = "Выбрать",
	["Buy a chair!"] = "Купи кресло!",
	["Chairs for «%s» arrive with that world"] = "Кресла мира «%s» появятся вместе с миром",
	["Free"] = "Бесплатно",
	["Exclusive"] = "Эксклюзив",
	["Coins ×%s"] = "Монеты ×%s",
	["%s coins"] = "%s монет",
	["Open shop"] = "Открыть магазин",

	-- Товары за Robux
	["Double coins for stages and finishes, forever"] = "Навсегда вдвое больше монет за этапы и финиш",
	["Coins ×%s, double jump, dash, shield. The best chair in World %s!"] = "Монеты ×%s, двойной прыжок, рывок, щит. Лучшее кресло мира %s!",
	["Coins ×%s, triple jump, glide, wall smash, shield. The best chair in World %s!"] = "Монеты ×%s, тройной прыжок, полёт, таран, щит. Лучшее кресло мира %s!",
	["1 skip"] = "1 пропуск",
	["5 skips"] = "5 пропусков",
	["Handful of coins"] = "Горсть монет",
	["Bag of coins"] = "Мешок монет",
	["Chest of coins"] = "Сундук монет",
	["Owned"] = "Куплено",
	["Studio test mode: items are free until they have an ID"] = "Режим проверки в Студии: покупки бесплатные, пока у товаров нет ID",

	-- Ворота зон
	["Gate locked"] = "Ворота закрыты",
	["Zone %d opens with the %s or better"] = "Для зоны %d нужно: «%s» или сильнее",
	["Buy for %s coins"] = "Купить за %s монет",
	["%s coins to go"] = "Не хватает %s монет",
	["Replay zone %d for coins"] = "Пройти зону %d ещё раз",
	["%s: opens every zone  ·  R$ %s"] = "%s: все зоны  ·  R$ %s",
	["Zone %d is open. Go!"] = "Зона %d открыта. Вперёд!",
	["Zone %d again: collect more coins!"] = "Снова зона %d: собирай монеты!",
	["You are on the %s now: this zone needs it"] = "Ты пересел: %s. Без него эту зону не пройти",
	["This zone needs the %s or better"] = "Для этой зоны нужно: %s или сильнее",
	["Opens zone %d"] = "Откроет зону %d",
	["Opens all zones"] = "Откроет все зоны",
	["YOU NEED:"] = "НУЖНО:",

	-- Награды и подарки
	["Day %s"] = "День %s",
	["+ skip"] = "+ пропуск",
	["+ 2 skips"] = "+ 2 пропуска",
	["Better chair = bigger rewards!"] = "Чем лучше твоё кресло, тем больше награда!",
	["Better chair = more coins in every pack!"] = "Чем лучше твоё кресло, тем больше монет в каждом наборе!",
	["Skip ticket"] = "Пропуск",
	["Claim reward"] = "Забрать награду",
	["Next reward in %s"] = "Следующая через %s",
	["Claim"] = "Забрать",
	["Claimed"] = "Получено",
	["Better chair = bigger gifts. New ones tomorrow!"] = "Чем лучше кресло, тем больше подарки. Завтра будут новые!",

	-- Миры
	["World %s"] = "Мир %s",
	["Office"] = "Офис",
	["School"] = "Школа",
	["Airport"] = "Аэропорт",
	["Skyscraper"] = "Небоскрёб",
	["Space"] = "Космос",
	["Play"] = "Играть",
	["Soon"] = "Скоро",
	["This world is still being built"] = "Этот мир ещё строится",
	["Finish World %d"] = "Пройди мир %d",
	["Finish World %d first: then «%s» opens!"] = "Сначала пройди мир %d, и откроется «%s»!",
	["You need the %s or better"] = "Нужно: %s или сильнее",
	["World %d «%s» is open! Go through the door"] = "Мир %d «%s» открыт! Заезжай в дверь",

	-- Во время игры
	["Zone %d  ·  Stage %d of %d"] = "Зона %d  ·  Этап %d из %d",
	["Best  %s"] = "Рекорд  %s",
	["No record yet"] = "Рекорда пока нет",
	["Dash [Q]"] = "Рывок [Q]",
	["Double jump: press jump again in the air"] = "Двойной прыжок: нажми прыжок ещё раз в воздухе",
	["Dash: tap the lightning bolt"] = "Рывок: жми на молнию",
	["Dash: press Q"] = "Рывок: клавиша Q",
	["Triple jump: you can jump twice more in the air"] = "Тройной прыжок: в воздухе можно прыгнуть ещё дважды",
	["Hold jump in the air to glide"] = "Держи прыжок в воздухе, и кресло полетит",
	["Your dash breaks book walls: press Q"] = "Рывок пробивает книжные стены: клавиша Q",
	["Your dash breaks book walls: tap the lightning bolt"] = "Рывок пробивает книжные стены: жми на молнию",
	["Dash into the books: press Q!"] = "Рывок в книги: клавиша Q!",
	["Dash into the books: tap the lightning bolt!"] = "Рывок в книги: жми на молнию!",
	["The shield blocks a hit and recharges in %d seconds"] = "Щит простит удар и зарядится за %d секунд",
	["Press again to skip this stage"] = "Нажми ещё раз, чтобы пропустить этап",
	["No skips left. Look for them in gifts!"] = "Пропусков нет. Ищи их в подарках!",
	["No music added yet"] = "Музыка ещё не добавлена",

	-- Сообщения сервера
	["World %d «%s» opens soon!"] = "Мир %d «%s» скоро откроется!",
	["Continuing from checkpoint %d"] = "Продолжаем с чекпоинта %d",
	["Day %d:  %s"] = "День %d:  %s",
	["Gift:  %s"] = "Подарок:  %s",
	["+%s coins"] = "+%s монет",
	["%s  and  %s"] = "%s  и  %s",
	["Skips only work on the track"] = "Пропуск работает только на трассе",
	["You have to beat the last stage yourself!"] = "Последний этап надо пройти самому!",
	["You are out of skips"] = "Пропуски закончились",
	["Stage %d skipped. This run is not timed"] = "Этап %d пропущен. Время не в зачёт",
	["Zone %d complete!   +%s coins"] = "Зона %d пройдена!   +%s монет",
	["Checkpoint %d/%d   +%s coins"] = "Чекпоинт %d/%d   +%s монет",
	["FINISH! %s\n%s+%s coins"] = "ФИНИШ! %s\n%s+%s монет",
	["FINISH!\n%s+%s coins"] = "ФИНИШ!\n%s+%s монет",
	["FIRST TIME!  "] = "ПЕРВЫЙ ФИНИШ!  ",
	["NEW RECORD!  "] = "НОВЫЙ РЕКОРД!  ",
	["You are already in this world"] = "Ты уже в этом мире",
	["Purchased:  %s"] = "Куплено:  %s",
	["Not enough coins:  %s more"] = "Не хватает монет:  ещё %s",

	-- Таблички в мире
	["OFFICE CHAIR OBBY"] = "ОББИ НА ОФИСНОМ КРЕСЛЕ",
	["CHAIR SHOP"] = "МАГАЗИН КРЕСЕЛ",
	["SCHOOL CHAIRS"] = "ШКОЛЬНЫЕ КРЕСЛА",
	["BEST TIME"] = "ЛУЧШЕЕ ВРЕМЯ",
	["WORLD %s"] = "МИР %s",
	["ZONE %s"] = "ЗОНА %s",
	["SOON"] = "СКОРО",
	["START"] = "СТАРТ",
	["FINISH"] = "ФИНИШ",
	["OFFICE"] = "ОФИС",
	["SCHOOL"] = "ШКОЛА",
	["AIRPORT"] = "АЭРОПОРТ",
	["SKYSCRAPER"] = "НЕБОСКРЁБ",
	["SPACE"] = "КОСМОС",
	["RECEPTION"] = "РЕСЕПШН",
	["OPEN OFFICE"] = "ОПЕНСПЕЙС",
	["WAREHOUSE"] = "СКЛАД",
	["SERVER ROOM"] = "СЕРВЕРНАЯ",
	["ROOFTOP"] = "КРЫША",
	["HALLWAY"] = "КОРИДОР",
	["CLASSROOM"] = "КЛАСС",
	["SCIENCE LAB"] = "ЛАБОРАТОРИЯ",
	["GYM"] = "СПОРТЗАЛ",
	["PROM NIGHT"] = "ВЫПУСКНОЙ",
	["BOSS"] = "БОСС",
	["DON'T FALL!"] = "НЕ ПАДАЙ!",
	["GO GO GO!"] = "ВПЕРЁД!",
	["YOU CAN DO IT!"] = "ТЫ СМОЖЕШЬ!",
	["ALMOST THERE!"] = "ПОЧТИ!",
	["PICK A DOOR!"] = "УГАДАЙ ДВЕРЬ!",
	["FULL SPEED!"] = "РАЗГОНЯЙСЯ!",
	["DON'T STOP!"] = "НЕ СТОЙ!",
	["RUN!"] = "УДИРАЙ!",
	["FLY!"] = "ЛЕТИ!",
	["DOUBLE JUMP!"] = "ДВОЙНОЙ ПРЫЖОК!",
	["CLIMB UP!"] = "ЛЕЗЬ НАВЕРХ!",
	["DASH IN THE AIR!"] = "РЫВОК В ВОЗДУХЕ!",
	["DASH TO THE GATE!"] = "РЫВОК К ВОРОТАМ!",
	["REMEMBER THE CODE!"] = "ЗАПОМНИ КОД!",
	["SHIELD ON!"] = "ВКЛЮЧАЙ ЩИТ!",
	["LOCKERS BITE!"] = "ШКАФЧИКИ КУСАЮТСЯ!",
	["SOLVE IT!"] = "РЕШИ ПРИМЕР!",
	["HOP ON THE BUS!"] = "САДИСЬ НА АВТОБУС!",
	["RED EYES: FREEZE!"] = "КРАСНЫЕ ГЛАЗА: ЗАМРИ!",
	["DASH TO SMASH!"] = "ПРОБЕЙ РЫВКОМ!",
	["RUN AND SMASH!"] = "УДИРАЙ И ПРОБИВАЙ!",
	["HOLD JUMP TO GLIDE!"] = "ДЕРЖИ ПРЫЖОК И ЛЕТИ!",
	["RIDE A BUBBLE!"] = "ПРОКАТИСЬ НА ПУЗЫРЕ!",
	["TRIPLE JUMP!"] = "ТРОЙНОЙ ПРЫЖОК!",
	["WATCH THE BALLS!"] = "БЕРЕГИСЬ МЯЧЕЙ!",
	["SHIELD ×%s!"] = "ЩИТ ×%s!",
	["STAY ON THE BRIGHT COLOUR!"] = "СТОЙ НА ЯРКОМ ЦВЕТЕ!",
	["NO RUNNING!"] = "НЕ БЕГАТЬ!",
	["A+"] = "5+",
	["HURRY UP!"] = "ПОТОРОПИСЬ!",
	["HOMEWORK: WIN!"] = "ДОМАШКА: ПОБЕДИТЬ!",
	["BE COOL!"] = "БУДЬ КРУТЫМ!",
	["STOP"] = "СТОП",
	["LAST STAGE!"] = "ПОСЛЕДНИЙ ЭТАП!",
	["TODAY'S TASK:"] = "ЗАДАЧА НА СЕГОДНЯ:",
	["roll to the finish"] = "доехать до финиша",
	["on a chair!"] = "на кресле!",
	["Loading..."] = "Загрузка...",
	["Records will appear once the game is published"] = "Рекорды появятся после публикации игры",
	["Could not load the records, trying again soon"] = "Не удалось загрузить рекорды, попробуем позже",
	["Nobody has finished yet. Be the first!"] = "Пока никто не доехал до финиша. Будь первым!",
	["+%d skip"] = skipsInRussian,
	["+%d skips"] = skipsInRussian,
}

local language = "en"
local autoLocalize = true -- можно ли Roblox самому переводить английский текст на другие языки

-- Русский перевод надписи или nil. Числа подставляются сами: «600 coins» находится по строке «%s coins»
local function russian(text)
	if RU[text] then return RU[text] end
	local numbers = {}
	local key = string.gsub(text, "%d[%d,%.]*", function(n)
		local tail = string.match(n, "[,%.]*$") or ""
		table.insert(numbers, string.sub(n, 1, #n - #tail))
		return "%s" .. tail
	end)
	if #numbers > 0 and type(RU[key]) == "string" then
		return string.format(RU[key], table.unpack(numbers))
	end
	-- таблички из нескольких строк или частей переводим по кусочкам
	for _, separator in ipairs({ "\n", " · " }) do
		if string.find(text, separator, 1, true) then
			local parts, found = string.split(text, separator), false
			for i, part in ipairs(parts) do
				local translated = russian(part)
				found = found or translated ~= nil
				parts[i] = translated or part
			end
			return found and table.concat(parts, separator) or nil
		end
	end
	return nil
end

-- Готовый текст на нужном языке. message — строка или { "фраза с %d и %s", значения... }
local function say(message)
	if type(message) == "string" then
		return language == "ru" and russian(message) or message
	elseif type(message) ~= "table" then
		return message
	end
	local values = {}
	for i = 2, #message do
		values[i - 1] = say(message[i])
	end
	local phrase = language == "ru" and RU[message[1]] or message[1]
	if type(phrase) == "function" then
		return phrase(table.unpack(values))
	end
	return string.format(phrase, table.unpack(values))
end

-- Поставить надпись так, чтобы она сама менялась вместе с языком
local spoken = {} -- [надпись] = что на ней написано
local function setText(textLabel, message)
	spoken[textLabel] = message
	textLabel.Text = say(message)
end

----------------------------------------------------------------
-- Вспомогательное
----------------------------------------------------------------
local function fmt(n) -- 1,234; от миллиона коротко: 1.25M
	if n >= 1000000 then
		return string.format("%.2f", math.floor(n / 10000) / 100):gsub("%.?0+$", "") .. "M"
	end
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
	return player:GetAttribute("Location") or 0 -- 0 = лобби, 1 = Мир 1, 2 = Мир 2
end
-- мир, в котором игрок сейчас, а в лобби — где он играл последний раз
local function currentWorld()
	return math.clamp(player:GetAttribute("World") or 1, 1, #worlds)
end

local function respawnCFrame(loc, stage)
	if loc == 0 then
		local p = lobbySpawn.Position + Vector3.new(0, 4, 0)
		return CFrame.lookAt(p, p + Vector3.new(1, 0, 0)), p.Y - 30
	end
	local world = worlds[loc] or worlds[1]
	local pad = (stage > 0 and world.checkpoints:FindFirstChild("Checkpoint" .. stage)) or world.start
	local top = pad.Position + Vector3.new(0, pad.Size.Y / 2 + 3.5, 0)
	-- Exit — куда от этой площадки идёт трасса, FallY — ниже этой высоты игрок считается упавшим
	return CFrame.lookAt(top, top + CFrame.Angles(0, math.rad(pad:GetAttribute("Exit") or 0), 0) * Vector3.new(1, 0, 0)),
		pad:GetAttribute("FallY") or (top.Y - 40)
end

----------------------------------------------------------------
-- Интерфейс (создаётся кодом, руками НЕ рисовать)
-- По краям экрана крупные рисованные значки с подписями, центр свободен.
----------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ChairObbyUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- считаем от самого верха экрана
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local INK = rgb(27, 21, 46)            -- тёмная обводка значков и букв
local FONT = Enum.Font.GothamBlack     -- жирный шрифт с русскими буквами
local FONT_NUM = Enum.Font.FredokaOne  -- круглые мультяшные цифры (русских букв в нём нет)

local function make(className, props, parent)
	local o = Instance.new(className)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

-- скругление: без числа — полностью круглое (кружок или «таблетка»)
local function round(parent, radius)
	return make("UICorner", { CornerRadius = radius and UDim.new(0, radius) or UDim.new(0.5, 0) }, parent)
end

-- обводка: border = true обводит рамку, иначе буквы
local function outline(parent, thickness, color, border)
	return make("UIStroke", {
		Thickness = thickness,
		Color = color or INK,
		ApplyStrokeMode = border and Enum.ApplyStrokeMode.Border or Enum.ApplyStrokeMode.Contextual,
	}, parent)
end

-- перелив: colors = { верх, низ }
local function gradient(parent, colors, rotation)
	return make("UIGradient", { Color = ColorSequence.new(colors[1], colors[2]), Rotation = rotation or 90 }, parent)
end
local function setGradient(grad, colors)
	grad.Color = ColorSequence.new(colors[1], colors[2])
end

-- надпись с тёмной обводкой; stroke = 0 убирает обводку
local function label(parent, props, stroke)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = FONT
	t.TextColor3 = WHITE
	t.TextSize = 20
	t.Text = ""
	for k, v in pairs(props) do
		t[k] = v
	end
	if t.Font == FONT_NUM then
		t.AutoLocalize = false -- числа переводить незачем
	elseif russian(t.Text) then
		setText(t, t.Text)
	end
	if stroke ~= 0 then
		outline(t, stroke or 3)
	end
	t.Parent = parent
	return t
end

local function tween(obj, goal, time, style, direction, repeatCount, reverses)
	local tw = TweenService:Create(obj, TweenInfo.new(
		time,
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out,
		repeatCount or 0,
		reverses or false
	), goal)
	tw:Play()
	return tw
end

-- «подпрыгивание»: резко больше и плавно назад
local function pop(scale, size)
	scale.Scale = size or 1.3
	tween(scale, { Scale = 1 }, 0.4, Enum.EasingStyle.Back)
end

-- Цвета кнопок и плашек: верх и низ перелива
local PALETTE = {
	blue = { rgb(105, 195, 255), rgb(45, 115, 240) },
	purple = { rgb(205, 145, 255), rgb(130, 70, 225) },
	green = { rgb(150, 240, 95), rgb(50, 180, 60) },
	orange = { rgb(255, 200, 80), rgb(245, 120, 35) },
	red = { rgb(255, 125, 115), rgb(220, 50, 65) },
	gold = { rgb(255, 235, 110), rgb(250, 160, 30) },
	grey = { rgb(205, 208, 222), rgb(135, 138, 160) },
	white = { rgb(255, 255, 255), rgb(214, 224, 245) },
	dark = { rgb(75, 75, 105), rgb(45, 43, 70) },
	metal = { rgb(225, 230, 242), rgb(150, 158, 182) },
	wood = { rgb(215, 155, 95), rgb(160, 100, 55) },
}

----------------------------------------------------------------
-- РИСОВАННЫЕ ЗНАЧКИ
-- Каждый собран из кружков и скруглённых плашек в сетке 100×100,
-- поэтому картинки загружать в Roblox не нужно.
-- S(x, y, ширина, высота, скругление 0..0.5, поворот, цвета) — часть с обводкой
-- D(...) — деталь внутри, без обводки;  J(...) — часть, слитая с соседними
----------------------------------------------------------------
local function shape(outer, line)
	return function(x, y, w, h, r, rot, colors)
		return { x = x, y = y, w = w, h = h, r = r, rot = rot or 0, colors = colors, outer = outer, line = line }
	end
end
local S = shape(true, true)
local J = shape(true, false)
local D = shape(false, false)
local INK2 = { INK, INK }
local P = PALETTE

local ICONS = {
	cart = {
		S(16, 20, 26, 9, 0.5, 0, P.metal), S(32, 44, 54, 9, 0.5, 74, P.metal),
		S(62, 40, 60, 34, 0.25, 0, P.orange),
		D(48, 40, 5, 20, 0.5, 0, { rgb(255, 240, 200), rgb(255, 215, 150) }),
		D(62, 40, 5, 20, 0.5, 0, { rgb(255, 240, 200), rgb(255, 215, 150) }),
		D(76, 40, 5, 20, 0.5, 0, { rgb(255, 240, 200), rgb(255, 215, 150) }),
		S(62, 67, 54, 9, 0.5, 0, P.metal),
		S(46, 85, 18, 18, 0.5, 0, P.dark), D(46, 85, 7, 7, 0.5, 0, P.white),
		S(79, 85, 18, 18, 0.5, 0, P.dark), D(79, 85, 7, 7, 0.5, 0, P.white),
	},
	chair = {
		S(50, 72, 9, 20, 0.3, 0, P.metal),
		S(33, 83, 38, 8, 0.5, -20, P.metal), S(67, 83, 38, 8, 0.5, 20, P.metal), S(50, 84, 8, 14, 0.3, 0, P.metal),
		S(16, 92, 12, 12, 0.5, 0, P.dark), S(50, 93, 12, 12, 0.5, 0, P.dark), S(84, 92, 12, 12, 0.5, 0, P.dark),
		S(50, 27, 46, 48, 0.32, 0, P.blue),
		D(50, 17, 28, 9, 0.5, 0, { rgb(200, 235, 255), rgb(160, 215, 255) }),
		D(50, 33, 26, 5, 0.5, 0, { rgb(60, 130, 235), rgb(50, 120, 230) }),
		S(16, 45, 24, 9, 0.5, 0, P.dark), S(84, 45, 24, 9, 0.5, 0, P.dark),
		S(17, 54, 8, 16, 0.4, 0, P.dark), S(83, 54, 8, 16, 0.4, 0, P.dark),
		S(50, 59, 66, 17, 0.45, 0, P.blue), D(50, 55, 46, 4, 0.5, 0, { rgb(200, 235, 255), rgb(160, 215, 255) }),
	},
	players = {
		S(74, 34, 28, 28, 0.5, 0, P.orange), S(74, 72, 44, 40, 0.4, 0, P.orange),
		S(38, 28, 36, 36, 0.5, 0, P.blue), S(38, 74, 60, 46, 0.4, 0, P.blue),
	},
	menu = { S(50, 24, 78, 19, 0.5, 0, P.blue), S(50, 50, 78, 19, 0.5, 0, P.gold), S(50, 76, 78, 19, 0.5, 0, P.green) },
	flag = {
		S(28, 91, 34, 11, 0.5, 0, P.metal), S(28, 50, 9, 82, 0.5, 0, P.wood),
		S(60, 31, 58, 40, 0.22, -4, P.green),
		D(52, 36, 20, 8, 0.5, 45, P.white), D(66, 30, 30, 8, 0.5, -48, P.white),
	},
	house = {
		S(72, 24, 13, 26, 0.2, 0, P.metal), S(50, 42, 56, 56, 0.14, 45, P.red),
		S(50, 68, 56, 42, 0.14, 0, { rgb(255, 245, 220), rgb(245, 215, 165) }),
		S(50, 77, 18, 24, 0.3, 0, P.wood), D(55, 78, 4, 4, 0.5, 0, P.gold),
		D(50, 38, 13, 13, 0.5, 0, P.blue),
	},
	music = {
		J(63, 20, 56, 17, 0.35, -10, P.purple), J(39, 50, 11, 54, 0.4, 0, P.purple), J(86, 42, 11, 54, 0.4, 0, P.purple),
		S(29, 77, 34, 25, 0.5, -14, P.purple), S(76, 69, 34, 25, 0.5, -14, P.purple),
		D(24, 73, 12, 6, 0.5, -20, P.white), D(71, 65, 12, 6, 0.5, -20, P.white),
	},
	music_off = {
		J(63, 20, 56, 17, 0.35, -10, P.grey), J(39, 50, 11, 54, 0.4, 0, P.grey), J(86, 42, 11, 54, 0.4, 0, P.grey),
		S(29, 77, 34, 25, 0.5, -14, P.grey), S(76, 69, 34, 25, 0.5, -14, P.grey),
		S(52, 50, 112, 13, 0.5, -42, P.red),
	},
	calendar = {
		S(50, 34, 80, 44, 0.3, 0, P.red), S(50, 62, 80, 62, 0.2, 0, P.white),
		S(31, 14, 10, 22, 0.5, 0, P.metal), S(69, 14, 10, 22, 0.5, 0, P.metal),
	},
	gift = {
		S(36, 20, 32, 19, 0.5, 28, P.gold), S(64, 20, 32, 19, 0.5, -28, P.gold),
		S(50, 67, 68, 50, 0.14, 0, P.purple), D(50, 68, 15, 47, 0, 0, P.gold),
		S(50, 41, 82, 22, 0.3, 0, P.purple), D(50, 41, 15, 21, 0, 0, P.gold),
		S(50, 25, 17, 17, 0.5, 0, P.gold),
	},
	gear = {
		J(50, 50, 94, 22, 0.3, 0, P.metal), J(50, 50, 94, 22, 0.3, 45, P.metal),
		J(50, 50, 94, 22, 0.3, 90, P.metal), J(50, 50, 94, 22, 0.3, 135, P.metal),
		J(50, 50, 70, 70, 0.5, 0, P.metal),
		D(50, 50, 42, 42, 0.5, 0, INK2), D(50, 50, 31, 31, 0.5, 0, P.blue),
	},
	globe = {
		S(50, 50, 86, 86, 0.5, 0, P.blue),
		D(37, 35, 34, 22, 0.5, 18, P.green), D(29, 47, 20, 18, 0.5, 0, P.green), D(37, 66, 16, 24, 0.5, -15, P.green),
		D(69, 56, 26, 32, 0.5, -18, P.green), D(66, 29, 20, 13, 0.5, 20, P.green),
		D(32, 21, 20, 7, 0.5, -32, P.white),
	},
	skip = {
		J(24, 33, 54, 22, 0.5, 45, P.white), J(24, 67, 54, 22, 0.5, -45, P.white),
		J(66, 33, 54, 22, 0.5, 45, P.green), J(66, 67, 54, 22, 0.5, -45, P.green),
	},
	trophy = {
		S(22, 32, 32, 34, 0.5, 0, P.gold), D(22, 32, 13, 15, 0.5, 0, INK2),
		S(78, 32, 32, 34, 0.5, 0, P.gold), D(78, 32, 13, 15, 0.5, 0, INK2),
		S(50, 68, 13, 22, 0.2, 0, P.gold), S(50, 35, 50, 54, 0.42, 0, P.gold),
		S(50, 13, 60, 13, 0.5, 0, P.gold), S(50, 85, 48, 17, 0.35, 0, P.wood),
		D(36, 35, 7, 24, 0.5, 0, P.white),
	},
	coin = {
		S(50, 50, 90, 90, 0.5, 0, P.gold), D(50, 50, 66, 66, 0.5, 0, { rgb(225, 135, 20), rgb(235, 150, 30) }),
		D(50, 51, 58, 58, 0.5, 0, { rgb(255, 225, 100), rgb(255, 200, 60) }),
		D(50, 40, 20, 22, 0.35, 0, { rgb(225, 135, 20), rgb(225, 135, 20) }),
		D(50, 56, 32, 8, 0.5, 0, { rgb(225, 135, 20), rgb(225, 135, 20) }),
		D(50, 66, 6, 14, 0.3, 0, { rgb(225, 135, 20), rgb(225, 135, 20) }),
		D(30, 22, 18, 7, 0.5, -42, P.white),
	},
	watch = {
		S(50, 11, 12, 16, 0.2, 0, P.metal), S(50, 6, 24, 9, 0.4, 0, P.metal), S(82, 23, 16, 10, 0.4, 45, P.metal),
		S(50, 57, 80, 80, 0.5, 0, P.red), D(50, 57, 60, 60, 0.5, 0, P.white),
		D(50, 46, 7, 26, 0.5, 0, INK2), D(59, 60, 22, 7, 0.5, 20, INK2), D(50, 57, 10, 10, 0.5, 0, P.red),
	},
	lock = {
		S(50, 32, 46, 52, 0.5, 0, P.metal), D(50, 35, 22, 32, 0.5, 0, INK2),
		S(50, 65, 66, 50, 0.22, 0, P.gold), D(50, 60, 14, 14, 0.5, 0, INK2), D(50, 70, 7, 18, 0.4, 0, INK2),
	},
	check = {
		J(32, 60, 40, 19, 0.5, 45, P.green), J(62, 48, 66, 19, 0.5, -50, P.green),
	},
	close = {
		J(50, 50, 84, 22, 0.5, 45, P.white), J(50, 50, 84, 22, 0.5, -45, P.white),
	},
	-- значки миров
	office = {
		S(50, 76, 16, 18, 0.2, 0, P.metal), S(50, 87, 52, 11, 0.5, 0, P.metal),
		S(50, 41, 92, 62, 0.14, 0, P.dark), D(50, 40, 78, 48, 0.1, 0, P.blue),
		D(38, 33, 36, 6, 0.5, 0, P.white), D(32, 45, 24, 6, 0.5, 0, P.white),
	},
	school = {
		S(50, 84, 78, 20, 0.25, 0, P.red), D(58, 84, 50, 5, 0.5, 0, P.white),
		S(54, 65, 72, 20, 0.25, 0, P.blue), D(62, 65, 44, 5, 0.5, 0, P.white),
		S(47, 46, 66, 20, 0.25, 0, P.orange), D(55, 46, 38, 5, 0.5, 0, P.white),
		S(47, 20, 30, 28, 0.5, 0, P.red), S(56, 5, 16, 8, 0.5, -30, P.green),
	},
	airport = {
		J(50, 50, 24, 96, 0.5, 45, P.white), S(46, 54, 98, 21, 0.45, 45, P.orange), S(22, 78, 46, 14, 0.45, 45, P.orange),
		D(74, 26, 12, 14, 0.5, 45, P.blue), D(50, 50, 20, 60, 0.4, 45, P.white),
	},
	skyscraper = {
		S(22, 66, 32, 60, 0.1, 0, P.purple), S(80, 62, 30, 68, 0.1, 0, P.purple), S(50, 52, 42, 88, 0.12, 0, P.blue),
		D(41, 24, 10, 10, 0.2, 0, P.gold), D(59, 24, 10, 10, 0.2, 0, P.gold),
		D(41, 42, 10, 10, 0.2, 0, P.gold), D(59, 42, 10, 10, 0.2, 0, P.white),
		D(41, 60, 10, 10, 0.2, 0, P.white), D(59, 60, 10, 10, 0.2, 0, P.gold),
		D(50, 84, 16, 22, 0.3, 0, INK2), D(17, 54, 9, 9, 0.2, 0, P.gold), D(83, 46, 9, 9, 0.2, 0, P.gold),
	},
	space = {
		S(50, 50, 66, 66, 0.5, 0, P.purple), D(38, 34, 22, 9, 0.5, -20, P.white), D(62, 66, 14, 14, 0.5, 0, P.blue),
		S(50, 53, 104, 13, 0.5, -20, P.gold),
	},
}

-- значки для окна «Донат»
ICONS.gem = {
	S(50, 50, 56, 56, 0.1, 45, { rgb(130, 235, 255), rgb(50, 130, 245) }),
	S(50, 32, 84, 24, 0.35, 0, { rgb(190, 250, 255), rgb(95, 205, 255) }),
	D(50, 54, 28, 28, 0.08, 45, { rgb(195, 248, 255), rgb(110, 200, 255) }),
	D(50, 32, 30, 15, 0.3, 0, { rgb(240, 255, 255), rgb(190, 242, 255) }),
	D(22, 29, 12, 6, 0.5, -25, P.white),
}
-- умения кресел
ICONS.dash = {
	J(60, 27, 24, 50, 0.2, 26, P.gold), J(40, 73, 24, 50, 0.2, 26, P.gold), J(50, 50, 56, 19, 0.3, -8, P.gold),
	D(63, 24, 7, 28, 0.5, 26, P.white),
}
ICONS.shield = {
	J(50, 36, 72, 50, 0.22, 0, P.blue), J(50, 58, 51, 51, 0.14, 45, P.blue),
	D(50, 36, 48, 30, 0.22, 0, { rgb(190, 235, 255), rgb(130, 200, 255) }), D(50, 53, 34, 34, 0.14, 45, { rgb(150, 210, 255), rgb(130, 200, 255) }),
}
ICONS.jump2 = {
	J(34, 36, 44, 18, 0.45, -45, P.green), J(66, 36, 44, 18, 0.45, 45, P.green),
	J(34, 70, 44, 18, 0.45, -45, P.green), J(66, 70, 44, 18, 0.45, 45, P.green),
}
ICONS.jump3 = {}
for i = 0, 2 do
	table.insert(ICONS.jump3, J(35, 24 + i * 27, 42, 16, 0.45, -42, P.orange))
	table.insert(ICONS.jump3, J(65, 24 + i * 27, 42, 16, 0.45, 42, P.orange))
end
ICONS.glide = { -- бумажный самолётик
	J(44, 58, 74, 16, 0.3, -32, P.metal), J(40, 40, 78, 18, 0.35, -14, P.white), J(60, 60, 18, 66, 0.35, 24, P.white),
	D(52, 48, 60, 5, 0.5, -38, P.blue),
}
ICONS.ram = { -- кулак-таран: молния пробивает кирпич
	S(30, 26, 40, 26, 0.12, -8, P.red), S(76, 24, 34, 26, 0.12, 14, P.red), S(24, 76, 34, 26, 0.12, 10, P.red), S(72, 78, 40, 26, 0.12, -12, P.red),
	J(58, 30, 20, 42, 0.2, 26, P.gold), J(42, 70, 20, 42, 0.2, 26, P.gold), J(50, 50, 48, 17, 0.3, -8, P.gold),
}
ICONS.magnet = {
	S(28, 34, 24, 48, 0.1, 0, P.red), S(72, 34, 24, 48, 0.1, 0, P.red), S(50, 66, 68, 44, 0.5, 0, P.red), S(28, 16, 24, 18, 0.1, 0, P.metal), S(72, 16, 24, 18, 0.1, 0, P.metal),
	D(28, 44, 21, 26, 0, 0, P.red), D(72, 44, 21, 26, 0, 0, P.red), D(50, 45, 21, 40, 0.45, 0, INK2),
}
ICONS.plus = { J(50, 50, 80, 26, 0.35, 0, P.white), J(50, 50, 26, 80, 0.35, 0, P.white) }

-- монетка поменьше в любом месте значка
do
	local COIN_DARK = { rgb(225, 135, 20), rgb(235, 150, 30) }
	local function smallCoin(list, x, y, size)
		table.insert(list, S(x, y, size, size, 0.5, 0, P.gold))
		table.insert(list, D(x, y, size * 0.62, size * 0.62, 0.5, 0, COIN_DARK))
		table.insert(list, D(x, y, size * 0.46, size * 0.46, 0.5, 0, { rgb(255, 225, 100), rgb(255, 200, 60) }))
	end
	ICONS.coins1 = {}
	smallCoin(ICONS.coins1, 32, 64, 46)
	smallCoin(ICONS.coins1, 70, 66, 46)
	smallCoin(ICONS.coins1, 51, 36, 50)
	ICONS.coins2 = {
		S(50, 24, 40, 16, 0.4, 0, P.wood), S(50, 62, 80, 66, 0.45, 0, P.wood), S(50, 33, 46, 10, 0.5, 0, P.gold),
	}
	smallCoin(ICONS.coins2, 50, 63, 42)
	smallCoin(ICONS.coins2, 86, 84, 26)
	ICONS.coins3 = {}
	smallCoin(ICONS.coins3, 30, 36, 34)
	smallCoin(ICONS.coins3, 70, 36, 34)
	smallCoin(ICONS.coins3, 50, 28, 38)
	for _, piece in ipairs({
		S(50, 66, 92, 50, 0.14, 0, P.wood), S(50, 50, 96, 16, 0.4, 0, P.gold),
		S(22, 72, 10, 38, 0.2, 0, P.gold), S(78, 72, 10, 38, 0.2, 0, P.gold),
		S(50, 62, 20, 24, 0.3, 0, P.gold), D(50, 63, 7, 11, 0.4, 0, INK2),
	}) do
		table.insert(ICONS.coins3, piece)
	end
end

-- клетчатый флаг финиша: клетки проще расставить циклом
do
	local flag = { S(20, 52, 10, 94, 0.5, 0, P.wood), S(60, 34, 72, 52, 0.08, 0, P.white) }
	for i = 0, 3 do
		for j = 0, 2 do
			if (i + j) % 2 == 0 then
				table.insert(flag, D(33 + i * 18, 17 + j * 17.3, 18.4, 17.6, 0, 0, INK2))
			end
		end
	end
	ICONS.finish = flag
end

local function drawPiece(holder, s, grow, colors, z)
	local side = math.min(s.w, s.h)
	local f = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(s.x / 100, s.y / 100),
		Size = UDim2.fromScale((s.w + grow * 2) / 100, (s.h + grow * 2) / 100),
		Rotation = s.rot,
		BackgroundColor3 = colors and WHITE or INK,
		BorderSizePixel = 0,
		ZIndex = z,
	}, holder)
	local radius = math.min(0.5, (s.r * side + grow) / (side + grow * 2))
	if radius > 0 then
		make("UICorner", { CornerRadius = UDim.new(radius, 0) }, f)
	end
	if colors then
		gradient(f, colors, 90 - s.rot) -- свет всегда падает сверху, даже на повёрнутую деталь
	end
end

-- Рисует значок размером size точек; props — положение и прочее
local function drawIcon(parent, name, size, props)
	local holder = make("Frame", {
		Name = "Icon_" .. name,
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
	}, nil)
	for k, v in pairs(props or {}) do
		holder[k] = v
	end
	local shapes = ICONS[name] or ICONS.coin
	for _, s in ipairs(shapes) do
		if s.outer then
			drawPiece(holder, s, 6, nil, 1) -- общий тёмный контур
		end
	end
	for _, s in ipairs(shapes) do
		if s.line then
			drawPiece(holder, s, 2.6, nil, 2) -- тонкая линия между частями
		end
		drawPiece(holder, s, 0, s.colors, 2)
	end
	holder.Parent = parent
	return holder
end

local CENTER = Vector2.new(0.5, 0.5)

----------------------------------------------------------------
-- Группы по краям экрана. Размер подстраивается под экран: телефон, ноутбук, монитор
----------------------------------------------------------------
local camera = Workspace.CurrentCamera
local autoScales = {}
local function updateScales()
	-- размер места без вырезов камеры: на телефоне оно уже экрана, иначе широкое окно обрежется по краям
	local v = gui.AbsoluteSize
	if v.X < 1 or v.Y < 1 then v = camera.ViewportSize end
	for _, a in ipairs(autoScales) do
		a.scale.Scale = math.clamp(math.min(v.Y / a.height, v.X / a.width), a.min, a.max)
	end
end
-- height, width — экран, на котором размер равен 1
local function autoScale(frame, height, width, min, max)
	table.insert(autoScales, { scale = make("UIScale", {}, frame), height = height, width = width, min = min, max = max })
end
local function cluster(name, anchor, position, size)
	local f = make("Frame", {
		Name = name,
		AnchorPoint = anchor,
		Position = position,
		Size = size,
		BackgroundTransparency = 1,
	}, gui)
	autoScale(f, 600, 1280, 0.5, 1.25)
	return f
end

----------------------------------------------------------------
-- Кнопка-значок с подписью
----------------------------------------------------------------
local badgeButtons = {} -- кнопки, которые покачиваются, когда на них горит «!»

local function iconButton(parent, iconName, caption, x, y, size)
	size = size or 72
	local button = make("TextButton", {
		Name = "Button_" .. iconName,
		AnchorPoint = CENTER,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(96, 100),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
	}, parent)
	local scale = make("UIScale", {}, button)

	-- мягкое свечение за значком, включается вместе с «!»
	local glow = make("Frame", {
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0, size / 2),
		Size = UDim2.fromOffset(size * 1.45, size * 1.45),
		BackgroundTransparency = 1,
		Visible = false,
	}, button)
	for k = 1, 4 do
		round(make("Frame", {
			AnchorPoint = CENTER,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.05 - k * 0.15, 1.05 - k * 0.15),
			BackgroundColor3 = rgb(255, 240, 120),
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
		}, glow))
	end
	tween(make("UIScale", { Scale = 0.92 }, glow), { Scale = 1.12 }, 0.8, Enum.EasingStyle.Sine,
		Enum.EasingDirection.InOut, -1, true)

	local icon = drawIcon(button, iconName, size, {
		AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, size / 2), ZIndex = 2,
	})
	local captionLabel = label(button, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, size - 2),
		Size = UDim2.fromOffset(130, 24),
		TextSize = 19,
		Text = caption,
		ZIndex = 3,
	}, 2.8)

	local badge = make("Frame", {
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, size / 2 - 4, 0, 8),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = WHITE,
		Visible = false,
		ZIndex = 4,
	}, button)
	round(badge)
	gradient(badge, PALETTE.red)
	outline(badge, 3, INK, true)
	label(badge, { Size = UDim2.fromScale(1, 1), Font = FONT_NUM, TextSize = 22, Text = "!" }, 0)

	-- живые кнопки: растут под мышкой и проседают при нажатии
	button.MouseEnter:Connect(function()
		tween(scale, { Scale = 1.1 }, 0.15)
	end)
	button.MouseLeave:Connect(function()
		tween(scale, { Scale = 1 }, 0.15)
	end)
	button.MouseButton1Down:Connect(function()
		tween(scale, { Scale = 0.86 }, 0.08)
	end)
	button.MouseButton1Up:Connect(function()
		tween(scale, { Scale = 1 }, 0.35, Enum.EasingStyle.Back)
	end)

	local b = { button = button, icon = icon, caption = captionLabel, badge = badge, glow = glow, scale = scale }
	table.insert(badgeButtons, b)
	return b
end
local function setBadge(b, on)
	b.badge.Visible = on
	b.glow.Visible = on
end

task.spawn(function()
	while true do
		task.wait(2.5)
		for _, r in ipairs({ -12, 10, -7, 5, 0 }) do
			for _, b in ipairs(badgeButtons) do
				if b.badge.Visible then
					tween(b.icon, { Rotation = r }, 0.09)
				end
			end
			task.wait(0.09)
		end
	end
end)

----------------------------------------------------------------
-- Верх по центру: пропуск этапа, полоса прогресса, флаг финиша
----------------------------------------------------------------
local topCluster = cluster("Top", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 10), UDim2.fromOffset(560, 80))
local skipUI = iconButton(topCluster, "skip", "Skip", 46, 54, 62)
local skipCount = label(skipUI.button, {
	AnchorPoint = CENTER, Position = UDim2.new(0.5, 34, 0, 6), Size = UDim2.fromOffset(40, 30),
	Font = FONT_NUM, TextSize = 30, TextColor3 = rgb(190, 255, 110), Text = "0", ZIndex = 5,
})

local topBar = make("Frame", {
	Position = UDim2.fromOffset(108, 6),
	Size = UDim2.fromOffset(400, 46),
	BackgroundColor3 = WHITE,
}, topCluster)
round(topBar, 16)
outline(topBar, 4, INK, true)
gradient(topBar, { rgb(70, 72, 105), rgb(42, 40, 70) })
local progressTrack = make("Frame", {
	Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), BackgroundTransparency = 1,
}, topBar)
local progressFill = make("Frame", {
	Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Visible = false,
}, progressTrack)
round(progressFill, 12)
make("UISizeConstraint", { MinSize = Vector2.new(24, 0) }, progressFill)
gradient(progressFill, PALETTE.green)
-- светлая полоска сверху заливки и блик, который по ней пробегает
local fillGloss = make("Frame", {
	Position = UDim2.new(0, 6, 0, 4), Size = UDim2.new(1, -12, 0, 8), BackgroundColor3 = WHITE,
	BackgroundTransparency = 0.55, BorderSizePixel = 0,
}, progressFill)
round(fillGloss)
local glossGradient = make("UIGradient", {
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(0.4, 0.45), NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.6, 0.45), NumberSequenceKeypoint.new(1, 0.45),
	}),
	Offset = Vector2.new(-1, 0),
}, fillGloss)
tween(glossGradient, { Offset = Vector2.new(1, 0) }, 2.2, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1)
local progressText = label(topBar, { Size = UDim2.fromScale(1, 1), TextSize = 28, ZIndex = 3 }, 3.5)
local finishFlag = drawIcon(topCluster, "finish", 74, {
	AnchorPoint = CENTER, Position = UDim2.fromOffset(516, 34), Rotation = 14, ZIndex = 3,
})
local finishFlagScale = make("UIScale", {}, finishFlag)
tween(finishFlag, { Rotation = 4 }, 1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

----------------------------------------------------------------
-- Справа сверху: ежедневная награда, подарки, настройки
----------------------------------------------------------------
local rightCluster = cluster("TopRight", Vector2.new(1, 0), UDim2.new(1, -12, 0, 10), UDim2.fromOffset(328, 100))
local dailyUI = iconButton(rightCluster, "calendar", "Daily", 54, 52, 68)
local giftUI = iconButton(rightCluster, "gift", "Gifts", 164, 52, 68)
local settingsUI = iconButton(rightCluster, "gear", "Settings", 274, 52, 68)
local dailyNumber = label(dailyUI.icon, {
	AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.64), Size = UDim2.fromScale(1, 0.5),
	Font = FONT_NUM, TextSize = 40, TextColor3 = INK, Text = "1", ZIndex = 5,
}, 0)

----------------------------------------------------------------
-- Слева: магазин, кресла, миры, музыка; на трассе ещё чекпоинт и лобби
----------------------------------------------------------------
-- На телефоне левый нижний угол (40% ширины и две трети высоты) занимает джойстик Roblox. Кнопка, которая там стоит,
-- забирает палец себе, и кресло не едет. Поэтому на телефоне всё, что нажимается, стоит выше: «Меню» и «Магазин»
-- в один ряд, а остальные кнопки выезжают из «Меню» вбок.
local touch = UserInputService.TouchEnabled
local menu = { items = {} }
local leftCluster = touch and cluster("Left", Vector2.new(0, 0), UDim2.fromOffset(10, 60), UDim2.fromOffset(222, 100))
	or cluster("Left", Vector2.new(0, 0.5), UDim2.new(0, 10, 0.5, -28), UDim2.fromOffset(222, 320))
leftCluster.ZIndex = 5
local shopUI = iconButton(leftCluster, "cart", "Shop", touch and 166 or 54, 50)
if touch then
	menu.ui = iconButton(leftCluster, "menu", "Menu", 54, 50)
	menu.panel = make("Frame", {
		Name = "MenuPanel", Position = UDim2.fromOffset(222, 0), Size = UDim2.fromOffset(456, 98), BackgroundColor3 = WHITE,
		Active = true, Visible = false, ClipsDescendants = false,
	}, leftCluster)
	round(menu.panel, 22)
	outline(menu.panel, 4, INK, true)
	gradient(menu.panel, { rgb(236, 246, 255), rgb(186, 212, 250) })
	menu.spring = make("UIScale", {}, menu.panel)
end
local function leftButton(iconName, caption, x, y)
	if not touch then return iconButton(leftCluster, iconName, caption, x, y) end
	local b = iconButton(menu.panel, iconName, caption, 0, 54, 58)
	b.button.Size = UDim2.fromOffset(86, 92)
	table.insert(menu.items, b)
	return b
end
local chairsUI = leftButton("chair", "Chairs", 166, 50)
local worldsUI = leftButton("globe", "Worlds", 54, 160)
local musicUI = leftButton("music", "Music", 166, 160)
local checkpointUI = leftButton("flag", "Checkpoint", 54, 270)
local lobbyUI = leftButton("house", "Lobby", 166, 270)
function menu.close()
	if not menu.opened then return end
	menu.opened = nil
	tween(menu.ui.icon, { Rotation = 0 }, 0.2)
	menu.panel.Visible = false
end
function menu.open()
	local x = 10
	for _, b in ipairs(menu.items) do -- в лобби нет «Чекпоинта» и «В лобби», полоса короче
		if b.button.Visible then
			b.button.Position = UDim2.fromOffset(x + 43, 54)
			x += 88
		end
	end
	menu.panel.Size = UDim2.fromOffset(x + 8, 98)
	menu.panel.Visible = true
	menu.spring.Scale = 0.8
	tween(menu.spring, { Scale = 1 }, 0.25, Enum.EasingStyle.Back)
	tween(menu.ui.icon, { Rotation = 90 }, 0.2)
	local my = {}
	menu.opened = my
	-- сворачивается само: поехал дальше или 8 секунд ничего не выбирал
	task.spawn(function()
		local wasMoving, untilTime = true, os.clock() + 8
		while menu.opened == my do
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			local moving = hum ~= nil and hum.MoveDirection.Magnitude > 0.1
			if (moving and not wasMoving) or os.clock() > untilTime then menu.close() end
			wasMoving = moving
			task.wait(0.1)
		end
	end)
end
if touch then
	menu.ui.button.Activated:Connect(function()
		if menu.opened then menu.close() else menu.open() end
	end)
	for _, b in ipairs(menu.items) do
		if b ~= musicUI then b.button.Activated:Connect(menu.close) end
	end
	-- нажал мимо меню — тоже сворачивается
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.Touch then menu.close() end
	end)
end
local musicButton = musicUI.button
local checkpointButton = checkpointUI.button

local musicOffIcon = drawIcon(musicUI.button, "music_off", touch and 58 or 72, {
	AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, touch and 29 or 36), Visible = false, ZIndex = 2,
})
-- вид кнопки музыки: "on", "off" или "none" (треки не добавлены)
local function setMusicLook(state)
	musicUI.icon.Visible = state == "on"
	musicOffIcon.Visible = state ~= "on"
	setText(musicUI.caption, state == "none" and "No tracks" or "Music")
end

----------------------------------------------------------------
-- Внизу слева кубки и монеты, внизу справа секундомер и рекорд
----------------------------------------------------------------
-- (на телефоне монеты, кубки и цель стоят сверху, под полосой прогресса: внизу слева джойстик)
local statsCluster = touch and make("Frame", {
	Name = "Stats", Position = UDim2.fromOffset(-64, 88), Size = UDim2.fromOffset(300, 90), BackgroundTransparency = 1,
}, topCluster) or cluster("Stats", Vector2.new(0, 1), UDim2.new(0, 14, 1, -12), UDim2.fromOffset(300, 156))
-- мягкая тень под числом, тает вправо
local function softShade(parent, props, from, to)
	local f = make("Frame", { BackgroundColor3 = INK, BorderSizePixel = 0 }, nil)
	for k, v in pairs(props) do
		f[k] = v
	end
	round(f)
	make("UIGradient", { Transparency = NumberSequence.new(from, to) }, f)
	f.Parent = parent
	return f
end
local function statRow(iconName, y, colors)
	local row = make("Frame", {
		Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(300, 58), BackgroundTransparency = 1,
	}, statsCluster)
	softShade(row, { Position = UDim2.fromOffset(28, 10), Size = UDim2.fromOffset(230, 38) }, 0.55, 1)
	local icon = drawIcon(row, iconName, 54, { Position = UDim2.fromOffset(2, 2), ZIndex = 2 })
	local value = label(row, {
		Position = UDim2.fromOffset(68, 0), Size = UDim2.new(1, -68, 1, 0), Font = FONT_NUM, TextSize = 42,
		TextXAlignment = Enum.TextXAlignment.Left, Text = "0", ZIndex = 3,
	}, 4)
	gradient(value, colors)
	return row, value, make("UIScale", {}, icon)
end
local cupRow, cupsValue, cupsScale = statRow("trophy", 0, { rgb(255, 225, 120), rgb(255, 165, 45) })
local coinRow, coinsValue, coinsScale = statRow("coin", touch and 0 or 62, { rgb(255, 250, 150), rgb(255, 215, 60) })
if touch then
	cupRow.Position = UDim2.fromOffset(250, 0)
	cupRow.Size = UDim2.fromOffset(130, 58)
	cupRow:FindFirstChildOfClass("Frame").Visible = false -- тень тут не нужна: рядом секундомер
end

-- «+» рядом с монетами открывает окно «Донат»
local plusButton = make("TextButton", {
	AnchorPoint = CENTER, Position = UDim2.fromOffset(226, 29), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = WHITE,
	AutoButtonColor = false, Text = "", ZIndex = 4,
}, coinRow)
round(plusButton)
outline(plusButton, 3.5, INK, true)
gradient(plusButton, PALETTE.green)
drawIcon(plusButton, "plus", 18, { AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5) })

-- Ближайшая цель: сколько накоплено на следующее кресло
local goalButton = make("TextButton", {
	Position = UDim2.fromOffset(30, touch and 61 or 127), Size = UDim2.fromOffset(212, 26), BackgroundColor3 = WHITE,
	AutoButtonColor = false, Text = "", Visible = false,
}, statsCluster)
round(goalButton)
outline(goalButton, 3.5, INK, true)
gradient(goalButton, PALETTE.dark)
local goalTrack = make("Frame", {
	Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1, -6, 1, -6), BackgroundTransparency = 1,
}, goalButton)
local goalFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0 }, goalTrack)
round(goalFill)
make("UISizeConstraint", { MinSize = Vector2.new(20, 0) }, goalFill)
gradient(goalFill, PALETTE.orange)
drawIcon(goalButton, "chair", 40, { AnchorPoint = CENTER, Position = UDim2.new(0, 0, 0.5, -2), ZIndex = 3 })
local goalText = label(goalButton, {
	Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -24, 1, 0), Font = FONT_NUM, TextSize = 21, ZIndex = 3,
}, 3)

-- Справа посередине: предложения за Robux
local offersCluster = cluster("Offers", Vector2.new(1, 0.5), UDim2.new(1, -12, 0.5, -20), UDim2.fromOffset(110, 214))
local x2UI = iconButton(offersCluster, "coin", "Coins", 55, 52, 72)
local donateUI = iconButton(offersCluster, "gem", "Robux Shop", 55, 162, 72)
local X2_TEXT = "x2"
label(x2UI.icon, {
	AnchorPoint = CENTER, Position = UDim2.fromScale(0.78, 0.74), Size = UDim2.fromOffset(60, 36), Rotation = -8,
	Font = FONT_NUM, TextSize = 38, TextColor3 = rgb(190, 255, 110), Text = X2_TEXT, ZIndex = 6,
}, 4)

local timerCluster = cluster("Timer", Vector2.new(1, 1), UDim2.new(1, -16, 1, -12), UDim2.fromOffset(300, 84))
if touch then
	-- на телефоне справа внизу кнопка прыжка, поэтому время стоит под полосой прогресса
	timerCluster.AnchorPoint = Vector2.new(0.5, 0)
	timerCluster.Position = UDim2.new(0.5, 60, 0, 52)
end
local timerWatch = drawIcon(timerCluster, "watch", 56, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), ZIndex = 2 })
local timerLabel = label(timerCluster, {
	Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, -64, 0, 54), Font = FONT_NUM, TextSize = 44,
	TextXAlignment = Enum.TextXAlignment.Right,
}, 4)
local bestLabel = label(timerCluster, {
	Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, -4, 0, 24), TextSize = 20,
	TextColor3 = rgb(255, 225, 110), TextXAlignment = Enum.TextXAlignment.Right,
})

-- «+10» вылетает над числом и тает
local function floater(row, textValue, color)
	local f = label(row, {
		Size = UDim2.fromOffset(160, 34), Position = UDim2.fromOffset(150, 6), TextSize = 30, Font = FONT_NUM,
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = color, Text = textValue, ZIndex = 4,
	})
	tween(f, { Position = UDim2.fromOffset(150, touch and 90 or -44), TextTransparency = 1 }, 1.2) -- на телефоне вниз: сверху кнопки
	tween(f:FindFirstChildOfClass("UIStroke"), { Transparency = 1 }, 1.2)
	task.delay(1.3, function()
		f:Destroy()
	end)
end

-- число плавно «докручивается» до нового значения
local function counter(valueLabel, iconScale, row, attribute, floatColor)
	local numberValue = Instance.new("NumberValue")
	local shown = nil
	numberValue.Changed:Connect(function(v)
		valueLabel.Text = fmt(math.floor(v + 0.5))
	end)
	return function()
		local target = player:GetAttribute(attribute) or 0
		if target == shown then return end
		if shown == nil then
			numberValue.Value = target
			valueLabel.Text = fmt(target)
		else
			if target > shown then
				pop(iconScale, 1.35)
				floater(row, "+" .. fmt(target - shown), floatColor)
			end
			tween(numberValue, { Value = target }, 0.7)
		end
		shown = target
	end
end
local updateCoins = counter(coinsValue, coinsScale, coinRow, "Coins", rgb(255, 245, 130))
local updateCups = counter(cupsValue, cupsScale, cupRow, "Wins", rgb(255, 205, 90))

----------------------------------------------------------------
-- Сообщения: выезжают слева над кубками; финиш — большая плашка с конфетти
----------------------------------------------------------------
local toastCluster = cluster("Toast", Vector2.new(0, 1), UDim2.new(0, 14, 1, -12), UDim2.fromOffset(320, 222))
toastCluster.ZIndex = 15 -- видно и поверх открытого окна
if touch then -- внизу слева большой палец закрыл бы надпись
	toastCluster.AnchorPoint = Vector2.new(0, 0)
	toastCluster.Position = UDim2.new(0, 14, 0.34, 4)
end
local toast = make("Frame", {
	Size = UDim2.new(1, 0, 0, 54), Position = UDim2.fromOffset(-460, 0), BackgroundColor3 = WHITE, Visible = false,
}, toastCluster)
round(toast, 16)
outline(toast, 3.5, INK, true)
local toastGradient = gradient(toast, PALETTE.green)
local toastText = label(toast, {
	Position = UDim2.fromOffset(48, 0), Size = UDim2.new(1, -58, 1, 0), TextSize = 19, TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
}, 2.5)
local toastGood = drawIcon(toast, "check", 28, { AnchorPoint = CENTER, Position = UDim2.new(0, 26, 0.5, 0) })
local toastBad = drawIcon(toast, "close", 24, { AnchorPoint = CENTER, Position = UDim2.new(0, 26, 0.5, 0) })

local bannerRoot = make("Frame", {
	AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.34), Size = UDim2.fromOffset(620, 112),
	BackgroundTransparency = 1, Visible = false, ZIndex = 20,
}, gui)
autoScale(bannerRoot, 600, 800, 0.5, 1.25)
local banner = make("Frame", {
	AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE,
}, bannerRoot)
round(banner, 28)
outline(banner, 5, INK, true)
gradient(banner, PALETTE.gold)
local bannerScale = make("UIScale", {}, banner)
drawIcon(banner, "trophy", 92, { AnchorPoint = CENTER, Position = UDim2.new(0, 22, 0.5, -4), Rotation = -10, ZIndex = 2 })
drawIcon(banner, "finish", 92, { AnchorPoint = CENTER, Position = UDim2.new(1, -16, 0.5, -6), Rotation = 10, ZIndex = 2 })
local bannerText = label(banner, {
	Position = UDim2.fromOffset(74, 0), Size = UDim2.new(1, -148, 1, 0), TextSize = 30, TextWrapped = true, ZIndex = 3,
}, 4)

local CONFETTI = { rgb(255, 90, 150), rgb(90, 200, 255), rgb(255, 220, 70), rgb(120, 235, 120), rgb(190, 130, 255), rgb(255, 150, 60) }
local function confettiBurst()
	for _ = 1, 50 do
		local x = math.random()
		local piece = make("Frame", {
			AnchorPoint = CENTER,
			Size = UDim2.fromOffset(math.random(8, 13), math.random(14, 22)),
			Position = UDim2.new(x, 0, 0, -30),
			Rotation = math.random(0, 360),
			BackgroundColor3 = CONFETTI[math.random(#CONFETTI)],
			BorderSizePixel = 0,
			ZIndex = 30,
		}, gui)
		round(piece, 4)
		local time = 1.8 + math.random() * 1.4
		tween(piece, {
			Position = UDim2.new(x + (math.random() - 0.5) * 0.25, 0, 1.1, 0),
			Rotation = piece.Rotation + math.random(-600, 600),
		}, time, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(time, function()
			piece:Destroy()
		end)
	end
end

local noteToken, bannerToken = 0, 0
local function showToast(message, kind) -- message — как в say()
	noteToken += 1
	local my = noteToken
	local bad = kind == "bad"
	setGradient(toastGradient, bad and PALETTE.red or PALETTE.green)
	toastGood.Visible = not bad
	toastBad.Visible = bad
	setText(toastText, message)
	toast.Visible = true
	toast.Position = UDim2.fromOffset(-460, 0)
	tween(toast, { Position = UDim2.fromOffset(0, 0) }, 0.35, Enum.EasingStyle.Back)
	task.delay(2.2, function()
		if my ~= noteToken then return end
		tween(toast, { Position = UDim2.fromOffset(-460, 0) }, 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.25, function()
			if my == noteToken then
				toast.Visible = false
			end
		end)
	end)
end
local function showFinish(message)
	bannerToken += 1
	local my = bannerToken
	setText(bannerText, message)
	bannerRoot.Visible = true
	banner.Rotation = -7
	bannerScale.Scale = 0
	tween(bannerScale, { Scale = 1 }, 0.5, Enum.EasingStyle.Back)
	tween(banner, { Rotation = 0 }, 0.9, Enum.EasingStyle.Elastic)
	confettiBurst()
	task.delay(3.6, function()
		if my ~= bannerToken then return end
		tween(bannerScale, { Scale = 0 }, 0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		task.delay(0.25, function()
			if my == bannerToken then
				bannerRoot.Visible = false
			end
		end)
	end)
end
net.Notify.OnClientEvent:Connect(function(message, kind)
	if kind == "finish" then
		showFinish(message)
	else
		showToast(message, kind)
	end
end)

-- Красная вспышка при падении
local flashFrame = make("Frame", {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(255, 40, 40), BackgroundTransparency = 1,
	BorderSizePixel = 0, Visible = false, ZIndex = 40,
}, gui)

----------------------------------------------------------------
-- ОКНА: общий каркас, карточки и кнопки
----------------------------------------------------------------
local dim = make("Frame", {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 1, BorderSizePixel = 0,
	Visible = false, ZIndex = 9,
}, gui)
local openedWindow = nil

local function closeWindow()
	local w = openedWindow
	if not w then return end
	openedWindow = nil
	tween(dim, { BackgroundTransparency = 1 }, 0.15)
	tween(w.spring, { Scale = 0.7 }, 0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.15, function()
		if openedWindow ~= w then
			w.root.Visible = false
		end
		if not openedWindow then
			dim.Visible = false
		end
	end)
end
local function openWindow(w)
	if openedWindow == w then return end
	if openedWindow then
		openedWindow.root.Visible = false
	end
	openedWindow = w
	w.root.Visible = true
	w.spring.Scale = 0.7
	tween(w.spring, { Scale = 1 }, 0.35, Enum.EasingStyle.Back)
	dim.Visible = true
	tween(dim, { BackgroundTransparency = 0.5 }, 0.2)
	if w.update then
		w.update()
	end
end
local function toggleWindow(w)
	if openedWindow == w then
		closeWindow()
	else
		openWindow(w)
	end
end

local function pillButton(parent, props, colors, textSize)
	local b = make("TextButton", { BackgroundColor3 = WHITE, AutoButtonColor = false, Text = "" }, nil)
	for k, v in pairs(props) do
		b[k] = v
	end
	round(b, 14)
	outline(b, 3.5, INK, true)
	local grad = gradient(b, colors)
	local textLabel = label(b, { Size = UDim2.fromScale(1, 1), TextSize = textSize or 21, ZIndex = 2 }, 2.8)
	local scale = make("UIScale", {}, b)
	b.MouseButton1Down:Connect(function()
		tween(scale, { Scale = 0.9 }, 0.08)
	end)
	b.MouseButton1Up:Connect(function()
		tween(scale, { Scale = 1 }, 0.3, Enum.EasingStyle.Back)
	end)
	b.MouseLeave:Connect(function()
		tween(scale, { Scale = 1 }, 0.15)
	end)
	b.Parent = parent
	return { button = b, text = textLabel, gradient = grad, scale = scale }
end

local function makeWindow(title, iconName, width, height, headerColors)
	local root = make("Frame", {
		Name = "Window_" .. iconName, AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.54),
		Size = UDim2.fromOffset(width, height), BackgroundTransparency = 1, Visible = false, ZIndex = 10,
	}, gui)
	autoScale(root, height + 100, width + 70, 0.4, 1.2)
	local frame = make("TextButton", { -- кнопка, чтобы клики не проходили сквозь окно
		AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE, AutoButtonColor = false, Text = "",
	}, root)
	round(frame, 30)
	outline(frame, 5, INK, true)
	gradient(frame, { rgb(236, 246, 255), rgb(186, 212, 250) })
	local spring = make("UIScale", {}, frame)

	local header = make("Frame", {
		AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(330, 60), BackgroundColor3 = WHITE, ZIndex = 3,
	}, frame)
	round(header, 20)
	outline(header, 4.5, INK, true)
	gradient(header, headerColors)
	label(header, {
		Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -56, 1, 0), TextSize = 30, Text = title, ZIndex = 2,
	}, 3.5)
	local headerIcon = drawIcon(header, iconName, 78, { AnchorPoint = CENTER, Position = UDim2.new(0, 14, 0.5, -4), Rotation = -8, ZIndex = 3 })

	local closeButton = pillButton(frame, {
		AnchorPoint = CENTER, Position = UDim2.new(1, -14, 0, 12), Size = UDim2.fromOffset(50, 50), ZIndex = 4,
	}, PALETTE.red)
	drawIcon(closeButton.button, "close", 26, { AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), ZIndex = 3 })
	closeButton.button.Activated:Connect(closeWindow)

	local body = make("Frame", {
		Position = UDim2.fromOffset(24, 52), Size = UDim2.new(1, -48, 1, -74), BackgroundTransparency = 1, ZIndex = 2,
	}, frame)
	return { root = root, spring = spring, body = body, icon = headerIcon }
end

-- карточки в один ряд по центру окна
local function cardRow(w, height)
	local row = make("Frame", { Size = UDim2.new(1, 0, 0, height), BackgroundTransparency = 1 }, w.body)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 12),
	}, row)
	return row
end
local function card(row, order, width, colors)
	local c = make("Frame", { Size = UDim2.new(0, width, 1, 0), BackgroundColor3 = WHITE, LayoutOrder = order }, row)
	round(c, 20)
	local stroke = outline(c, 3.5, INK, true)
	return c, gradient(c, colors), stroke
end
local CARD = { rgb(255, 255, 255), rgb(226, 236, 252) }
local CARD_GOLD = { rgb(255, 248, 190), rgb(255, 214, 100) }
local CARD_DONE = { rgb(214, 245, 205), rgb(170, 226, 165) }
local CARD_OFF = { rgb(214, 218, 230), rgb(180, 185, 204) }

-- «+50» и «+1 пропуск» под картинкой награды
-- PackScale: чем лучше кресло игрока, тем больше монет в наградах и наборах (CHAIRS.Packs на сервере)
local function packCoins(coins)
	return coins * (player:GetAttribute("PackScale") or 1)
end
local function rewardText(cfg)
	local coins, skips = packCoins(cfg:GetAttribute("Coins") or 0), cfg:GetAttribute("Skips") or 0
	if coins > 0 and skips > 0 then
		return fmt(coins) .. (skips == 2 and "\n+ 2 skips" or "\n+ skip")
	elseif skips > 0 then
		return "Skip ticket"
	end
	return fmt(coins)
end
local function rewardIcon(cfg)
	return (cfg:GetAttribute("Coins") or 0) > 0 and "coin" or "skip"
end
local function sortedList(folderName)
	local folder = ReplicatedStorage:WaitForChild(folderName)
	local items = folder:GetChildren()
	table.sort(items, function(a, b)
		return tonumber(a.Name) < tonumber(b.Name)
	end)
	return items
end
local function clockText(seconds)
	seconds = math.max(0, math.ceil(seconds))
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
	end
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

----------------------------------------------------------------
-- Товары за Robux: список приходит с сервера (таблица ROBUX_SHOP)
----------------------------------------------------------------
local robuxItems = {}
local robuxByKey = {}
for _, cfg in ipairs(sortedList("RobuxShop")) do
	local item = {
		Key = cfg:GetAttribute("Key"), Kind = cfg:GetAttribute("Kind"), Id = cfg:GetAttribute("Id") or 0,
		Price = cfg:GetAttribute("Price") or 0, Name = cfg:GetAttribute("DisplayName") or "", Text = cfg:GetAttribute("Text") or "",
		Coins = cfg:GetAttribute("Coins") or 0, Skips = cfg:GetAttribute("Skips") or 0, Chair = cfg:GetAttribute("Chair") or "",
		Test = cfg:GetAttribute("Test") == true, -- в Студии, пока нет ID: выдаётся бесплатно для проверки
	}
	if item.Id > 0 or item.Test then -- товар без ID в настоящей игре не показываем
		table.insert(robuxItems, item)
		robuxByKey[item.Key] = item
	end
end

local function buyRobux(item)
	if not item then return end
	if item.Test then
		net.TestBuy:FireServer(item.Key)
	elseif item.Kind == "pass" then
		MarketplaceService:PromptGamePassPurchase(player, item.Id)
	else
		MarketplaceService:PromptProductPurchase(player, item.Id)
	end
end
local function ownsPass(key)
	if key == "x2coins" then
		return player:GetAttribute("HasX2") == true
	end
	local item = robuxByKey[key]
	return item ~= nil and string.find("," .. (player:GetAttribute("OwnedChairs") or "") .. ",", "," .. item.Chair .. ",", 1, true) ~= nil
end

----------------------------------------------------------------
-- Магазин и «Мои кресла»: одно окно, во втором случае видны только купленные
----------------------------------------------------------------
local shopWindow = makeWindow("Shop", "cart", 900, 462, PALETTE.orange)
local chairsWindow = makeWindow("My Chairs", "chair", 900, 462, PALETTE.blue)

-- сколько монет у игрока: справа от заголовка
local balanceLabels = {}
for _, w in ipairs({ shopWindow, chairsWindow }) do
	local pill = make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -56, 0, 4), Size = UDim2.fromOffset(150, 42),
		BackgroundColor3 = WHITE, ZIndex = 3,
	}, w.body.Parent)
	round(pill)
	outline(pill, 4, INK, true)
	gradient(pill, PALETTE.dark)
	drawIcon(pill, "coin", 44, { AnchorPoint = CENTER, Position = UDim2.new(0, 16, 0.5, 0), ZIndex = 2 })
	table.insert(balanceLabels, label(pill, {
		Position = UDim2.fromOffset(40, 0), Size = UDim2.new(1, -52, 1, 0), Font = FONT_NUM, TextSize = 28,
		TextColor3 = rgb(255, 235, 120), ZIndex = 2,
	}))
end

local chairDefs = {}
for _, cfg in ipairs(shopFolder:GetChildren()) do
	table.insert(chairDefs, {
		Id = cfg.Name,
		Name = cfg:GetAttribute("DisplayName") or cfg.Name,
		Price = cfg:GetAttribute("Price") or 0,
		Speed = cfg:GetAttribute("Speed") or 0,
		Jump = cfg:GetAttribute("Jump") or 0,
		Order = cfg:GetAttribute("Order") or 0, Rank = cfg:GetAttribute("Rank") or 0, -- Rank — кто сильнее, с этим числом сравнивают ворота
		Pass = cfg:GetAttribute("Pass") or "",
		World = cfg:GetAttribute("World") or 1, Zone = cfg:GetAttribute("OpensZone") or 0,
		Coins = cfg:GetAttribute("Coins") or 1,
		DoubleJump = cfg:GetAttribute("DoubleJump") == true,
		Triple = cfg:GetAttribute("Triple") == true, Ram = cfg:GetAttribute("Ram") == true,
		Glide = cfg:GetAttribute("Glide") == true, Magnet = cfg:GetAttribute("Magnet") == true,
		Dash = cfg:GetAttribute("Dash") == true,
		DashCooldown = cfg:GetAttribute("DashCooldown") or 4,
		Shield = cfg:GetAttribute("Shield") or 0, ShieldCooldown = cfg:GetAttribute("ShieldCooldown") or 30,
	})
end
table.sort(chairDefs, function(a, b)
	return a.Order < b.Order
end)

local chairById = {}
local maxOf = {} -- [мир] = { самая большая скорость, больше всего монет }: полоски сравнивают кресла одного мира
for _, def in ipairs(chairDefs) do
	chairById[def.Id] = def
	local best = maxOf[def.World] or { 0, 0, 0 }
	maxOf[def.World] = { math.max(best[1], def.Speed), math.max(best[2], def.Coins), best[3] + 1 }
	def.Tier = best[3] + 1 -- какое оно по счёту в своём мире
end
-- кресло, на котором игрок едет сейчас
local function myChair()
	return chairById[player:GetAttribute("EquippedChair") or ""] or chairDefs[1]
end

local function ownedSet()
	local set = {}
	for id in string.gmatch(player:GetAttribute("OwnedChairs") or "", "[^,]+") do
		set[id] = true
	end
	return set
end

-- ранг самого сильного кресла игрока
local bestRank
do
	local best, bestOf = 0, nil
	function bestRank()
		local list = player:GetAttribute("OwnedChairs")
		if list ~= bestOf then
			best, bestOf = 0, list
			for id in pairs(ownedSet()) do
				best = math.max(best, chairById[id] and chairById[id].Rank or 0)
			end
		end
		return best
	end
end

-- фон карточки: от простого кресла к дорогому
local TIERS = {
	{ rgb(190, 228, 255), rgb(120, 185, 250) },
	{ rgb(240, 205, 165), rgb(205, 150, 100) },
	{ rgb(255, 180, 180), rgb(240, 95, 110) },
	{ rgb(175, 250, 255), rgb(60, 205, 240) },
	{ rgb(255, 245, 165), rgb(255, 195, 55) },
	{ rgb(225, 170, 255), rgb(130, 75, 225) },
}

-- Настоящее кресло в карточке: копия с витрины лобби, камера покачивается перед ним
local previews = {}
local function chairPreview(parent, id, w)
	local view = make("ViewportFrame", {
		Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 1, -12), BackgroundTransparency = 1,
		Ambient = rgb(190, 190, 200), LightColor = WHITE, LightDirection = Vector3.new(-1, -1.4, -0.8),
	}, parent)
	task.spawn(function()
		local source = lobby:WaitForChild("Display_" .. id, 15)
		if not source then return end
		local model = source:Clone()
		model.Parent = view
		local cam = make("Camera", { FieldOfView = 30 }, view)
		view.CurrentCamera = cam
		local cf, size = model:GetBoundingBox()
		table.insert(previews, { cam = cam, center = cf.Position, distance = size.Magnitude * 1.42, window = w })
	end)
	return view
end

local function statBar(parent, y, name, value, maxValue, colors, text)
	label(parent, {
		Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 15), TextSize = 15, TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Left, Text = name,
	}, 0)
	label(parent, {
		Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 15), TextSize = 19, Font = FONT_NUM, TextColor3 = INK,
		TextXAlignment = Enum.TextXAlignment.Right, Text = text or tostring(value),
	}, 0)
	local back = make("Frame", {
		Position = UDim2.fromOffset(12, y + 17), Size = UDim2.new(1, -24, 0, 9), BackgroundColor3 = INK, BorderSizePixel = 0,
	}, parent)
	round(back)
	local fill = make("Frame", {
		Position = UDim2.fromOffset(2, 2), Size = UDim2.new(value / maxValue, -4, 1, -4), BackgroundColor3 = WHITE, BorderSizePixel = 0,
	}, back)
	round(fill)
	gradient(fill, colors)
end

-- Умения кресла рядом значков; у щита число ударов
local PERKS = { -- значок, есть ли умение у кресла, что оно делает
	{ "jump2", function(def) return def.DoubleJump and not def.Triple end, "Double jump" },
	{ "jump3", function(def) return def.Triple end, "Triple jump" },
	{ "glide", function(def) return def.Glide end, "Glides" },
	{ "dash", function(def) return def.Dash and not (def.Ram and def.World > 1) end, "Dash" },
	{ "ram", function(def) return def.Ram and def.World > 1 end, "Smashes walls" },
	{ "shield", function(def) return def.Shield > 0 end, "Blocks a hit" },
	{ "magnet", function(def) return def.Magnet end, "Coin magnet" },
}
local function perkRow(parent, def, y, size)
	local list = {}
	for _, perk in ipairs(PERKS) do
		if perk[2](def) and perk[1] ~= "magnet" then -- магнит есть у всех кресел Школы, он только в подписи внизу
			table.insert(list, perk[1])
		end
	end
	size = #list > 3 and math.floor(size * 0.82) or size
	for i, name in ipairs(list) do
		local icon = drawIcon(parent, name, size, {
			AnchorPoint = CENTER, Position = UDim2.new(0.5, (i - (#list + 1) / 2) * (size + (#list > 3 and 4 or 8)) - (#list > 3 and 4 or 0), 0, y), ZIndex = 4,
		})
		if name == "shield" and def.Shield > 1 then
			label(icon, {
				AnchorPoint = CENTER, Position = UDim2.fromScale(0.85, 0.8), Size = UDim2.fromOffset(40, 24), Font = FONT_NUM,
				TextSize = 22, TextColor3 = rgb(190, 255, 110), Text = "x" .. def.Shield, ZIndex = 6,
			}, 3)
		end
	end
	return #list
end
-- подпись внизу окна: какой значок что значит
local legends = {} -- { строка подписей, её мир }
local function perkLegend(w, world)
	local line = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1 }, w.body)
	table.insert(legends, { line = line, world = world })
	local list = {}
	for _, perk in ipairs(PERKS) do
		for _, def in ipairs(chairDefs) do
			if def.World == world and perk[2](def) then
				table.insert(list, perk)
				break
			end
		end
	end
	local step = math.min(240, 852 / #list)
	for i, perk in ipairs(list) do
		local x = (i - 1 - #list / 2) * step + (step == 240 and 24 or 0)
		drawIcon(line, perk[1], 24, { AnchorPoint = CENTER, Position = UDim2.new(0.5, x + 14, 0.5, 0), ZIndex = 2 })
		label(line, {
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, x + 31, 0.5, 0), Size = UDim2.fromOffset(step - 32, 22), TextSize = step == 240 and 17 or 12.5,
			TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Left, Text = perk[3],
		}, 0)
	end
end

local chairCards = {}
local shopWorld = 1 -- кресла какого мира показывают магазин и «Мои кресла»
for _, w in ipairs({ shopWindow, chairsWindow }) do
	local row = cardRow(w, 354)
	for world in ipairs(worlds) do
		perkLegend(w, world)
	end
	for _, def in ipairs(chairDefs) do
		local c = card(row, def.Order, 132, CARD)
		local top = make("Frame", {
			Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 0, 136), BackgroundColor3 = WHITE,
		}, c)
		round(top, 14)
		gradient(top, TIERS[def.Tier] or CARD)
		chairPreview(top, def.Id, w)
		label(c, {
			Position = UDim2.fromOffset(4, 146), Size = UDim2.new(1, -8, 0, 42), TextSize = 19, TextWrapped = true, Text = def.Name,
		}, 2.8)
		statBar(c, 190, "Speed", def.Speed, maxOf[def.World][1], PALETTE.green)
		statBar(c, 222, "Coins", def.Coins, maxOf[def.World][2], PALETTE.gold, "x" .. def.Coins)
		local opens = def.Pass ~= "" and "Opens all zones" or def.Zone > 0 and { "Opens zone %d", def.Zone } or nil
		if opens then
			local tag = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.new(1, 0, 0, 22),
				BackgroundColor3 = INK, BackgroundTransparency = 0.25, ZIndex = 3 }, top)
			round(tag, 10)
			setText(label(tag, { Size = UDim2.fromScale(1, 1), TextSize = 13, TextColor3 = rgb(190, 255, 110), ZIndex = 4 }, 0), opens)
		end
		if perkRow(c, def, 272, 32) == 0 then
			label(c, { Position = UDim2.fromOffset(4, 262), Size = UDim2.new(1, -8, 0, 20), TextSize = 15, TextColor3 = rgb(130, 135, 165), Text = "No abilities" }, 0)
		end
		local b = pillButton(c, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -24, 0, 46),
		}, PALETTE.green, 20)
		local coin = drawIcon(b.button, "coin", 26, { AnchorPoint = CENTER, Position = UDim2.new(0, 17, 0.5, 0), ZIndex = 3 })
		b.button.Activated:Connect(function()
			local isOwned = ownedSet()[def.Id]
			if def.Pass ~= "" and not isOwned then
				buyRobux(robuxByKey[def.Pass])
			else
				net.ChairAction:FireServer(isOwned and "equip" or "buy", def.Id)
			end
		end)
		table.insert(chairCards, { def = def, card = c, button = b, coin = coin, onlyOwned = w == chairsWindow })
	end
end

-- Общие вещи трассы: заполняются ниже, в разделе ТРАССА
local track: any = {
	off = {},      -- [деталь] = true: препятствие сейчас не опасно
	bouncers = {}, cannons = {}, boosts = {}, vents = {}, chargers = {}, -- площадки, на которые наезжают
	bump = nil,    -- оттолкнуть игрока (задаётся в разделе УМЕНИЯ)
	onGate = nil,  -- игрок подъехал к закрытым воротам
}

-- Ворота зоны: какое кресло нужно и как его получить
do
	local w = makeWindow("Gate locked", "lock", 640, 372, PALETTE.orange)
	local shown = nil -- кресло и зона, которые сейчас в окне
	local zoneNow = 2
	local cardFrame = make("Frame", { Size = UDim2.fromOffset(190, 298), BackgroundColor3 = WHITE }, w.body)
	round(cardFrame, 20)
	outline(cardFrame, 3.5, INK, true)
	gradient(cardFrame, CARD)
	local top = make("Frame", { Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 0, 194), BackgroundColor3 = WHITE }, cardFrame)
	round(top, 14)
	local topGradient = gradient(top, CARD)
	local nameLabel = label(cardFrame, { Position = UDim2.fromOffset(6, 206), Size = UDim2.new(1, -12, 0, 46), TextSize = 22, TextWrapped = true }, 2.8)
	local perks = make("Frame", { Position = UDim2.fromOffset(0, 254), Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1 }, cardFrame)
	local view = nil

	local right = make("Frame", { Position = UDim2.fromOffset(210, 0), Size = UDim2.new(1, -210, 0, 298), BackgroundTransparency = 1 }, w.body)
	local info = label(right, { Size = UDim2.new(1, 0, 0, 52), TextSize = 20, TextColor3 = INK, TextWrapped = true }, 0)
	local bar = make("Frame", { Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = WHITE }, right)
	round(bar)
	outline(bar, 3.5, INK, true)
	gradient(bar, PALETTE.dark)
	local fill = make("Frame", { Position = UDim2.fromOffset(4, 4), Size = UDim2.new(0, 0, 1, -8), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2 }, bar)
	round(fill)
	gradient(fill, PALETTE.gold)
	local barText = label(bar, { Size = UDim2.fromScale(1, 1), Font = FONT_NUM, TextSize = 24, ZIndex = 3 }, 3)

	local function wide(y, colors)
		return pillButton(right, { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 56) }, colors, 21)
	end
	local buy = wide(108, PALETTE.green)
	local replay = wide(174, PALETTE.blue)
	local special = wide(240, PALETTE.purple)
	local comet = nil -- кресло за Robux, которое открывает все зоны этого мира

	local function update()
		local world = currentWorld()
		comet = nil
		for _, d in ipairs(chairDefs) do
			if d.World == world and d.Pass ~= "" then
				comet = robuxByKey[d.Pass]
			end
		end
		local def = track.zoneChair(world, zoneNow)
		if shown ~= def then
			shown = def
			if view then
				view:Destroy()
				perks:ClearAllChildren()
			end
			view = chairPreview(top, def.Id, w)
			setGradient(topGradient, TIERS[def.Tier] or CARD)
			perkRow(perks, def, 20, 34)
		end
		local coins = player:GetAttribute("Coins") or 0
		local enough = coins >= def.Price
		setText(nameLabel, def.Name)
		setText(info, { "Zone %d opens with the %s or better", zoneNow, { "%s", def.Name } })
		barText.Text = fmt(math.min(coins, def.Price)) .. " / " .. fmt(def.Price)
		fill.Size = UDim2.new(math.clamp(coins / math.max(1, def.Price), 0.06, 1), -8, 1, -8)
		setGradient(buy.gradient, enough and PALETTE.green or PALETTE.grey)
		setText(buy.text, enough and { "Buy for %s coins", fmt(def.Price) } or { "%s coins to go", fmt(def.Price - coins) })
		setText(replay.text, { "Replay zone %d for coins", zoneNow - 1 })
		special.button.Visible = comet ~= nil
		if comet then
			setText(special.text, { "%s: opens every zone  ·  R$ %s", { "%s", comet.Name }, fmt(comet.Price) })
		end
	end
	w.update = update
	buy.button.Activated:Connect(function()
		local def = track.zoneChair(currentWorld(), zoneNow)
		if (player:GetAttribute("Coins") or 0) >= def.Price then
			net.ChairAction:FireServer("buy", def.Id)
		else
			track.openShop(currentWorld())
		end
	end)
	replay.button.Activated:Connect(function()
		net.ReplayZone:FireServer()
		closeWindow()
	end)
	special.button.Activated:Connect(function()
		buyRobux(comet)
	end)
	player.AttributeChanged:Connect(function(name)
		if openedWindow ~= w or name ~= "Coins" and name ~= "OwnedChairs" then return end
		if track.zoneOpen(currentWorld(), zoneNow) then
			closeWindow()
			showToast({ "Zone %d is open. Go!", zoneNow }, "good")
		else
			update()
		end
	end)
	function track.onGate(zone)
		zoneNow = zone
		openWindow(w)
	end
end

-- Вкладки миров слева от заголовка: и в магазине, и в «Моих креслах»
local worldTabs = {}
local updateShop
for _, w in ipairs({ shopWindow, chairsWindow }) do
	for i, cfg in ipairs(sortedList("Worlds")) do
		local tab = pillButton(w.body.Parent, {
			AnchorPoint = CENTER, Position = UDim2.new(0, 38 + (i - 1) * 46, 0, 4), Size = UDim2.fromOffset(41, 41), ZIndex = 4,
		}, PALETTE.grey)
		drawIcon(tab.button, cfg:GetAttribute("Icon") or "globe", 34, { AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), ZIndex = 3 })
		if not worlds[i] then
			drawIcon(tab.button, "lock", 24, { AnchorPoint = CENTER, Position = UDim2.fromScale(0.86, 0.86), ZIndex = 5 })
		end
		table.insert(worldTabs, { gradient = tab.gradient, world = i })
		tab.button.Activated:Connect(function()
			if worlds[i] then
				shopWorld = i
				updateShop()
			else
				showToast({ "Chairs for «%s» arrive with that world", cfg:GetAttribute("DisplayName") or "" }, "bad")
			end
		end)
	end
end
-- магазин открывается на креслах того мира, где игрок сейчас (или где он подошёл к витрине)
local function openShop(world)
	shopWorld = worlds[world] and world or currentWorld()
	updateShop()
	openWindow(shopWindow)
end
track.openShop = openShop

function updateShop()
	for _, tab in ipairs(worldTabs) do
		setGradient(tab.gradient, tab.world == shopWorld and PALETTE.gold or PALETTE.grey)
	end
	for _, l in ipairs(legends) do
		l.line.Visible = l.world == shopWorld
	end
	local owned = ownedSet()
	local equipped = player:GetAttribute("EquippedChair")
	local coins = player:GetAttribute("Coins") or 0
	local canBuySomething = false
	for _, l in ipairs(balanceLabels) do
		l.Text = fmt(coins)
	end
	for _, c in ipairs(chairCards) do
		local b, id = c.button, c.def.Id
		local isOwned = owned[id] == true
		local robux = c.def.Pass ~= "" and robuxByKey[c.def.Pass] or nil
		if c.onlyOwned then
			c.card.Visible = isOwned and c.def.World == shopWorld
		else
			c.card.Visible = c.def.World == shopWorld and (isOwned or c.def.Pass == "" or robux ~= nil)
		end
		c.coin.Visible = not isOwned and not robux
		b.text.Font = isOwned and FONT or FONT_NUM
		b.text.TextSize = isOwned and 20 or (c.def.Price >= 100000 and 21 or 25)
		b.text.Position = UDim2.fromOffset((isOwned or robux) and 0 or 13, 0)
		if id == equipped then
			setText(b.text, "Equipped")
			setGradient(b.gradient, PALETTE.gold)
		elseif isOwned then
			setText(b.text, "Equip")
			setGradient(b.gradient, PALETTE.blue)
		elseif robux then
			setText(b.text, "R$ " .. fmt(robux.Price))
			setGradient(b.gradient, PALETTE.purple)
		else
			local affordable = coins >= c.def.Price
			setText(b.text, fmt(c.def.Price))
			setGradient(b.gradient, affordable and PALETTE.green or PALETTE.grey)
			canBuySomething = canBuySomething or affordable and c.def.Rank > bestRank()
		end
	end
	setBadge(shopUI, canBuySomething)

	-- цель: самое дешёвое из тех, что сильнее нынешнего лучшего
	local goal = nil
	for _, def in ipairs(chairDefs) do
		if def.Rank > bestRank() and def.Pass == "" and (goal == nil or def.Price < goal.Price) then
			goal = def
		end
	end
	goalButton.Visible = goal ~= nil
	if goal then
		tween(goalFill, { Size = UDim2.fromScale(math.clamp(coins / goal.Price, 0, 1), 1) }, 0.6)
		goalText.Font = coins >= goal.Price and FONT or FONT_NUM
		setText(goalText, coins >= goal.Price and "Buy a chair!" or (fmt(coins) .. " / " .. fmt(goal.Price)))
	end
end

RunService.RenderStepped:Connect(function()
	if not openedWindow then return end
	local a = 0.35 + math.sin(os.clock() * 0.9) * 0.9 -- покачивается, но всегда видно лицевую сторону
	for _, p in ipairs(previews) do
		if p.window == openedWindow then
			local offset = Vector3.new(math.sin(a), 0.32, math.cos(a)) * p.distance
			p.cam.CFrame = CFrame.lookAt(p.center + offset, p.center)
		end
	end
end)

----------------------------------------------------------------
-- Окно «Донат»: сверху то, что покупается навсегда, снизу монеты и пропуски
----------------------------------------------------------------
local donateWindow = makeWindow("Robux Shop", "gem", 900, 486, PALETTE.purple)
local donateCards = {}
local passRow = cardRow(donateWindow, 176)
local productRow = cardRow(donateWindow, 196)
productRow.Position = UDim2.fromOffset(0, 190)

for i, item in ipairs(robuxItems) do
	local isPass = item.Kind == "pass"
	local small = robuxItems[3] ~= nil and robuxItems[3].Kind == "pass" -- карточек в ряду три: уже картинка и мельче буквы
	local pictureW = small and 98 or 150
	local c, grad = card(isPass and passRow or productRow, i, isPass and (small and 276 or 414) or 156, isPass and CARD_GOLD or CARD)
	local buyProps, textSize
	if isPass then
		local picture = make("Frame", { Position = UDim2.fromOffset(10, 10), Size = UDim2.new(0, pictureW, 1, -20), BackgroundColor3 = WHITE }, c)
		round(picture, 14)
		if item.Chair ~= "" then
			gradient(picture, TIERS[chairById[item.Chair] and chairById[item.Chair].Tier or 6])
			chairPreview(picture, item.Chair, donateWindow)
		else
			gradient(picture, { rgb(255, 250, 215), rgb(255, 225, 130) })
			local icon = drawIcon(picture, "coin", small and 78 or 104, { AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.48) })
			label(icon, {
				AnchorPoint = CENTER, Position = UDim2.fromScale(0.78, 0.78), Size = UDim2.fromOffset(80, 50), Rotation = -8,
				Font = FONT_NUM, TextSize = small and 46 or 58, TextColor3 = rgb(190, 255, 110), Text = X2_TEXT, ZIndex = 6,
			}, 5)
		end
		label(c, { Position = UDim2.fromOffset(pictureW + 16, 10), Size = UDim2.new(1, -pictureW - 22, 0, 30), TextSize = small and 17 or 25, Text = item.Name })
		label(c, {
			Position = UDim2.fromOffset(pictureW + 18, small and 38 or 42), Size = UDim2.new(1, -pictureW - 28, 0, small and 74 or 68),
			TextSize = small and 13 or 17, TextWrapped = true, TextColor3 = INK, Text = item.Text,
		}, 0)
		buyProps = { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.new(1, -pictureW - 34, 0, 48) }
		textSize = 30
	else
		local icon = drawIcon(c, item.Coins > 0 and item.Key or "skip", 78, { AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, 54) })
		if item.Skips > 0 then
			label(icon, {
				AnchorPoint = CENTER, Position = UDim2.fromScale(0.95, 0.85), Size = UDim2.fromOffset(60, 36),
				Font = FONT_NUM, TextSize = 36, TextColor3 = rgb(190, 255, 110), Text = "x" .. item.Skips, ZIndex = 6,
			}, 4)
		end
		item.amount = label(c, {
			Position = UDim2.fromOffset(4, 98), Size = UDim2.new(1, -8, 0, 32), Font = item.Coins > 0 and FONT_NUM or FONT, TextSize = item.Coins > 0 and 31 or 21,
			Text = item.Coins > 0 and fmt(item.Coins) or item.Name,
		})
		buyProps = { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -24, 0, 46) }
		textSize = 27
	end
	local b = pillButton(c, buyProps, PALETTE.green, textSize)
	b.button.Activated:Connect(function()
		if not (isPass and ownsPass(item.Key)) then
			buyRobux(item)
		end
	end)
	-- честная метка выгоды: насколько больше дают за тот же Robux, чем в самом маленьком наборе
	local ribbon = make("Frame", {
		AnchorPoint = CENTER, Position = UDim2.new(1, -24, 0, 12), Size = UDim2.fromOffset(74, 30), Rotation = 8, BackgroundColor3 = WHITE,
		Visible = false, ZIndex = 5,
	}, c)
	round(ribbon)
	outline(ribbon, 3, INK, true)
	gradient(ribbon, PALETTE.red)
	local ribbonText = label(ribbon, { Size = UDim2.fromScale(1, 1), Font = FONT_NUM, TextSize = 22, ZIndex = 2 }, 2.5)
	donateCards[i] = { item = item, button = b, gradient = grad, ribbon = ribbon, ribbonText = ribbonText }
end
label(donateWindow.body, {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 10), Size = UDim2.new(1, 0, 0, 22), TextSize = 16, TextColor3 = INK,
	Text = robuxItems[1] ~= nil and robuxItems[1].Test and "Studio test mode: items are free until they have an ID"
		or "Better chair = more coins in every pack!",
}, 0)

local function updateDonate()
	local base = {} -- сколько монет (или пропусков) дают за 1 Robux в самом маленьком наборе
	for _, c in ipairs(donateCards) do
		local item = c.item
		local owned = item.Kind == "pass" and ownsPass(item.Key)
		c.button.text.Font = owned and FONT or FONT_NUM
		setText(c.button.text, owned and "Owned" or ("R$ " .. fmt(item.Price)))
		setGradient(c.button.gradient, owned and PALETTE.gold or PALETTE.green)
		if item.Coins > 0 then
			setText(item.amount, fmt(packCoins(item.Coins)))
		end
		if item.Kind == "product" and item.Price > 0 then
			local kind = item.Coins > 0 and "coins" or "skips"
			local perRobux = (item.Coins > 0 and item.Coins or item.Skips) / item.Price
			base[kind] = base[kind] or perRobux
			local bonus = math.floor((perRobux / base[kind] - 1) * 100 + 0.5)
			c.ribbon.Visible = bonus >= 10
			c.ribbonText.Text = "+" .. bonus .. "%"
		end
	end
	x2UI.button.Visible = robuxByKey.x2coins ~= nil and not ownsPass("x2coins")
	donateUI.button.Visible = #robuxItems > 0
	plusButton.Visible = #robuxItems > 0
end

-- настоящие цены спрашиваем у Roblox: у разных стран они могут отличаться
for _, item in ipairs(robuxItems) do
	if item.Id > 0 then
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(item.Id, item.Kind == "pass" and Enum.InfoType.GamePass or Enum.InfoType.Product)
			end)
			if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
				item.Price = info.PriceInRobux
				updateDonate()
				updateShop()
			end
		end)
	end
end

----------------------------------------------------------------
-- Ежедневная награда
----------------------------------------------------------------
local dailyWindow = makeWindow("Daily", "calendar", 860, 364, PALETTE.red)
label(dailyWindow.icon, {
	AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.64), Size = UDim2.fromScale(1, 0.5),
	Font = FONT_NUM, TextSize = 46, TextColor3 = INK, Text = "7", ZIndex = 5,
}, 0)
local dailyCards = {}
do
	local row = cardRow(dailyWindow, 176)
	for i, cfg in ipairs(sortedList("DailyRewards")) do
		local c, grad = card(row, i, 104, CARD)
		label(c, { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 24), TextSize = 21, Text = "Day " .. i })
		-- чем ближе к седьмому дню, тем богаче картинка: монета, мешок, сундук
		local picture = i == 7 and "coins3" or (i >= 5 and "coins2" or rewardIcon(cfg))
		drawIcon(c, picture, i == 7 and 76 or 64, { AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, 76) })
		local amount = label(c, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -4, 0, 46), TextSize = i == 7 and 16 or 18,
		})
		local done = drawIcon(c, "check", 58, { AnchorPoint = CENTER, Position = UDim2.new(0.5, 14, 0, 88), Visible = false, ZIndex = 4 })
		dailyCards[i] = { gradient = grad, done = done, cfg = cfg, amount = amount }
	end
end
label(dailyWindow.body, {
	Position = UDim2.fromOffset(0, 188), Size = UDim2.new(1, 0, 0, 26), TextSize = 19, Text = "Better chair = bigger rewards!",
})
local dailyButton = pillButton(dailyWindow.body, {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 2), Size = UDim2.fromOffset(420, 56),
}, PALETTE.green, 26)
dailyButton.button.Activated:Connect(function()
	if player:GetAttribute("DailyReady") then
		net.ClaimReward:FireServer("daily")
	end
end)

local function updateDaily()
	local ready = player:GetAttribute("DailyReady") == true
	local claimed = player:GetAttribute("DailyDay") or 0
	setBadge(dailyUI, ready)
	dailyNumber.Text = tostring(math.clamp(ready and claimed + 1 or claimed, 1, 7))
	for i, c in ipairs(dailyCards) do
		setText(c.amount, rewardText(c.cfg))
		c.done.Visible = i <= claimed
		setGradient(c.gradient, i <= claimed and CARD_DONE or ((ready and i == claimed + 1) and CARD_GOLD or CARD))
	end
	setGradient(dailyButton.gradient, ready and PALETTE.green or PALETTE.grey)
	setText(dailyButton.text, ready and "Claim reward"
		or { "Next reward in %s", clockText((player:GetAttribute("DailyNextAt") or 0) - Workspace:GetServerTimeNow()) })
end

----------------------------------------------------------------
-- Подарки за время в игре
----------------------------------------------------------------
local giftWindow = makeWindow("Gifts", "gift", 860, 326, PALETTE.purple)
local giftCards = {}
do
	local row = cardRow(giftWindow, 206)
	for i, cfg in ipairs(sortedList("Gifts")) do
		local c, grad = card(row, i, 124, CARD)
		drawIcon(c, rewardIcon(cfg), 64, { AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, 50) })
		local amount = label(c, { Position = UDim2.fromOffset(4, 88), Size = UDim2.new(1, -8, 0, 46), TextSize = 21 })
		local b = pillButton(c, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -22, 0, 44),
		}, PALETTE.grey, 20)
		local got = label(c, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -8, 0, 44), TextSize = 19, Text = "Claimed",
		})
		local done = drawIcon(c, "check", 58, { AnchorPoint = CENTER, Position = UDim2.new(0.5, 14, 0, 62), Visible = false, ZIndex = 4 })
		giftCards[i] = { seconds = cfg:GetAttribute("Seconds") or 0, gradient = grad, button = b, done = done, got = got, cfg = cfg, amount = amount }
		b.button.Activated:Connect(function()
			if i == (player:GetAttribute("GiftClaimed") or 0) + 1 then
				net.ClaimReward:FireServer("gift")
			end
		end)
	end
end
label(giftWindow.body, {
	AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.new(1, 0, 0, 28), TextSize = 21,
	Text = "Better chair = bigger gifts. New ones tomorrow!",
})

local function updateGifts()
	local claimed = player:GetAttribute("GiftClaimed") or 0
	local startedAt = player:GetAttribute("GiftStartedAt")
	local elapsed = startedAt and Workspace:GetServerTimeNow() - startedAt or 0
	local nextGift = giftCards[claimed + 1]
	local ready = nextGift ~= nil and startedAt ~= nil and elapsed >= nextGift.seconds
	setBadge(giftUI, ready)
	setText(giftUI.caption, (nextGift and not ready and startedAt) and clockText(nextGift.seconds - elapsed) or "Gifts")
	if openedWindow ~= giftWindow then return end
	for i, g in ipairs(giftCards) do
		local isDone, isReady = i <= claimed, elapsed >= g.seconds
		setText(g.amount, rewardText(g.cfg))
		g.done.Visible = isDone
		g.got.Visible = isDone
		g.button.button.Visible = not isDone
		setGradient(g.gradient, isDone and CARD_DONE or (isReady and CARD_GOLD or CARD))
		setGradient(g.button.gradient, isReady and PALETTE.green or PALETTE.grey)
		g.button.text.Font = isReady and FONT or FONT_NUM
		g.button.text.TextSize = isReady and 20 or 28
		setText(g.button.text, isReady and "Claim" or clockText(g.seconds - elapsed))
	end
end

----------------------------------------------------------------
-- Миры
----------------------------------------------------------------
local worldsWindow = makeWindow("Worlds", "globe", 812, 326, PALETTE.blue)
do
	local row = cardRow(worldsWindow, 250)
	for i, cfg in ipairs(sortedList("Worlds")) do
		local c, grad = card(row, i, 142, CARD_OFF)
		label(c, { Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 20), TextSize = 20, Text = "World " .. i })
		drawIcon(c, cfg:GetAttribute("Icon") or "globe", 88, { AnchorPoint = CENTER, Position = UDim2.new(0.5, 0, 0, 90) })
		label(c, { Position = UDim2.fromOffset(4, 146), Size = UDim2.new(1, -8, 0, 26), TextSize = 22, Text = cfg:GetAttribute("DisplayName") or "" })
		local b = pillButton(c, {
			AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -20, 0, 48),
		}, PALETTE.grey, 23)
		local lock = drawIcon(c, "lock", 46, { AnchorPoint = CENTER, Position = UDim2.new(0.5, 40, 0, 122), Rotation = 8, ZIndex = 4 })
		b.button.Activated:Connect(function()
			if worlds[i] then
				closeWindow()
				net.EnterWorld:FireServer(i) -- закрыт — сервер сам напишет, что нужно
			else
				showToast("This world is still being built", "bad")
			end
		end)
		local function update()
			local open = i <= (player:GetAttribute("WorldsOpen") or 1)
			setGradient(grad, open and CARD_GOLD or CARD_OFF)
			setGradient(b.gradient, open and PALETTE.green or worlds[i] and PALETTE.orange or PALETTE.grey)
			setText(b.text, open and "Play" or worlds[i] and { "Finish World %d", i - 1 } or "Soon")
			b.text.TextSize = (open or not worlds[i]) and 23 or 16
			lock.Visible = not open
		end
		update()
		player:GetAttributeChangedSignal("WorldsOpen"):Connect(update)
	end
	-- двери в лобби: у открытого мира нет замка и сквозь дверь можно проехать
	for _, door in ipairs(lobby:GetDescendants()) do
		local world = door:GetAttribute("World")
		if door:IsA("Model") and world and worlds[world] and door:FindFirstChild("Lock") then
			local function update()
				local open = world <= (player:GetAttribute("WorldsOpen") or 1)
				for _, p in ipairs(door:GetDescendants()) do
					if p:IsA("BasePart") and p.Parent.Name == "Lock" then
						p.Transparency = open and 1 or 0
					elseif p.Name == "Portal" or p.Name == "PortalTop" then
						p.CanCollide = not open
						p.Transparency = open and 0.35 or 0.12
					end
				end
			end
			update()
			player:GetAttributeChangedSignal("WorldsOpen"):Connect(update)
		end
	end
end

----------------------------------------------------------------
-- Настройки: переключатели
----------------------------------------------------------------
local settingsWindow = makeWindow("Settings", "gear", 470, 400, PALETTE.dark)
local function settingRow(order, text, iconName)
	local row = make("Frame", {
		Position = UDim2.fromOffset(0, (order - 1) * 84), Size = UDim2.new(1, 0, 0, 72), BackgroundColor3 = WHITE,
	}, settingsWindow.body)
	round(row, 18)
	outline(row, 3.5, INK, true)
	gradient(row, CARD)
	drawIcon(row, iconName, 46, { AnchorPoint = CENTER, Position = UDim2.new(0, 42, 0.5, 0) })
	label(row, {
		Position = UDim2.fromOffset(80, 0), Size = UDim2.new(1, -190, 1, 0), TextSize = 23,
		TextXAlignment = Enum.TextXAlignment.Left, Text = text,
	})
	return row
end
local function settingToggle(order, text, iconName, on, onClick)
	local row = settingRow(order, text, iconName)
	local track = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(84, 42),
		BackgroundColor3 = WHITE, AutoButtonColor = false, Text = "",
	}, row)
	round(track)
	outline(track, 3.5, INK, true)
	local grad = gradient(track, PALETTE.green)
	local knob = make("Frame", {
		AnchorPoint = CENTER, Position = UDim2.new(0, 63, 0.5, 0), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = WHITE,
	}, track)
	round(knob)
	outline(knob, 3, INK, true)
	local function set(value)
		on = value
		setGradient(grad, on and PALETTE.green or PALETTE.grey)
		tween(knob, { Position = UDim2.new(0, on and 63 or 21, 0.5, 0) }, 0.2, Enum.EasingStyle.Back)
	end
	set(on)
	local toggle = { set = set, onClick = onClick }
	track.Activated:Connect(function()
		toggle.onClick(not on)
	end)
	return toggle
end
-- что делают «Музыка» и «Звук колёсиков», записано ниже, в разделе ЗВУК
local musicToggle = settingToggle(1, "Music", "music", true, function() end)
local rollToggle = settingToggle(2, "Rolling sound", "chair", true, function() end)

-- Список игроков Roblox стоит в том же углу, что и значки, поэтому сначала он спрятан
do
	local playersToggle
	local function showPlayerList(on)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, on)
		rightCluster.Position = UDim2.new(1, on and -330 or -12, 0, 10)
		playersToggle.set(on)
	end
	playersToggle = settingToggle(3, "Player list", "players", false, showPlayerList)
	showPlayerList(false)
end

-- Язык: на кнопке выбранный, нажатие переключает на другой. Выбор запоминается
do
	local b = pillButton(settingRow(4, "Language", "globe"), {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(136, 46),
	}, PALETTE.blue, 20)
	setText(b.text, "English") -- в переводе здесь «Русский»
	b.button.Activated:Connect(function()
		local other = language == "ru" and "en" or "ru"
		player:SetAttribute("Language", other)
		net.SetLanguage:FireServer(other)
	end)
end

----------------------------------------------------------------
-- Что делают кнопки
----------------------------------------------------------------
dailyWindow.update = updateDaily
giftWindow.update = updateGifts
for _, link in ipairs({
	{ shopUI, shopWindow }, { chairsUI, chairsWindow }, { worldsUI, worldsWindow },
	{ dailyUI, dailyWindow }, { giftUI, giftWindow }, { settingsUI, settingsWindow },
	{ donateUI, donateWindow }, { x2UI, donateWindow },
}) do
	link[1].button.Activated:Connect(function()
		if link[2] == shopWindow then
			shopWorld = currentWorld()
			updateShop()
		elseif link[2] == chairsWindow then
			shopWorld = myChair().World
			updateShop()
		end
		toggleWindow(link[2])
	end)
end
net.OpenShop.OnClientEvent:Connect(openShop)
lobbyUI.button.Activated:Connect(function()
	net.GoLobby:FireServer()
end)
plusButton.Activated:Connect(function()
	openWindow(donateWindow)
end)
goalButton.Activated:Connect(function()
	for _, def in ipairs(chairDefs) do -- открываем на том мире, где продаётся следующее кресло
		if def.Rank > bestRank() and def.Pass == "" then
			return openShop(def.World)
		end
	end
	openShop()
end)

-- Пропуск: первое нажатие спрашивает, второе тратит. Если пропусков нет, предлагаем купить
do
	local skipAskedAt = -10
	skipUI.button.Activated:Connect(function()
		if (player:GetAttribute("Skips") or 0) > 0 then
			if os.clock() - skipAskedAt < 4 then
				skipAskedAt = -10
				net.SkipStage:FireServer()
			else
				skipAskedAt = os.clock()
				showToast("Press again to skip this stage", "good")
			end
		elseif robuxByKey.skip1 and not robuxByKey.skip1.Test and currentStage() < worlds[currentWorld()].total - 1 then
			buyRobux(robuxByKey.skip1)
		elseif robuxByKey.skip1 then
			openWindow(donateWindow)
		else
			showToast("No skips left. Look for them in gifts!", "bad")
		end
	end)
end

player.AttributeChanged:Connect(function()
	updateShop()
	updateDonate()
	updateDaily()
	updateGifts()
end)
updateShop()
updateDonate()
updateDaily()
updateGifts()

camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScales)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScales)
updateScales()

----------------------------------------------------------------
-- ЯЗЫК: таблички в мире (их ставит сервер, по-английски) и смена языка
----------------------------------------------------------------
do
	local signs = {} -- [табличка или подсказка] = { функции, которые ставят текст на нужном языке }
	local function watchText(o, property)
		local source, shown = o[property], nil
		local mayLocalize = o.AutoLocalize
		local function show()
			shown = say(source)
			o.AutoLocalize = mayLocalize and autoLocalize
			if o[property] ~= shown then
				o[property] = shown
			end
		end
		table.insert(signs[o], show)
		show()
		-- сервер поменял текст (например, рекорды на доске)
		o:GetPropertyChangedSignal(property):Connect(function()
			if o[property] ~= shown then
				source = o[property]
				show()
			end
		end)
	end
	local function watchSign(o)
		if signs[o] then
			return -- трасса мира вернулась на место, эти таблички уже знакомы
		elseif o:IsA("TextLabel") then
			signs[o] = {}
			watchText(o, "Text")
		elseif o:IsA("ProximityPrompt") then
			signs[o] = {}
			watchText(o, "ActionText")
			watchText(o, "ObjectText")
		end
	end

	local function applyLanguage()
		local chosen = player:GetAttribute("Language")
		local russianAccount = string.sub(player.LocaleId, 1, 2) == "ru"
		language = chosen or (russianAccount and "ru" or "en")
		-- английский текст Roblox может сам перевести, скажем, на испанский; наш русский трогать не надо
		autoLocalize = language == "en" and not russianAccount
		gui.AutoLocalize = autoLocalize
		for textLabel, message in pairs(spoken) do
			textLabel.Text = say(message)
		end
		for _, list in pairs(signs) do
			for _, show in ipairs(list) do
				show()
			end
		end
	end
	applyLanguage()
	player:GetAttributeChangedSignal("Language"):Connect(applyLanguage)
	player:GetPropertyChangedSignal("LocaleId"):Connect(applyLanguage)

	for _, o in ipairs(Workspace:GetDescendants()) do
		watchSign(o)
	end
	Workspace.DescendantAdded:Connect(watchSign)
	Workspace.DescendantRemoving:Connect(function(o)
		if signs[o] then
			task.defer(function() -- спрятанная трасса другого мира остаётся в игре, её таблички не забываем
				if not o:IsDescendantOf(game) then
					signs[o] = nil
				end
			end)
		end
	end)
end

----------------------------------------------------------------
-- Обновление надписей каждый кадр
----------------------------------------------------------------
do
	local shownStage, shownBest = nil, nil
	local slowTimer = 0
	RunService.Heartbeat:Connect(function(dt)
		local stage = currentStage()
		local inLobby = currentLocation() == 0
		local world = currentWorld()
		local total = worlds[world].total
		local pct = math.clamp(stage / total, 0, 1)
		if stage + world * 1000 ~= shownStage then
			-- полоса плавно доезжает до нового значения, флаг подпрыгивает
			progressFill.Visible = pct > 0
			tween(progressFill, { Size = UDim2.fromScale(pct, 1) }, shownStage and 0.6 or 0)
			if shownStage and stage + world * 1000 > shownStage then
				pop(finishFlagScale)
			end
			shownStage = stage + world * 1000
			local zone = math.min(math.ceil(total / ZONE_LENGTH), stage // ZONE_LENGTH + 1)
			setText(progressText, { "Zone %d  ·  Stage %d of %d", zone, stage, total })
		end
		if menu.lobby ~= inLobby then
			menu.lobby = inLobby
			menu.close()
		end
		checkpointUI.button.Visible = not inLobby
		lobbyUI.button.Visible = not inLobby
		skipUI.button.Visible = not inLobby
		local skips = player:GetAttribute("Skips") or 0
		skipCount.Text = (skips == 0 and robuxByKey.skip1) and "+" or tostring(skips)

		-- секундомер виден только на трассе
		local started = player:GetAttribute("RunStart")
		timerWatch.Visible = not inLobby
		timerLabel.Visible = not inLobby
		if started then
			timerLabel.Text = formatTime(math.max(0, Workspace:GetServerTimeNow() - started))
		else
			timerLabel.Text = stage == 0 and "0:00.00" or "-:--"
		end
		local best = player:GetAttribute("BestTime") or 0
		bestLabel.Visible = not (inLobby and touch) -- на телефоне в лобби надпись висела бы посреди экрана
		if best ~= shownBest then
			shownBest = best
			setText(bestLabel, best > 0 and { "Best  %s", formatTime(best) } or "No record yet")
		end

		updateCoins()
		updateCups()

		slowTimer += dt
		if slowTimer > 0.25 then
			slowTimer = 0
			updateGifts()
			if openedWindow == dailyWindow then
				updateDaily()
			end
		end
	end)
end

local floorOffset = 3 -- от центра персонажа до пола

----------------------------------------------------------------
-- ТРАССА: движение препятствий, ворота зон и монетки.
-- Что ходит по часам (ящики, лазеры, прессы…), у всех игроков одинаково, по времени сервера.
-- Погоня, потоп, клавиши, двери и ворота с таймером у каждого игрока свои.
----------------------------------------------------------------
do
	local RANGE = 520 -- двигаем только то, что ближе к камере: трасса длинная, телефону так легче
	local WARN_COLOR = rgb(255, 90, 90)
	local moversOf = {} -- [мир] = { всё, что движется на его трассе }
	local LISTS = { Bouncer = track.bouncers, Cannon = track.cannons, Boost = track.boosts, Vent = track.vents, Charger = track.chargers }

	local function register(p, world)
		if not p:IsA("BasePart") then return end
		local kind = p:GetAttribute("Kind")
		if not kind then return end
		if kind == "Conveyor" then
			-- конвейер и горка просто толкают, двигать их не нужно
			p.AssemblyLinearVelocity = p:GetAttribute("Push") or Vector3.zero
			return
		end
		local turn = CFrame.Angles(0, math.rad(p:GetAttribute("Turn") or 0), 0)
		local m: any = {
			part = p, base = p.CFrame, kind = kind, color = p.Color, clear = p.Transparency, half = p.Size / 2,
			ahead = turn * Vector3.new(1, 0, 0), side = turn * Vector3.new(0, 0, 1), turn = turn, -- вперёд и вбок по этапу
			stage = p:GetAttribute("Stage") or 0, riders = {},
			phase = p:GetAttribute("Phase") or 0, period = p:GetAttribute("Period") or 2,
			speed = p:GetAttribute("Speed") or 0, amp = p:GetAttribute("Amplitude") or 0,
			onFrac = p:GetAttribute("OnFraction") or 0.5, dist = p:GetAttribute("Dist") or 0, pivot = p:GetAttribute("Pivot"),
			power = p:GetAttribute("Power") or 80, forward = p:GetAttribute("Forward") or 0, time = p:GetAttribute("Time") or 1,
			mult = p:GetAttribute("Mult") or 1, rise = p:GetAttribute("Rise") or 0, hold = p:GetAttribute("Hold") or 0.5,
			trigger = p:GetAttribute("Trigger") or 0, delay = p:GetAttribute("Delay") or 0, drop = p:GetAttribute("Drop") or 0,
			lead = p:GetAttribute("Lead") or 0, open = p:GetAttribute("Open") or 1, zone = p:GetAttribute("Zone") or 0,
			real = p:GetAttribute("Real") == true, good = p:GetAttribute("Good") == true,
			k = 0, -- насколько открыто: 0 закрыто, 1 открыто
		}
		-- детали внутри движущейся детали едут вместе с ней
		local function addRider(child)
			if child:IsA("BasePart") then
				table.insert(m.riders, { part = child, offset = m.base:Inverse() * child.CFrame, clear = child.Transparency })
			end
		end
		for _, child in ipairs(p:GetChildren()) do
			addRider(child)
		end
		p.ChildAdded:Connect(addRider)
		m.world = world
		table.insert(LISTS[kind] or moversOf[world], m)
	end
	for world, w in ipairs(worlds) do
		moversOf[world] = {}
		for _, folder in ipairs({ w.hazards, w.movers }) do
			for _, p in ipairs(folder:GetDescendants()) do
				register(p, world)
			end
		end
	end

	-- На экране только та трасса, где игрок: остальные лежат в ReplicatedStorage и не нагружают телефон.
	-- Прячется только у этого игрока, у других всё на месте. В лобби за дверями видна трасса Мира 1
	local function showWorld()
		local shown = worlds[currentLocation()] or worlds[1]
		for _, w in ipairs(worlds) do
			local parent = w == shown and Workspace or ReplicatedStorage
			if w.folder.Parent ~= parent then
				w.folder.Parent = parent
			end
		end
	end
	showWorld()
	player:GetAttributeChangedSignal("Location"):Connect(showWorld)

	local function place(m, cf)
		m.part.CFrame = cf
		for _, r in ipairs(m.riders) do
			r.part.CFrame = cf * r.offset
		end
	end
	local function fade(m, hidden) -- hidden: 0 видно, 1 не видно
		m.part.Transparency = m.clear + (1 - m.clear) * hidden
		for _, r in ipairs(m.riders) do
			r.part.Transparency = r.clear + (1 - r.clear) * hidden
		end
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
	-- лифт: стоит внизу, едет вверх, стоит наверху, едет вниз
	local function liftHeight(u)
		local t = u < 0.2 and 0 or u < 0.45 and (u - 0.2) / 0.25 or u < 0.7 and 1 or u < 0.95 and 1 - (u - 0.7) / 0.25 or 0
		return t * t * (3 - 2 * t)
	end

	-- Открыта ли игроку зона: есть нужное кресло или любое сильнее
	local zoneChairs = {}
	for _, cfg in ipairs(sortedList("Zones")) do
		zoneChairs[cfg:GetAttribute("World") .. "/" .. cfg:GetAttribute("Zone")] = chairById[cfg:GetAttribute("Chair") or ""]
	end
	function track.zoneChair(world, zone)
		return zoneChairs[world .. "/" .. zone] or chairDefs[1]
	end
	function track.zoneOpen(world, zone)
		return bestRank() >= track.zoneChair(world, zone).Rank
	end

	-- всё, что запустил сам игрок, возвращается в начало: после падения и на новом этапе
	function track.reset()
		for _, m in ipairs(moversOf[currentWorld()]) do
			m.startedAt = nil
			m.touchedAt = nil
			m.brokenAt = nil
		end
	end

	-- как двигается каждый вид. now — время сервера, clock — своё, u — где мы в цикле от 0 до 1
	-- me — где игрок относительно детали: x вперёд, z вбок, y его ступни (nil, если он не на этом этапе)
	local MOVE: { [string]: any } = {}
	function MOVE.Roller(m, _, _, u)
		-- рулон катится навстречу; в начале и в конце пути он полупрозрачный и не опасный
		local active = u > 0.03 and u < 0.97
		track.off[m.part] = not active
		m.part.Transparency = active and 0 or 0.7
		local path = m.dist * u
		place(m, (m.base - m.ahead * path) * CFrame.Angles(path / 2.1, 0, 0))
	end
	function MOVE.Ferry(m, _, _, u)
		-- скорость нужна, чтобы платформа везла игрока с собой
		place(m, m.base + m.side * (m.amp * math.sin(2 * math.pi * u)))
		m.part.AssemblyLinearVelocity = m.side * (m.amp * 2 * math.pi / m.period * math.cos(2 * math.pi * u))
	end
	function MOVE.Spinner(m, now)
		place(m, m.base * CFrame.Angles(0, math.rad((m.speed * now + m.phase) % 360), 0))
	end
	function MOVE.Slider(m, _, _, u)
		place(m, m.base + m.side * (m.amp * math.sin(2 * math.pi * u)))
	end
	function MOVE.Laser(m, _, _, u)
		local on = u < m.onFrac
		track.off[m.part] = not on
		m.part.Transparency = on and 0.25 or 0.9
	end
	function MOVE.Crusher(m, _, _, u)
		place(m, m.base - Vector3.new(0, m.amp * crusherDrop(u), 0))
	end
	function MOVE.Pendulum(m, _, _, u)
		local angle = math.rad(m.amp) * math.sin(2 * math.pi * u)
		place(m, CFrame.new(m.pivot) * m.turn * CFrame.Angles(angle, 0, 0) * CFrame.new(0, -m.dist, 0))
	end
	function MOVE.Blinker(m, now, _, u)
		-- плитка есть, пока u < onFrac; последние полсекунды мигает красным
		local on = u < m.onFrac
		local warn = on and (m.onFrac - u) * m.period < 0.5
		m.part.CanCollide = on
		if not on then
			m.part.Transparency = 0.85
			m.part.Color = m.color
		elseif warn then
			m.part.Transparency = math.floor(now * 10) % 2 == 0 and 0.15 or 0.5
			m.part.Color = WARN_COLOR
		else
			m.part.Transparency = 0
			m.part.Color = m.color
		end
	end
	function MOVE.Lift(m, _, _, u)
		place(m, m.base + Vector3.new(0, m.rise * liftHeight(u), 0))
	end
	-- Погоня: рулон висит над началом этапа, падает за спиной игрока и катится следом
	function MOVE.Chaser(m, _, clock, _, me)
		if me and not m.startedAt and me.x > m.trigger and me.x < m.dist then
			m.startedAt = clock
		end
		local t = m.startedAt and clock - m.startedAt or 0
		local path = math.max(0, t - m.delay) * m.speed
		local done = path >= m.dist
		track.off[m.part] = m.startedAt == nil or done
		if done ~= m.gone then
			m.gone = done
			fade(m, done and 1 or 0)
		end
		local fall = m.drop * math.min(1, (t / 0.4) ^ 2)
		place(m, (m.base + m.ahead * math.min(path, m.dist) - Vector3.new(0, fall, 0)) * CFrame.Angles(-path / 6, 0, 0))
	end
	-- Потоп: поднимается, как только игрок поехал
	function MOVE.Flood(m, _, clock, _, me)
		if me and not m.startedAt and me.x > m.trigger then
			m.startedAt = clock
		end
		local t = m.startedAt and clock - m.startedAt or 0
		place(m, m.base + Vector3.new(0, math.min(m.rise, t * m.speed) + math.sin(clock * 2) * 0.15, 0))
	end
	-- Плитка, которая проваливается под игроком и через пару секунд возвращается
	local function sinking(m, clock, me, hold)
		if me and not m.touchedAt and me.grounded and math.abs(me.x) < m.half.X + 0.7 and math.abs(me.z) < m.half.Z + 0.7
			and math.abs(me.y - m.half.Y) < 1.3 then
			m.touchedAt = clock
		end
		local t = m.touchedAt and clock - m.touchedAt or -1
		if t > hold + 2.6 then
			m.touchedAt = nil
			t = -1
		end
		m.part.CanCollide = t < hold
		if t < 0 then
			if m.moved then
				m.moved = false
				fade(m, 0)
				place(m, m.base)
			end
		elseif t < hold then -- дрожит
			m.moved = true
			place(m, m.base + Vector3.new(0, -0.35 - 0.12 * math.sin(clock * 45), 0))
		else -- падает
			m.moved = true
			local fall = t - hold
			fade(m, math.min(1, fall / 0.8))
			place(m, m.base - Vector3.new(0, math.min(60, 70 * fall * fall), 0))
		end
		return t
	end
	function MOVE.FallTile(m, _, clock, _, me)
		local t = sinking(m, clock, me, m.hold)
		m.part.Color = t >= 0 and WARN_COLOR or m.color
	end
	function MOVE.Memory(m, _, clock, u, me)
		local t = sinking(m, clock, not m.good and me or nil, 0.12)
		-- раз в несколько секунд загорается безопасный путь
		local lit = m.good and u < 0.36
		m.part.Color = t >= 0 and WARN_COLOR or lit and rgb(90, 255, 130) or m.color
		m.part.Material = lit and Enum.Material.Neon or Enum.Material.SmoothPlastic
	end
	-- Двери: настоящая распахивается, остальные отталкивают
	function MOVE.Door(m, _, clock, _, me, dt)
		local near = me and math.abs(me.z) < m.half.Z + 0.8 and math.abs(me.y) < 9
		if m.real then
			if near and math.abs(me.x) < 5 then
				m.touchedAt = clock
			end
			local target = m.touchedAt and clock - m.touchedAt < 1.5 and 1 or 0
			m.k += (target - m.k) * math.min(1, dt * 14)
			m.part.CanCollide = target == 0
			place(m, m.base * CFrame.new(0, 0, -m.half.Z) * CFrame.Angles(0, math.rad(100) * m.k, 0) * CFrame.new(0, 0, m.half.Z))
		else
			if near and me.x < 0 and me.x > -2.1 and clock - (m.touchedAt or -9) > 0.7 then
				m.touchedAt = clock
				if track.bump then
					track.bump(-m.ahead)
				end
			end
			local t = clock - (m.touchedAt or -9)
			m.part.Color = t < 0.6 and WARN_COLOR or m.color
			place(m, m.base * CFrame.Angles(0, t < 0.5 and math.sin(t * 50) * 0.05 * (0.5 - t) / 0.5 or 0, 0))
		end
	end
	-- Ворота с таймером: пока игрок на жёлтой полосе, открыты; потом есть open секунд
	function MOVE.Shutter(m, _, clock, _, me, dt)
		if me and math.abs(me.x + m.lead) < 3 then
			m.touchedAt = clock
		end
		local target = m.touchedAt and clock - m.touchedAt < m.open and 1 or 0
		m.k = math.clamp(m.k + (target == 1 and 7 or -6) * dt, 0, 1)
		m.part.CanCollide = m.k < 0.4
		place(m, m.base + Vector3.new(0, m.rise * m.k, 0))
	end
	-- Ворота зоны: уходят под землю, когда у игрока есть нужное кресло
	function MOVE.ZoneDoor(m, _, _, _, me, dt)
		local isOpen = track.zoneOpen(m.world, m.zone)
		m.part.CanCollide = not isOpen
		if m.part.Name ~= "ZoneDoor" then return end
		m.k = math.clamp(m.k + (isOpen and 1.6 or -3) * dt, 0, 1)
		place(m, m.base - Vector3.new(0, (m.half.Y * 2 + 1.5) * m.k, 0))
		if me and not isOpen and track.onGate then
			if math.abs(me.x) < 9 and not m.asked then
				m.asked = true
				track.onGate(m.zone)
			elseif math.abs(me.x) > 15 then
				m.asked = false
			end
		end
	end

	-- ЛОВУШКИ МИРА 2
	-- Шкафчик или перчатка: прячется сбоку, дрожит, вылетает на дорогу и уезжает обратно
	function MOVE.Piston(m, _, clock, u)
		local out, shake = 0, 0
		if u >= 0.38 and u < 0.52 then
			shake = math.sin(clock * 60) * 0.25
		elseif u >= 0.52 and u < 0.6 then
			out = (u - 0.52) / 0.08
		elseif u >= 0.6 and u < 0.78 then
			out = 1
		elseif u >= 0.78 and u < 0.95 then
			out = 1 - (u - 0.78) / 0.17
		end
		place(m, m.base + m.side * (m.forward * m.dist * out + shake))
	end
	-- Мяч скачет навстречу; в начале и в конце пути полупрозрачный и не опасный
	function MOVE.Bounce(m, _, _, u)
		local active = u > 0.04 and u < 0.96
		track.off[m.part] = not active
		if m.gone == active then
			m.gone = not active
			fade(m, active and 0 or 0.7)
		elseif m.gone == nil then
			m.gone = not active
		end
		local path = m.dist * u
		local height = m.amp * math.abs(math.sin(math.pi * m.rise * u))
		place(m, (m.base - m.ahead * path + Vector3.new(0, height, 0)) * CFrame.Angles(0, 0, path / 4))
	end
	-- Сова: зелёный — едь, жёлтый — готовься, красный — замри. Фонари, глаза и невидимая зона живут по одним часам
	function MOVE.Watcher(m, _, _, u, me)
		local state = u < m.onFrac and 1 or u < m.onFrac + m.hold and 2 or 3
		if m.part.Name ~= "WatchZone" then
			if m.shown ~= state then
				m.shown = state
				m.part.Color = state == 1 and rgb(80, 230, 110) or state == 2 and rgb(255, 215, 60) or rgb(255, 55, 65)
			end
			return
		end
		local inside = me and math.abs(me.x) < m.half.X and math.abs(me.z) < m.half.Z
		if inside and state ~= m.shown then
			track.beep(state)
		end
		m.shown = inside and state or nil
		-- у красного есть треть секунды форы: кресло не останавливается мгновенно
		if inside and state == 3 and (u - m.onFrac - m.hold) * m.period > 0.35 and me.speed > 5 then
			track.hit()
		end
	end
	-- Танцпол: горит один цвет, потом остальные плитки проваливаются
	local DANCE = { 1, 3, 2, 4, 1, 4, 2, 3, 1, 2, 4, 3 }
	function MOVE.Disco(m, now, _, u)
		local safe = DANCE[math.floor(now / m.period) % #DANCE + 1] == m.zone
		local here = safe or u < m.onFrac
		m.part.CanCollide = here
		m.part.Material = safe and Enum.Material.Neon or Enum.Material.SmoothPlastic
		local hidden = here and (not safe and (m.onFrac - u) * m.period < 0.6 and math.floor(now * 10) % 2 == 0 and 0.45 or 0) or 0.9
		if hidden ~= m.hidden then
			m.hidden = hidden
			fade(m, hidden)
		end
	end
	-- Пузырь поднимается с пола до самого верха и лопается
	function MOVE.Bubble(m, _, _, u)
		local alive = u < m.onFrac
		local k = math.min(1, u / m.onFrac)
		m.part.CanCollide = alive
		if alive ~= m.alive then
			m.alive = alive
			fade(m, alive and 0 or 1)
		end
		place(m, m.base + Vector3.new(0, m.rise * k, 0))
	end
	-- Страница: лежит, дрожит и переворачивается
	function MOVE.Flip(m, _, clock, u)
		local flat = u < m.onFrac
		m.part.CanCollide = flat
		local angle = 0
		if not flat then
			local k = (u - m.onFrac) / (1 - m.onFrac)
			angle = 2 * math.pi * k * k * (3 - 2 * k)
		elseif (m.onFrac - u) * m.period < 0.5 then
			angle = math.sin(clock * 40) * 0.02
		end
		place(m, m.base * CFrame.Angles(0, 0, angle))
	end
	-- Автобус: трогается, когда игрок сел на крышу, и везёт его до другого берега
	function MOVE.Ride(m, _, clock, _, me)
		local t = m.startedAt and clock - m.startedAt or 0
		local path = math.clamp((t - 0.7) * m.speed, 0, m.dist)
		local on = false
		if me then
			local x = me.x - path
			on = math.abs(x) < m.half.X + 1 and math.abs(me.z) < m.half.Z + 1 and me.y > m.half.Y - 1.5 and me.y < 45
			if on and me.grounded and not m.startedAt then
				m.startedAt = clock
			elseif m.startedAt and not on and path > 12 and me.x < m.half.X + 4 then
				m.startedAt = nil -- уехал без игрока: возвращается
				path = 0
			end
		end
		local moving = m.startedAt ~= nil and path > 0 and path < m.dist
		local velocity = moving and m.ahead * m.speed or Vector3.zero
		place(m, m.base + m.ahead * path)
		m.part.AssemblyLinearVelocity = velocity
		-- в прыжке автобус продолжает везти игрока: раздел УМЕНИЯ сдвигает его вместе с крышей
		if on and m.startedAt then
			track.ride = { velocity = velocity, untilTime = clock + 0.1 }
		end
	end
	-- Стена из книг: рывок тараном разбивает её, книги разлетаются
	local function scatter(m, t) -- t — сколько секунд назад разбили
		for i, r in ipairs(m.riders) do
			local spread = Vector3.new(22 + i * 7 % 26, 10 + i * 5 % 17, (i * 13 % 37) - 18)
			local offset = m.ahead * (spread.X * t) + m.side * (spread.Z * t) + Vector3.new(0, spread.Y * t - 40 * t * t, 0)
			r.part.CFrame = (m.base * r.offset + offset) * CFrame.Angles(t * (i % 5 - 2) * 3, t * 2, t * (i % 3 - 1) * 4)
			r.part.Transparency = r.clear + (1 - r.clear) * math.clamp(t / 0.9, 0, 1)
		end
	end
	function MOVE.Ram(m, _, clock, _, me)
		if me and not m.brokenAt and me.x > -7 and me.x < 5 then
			if track.ramming and track.ramming() then
				m.brokenAt = clock
				if #m.riders > 0 then
					track.smash(m.base.Position)
				end
			elseif #m.riders > 0 and me.x > -4 and clock - (track.ramHintAt or -9) > 5 then
				track.ramHintAt = clock
				showToast(touch and "Dash into the books: tap the lightning bolt!" or "Dash into the books: press Q!", "good")
			end
		end
		m.part.CanCollide = m.brokenAt == nil
		if m.brokenAt then
			m.whole = false
			if clock - m.brokenAt < 1.1 then
				scatter(m, clock - m.brokenAt)
			end
		elseif m.whole == false then
			m.whole = true
			place(m, m.base)
			fade(m, 0)
		end
	end

	-- Монетки: крутятся на ближайших этапах, подбираются сами
	local coinsOf = {} -- [мир][этап] = { монетки }
	local coinSound = Instance.new("Sound")
	coinSound.Name = "CoinSound"
	coinSound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	coinSound.Volume = 0.35
	coinSound.Parent = SoundService
	local coinStreak, coinAt = 0, 0
	for world, w in ipairs(worlds) do
		local coins = {}
		coinsOf[world] = coins
		for _, p in ipairs(w.coins:GetChildren()) do
			local stage = p:GetAttribute("Stage")
			if stage then
				coins[stage] = coins[stage] or {}
				table.insert(coins[stage], { part = p, base = p.CFrame, index = p:GetAttribute("Index") or 0, taken = false })
			end
		end
	end
	local function showCoin(coin, visible)
		coin.part.Transparency = visible and 0 or 1
		for _, inner in ipairs(coin.part:GetChildren()) do
			if inner:IsA("BasePart") then
				inner.Transparency = visible and 0 or 1
			end
		end
	end
	local function putCoin(coin, cf)
		coin.part.CFrame = cf
		for _, inner in ipairs(coin.part:GetChildren()) do
			if inner:IsA("BasePart") then
				inner.CFrame = cf
			end
		end
	end
	local coinStage = nil
	local flying = {} -- монетки, которые магнит тянет к игроку
	local function updateCoins3D(clock, stage, position)
		local coins = coinsOf[currentWorld()]
		if stage + currentWorld() * 1000 ~= coinStage then
			-- на новом этапе монетки лежат заново, а позади их уже нет
			coinStage = stage + currentWorld() * 1000
			table.clear(flying)
			for s, list in pairs(coins) do
				for _, coin in ipairs(list) do
					coin.taken = false
					showCoin(coin, s > stage)
				end
			end
		end
		for s = stage + 1, stage + 2 do
			for _, coin in ipairs(coins[s] or {}) do
				if not coin.taken then
					local cf = CFrame.new(coin.base.Position + Vector3.new(0, math.sin(clock * 2.5 + coin.index) * 0.3, 0)) * CFrame.Angles(0, clock * 3 + coin.index * 0.5, 0)
					putCoin(coin, cf)
					local distance = s == stage + 1 and position and (coin.base.Position - position).Magnitude or math.huge
					if distance < (myChair().Magnet and 19 or 5.5) then
						coin.taken = true
						if distance > 7 then
							table.insert(flying, { coin = coin, at = clock })
						else
							showCoin(coin, false)
						end
						net.TakeCoin:FireServer(s, coin.index)
						coinStreak = clock - coinAt < 1.2 and math.min(coinStreak + 1, 8) or 0
						coinAt = clock
						coinSound.PlaybackSpeed = 1 + coinStreak * 0.08
						coinSound:Play()
					end
				end
			end
		end
		for i = #flying, 1, -1 do
			local f = flying[i]
			local k = (clock - f.at) / 0.28
			if k >= 1 or not position then
				showCoin(f.coin, false)
				table.remove(flying, i)
			else
				putCoin(f.coin, CFrame.new(f.coin.base.Position:Lerp(position, k * k)) * CFrame.Angles(0, clock * 12, 0))
			end
		end
	end

	RunService.RenderStepped:Connect(function(dt)
		local now, clock = Workspace:GetServerTimeNow(), os.clock()
		local eye = camera.CFrame.Position
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local position = hrp and currentLocation() ~= 0 and hrp.Position or nil
		local stage = currentStage()
		if stage ~= track.stage then
			track.stage = stage
			track.reset()
		end
		local grounded = hum ~= nil and hum.FloorMaterial ~= Enum.Material.Air
		local speed = hrp and (hrp.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude or 0
		for _, m in ipairs(moversOf[currentWorld()]) do
			local away = m.base.Position - eye
			if away.X * away.X + away.Z * away.Z < RANGE * RANGE then
				local me = nil
				if position and m.stage == stage + 1 or position and m.kind == "ZoneDoor" and m.stage == stage then
					local d = position - m.base.Position
					me = { x = d:Dot(m.ahead), z = d:Dot(m.side), y = d.Y - floorOffset, grounded = grounded, speed = speed }
				end
				MOVE[m.kind](m, now, clock, (now / m.period + m.phase) % 1, me, dt)
			end
		end
		updateCoins3D(clock, stage, position)
	end)
end

----------------------------------------------------------------
-- Падения и столкновения
----------------------------------------------------------------
local hitbox = nil
local respawning = false
-- Щит. Заряды возвращаются только со временем: ни чекпоинт, ни возврат, ни смена кресла их не дают
local shield = {
	hold = 1,      -- столько секунд после удара ничего не страшно, чтобы успеть отъехать
	safeUntil = 0, -- до какого времени это действует
	spent = 0,     -- сколько зарядов потрачено
	backAt = 0,    -- когда вернётся следующий
}
function shield.left() -- сколько ударов ещё простит
	return math.max(0, myChair().Shield - shield.spent)
end
local onShieldHit = nil       -- что показать, когда щит сработал (задаётся в разделе УМЕНИЯ)
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
do
	local list = {}
	for _, w in ipairs(worlds) do
		table.insert(list, w.hazards)
	end
	overlap.FilterDescendantsInstances = list
end

local function flash()
	flashFrame.Visible = true
	flashFrame.BackgroundTransparency = 0.45
	local tween = TweenService:Create(flashFrame, TweenInfo.new(0.4), { BackgroundTransparency = 1 })
	tween.Completed:Connect(function()
		flashFrame.Visible = false
	end)
	tween:Play()
end

-- Камера сама поворачивается туда, куда идёт трасса: сразу после возврата и плавно на повороте
local lookAhead
do
	local target, untilTime, speed = nil, 0, 0
	function lookAhead(seconds)
		target = respawnCFrame(currentLocation(), currentStage()).LookVector
		untilTime, speed = os.clock() + math.max(seconds, 0.1), seconds > 0 and 4 / seconds or 1000
	end
	RunService.RenderStepped:Connect(function(dt)
		if not target then return end
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp or os.clock() > untilTime then
			target = nil
			return
		end
		local look = camera.CFrame.LookVector
		local turn = math.atan2(-target.X, -target.Z) - math.atan2(-look.X, -look.Z)
		turn = (turn + math.pi) % (2 * math.pi) - math.pi
		local center = CFrame.new(hrp.Position)
		camera.CFrame = center * CFrame.Angles(0, turn * math.min(1, dt * speed), 0) * center:Inverse() * camera.CFrame
	end)
	local lastExit = 0
	player:GetAttributeChangedSignal("Stage"):Connect(function()
		local ahead = respawnCFrame(currentLocation(), currentStage()).LookVector
		local exit = math.atan2(ahead.X, ahead.Z)
		if currentLocation() ~= 0 and math.abs(exit - lastExit) > 0.1 then
			lookAhead(0.8)
		end
		lastExit = exit
	end)
	player:GetAttributeChangedSignal("Location"):Connect(function()
		task.wait(0.1) -- сервер сначала меняет место, потом переносит персонажа
		lookAhead(0)
	end)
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
	track.reset()
	lookAhead(0)
	flash()
	task.delay(0.4, function()
		respawning = false
	end)
end

checkpointButton.Activated:Connect(respawn)

-- Игрока задело: щит тратит заряд, без щита — назад на чекпоинт
function track.hit()
	if respawning or os.clock() < shield.safeUntil then return end
	if shield.left() <= 0 then
		respawn()
		return
	end
	if shield.spent == 0 then
		shield.backAt = os.clock() + myChair().ShieldCooldown
	end
	shield.spent += 1
	shield.safeUntil = os.clock() + shield.hold
	if onShieldHit then
		onShieldHit()
	end
end

RunService.Heartbeat:Connect(function()
	if respawning then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	-- упал вниз (проверяем, что именно падает, а не стоит после телепорта)
	local _, fallY = respawnCFrame(currentLocation(), currentStage())
	if hrp.Position.Y < fallY and hrp.AssemblyLinearVelocity.Y < -5 then
		respawn()
		return
	end

	-- задел препятствие
	if hitbox and hitbox.Parent and os.clock() > shield.safeUntil then
		for _, p in ipairs(Workspace:GetPartsInPart(hitbox, overlap)) do
			if not track.off[p] then
				track.hit()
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
	floorOffset = (hum.RigType == Enum.HumanoidRigType.R15) and (hum.HipHeight + hrp.Size.Y / 2) or 3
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
-- УМЕНИЯ КРЕСЕЛ: двойной прыжок, рывок, щит. И батуты
----------------------------------------------------------------
do
	local DASH_TIME, DASH_BOOST = 0.35, 2.3
	local cluster_ = cluster("Abilities", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -8), UDim2.fromOffset(230, 104))
	if touch then
		-- на телефоне слева от кнопки прыжка
		local small = math.min(camera.ViewportSize.X, camera.ViewportSize.Y) <= 500
		cluster_.AnchorPoint = Vector2.new(1, 1)
		cluster_.Position = UDim2.new(1, small and -104 or -184, 1, -14)
	end
	local dashUI = iconButton(cluster_, "dash", touch and "Dash" or "Dash [Q]", 60, 52, 72)
	local shieldUI = iconButton(cluster_, "shield", "Shield", 170, 52, 72)
	updateScales()
	-- тёмный кружок с числом поверх значка: умение перезаряжается
	local function cooldownCover(ui)
		local cover = make("Frame", {
			AnchorPoint = CENTER, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1.05, 1.05), BackgroundColor3 = INK,
			BackgroundTransparency = 0.35, Visible = false, ZIndex = 7,
		}, ui.icon)
		round(cover)
		return cover, label(cover, { Size = UDim2.fromScale(1, 1), Font = FONT_NUM, TextSize = 40, ZIndex = 8 }, 3.5)
	end
	local dashCover, dashText = cooldownCover(dashUI)
	local shieldCover, shieldText = cooldownCover(shieldUI)
	local shieldCount = label(shieldUI.icon, {
		AnchorPoint = CENTER, Position = UDim2.fromScale(0.88, 0.82), Size = UDim2.fromOffset(50, 34), Font = FONT_NUM, TextSize = 34,
		TextColor3 = rgb(190, 255, 110), ZIndex = 6,
	}, 4)

	local function body()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hum and hrp and hum.Health > 0 then
			return hum, hrp, char
		end
		return nil
	end
	local jumpSound = Instance.new("Sound")
	jumpSound.Name = "AbilitySound"
	jumpSound.SoundId = "rbxasset://sounds/action_jump.mp3"
	jumpSound.Volume = 0.6
	jumpSound.Parent = SoundService
	local function playSound(pitch)
		jumpSound.PlaybackSpeed = pitch
		jumpSound:Play()
	end
	-- светящееся кольцо расходится под креслом
	local function ringEffect(hrp, color)
		local ring = Instance.new("Part")
		ring.Name = "AbilityRing"
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanTouch = false
		ring.CanQuery = false
		ring.CastShadow = false
		ring.Material = Enum.Material.Neon
		ring.Color = color
		ring.Transparency = 0.2
		ring.Size = Vector3.new(0.15, 3, 3)
		ring.CFrame = CFrame.new(hrp.Position - Vector3.new(0, floorOffset - 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Parent = Workspace
		tween(ring, { Size = Vector3.new(0.15, 11, 11), Transparency = 1 }, 0.4)
		task.delay(0.45, function()
			ring:Destroy()
		end)
	end

	-- ПРЫЖКИ В ВОЗДУХЕ: новое нажатие прыжка. У двойного прыжка один такой, у тройного два
	local airJumps = 0 -- сколько уже потрачено
	local airSince = 0
	local lastPush = 0 -- когда последний раз подбросило
	local pushPower = 0
	local function push(hum, hrp, power, state)
		hum:ChangeState(state)
		local v = hrp.AssemblyLinearVelocity
		hrp.AssemblyLinearVelocity = Vector3.new(v.X, power, v.Z)
		lastPush, pushPower = os.clock(), power
	end
	local function tryDoubleJump()
		local hum, hrp = body()
		local def = myChair()
		if not hum or airJumps >= (def.Triple and 2 or def.DoubleJump and 1 or 0) then return end
		if hum.FloorMaterial ~= Enum.Material.Air or os.clock() - airSince < 0.12 then return end
		airJumps += 1
		push(hum, hrp, hum.JumpPower, Enum.HumanoidStateType.Jumping)
		ringEffect(hrp, airJumps == 2 and rgb(255, 190, 80) or rgb(150, 255, 170))
		playSound(1.2 + airJumps * 0.3)
	end

	-- ПОЛЁТ из пушки или от двери: скорость вперёд держим сами, чтобы долетел, даже если ничего не нажимать
	local flight = { untilTime = 0, startedAt = 0, velocity = Vector3.zero }
	local function launch(hum, hrp, velocity, seconds)
		push(hum, hrp, velocity.Y, Enum.HumanoidStateType.Freefall)
		flight.velocity = Vector3.new(velocity.X, 0, velocity.Z)
		flight.startedAt, flight.untilTime = os.clock(), os.clock() + seconds
		airJumps = 0
	end
	function track.bump(dir)
		local hum, hrp = body()
		if hum and hrp then
			launch(hum, hrp, dir * 30 + Vector3.new(0, 34, 0), 0.4)
			playSound(0.45)
		end
	end

	-- РЫВОК
	local boostUntil, boostMult = 0, 1
	local dashUntil, dashReadyAt = 0, 0
	local walkSpeed = 0
	local function tryDash()
		local def = myChair()
		local hum, hrp = body()
		if not hum or not def.Dash or os.clock() < dashReadyAt then return end
		dashUntil = os.clock() + DASH_TIME
		dashReadyAt = os.clock() + def.DashCooldown
		flight.untilTime = 0
		local dir = hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection or hrp.CFrame.LookVector
		dir = Vector3.new(dir.X, 0, dir.Z).Unit
		local speed = def.Speed * DASH_BOOST
		hum.WalkSpeed = speed
		hrp.AssemblyLinearVelocity = dir * speed + Vector3.new(0, math.max(hrp.AssemblyLinearVelocity.Y, 0), 0)
		ringEffect(hrp, rgb(120, 230, 255))
		playSound(0.75)
		pop(dashUI.scale)
	end
	dashUI.button.Activated:Connect(tryDash)

	-- ТАРАН: рывок ещё чуть-чуть «помнит» себя, чтобы стена сломалась, даже если в неё уже упёрлись
	function track.ramming()
		return myChair().Ram and os.clock() < dashUntil + 0.1
	end
	function track.smash()
		local _, hrp = body()
		if hrp then
			ringEffect(hrp, rgb(255, 235, 120))
			playSound(0.35)
		end
	end
	function track.beep(state) -- сова сменила цвет: 1 зелёный, 2 жёлтый, 3 красный
		playSound(state == 1 and 1.9 or state == 2 and 1.3 or 0.6)
	end

	-- ПЛАНИРОВАНИЕ: пока прыжок зажат, кресло падает медленно
	local glide = {
		fall = 13,    -- быстрее этого не падаем
		held = false, -- палец на кнопке прыжка (телефон)
		on = false,
	}
	function glide.wanted()
		return glide.held or UserInputService:IsKeyDown(Enum.KeyCode.Space)
			or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
	end

	UserInputService.InputBegan:Connect(function(input)
		if UserInputService:GetFocusedTextBox() then return end -- игрок пишет в чат
		if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonX then
			tryDash()
		elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			tryDoubleJump()
		end
	end)
	if touch then
		-- кнопку прыжка создаёт сам Roblox и иногда пересоздаёт, поэтому следим за её появлением
		local playerGui = player:WaitForChild("PlayerGui")
		local function watchButton(o)
			if o.Name == "JumpButton" and o:IsA("GuiObject") then
				o.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.Touch then
						glide.held = true
						tryDoubleJump()
					end
				end)
				o.InputEnded:Connect(function()
					glide.held = false
				end)
			end
		end
		playerGui.DescendantAdded:Connect(watchButton)
		for _, o in ipairs(playerGui:GetDescendants()) do
			watchButton(o)
		end
	end

	-- ЩИТ
	onShieldHit = function()
		local _, hrp, char = body()
		if not hrp then return end
		ringEffect(hrp, rgb(110, 190, 255))
		playSound(0.5)
		pop(shieldUI.scale)
		local bubble = Instance.new("ForceField")
		bubble.Parent = char
		task.delay(shield.hold, function()
			bubble:Destroy()
		end)
	end

	-- подсказка, когда игрок впервые сел на кресло с новым умением
	local hinted = {}
	local function onEquip()
		local def = myChair()
		local hints = {
			{ def.DoubleJump and not def.Triple, "Double jump: press jump again in the air" },
			{ def.Dash and def.World == 1, touch and "Dash: tap the lightning bolt" or "Dash: press Q" },
			{ def.Shield > 0, { "The shield blocks a hit and recharges in %d seconds", def.ShieldCooldown } },
			{ def.Ram and def.World > 1, touch and "Your dash breaks book walls: tap the lightning bolt" or "Your dash breaks book walls: press Q" },
			{ def.Glide, "Hold jump in the air to glide" },
			{ def.Triple, "Triple jump: you can jump twice more in the air" },
		}
		task.spawn(function()
			for i, hint in ipairs(hints) do
				if hint[1] and not hinted[i] then
					hinted[i] = true
					task.wait(2.4)
					showToast(hint[2], "good")
				end
			end
		end)
	end
	player:GetAttributeChangedSignal("EquippedChair"):Connect(onEquip)
	onEquip()

	local baseFov = camera.FieldOfView
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		local def = myChair()
		-- кнопки умений
		dashUI.button.Visible = def.Dash
		shieldUI.button.Visible = def.Shield > 0
		dashUI.button.Position = UDim2.fromOffset(def.Shield > 0 and 60 or 115, 52)
		local wait = dashReadyAt - now
		dashCover.Visible = wait > 0
		if wait > 0 then
			dashText.Text = tostring(math.ceil(wait))
		end
		if shield.spent > 0 and now >= shield.backAt then
			shield.spent -= 1
			shield.backAt = now + def.ShieldCooldown
		end
		local left = shield.left()
		shieldCover.Visible = left <= 0
		shieldText.Text = tostring(math.max(1, math.ceil(shield.backAt - now)))
		shieldCount.Text = left > 0 and "x" .. left or ""

		local hum, hrp = body()
		if not hum then return end
		if hum.FloorMaterial ~= Enum.Material.Air then
			airSince = now
			if now - lastPush > 0.2 then
				airJumps = 0
			end
		end
		local v = hrp.AssemblyLinearVelocity
		-- первые доли секунды не даём «прилипнуть» к полу
		if now - lastPush < 0.08 and v.Y < pushPower * 0.8 then
			hrp.AssemblyLinearVelocity = Vector3.new(v.X, pushPower, v.Z)
		end
		-- скорость: обычная, на полосе ускорения или в рывке
		local wanted = def.Speed * (now < dashUntil and DASH_BOOST or now < boostUntil and boostMult or 1)
		if wanted ~= walkSpeed or hum.WalkSpeed < def.Speed then
			walkSpeed = wanted
			hum.WalkSpeed = wanted
		end
		-- площадки: батуты, пушки, ускорение, зарядка щита. feet — ступни
		local pos = hrp.Position
		local feet = pos.Y - floorOffset
		local function over(m) -- над круглой площадкой?
			local c = m.base.Position
			local dx, dz = pos.X - c.X, pos.Z - c.Z
			return dx * dx + dz * dz < m.half.Y * m.half.Y and math.abs(feet - c.Y) < 1.4
		end
		if now - lastPush > 0.35 and v.Y < 8 then
			for _, m in ipairs(track.bouncers) do
				if over(m) then
					push(hum, hrp, m.power, Enum.HumanoidStateType.Freefall)
					airJumps = 0
					ringEffect(hrp, m.color)
					playSound(1.15)
					break
				end
			end
			for _, m in ipairs(track.cannons) do
				if over(m) then
					launch(hum, hrp, m.ahead * m.forward + Vector3.new(0, m.power, 0), m.time)
					dashUntil, boostUntil = 0, 0
					ringEffect(hrp, m.color)
					playSound(0.8)
					break
				end
			end
		end
		for _, m in ipairs(track.boosts) do
			local d = pos - m.base.Position
			if math.abs(d:Dot(m.ahead)) < m.half.X and math.abs(d:Dot(m.side)) < m.half.Z and math.abs(feet - m.base.Position.Y) < 1.5 then
				if now > boostUntil then
					ringEffect(hrp, m.color)
					playSound(1.3)
				end
				boostUntil, boostMult = now + m.time, m.mult
			end
		end
		for _, m in ipairs(track.chargers) do
			if shield.spent > 0 and def.Shield > 0 and over(m) then
				shield.spent = 0
				ringEffect(hrp, m.color)
				playSound(1.7)
				pop(shieldUI.scale)
			end
		end
		-- планируем: падаем не быстрее glide.fall
		if hum.FloorMaterial ~= Enum.Material.Air then
			glide.on = false
		elseif def.Glide and v.Y < -glide.fall and glide.wanted() then
			hrp.AssemblyLinearVelocity = Vector3.new(v.X, -glide.fall, v.Z)
			if not glide.on then
				glide.on = true
				ringEffect(hrp, WHITE)
				playSound(1.8)
			end
		end
		-- прыгнул на едущем автобусе: летим вместе с ним, крыша не уезжает из-под колёс
		local ride = track.ride
		if ride and now < ride.untilTime and hum.FloorMaterial == Enum.Material.Air then
			local along = hrp.AssemblyLinearVelocity
			if not track.rideAir and along:Dot(ride.velocity) > ride.velocity:Dot(ride.velocity) * 0.8 then
				hrp.AssemblyLinearVelocity = along - ride.velocity -- скорость автобуса добавим сами
			end
			track.rideAir = true
			hrp.CFrame += ride.velocity * dt
		else
			track.rideAir = false
		end
		-- вентиляторы держат в воздухе у верхнего края потока
		for _, m in ipairs(track.vents) do
			local c = m.base.Position
			local dx, dz = pos.X - c.X, pos.Z - c.Z
			local top = c.Y + m.half.X
			if dx * dx + dz * dz < m.half.Y * m.half.Y and feet < top and feet > c.Y - m.half.X then
				local lift = math.min(34, (top - feet) * 5)
				if hrp.AssemblyLinearVelocity.Y < lift then
					if hum.FloorMaterial ~= Enum.Material.Air then
						hum:ChangeState(Enum.HumanoidStateType.Freefall)
					end
					hrp.AssemblyLinearVelocity = Vector3.new(v.X, lift, v.Z)
				end
			end
		end
		-- летим из пушки
		if now < flight.untilTime then
			if now - flight.startedAt > 0.3 and hum.FloorMaterial ~= Enum.Material.Air then
				flight.untilTime = 0
			else
				hrp.AssemblyLinearVelocity = flight.velocity + Vector3.new(0, hrp.AssemblyLinearVelocity.Y, 0)
			end
		end
		-- чем быстрее кресло, тем шире обзор: скорость чувствуется
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local target = baseFov + math.clamp((speed - 18) / 22, 0, 1.4) * 9 + (now < dashUntil and 9 or 0)
		camera.FieldOfView += (target - camera.FieldOfView) * math.min(1, dt * 7)
	end)
end

----------------------------------------------------------------
-- Звёздочки на орбите у «Кометы»: летают вокруг кресла у всех игроков и на витрине
----------------------------------------------------------------
do
	local orbits = {}
	local function watchChair(model)
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") and part:GetAttribute("OrbitRadius") then
				local weld = part:FindFirstChildOfClass("Weld")
				local r, a = part:GetAttribute("OrbitRadius"), math.rad(part:GetAttribute("OrbitAngle") or 0)
				local offset = CFrame.new(math.cos(a) * r, 0, math.sin(a) * r)
				local start = weld and weld.C0 or part.CFrame
				table.insert(orbits, { part = part, weld = weld, center = start * offset:Inverse(), offset = offset, a = a })
			end
		end
	end
	local function watchCharacter(char)
		local chair = char:FindFirstChild("Chair")
		if chair then
			watchChair(chair)
		end
		char.ChildAdded:Connect(function(child)
			if child.Name == "Chair" then
				task.wait(0.1) -- детали кресла приходят с сервера следом за моделью
				watchChair(child)
			end
		end)
	end
	local function watch(p)
		p.CharacterAdded:Connect(watchCharacter)
		if p.Character then
			watchCharacter(p.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in ipairs(Players:GetPlayers()) do
		watch(p)
	end
	for _, child in ipairs(lobby:GetChildren()) do
		if string.sub(child.Name, 1, 8) == "Display_" then
			watchChair(child)
		end
	end
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		for i = #orbits, 1, -1 do
			local o = orbits[i]
			if not o.part.Parent or not o.part:IsDescendantOf(Workspace) then
				table.remove(orbits, i)
			else
				local cf = o.center * CFrame.Angles(0, t * 2.2, 0) * o.offset * CFrame.new(0, math.sin(t * 3 + o.a) * 0.35, 0)
				if o.weld then
					o.weld.C0 = cf
				else
					o.part.CFrame = cf
				end
			end
		end
	end)
end

----------------------------------------------------------------
-- ЗВУК: фоновая музыка, шорох колёсиков вместо шагов
----------------------------------------------------------------
local ROLL_VOLUME = 0.6

-- Песни играют по кругу, у каждой свой Sound. Закончилась ли песня, проверяем по тому, движется ли TimePosition:
-- событие Ended приходит не всегда, а IsPaused у закончившейся песни тоже true, верить ему нельзя
local jukebox = { songs = {}, index = 0, on = true, position = 0, movedAt = 0 }
for id in string.gmatch(ReplicatedStorage:GetAttribute("MusicIds") or "", "[^,]+") do
	local song = Instance.new("Sound")
	song.Name = "BackgroundMusic" .. #jukebox.songs + 1
	song.SoundId = "rbxassetid://" .. id
	song.Volume = 0.35
	song.Parent = SoundService -- загружается заранее, пока играет предыдущая
	table.insert(jukebox.songs, song)
end
function jukebox.watch() -- начать отсчёт заново
	jukebox.position, jukebox.movedAt = jukebox.songs[jukebox.index].TimePosition, os.clock()
end
function jukebox.next()
	local old = jukebox.songs[jukebox.index]
	if old then old:Stop() end
	jukebox.index = jukebox.index % #jukebox.songs + 1
	local song = jukebox.songs[jukebox.index]
	song.TimePosition = 0
	song:Play()
	jukebox.watch()
end
if #jukebox.songs > 0 then
	for i, song in ipairs(jukebox.songs) do
		song.Ended:Connect(function()
			if jukebox.on and jukebox.index == i then jukebox.next() end
		end)
	end
	jukebox.next()
	task.spawn(function()
		local checkedAt = os.clock()
		while true do
			task.wait(0.5)
			local now, song = os.clock(), jukebox.songs[jukebox.index]
			if now - checkedAt > 3 then jukebox.watch() end -- игра была свёрнута: песня не виновата, что стояла
			checkedAt = now
			if jukebox.on then
				if song.TimePosition > jukebox.position then
					jukebox.watch()
				elseif now - jukebox.movedAt > (song.IsLoaded and 2 or 15) then
					jukebox.next() -- закончилась или не загрузилась: ставим следующую
				end
			end
		end
	end)
end

local function updateMusicButton()
	setMusicLook(#jukebox.songs == 0 and "none" or (jukebox.on and "on" or "off"))
	musicToggle.set(#jukebox.songs > 0 and jukebox.on)
end
updateMusicButton()

local function toggleMusic()
	local song = jukebox.songs[jukebox.index]
	if not song then
		showToast("No music added yet", "bad")
		return
	end
	jukebox.on = not jukebox.on
	updateMusicButton()
	if jukebox.on then
		song:Resume()
		jukebox.watch()
	else
		song:Pause()
	end
end
musicButton.Activated:Connect(toggleMusic)
musicToggle.onClick = toggleMusic

local rollOn = true
rollToggle.onClick = function(on)
	rollOn = on
	rollToggle.set(on)
end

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
		local target = (rollOn and onGround) and k * ROLL_VOLUME or 0
		local s = r.sound
		s.Volume += (target - s.Volume) * math.min(1, dt * 10)
		s.PlaybackSpeed = ROLL_PITCH * (0.8 + 0.5 * k)
	end
end)

----------------------------------------------------------------
-- Свет: у каждой зоны своё время суток, меняется плавно
----------------------------------------------------------------
do
	local Lighting = game:GetService("Lighting")
	local LOBBY_LOOK = { 13, 2.5, rgb(150, 150, 165), rgb(205, 228, 255), rgb(255, 255, 255) } -- время, яркость, свет в тени, цвет дымки, оттенок
	local LOOKS = {
		{ -- Мир 1
			LOBBY_LOOK,                                                                 -- ресепшн: ясный день
			{ 9.2, 2.6, rgb(160, 155, 160), rgb(255, 240, 205), rgb(255, 250, 238) },   -- опенспейс: солнечное утро
			{ 16.2, 2.3, rgb(160, 145, 135), rgb(255, 214, 170), rgb(255, 240, 222) },  -- склад: тёплый вечер
			{ 20.5, 1.6, rgb(135, 130, 190), rgb(70, 65, 140), rgb(228, 228, 255) },    -- серверная: ночь и неон
			{ 17.75, 2.2, rgb(170, 140, 165), rgb(255, 170, 190), rgb(255, 232, 238) }, -- крыша: закат
		},
		{ -- Мир 2
			{ 8.6, 2.5, rgb(155, 155, 165), rgb(255, 236, 200), rgb(255, 250, 240) },   -- коридор: утро перед уроками
			{ 13, 2.6, rgb(150, 155, 165), rgb(200, 230, 255), rgb(255, 255, 255) },    -- класс: полдень
			{ 14.5, 2.2, rgb(140, 165, 155), rgb(175, 240, 205), rgb(236, 255, 242) },  -- лаборатория: зелёный пар
			{ 16.6, 2.3, rgb(165, 145, 130), rgb(255, 200, 150), rgb(255, 240, 225) },  -- спортзал: тёплый вечер
			{ 21, 1.7, rgb(150, 120, 190), rgb(105, 50, 140), rgb(242, 226, 255) },     -- выпускной: ночь и огни
		},
	}
	local shownLook = nil
	local function updateLight()
		local looks = LOOKS[currentLocation()]
		local index = looks and looks[math.clamp(currentStage() // ZONE_LENGTH + 1, 1, #looks)] or LOBBY_LOOK
		if index == shownLook then return end
		local time = shownLook and 3 or 0
		shownLook = index
		local look = index
		tween(Lighting, { ClockTime = look[1], Brightness = look[2], OutdoorAmbient = look[3] }, time)
		local air, colors = Lighting:FindFirstChild("ChairObbyAir"), Lighting:FindFirstChild("ChairObbyColors")
		if air then
			tween(air, { Color = look[4] }, time)
		end
		if colors then
			tween(colors, { TintColor = look[5] }, time)
		end
	end
	updateLight()
	player:GetAttributeChangedSignal("Stage"):Connect(updateLight)
	player:GetAttributeChangedSignal("Location"):Connect(updateLight)
end

----------------------------------------------------------------
-- Значки миров над дверями и большие офисные вещи у трассы медленно крутятся
----------------------------------------------------------------
local spinners = {}
do
	local folders = { lobby }
	for _, w in ipairs(worlds) do
		table.insert(folders, w.decor)
	end
	for _, folder in ipairs(folders) do
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("Model") and d:GetAttribute("SpinSpeed") then
				table.insert(spinners, { model = d, pivot = d:GetPivot(), speed = math.rad(d:GetAttribute("SpinSpeed")) })
			end
		end
	end
end
RunService.RenderStepped:Connect(function()
	local t = Workspace:GetServerTimeNow()
	local eye = camera.CFrame.Position
	for _, sp in ipairs(spinners) do
		if (sp.pivot.Position - eye).Magnitude > 420 then continue end
		sp.model:PivotTo(sp.pivot * CFrame.Angles(0, t * sp.speed, 0))
	end
end)
