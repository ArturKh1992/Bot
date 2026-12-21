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
-- Стиль: всё круглое, толстая белая обводка, цветные переливы, плавная анимация
----------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ChairObbyUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- считаем от самого верха экрана
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local WHITE = Color3.new(1, 1, 1)
local INK = Color3.fromRGB(40, 25, 70) -- тёмная обводка букв
local FONT = Enum.Font.GothamBlack   -- жирный шрифт с русскими буквами
local DARK_GLASS = Color3.fromRGB(30, 30, 70)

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
	make("UICorner", { CornerRadius = radius and UDim.new(0, radius) or UDim.new(0.5, 0) }, parent)
end

-- обводка: border = true обводит рамку, иначе буквы
local function outline(parent, thickness, color, border)
	return make("UIStroke", {
		Thickness = thickness,
		Color = color or INK,
		ApplyStrokeMode = border and Enum.ApplyStrokeMode.Border or Enum.ApplyStrokeMode.Contextual,
	}, parent)
end

-- перелив сверху вниз
local function gradient(parent, top, bottom)
	return make("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90 }, parent)
end
local function setGradient(grad, colors)
	grad.Color = ColorSequence.new(colors[1], colors[2])
end

-- надпись круглым шрифтом с тёмной обводкой
local function label(parent, props, strokeThickness)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = FONT
	t.TextColor3 = WHITE
	t.TextSize = 20
	for k, v in pairs(props) do
		t[k] = v
	end
	if strokeThickness ~= 0 then
		outline(t, strokeThickness or 2.5)
	end
	t.Parent = parent
	return t
end

-- значок-эмодзи (без обводки, чтобы не портить картинку)
local function emoji(parent, props)
	return label(parent, props, 0)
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

-- Цвета кнопок: верх и низ перелива
local PALETTE = {
	blue = { Color3.fromRGB(100, 180, 255), Color3.fromRGB(40, 95, 230) },
	purple = { Color3.fromRGB(210, 140, 255), Color3.fromRGB(130, 60, 220) },
	green = { Color3.fromRGB(130, 240, 120), Color3.fromRGB(35, 165, 70) },
	orange = { Color3.fromRGB(255, 200, 90), Color3.fromRGB(240, 115, 35) },
	red = { Color3.fromRGB(255, 120, 120), Color3.fromRGB(205, 45, 65) },
	gold = { Color3.fromRGB(255, 230, 110), Color3.fromRGB(245, 145, 25) },
	grey = { Color3.fromRGB(190, 190, 205), Color3.fromRGB(110, 110, 130) },
}

----------------------------------------------------------------
-- Прогресс сверху: полоса с бегущим бликом, значок мира и клетчатый флажок
----------------------------------------------------------------
local topBar = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(420, 40),
	Position = UDim2.new(0.5, 10, 0, 12),
	BackgroundColor3 = DARK_GLASS,
	BackgroundTransparency = 0.25,
}, gui)
round(topBar)
outline(topBar, 3, WHITE, true)

local progressFill = make("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = WHITE,
	BorderSizePixel = 0,
	Visible = false,
}, topBar)
round(progressFill)
make("UISizeConstraint", { MinSize = Vector2.new(40, 0) }, progressFill)
local FILL = Color3.fromRGB(80, 225, 95)
local FILL_SHINE = Color3.fromRGB(215, 255, 205)
local fillGradient = make("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, FILL),
		ColorSequenceKeypoint.new(0.42, FILL),
		ColorSequenceKeypoint.new(0.5, FILL_SHINE),
		ColorSequenceKeypoint.new(0.58, FILL),
		ColorSequenceKeypoint.new(1, FILL),
	}),
	Offset = Vector2.new(-1, 0),
}, progressFill)
tween(fillGradient, { Offset = Vector2.new(1, 0) }, 2.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1)

local progressText = label(topBar, {
	Size = UDim2.fromScale(1, 1),
	TextSize = 22,
	Text = "",
	ZIndex = 2,
})

-- кружок с номером мира слева
local worldBadge = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(54, 54),
	Position = UDim2.new(0, 0, 0.5, 0),
	BackgroundColor3 = WHITE,
	ZIndex = 3,
}, topBar)
round(worldBadge)
gradient(worldBadge, PALETTE.orange[1], PALETTE.orange[2])
outline(worldBadge, 3, WHITE, true)
local worldBadgeScale = make("UIScale", {}, worldBadge)
label(worldBadge, { Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 7), TextSize = 12, Text = "МИР", ZIndex = 4 }, 1.5)
local worldNumber = label(worldBadge, { Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 19), TextSize = 28, Text = "1", ZIndex = 4 })

-- флажок финиша справа
local finishFlag = emoji(topBar, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(46, 46),
	Position = UDim2.new(1, 4, 0.5, -4),
	TextSize = 38,
	Rotation = 12,
	Text = "🏁",
	ZIndex = 3,
})
tween(finishFlag, { Rotation = -4 }, 0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

-- таймер в «таблетке» и рекорд под ним
local timerPill = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(220, 34),
	Position = UDim2.new(0.5, 10, 0, 60),
	BackgroundColor3 = DARK_GLASS,
	BackgroundTransparency = 0.3,
}, gui)
round(timerPill)
outline(timerPill, 2, WHITE, true)
local timerLabel = label(timerPill, { Size = UDim2.fromScale(1, 1), TextSize = 22, Text = "" })
local bestLabel = label(gui, {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(300, 20),
	Position = UDim2.new(0.5, 10, 0, 98),
	TextSize = 17,
	TextColor3 = Color3.fromRGB(255, 225, 100),
	Text = "",
}, 2)

----------------------------------------------------------------
-- Круглые кнопки слева: значок в цветном кружке и подпись снизу
----------------------------------------------------------------
local BUTTON_SIZE = 66
local function roundButton(icon, caption, colors, x, y)
	local holder = make("Frame", {
		Size = UDim2.fromOffset(84, 96),
		Position = UDim2.new(0, x, 0.5, y),
		BackgroundTransparency = 1,
	}, gui)
	local scale = make("UIScale", {}, holder)
	local button = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(BUTTON_SIZE, BUTTON_SIZE),
		Position = UDim2.new(0.5, 0, 0, 0),
		BackgroundColor3 = WHITE,
		AutoButtonColor = false,
		Text = "",
	}, holder)
	round(button)
	local grad = gradient(button, colors[1], colors[2])
	outline(button, 3, WHITE, true)
	-- блик сверху, как на стеклянной кнопке
	local gloss = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromScale(0.62, 0.32),
		Position = UDim2.fromScale(0.5, 0.08),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.72,
	}, button)
	round(gloss)
	local iconLabel = emoji(button, { Size = UDim2.fromScale(1, 1), TextSize = 34, Text = icon })
	local captionLabel = label(holder, {
		Size = UDim2.new(1, 24, 0, 24),
		Position = UDim2.new(0, -12, 0, BUTTON_SIZE + 2),
		TextSize = 15,
		Text = caption,
	})
	-- живые кнопки: растут под мышкой и проседают при нажатии
	button.MouseEnter:Connect(function()
		tween(scale, { Scale = 1.08 }, 0.15)
	end)
	button.MouseLeave:Connect(function()
		tween(scale, { Scale = 1 }, 0.15)
	end)
	button.MouseButton1Down:Connect(function()
		tween(scale, { Scale = 0.88 }, 0.08)
	end)
	button.MouseButton1Up:Connect(function()
		tween(scale, { Scale = 1 }, 0.3, Enum.EasingStyle.Back)
	end)
	return { holder = holder, button = button, icon = iconLabel, caption = captionLabel, gradient = grad }
end

local shopUI = roundButton("🛒", "Кресла", PALETTE.blue, 10, -120)
local musicUI = roundButton("🎵", "Музыка", PALETTE.purple, 94, -120)
local checkpointUI = roundButton("🚩", "Чекпоинт", PALETTE.green, 10, -16)
local lobbyUI = roundButton("🏠", "Лобби", PALETTE.orange, 94, -16)
local shopButton = shopUI.button
local musicButton = musicUI.button
local checkpointButton = checkpointUI.button
local lobbyButton = lobbyUI.button

-- красный кружок «!» на кнопке кресел, когда хватает монет на новое
local shopBadge = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(26, 26),
	Position = UDim2.new(0.5, BUTTON_SIZE / 2 - 6, 0, 6),
	BackgroundColor3 = WHITE,
	Visible = false,
	ZIndex = 3,
}, shopUI.holder)
round(shopBadge)
gradient(shopBadge, PALETTE.red[1], PALETTE.red[2])
outline(shopBadge, 2, WHITE, true)
label(shopBadge, { Size = UDim2.fromScale(1, 1), TextSize = 18, Text = "!", ZIndex = 4 }, 1.5)
tween(shopBadge, { Position = UDim2.new(0.5, BUTTON_SIZE / 2 - 6, 0, 1) }, 0.5, Enum.EasingStyle.Sine,
	Enum.EasingDirection.InOut, -1, true)

-- вид кнопки музыки: "on", "off" или "none" (треки не добавлены)
local function setMusicLook(state)
	musicUI.icon.Text = state == "on" and "🎵" or "🔇"
	musicUI.caption.Text = state == "none" and "Нет музыки" or (state == "on" and "Музыка" or "Без музыки")
	setGradient(musicUI.gradient, state == "on" and PALETTE.purple or PALETTE.grey)
end

----------------------------------------------------------------
-- Монеты и кубки внизу слева: крупные цифры с переливом
----------------------------------------------------------------
local function statRow(yFromBottom, valueTop, valueBottom, strokeColor)
	local row = make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.fromOffset(240, 50),
		Position = UDim2.new(0, 12, 1, yFromBottom),
		BackgroundTransparency = 1,
	}, gui)
	-- мягкая тёмная подложка, которая тает вправо
	local back = make("Frame", {
		Size = UDim2.new(1, -20, 0, 38),
		Position = UDim2.fromOffset(22, 6),
		BackgroundColor3 = DARK_GLASS,
	}, row)
	round(back)
	make("UIGradient", { Transparency = NumberSequence.new(0.35, 1) }, back)
	local scale = make("UIScale", {}, row)
	local value = label(row, {
		Size = UDim2.new(1, -62, 1, 0),
		Position = UDim2.fromOffset(60, 0),
		TextSize = 36,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "0",
	}, 3)
	value:FindFirstChildOfClass("UIStroke").Color = strokeColor
	gradient(value, valueTop, valueBottom)
	return row, value, scale
end

local cupRow, cupsValue, cupsScale = statRow(-66, Color3.fromRGB(255, 245, 170), Color3.fromRGB(255, 175, 40), Color3.fromRGB(110, 50, 0))
emoji(cupRow, { AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(50, 50), Position = UDim2.new(0, 0, 0.5, 0), TextSize = 40, Text = "🏆" })

local coinRow, coinsValue, coinsScale = statRow(-14, Color3.fromRGB(255, 250, 160), Color3.fromRGB(255, 200, 40), Color3.fromRGB(110, 60, 0))
-- монета: золотой кружок с ободком и светлой серединой
local coinIcon = make("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Size = UDim2.fromOffset(44, 44),
	Position = UDim2.new(0, 3, 0.5, 0),
	BackgroundColor3 = WHITE,
}, coinRow)
round(coinIcon)
gradient(coinIcon, Color3.fromRGB(255, 230, 100), Color3.fromRGB(235, 145, 20))
outline(coinIcon, 3, Color3.fromRGB(150, 80, 0), true)
local coinInner = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(24, 24),
	Position = UDim2.fromScale(0.5, 0.5),
	BackgroundColor3 = Color3.fromRGB(255, 225, 110),
}, coinIcon)
round(coinInner)
outline(coinInner, 2, Color3.fromRGB(210, 130, 0), true)
-- монета медленно «поворачивается»
tween(coinIcon, { Rotation = 12 }, 1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

-- «+10» вылетает над числом и тает
local function floater(row, textValue, color)
	local f = label(row, {
		Size = UDim2.fromOffset(120, 30),
		Position = UDim2.fromOffset(64, -6),
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color,
		Text = textValue,
	}, 2.5)
	local stroke = f:FindFirstChildOfClass("UIStroke")
	tween(f, { Position = UDim2.fromOffset(64, -46), TextTransparency = 1 }, 1.1)
	tween(stroke, { Transparency = 1 }, 1.1)
	task.delay(1.2, function()
		f:Destroy()
	end)
end

-- число плавно «докручивается» до нового значения
local function counter(valueLabel, scale, row, attribute, floatColor)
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
				pop(scale, 1.2)
				floater(row, "+" .. fmt(target - shown), floatColor)
			end
			tween(numberValue, { Value = target }, 0.7)
		end
		shown = target
	end
end
local updateCoins = counter(coinsValue, coinsScale, coinRow, "Coins", Color3.fromRGB(255, 240, 120))
local updateCups = counter(cupsValue, cupsScale, cupRow, "Wins", Color3.fromRGB(255, 200, 80))

----------------------------------------------------------------
-- Сообщения: выезжают слева над монетами, финиш — большой баннер с конфетти
----------------------------------------------------------------
local toast = make("Frame", {
	AnchorPoint = Vector2.new(0, 1),
	Size = UDim2.fromOffset(330, 46),
	Position = UDim2.new(0, -360, 1, -128),
	BackgroundColor3 = WHITE,
	Visible = false,
}, gui)
round(toast)
outline(toast, 2.5, WHITE, true)
local toastGradient = gradient(toast, PALETTE.green[1], PALETTE.green[2])
local toastText = label(toast, {
	Size = UDim2.new(1, -24, 1, 0),
	Position = UDim2.fromOffset(12, 0),
	TextSize = 17,
	TextWrapped = true,
	Text = "",
})

local banner = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(440, 92),
	Position = UDim2.fromScale(0.5, 0.33),
	BackgroundColor3 = WHITE,
	Visible = false,
	ZIndex = 20,
}, gui)
round(banner)
outline(banner, 4, WHITE, true)
gradient(banner, PALETTE.gold[1], PALETTE.gold[2])
local bannerScale = make("UIScale", { Scale = 0 }, banner)
local bannerText = label(banner, { Size = UDim2.fromScale(1, 1), TextSize = 34, TextWrapped = true, Text = "", ZIndex = 21 }, 3)

local CONFETTI = {
	Color3.fromRGB(255, 90, 150), Color3.fromRGB(90, 200, 255), Color3.fromRGB(255, 220, 70),
	Color3.fromRGB(120, 235, 120), Color3.fromRGB(190, 130, 255), Color3.fromRGB(255, 150, 60),
}
local function confettiBurst()
	for _ = 1, 45 do
		local x = math.random()
		local piece = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(math.random(8, 13), math.random(14, 22)),
			Position = UDim2.new(x, 0, 0, -30),
			Rotation = math.random(0, 360),
			BackgroundColor3 = CONFETTI[math.random(#CONFETTI)],
			BorderSizePixel = 0,
			ZIndex = 30,
		}, gui)
		round(piece, 3)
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

----------------------------------------------------------------
-- Красная вспышка при падении
----------------------------------------------------------------
local flashFrame = make("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(255, 40, 40),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 40,
}, gui)

----------------------------------------------------------------
-- Магазин кресел: окно с плашкой-заголовком и карточками
----------------------------------------------------------------
local shopFrame = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.53),
	Size = UDim2.fromScale(0.55, 0.75),
	BackgroundColor3 = WHITE,
	Visible = false,
	ZIndex = 10,
}, gui)
round(shopFrame, 28)
outline(shopFrame, 4, WHITE, true)
gradient(shopFrame, Color3.fromRGB(85, 120, 235), Color3.fromRGB(45, 45, 140))
make("UISizeConstraint", { MinSize = Vector2.new(340, 270), MaxSize = Vector2.new(540, 470) }, shopFrame)
local shopScale = make("UIScale", {}, shopFrame)

-- заголовок-плашка, наполовину выходит за верх окна
local shopTitle = make("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(260, 52),
	Position = UDim2.new(0.5, 0, 0, 0),
	BackgroundColor3 = WHITE,
	ZIndex = 11,
}, shopFrame)
round(shopTitle)
outline(shopTitle, 3.5, WHITE, true)
gradient(shopTitle, PALETTE.gold[1], PALETTE.gold[2])
label(shopTitle, { Size = UDim2.fromScale(1, 1), TextSize = 28, Text = "🛒 Кресла", ZIndex = 12 }, 3)

-- круглая красная кнопка закрытия на углу
local closeButton = make("TextButton", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(46, 46),
	Position = UDim2.new(1, -16, 0, 16),
	BackgroundColor3 = WHITE,
	AutoButtonColor = false,
	Text = "",
	ZIndex = 12,
}, shopFrame)
round(closeButton)
gradient(closeButton, PALETTE.red[1], PALETTE.red[2])
outline(closeButton, 3, WHITE, true)
label(closeButton, { Size = UDim2.fromScale(1, 1), TextSize = 26, Text = "X", ZIndex = 13 }, 2)

local list = make("ScrollingFrame", {
	Size = UDim2.new(1, -28, 1, -62),
	Position = UDim2.fromOffset(14, 42),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = WHITE,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ZIndex = 11,
}, shopFrame)
make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, list)
make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingRight = UDim.new(0, 10) }, list)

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

-- цвет кружка у карточки: от простого к дорогому
local TIER_COLORS = {
	{ Color3.fromRGB(160, 210, 255), Color3.fromRGB(70, 130, 230) },
	{ Color3.fromRGB(215, 160, 110), Color3.fromRGB(140, 80, 40) },
	{ Color3.fromRGB(255, 110, 120), Color3.fromRGB(180, 30, 50) },
	{ Color3.fromRGB(120, 240, 255), Color3.fromRGB(0, 160, 220) },
	PALETTE.gold,
}

local rowButtons = {}
for index, def in ipairs(chairDefs) do
	local card = make("Frame", {
		Size = UDim2.new(1, 0, 0, 82),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.86,
		LayoutOrder = def.Order,
		ZIndex = 11,
	}, list)
	round(card, 20)
	outline(card, 2, WHITE, true).Transparency = 0.4

	local tier = TIER_COLORS[index] or PALETTE.grey
	local badge = make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(60, 60),
		Position = UDim2.new(0, 10, 0.5, 0),
		BackgroundColor3 = WHITE,
		ZIndex = 12,
	}, card)
	round(badge)
	gradient(badge, tier[1], tier[2])
	outline(badge, 2.5, WHITE, true)
	emoji(badge, { Size = UDim2.fromScale(1, 1), TextSize = 32, Text = "💺", ZIndex = 13 })

	label(card, {
		Size = UDim2.new(1, -220, 0, 26),
		Position = UDim2.fromOffset(80, 6),
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = def.Name,
		ZIndex = 12,
	})
	label(card, {
		Size = UDim2.new(1, -220, 0, 18),
		Position = UDim2.fromOffset(80, 33),
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(255, 220, 80),
		Text = string.rep("★", index),
		ZIndex = 12,
	}, 1.5)
	label(card, {
		Size = UDim2.new(1, -220, 0, 20),
		Position = UDim2.fromOffset(80, 54),
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(215, 230, 255),
		Text = string.format("⚡ %d    ⬆ %d", def.Speed, def.Jump),
		ZIndex = 12,
	}, 1.5)

	local btn = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Size = UDim2.fromOffset(126, 50),
		Position = UDim2.new(1, -12, 0.5, 0),
		BackgroundColor3 = WHITE,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 12,
	}, card)
	round(btn)
	local btnGradient = gradient(btn, PALETTE.green[1], PALETTE.green[2])
	outline(btn, 2.5, WHITE, true)
	local btnText = label(btn, { Size = UDim2.fromScale(1, 1), TextSize = 19, Text = "", ZIndex = 13 }, 2)
	local btnScale = make("UIScale", {}, btn)
	btn.MouseButton1Down:Connect(function()
		tween(btnScale, { Scale = 0.9 }, 0.08)
	end)
	btn.MouseButton1Up:Connect(function()
		tween(btnScale, { Scale = 1 }, 0.3, Enum.EasingStyle.Back)
	end)
	btn.MouseLeave:Connect(function()
		tween(btnScale, { Scale = 1 }, 0.15)
	end)
	btn.Activated:Connect(function()
		if ownedSet()[def.Id] then
			chairRemote:FireServer("equip", def.Id)
		else
			chairRemote:FireServer("buy", def.Id)
		end
	end)
	rowButtons[def.Id] = { text = btnText, gradient = btnGradient }
end

local function updateShop()
	local owned = ownedSet()
	local equipped = player:GetAttribute("EquippedChair")
	local coins = player:GetAttribute("Coins") or 0
	local canBuySomething = false
	for _, def in ipairs(chairDefs) do
		local b = rowButtons[def.Id]
		if def.Id == equipped then
			b.text.Text = "✓ Выбрано"
			setGradient(b.gradient, PALETTE.gold)
		elseif owned[def.Id] then
			b.text.Text = "Выбрать"
			setGradient(b.gradient, PALETTE.blue)
		else
			b.text.Text = "💰 " .. fmt(def.Price)
			local affordable = coins >= def.Price
			setGradient(b.gradient, affordable and PALETTE.green or PALETTE.grey)
			canBuySomething = canBuySomething or affordable
		end
	end
	shopBadge.Visible = canBuySomething
end
player.AttributeChanged:Connect(updateShop)
updateShop()

-- окно открывается «пружинкой» и закрывается, сжимаясь
local shopToken = 0
local function openShop()
	shopToken += 1
	shopFrame.Visible = true
	shopScale.Scale = 0.6
	tween(shopScale, { Scale = 1 }, 0.35, Enum.EasingStyle.Back)
end
local function closeShop()
	if not shopFrame.Visible then return end
	shopToken += 1
	local my = shopToken
	tween(shopScale, { Scale = 0.6 }, 0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.15, function()
		if my == shopToken then
			shopFrame.Visible = false
		end
	end)
end

shopButton.Activated:Connect(function()
	if shopFrame.Visible then
		closeShop()
	else
		openShop()
	end
end)
openShopRemote.OnClientEvent:Connect(openShop)
closeButton.Activated:Connect(closeShop)
lobbyButton.Activated:Connect(function()
	goLobbyRemote:FireServer()
end)

-- кнопка кресел покачивается, когда хватает монет на новое кресло
task.spawn(function()
	while true do
		task.wait(3)
		if shopBadge.Visible and not shopFrame.Visible then
			for _, r in ipairs({ -14, 12, -8, 6, 0 }) do
				tween(shopButton, { Rotation = r }, 0.09)
				task.wait(0.09)
			end
		end
	end
end)

----------------------------------------------------------------
-- Сообщения от сервера
----------------------------------------------------------------
local TOAST_COLORS = { good = PALETTE.green, bad = PALETTE.red, finish = PALETTE.gold }
local noteToken = 0
notifyRemote.OnClientEvent:Connect(function(textValue, kind)
	noteToken += 1
	local my = noteToken
	if kind == "finish" then
		-- большой баннер посередине: выпрыгивает, покачивается, сверху сыплется конфетти
		bannerText.Text = textValue
		banner.Visible = true
		banner.Rotation = -8
		bannerScale.Scale = 0
		tween(bannerScale, { Scale = 1 }, 0.5, Enum.EasingStyle.Back)
		tween(banner, { Rotation = 3 }, 0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 3, true)
		confettiBurst()
		task.delay(3.6, function()
			if my ~= noteToken then return end
			tween(bannerScale, { Scale = 0 }, 0.25, Enum.EasingStyle.Back, Enum.EasingDirection.In)
			task.delay(0.25, function()
				if my == noteToken then
					banner.Visible = false
				end
			end)
		end)
		return
	end
	-- обычное сообщение выезжает слева над монетами, не закрывая дорогу
	setGradient(toastGradient, TOAST_COLORS[kind] or PALETTE.green)
	toastText.Text = textValue
	toast.Visible = true
	toast.Position = UDim2.new(0, -360, 1, -128)
	tween(toast, { Position = UDim2.new(0, 12, 1, -128) }, 0.35, Enum.EasingStyle.Back)
	task.delay(1.9, function()
		if my ~= noteToken then return end
		tween(toast, { Position = UDim2.new(0, -360, 1, -128) }, 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.25, function()
			if my == noteToken then
				toast.Visible = false
			end
		end)
	end)
end)

----------------------------------------------------------------
-- Обновление надписей каждый кадр
----------------------------------------------------------------
local shownStage = nil
RunService.Heartbeat:Connect(function()
	local stage = currentStage()
	local inLobby = currentLocation() == 0
	local pct = TOTAL > 0 and math.clamp(stage / TOTAL, 0, 1) or 0
	if stage ~= shownStage then
		-- полоса плавно доезжает до нового значения, значок мира подпрыгивает
		progressFill.Visible = pct > 0
		tween(progressFill, { Size = UDim2.fromScale(pct, 1) }, shownStage and 0.6 or 0)
		if shownStage and stage > shownStage then
			pop(worldBadgeScale)
		end
		shownStage = stage
	end
	worldNumber.Text = "1"
	progressText.Text = string.format("Этап %d / %d  ·  %d%%", stage, TOTAL, math.floor(pct * 100))
	checkpointUI.holder.Visible = not inLobby
	lobbyUI.holder.Visible = not inLobby

	local started = player:GetAttribute("RunStart")
	if inLobby then
		timerLabel.Text = "🚪 Выбери мир"
	elseif started then
		timerLabel.Text = "⏱ " .. formatTime(Workspace:GetServerTimeNow() - started)
	elseif stage == 0 then
		timerLabel.Text = "⏱ 0:00.00"
	else
		timerLabel.Text = "⏱ --:--"
	end

	local best = player:GetAttribute("BestTime") or 0
	bestLabel.Text = best > 0 and ("🏆 Рекорд " .. formatTime(best)) or "Рекорд: пока нет"

	updateCoins()
	updateCups()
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
	setMusicLook(#musicIds == 0 and "none" or (musicOn and "on" or "off"))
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
