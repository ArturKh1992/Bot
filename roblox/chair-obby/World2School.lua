-- World2School: ModuleScript в ServerScriptService, рядом с ChairObbyServer
-- МИР 2 «ШКОЛА»: зоны, этапы, новые ловушки, украшения и вид кресел.
-- Сам этот файл ничего не запускает: его читает ChairObbyServer. Цены и умения кресел — там, в таблице CHAIRS.
-- Надписи написаны по-английски, русский перевод лежит в таблице RU в начале ChairObbyClient.

local School = {}

local rgb = Color3.fromRGB
local V = Vector3.new
local WHITE = Color3.new(1, 1, 1)
local PLASTIC, NEON, METAL = Enum.Material.SmoothPlastic, Enum.Material.Neon, Enum.Material.Metal
local WOOD, FABRIC, FOIL, GLASS = Enum.Material.Wood, Enum.Material.Fabric, Enum.Material.Foil, Enum.Material.Glass
local CYLINDER, BALL = Enum.PartType.Cylinder, Enum.PartType.Ball

----------------------------------------------------------------
-- РИСУНКИ ПОЛА. tile(x, z, длина, ширина, цвет, материал) кладёт плитку; len и width — размеры пола
----------------------------------------------------------------
local function courtPattern(tile, len, width) -- разметка спортзала
	for k = -2, 2 do
		tile(len / 2, k * width / 5.4, len, 0.3, rgb(190, 120, 60))
	end
	for _, z in ipairs({ -width / 2 + 5, width / 2 - 5 }) do
		tile(len / 2, z, len, 0.9, WHITE)
	end
	tile(len / 2, 0, 0.9, width - 10, WHITE)
	if len > 30 then
		for _, x in ipairs({ 9, len - 9 }) do
			tile(x, 0, 0.7, 16, WHITE)
		end
	end
end
local DISCO = { rgb(255, 70, 150), rgb(60, 200, 255), rgb(255, 215, 60), rgb(110, 240, 120) }
local function dancePattern(tile, len, width) -- танцпол
	local rows, cols = math.max(1, math.floor(len / 11 + 0.5)), 4
	for row = 1, rows do
		for c = 1, cols do
			if (row + c) % 2 == 0 then
				tile((row - 0.5) * len / rows, (c - 0.5) * width / cols - width / 2, len / rows - 2.4, width / cols - 2.4,
					DISCO[(row * 3 + c) % #DISCO + 1]:Lerp(rgb(60, 40, 110), 0.35), NEON)
			end
		end
	end
end

----------------------------------------------------------------
-- ЗОНЫ. Chair — кресло, без которого ворота закрыты. Reward — монеты за чекпоинт, Bonus — за пройденную зону,
-- Coin — за монетку; всё умножается на кресло и ещё на CoinRate мира (таблица WORLDS в ChairObbyServer).
-- Баланс: на первое кресло хватает одного прохода, дальше зону надо пройти 2-3, 3-4 и 4-5 раз.
----------------------------------------------------------------
School.Zones = {
	{ Name = "HALLWAY", Chair = "gold", Reward = 350, Bonus = 1400, Coin = 40, Pattern = "checker", Color = rgb(255, 190, 40), Themes = {
		{ floor = rgb(255, 226, 150), trim = rgb(45, 120, 220) },   -- жёлтый линолеум, синие стены
		{ floor = rgb(160, 215, 255), trim = rgb(230, 80, 70) },    -- голубой и красный
	} },
	{ Name = "CLASSROOM", Chair = "desk", Reward = 700, Bonus = 2800, Coin = 80, Pattern = "planks", Color = rgb(40, 150, 95), Themes = {
		{ floor = rgb(235, 190, 135), trim = rgb(35, 120, 80) },    -- паркет и школьная доска
		{ floor = rgb(150, 215, 165), trim = rgb(170, 100, 50) },   -- зелёный и дерево
	} },
	{ Name = "SCIENCE LAB", Chair = "plane", Reward = 1300, Bonus = 5200, Coin = 150, Pattern = "grid", Color = rgb(90, 220, 90), Themes = {
		{ floor = rgb(225, 245, 240), trim = rgb(40, 200, 140) },   -- белый кафель
		{ floor = rgb(215, 215, 250), trim = rgb(140, 90, 240) },   -- сиреневый
	} },
	{ Name = "GYM", Chair = "hoop", Reward = 2300, Bonus = 9200, Coin = 270, Pattern = courtPattern, Color = rgb(255, 110, 40), Themes = {
		{ floor = rgb(238, 172, 105), trim = rgb(220, 60, 50) },    -- паркет зала
		{ floor = rgb(110, 175, 240), trim = rgb(255, 150, 40) },   -- синее покрытие
	} },
	{ Name = "PROM NIGHT", Chair = "chem", Reward = 4000, Bonus = 0, Coin = 450, Pattern = dancePattern, Color = rgb(200, 70, 230), Themes = {
		{ floor = rgb(62, 44, 120), trim = rgb(255, 90, 190) },     -- танцпол
		{ floor = rgb(40, 52, 118), trim = rgb(80, 220, 255) },
	} },
}

----------------------------------------------------------------
-- КРЕСЛА: как они выглядят. k — набор деталей из ChairObbyServer (ножки, валики, трубки, шары)
----------------------------------------------------------------
function School.Styles(styles)
	-- Школьная парта: деревянное сиденье, крышка с тетрадкой и рюкзак за спинкой
	function styles.desk(k)
		local wood, dark, steel, red = rgb(240, 190, 120), rgb(200, 140, 75), rgb(70, 140, 230), rgb(235, 65, 65)
		k.wheels(steel, PLASTIC, rgb(255, 205, 60), PLASTIC, rgb(255, 205, 60))
		k.egg(V(2.9, 0.62, 2.8), CFrame.new(0, k.top - 0.3, k.fz), wood)
		k.egg(V(2.5, 0.3, 2.4), CFrame.new(0, k.top - 0.02, k.fz), dark)
		local f = k.backFrame(7, 1.0)
		for _, s in ipairs({ -1, 1 }) do
			k.chain({ V(s * 1.15, k.top - 0.4, 0.4), V(s * 1.2, k.top - 0.1, 1.15), f * V(s * 1.2, 1.4, 0.12), f * V(s * 1.05, 3.0, 0.12) }, 0.14, steel)
			-- стойка крышки парты
			k.chain({ V(s * 1.3, k.top - 0.4, 0.3), V(s * 1.75, k.top + 0.2, -0.4), V(s * 1.7, k.top + 1.1, -1.3) }, 0.13, steel)
		end
		for i, y in ipairs({ 1.0, 1.75, 2.5 }) do
			k.roll(f, 2.7 - i * 0.1, y, -0.02, 0.3, i % 2 == 0 and dark or wood)
		end
		-- крышка парты перед игроком, на ней тетрадь и карандаш
		k.piece("DeskTop", V(3.9, 0.22, 1.7), CFrame.new(0, k.top + 1.25, -1.9) * CFrame.Angles(math.rad(-6), 0, 0), wood)
		k.chain({ V(-1.95, k.top + 1.22, -1.05), V(1.95, k.top + 1.22, -1.05) }, 0.16, dark)
		k.piece("Notebook", V(1.2, 0.1, 0.9), CFrame.new(-0.6, k.top + 1.42, -1.95) * CFrame.Angles(math.rad(-6), math.rad(14), 0), rgb(90, 200, 120))
		k.tube(V(0.6, k.top + 1.46, -2.3), V(1.3, k.top + 1.42, -1.6), 0.09, rgb(255, 205, 50))
		-- рюкзак
		k.egg(V(2.2, 2.5, 1.2), f * CFrame.new(0, 1.65, 0.85), red)
		k.egg(V(1.6, 1.1, 0.7), f * CFrame.new(0, 1.15, 1.35), rgb(255, 215, 70))
		k.chain({ f * V(-0.45, 2.85, 0.85), f * V(0, 3.2, 0.85), f * V(0.45, 2.85, 0.85) }, 0.1, red)
		k.star(f * CFrame.new(0, 2.15, 1.4), 0.34, rgb(255, 240, 120), WHITE)
		k.trail({ rgb(255, 215, 70) }, 1.4, 0.4)
	end

	-- Бумажный самолётик: белые сложенные крылья, сиденье внутри
	function styles.plane(k)
		local paper, shade, line, sky = rgb(252, 252, 255), rgb(214, 226, 245), rgb(90, 160, 255), rgb(70, 180, 255)
		k.hover(paper, sky, rgb(180, 235, 255))
		k.egg(V(2.6, 0.7, 2.7), CFrame.new(0, k.top - 0.28, k.fz), sky)
		local f = k.backFrame(9, 1.0)
		k.egg(V(2.3, 3.2, 0.7), f * CFrame.new(0, 1.6, 0), sky)
		k.egg(V(1.7, 2.4, 0.5), f * CFrame.new(0, 1.65, -0.2), rgb(150, 215, 255))
		for _, s in ipairs({ -1, 1 }) do
			-- крыло: три сложенных листа, каждый следующий выше и короче
			for i = 0, 2 do
				local tilt = CFrame.Angles(math.rad(-3), math.rad(s * (18 + i * 7)), math.rad(s * (10 + i * 13)))
				k.piece("Wing", V(3.3 - i * 0.7, 0.1, 5.2 - i * 0.7), CFrame.new(s * (1.95 - i * 0.12), k.top - 0.25 + i * 0.34, 0.75) * tilt, i == 1 and shade or paper)
			end
			k.chain({ V(s * 0.2, k.top - 0.1, -3.5), V(s * 1.5, k.top + 0.05, -0.6), V(s * 3.4, k.top + 0.3, 2.9) }, 0.07, line, NEON)
			k.tube(V(s * 1.5, k.top + 0.55, 0.5), V(s * 1.45, k.top + 0.55, -0.7), 0.16, sky)
		end
		-- нос и киль
		k.tube(V(0, k.top - 0.35, -1.2), V(0, k.top - 0.1, -3.7), 0.2, paper)
		k.ball(V(0, k.top - 0.1, -3.7), 0.42, rgb(255, 90, 90))
		k.piece("Keel", V(0.12, 1.1, 4.6), CFrame.new(0, k.top - 0.85, 0.3) * CFrame.Angles(math.rad(6), 0, 0), shade)
		k.piece("Tail", V(0.12, 1.7, 1.5), f * CFrame.new(0, 2.7, 0.9), paper)
		k.star(f * CFrame.new(0, 1.7, 0.5), 0.5, rgb(255, 225, 90), WHITE)
		k.trail({ WHITE, sky }, 1.6, 0.6)
		k.light(sky, 9)
	end

	-- Баскетбольное кресло: кресло-мяч, щит с кольцом и пружина внизу
	function styles.hoop(k)
		local ball, line, white, red = rgb(245, 125, 35), rgb(60, 32, 20), rgb(250, 250, 255), rgb(235, 50, 50)
		k.wheels(rgb(60, 65, 85), PLASTIC, ball, PLASTIC, ball)
		-- пружина под сиденьем: на ней и прыгаем
		local coil = {}
		for i = 0, 12 do
			local a = i * math.rad(75)
			coil[i + 1] = V(math.cos(a) * 0.62, 0.7 + (k.top - 1.3) * i / 12, math.sin(a) * 0.62)
		end
		k.chain(coil, 0.09, rgb(120, 255, 170), NEON)
		k.egg(V(3.3, 1.5, 3.3), CFrame.new(0, k.top - 0.62, k.fz), ball)
		k.egg(V(2.6, 0.5, 2.6), CFrame.new(0, k.top - 0.1, k.fz), line)
		local f = k.backFrame(8, 1.05)
		-- спинка-мяч со швами
		k.egg(V(3.3, 3.3, 1.4), f * CFrame.new(0, 1.6, 0.1), ball)
		k.chain({ f * V(0, 0.05, 0.62), f * V(0, 1.6, 0.86), f * V(0, 3.15, 0.62) }, 0.08, line)
		k.chain({ f * V(-1.5, 1.6, 0.4), f * V(0, 1.6, 0.86), f * V(1.5, 1.6, 0.4) }, 0.08, line)
		for _, s in ipairs({ -1, 1 }) do
			k.chain({ f * V(s * 1.05, 0.5, 0.55), f * V(s * 0.62, 1.6, 0.8), f * V(s * 1.05, 2.7, 0.55) }, 0.08, line)
			k.chain({ V(s * 1.6, k.top + 0.6, 0.6), V(s * 1.62, k.top + 0.62, -0.7) }, 0.2, white)
			k.chain({ f * V(s * 0.8, 3.0, 0.3), f * V(s * 0.8, 4.0, 0.3) }, 0.12, rgb(60, 65, 85))
		end
		-- щит и кольцо с сеткой
		k.piece("Backboard", V(2.8, 1.8, 0.16), f * CFrame.new(0, 4.6, 0.35), white)
		k.chain({ f * V(-0.5, 4.2, 0.46), f * V(-0.5, 4.9, 0.46), f * V(0.5, 4.9, 0.46), f * V(0.5, 4.2, 0.46) }, 0.06, red, NEON, true)
		local ring, net = {}, {}
		for i = 0, 9 do
			local a = math.rad(i * 36)
			ring[i + 1] = f * V(math.cos(a) * 0.72, 4.15, 1.2 + math.sin(a) * 0.72)
			net[i + 1] = f * V(math.cos(a) * 0.4, 3.35, 1.2 + math.sin(a) * 0.4)
			if i % 2 == 0 then
				k.tube(ring[i + 1], net[i + 1], 0.035, white)
			end
		end
		k.chain(ring, 0.09, red, NEON, true)
		local orb = k.piece("Orbit", V(0.9, 0.9, 0.9), CFrame.new(2.6, k.top + 1.2, 0), ball, PLASTIC, BALL, 0, true)
		orb:SetAttribute("OrbitAngle", 0)
		orb:SetAttribute("OrbitRadius", 2.6)
		k.trail({ ball, rgb(255, 220, 90) }, 1.0, 0.5)
		k.light(ball, 10)
	end

	-- Кресло химика: колба вместо спинки, пробирки по бокам, светящиеся пузыри
	function styles.chem(k)
		local glass, acid, pink, steel, white = rgb(200, 245, 255), rgb(90, 255, 120), rgb(255, 90, 210), rgb(95, 105, 130), rgb(245, 250, 255)
		k.hover(white, acid, rgb(200, 255, 170))
		k.egg(V(3.1, 1.3, 3.2), CFrame.new(0, k.top - 0.55, 0.1 + k.fz), white, PLASTIC, 0.05)
		k.egg(V(2.5, 0.62, 2.7), CFrame.new(0, k.top - 0.18, k.fz), rgb(60, 190, 130))
		local f = k.backFrame(8, 1.05)
		k.egg(V(2.3, 2.6, 0.6), f * CFrame.new(0, 1.35, -0.15), rgb(60, 190, 130))
		-- большая колба за спиной: кислота внутри видна сзади
		k.egg(V(3.0, 2.9, 1.9), f * CFrame.new(0, 1.35, 0.75), acid, NEON)
		local flask = k.egg(V(3.5, 3.4, 2.3), f * CFrame.new(0, 1.5, 0.75), glass, PLASTIC)
		flask.Transparency = 0.55
		k.tube(f * V(0, 2.9, 0.75), f * V(0, 4.3, 0.75), 0.55, glass).Transparency = 0.4
		k.disc(f * V(0, 4.35, 0.75), 1.5, 0.22, white)
		for i, b in ipairs({ { -0.5, 1.7, 0.5 }, { 0.55, 1.2, 0.42 }, { 0.1, 2.4, 0.36 }, { 0.25, 4.9, 0.6 }, { -0.35, 5.5, 0.45 } }) do
			k.ball(f * V(b[1], b[2], i > 3 and 0.75 or 1.85), b[3], i % 2 == 0 and pink or rgb(215, 255, 190), NEON)
		end
		for _, s in ipairs({ -1, 1 }) do
			-- пробирки в держателе — вместо подлокотников
			k.chain({ V(s * 1.7, k.top + 0.45, 0.9), V(s * 1.7, k.top + 0.45, -1.0) }, 0.16, steel)
			for j, z in ipairs({ -0.7, 0, 0.7 }) do
				local color = ({ pink, rgb(90, 200, 255), rgb(255, 220, 80) })[j]
				k.tube(V(s * 1.75, k.top - 0.1, z), V(s * 1.75, k.top + 0.75, z), 0.2, color, NEON)
				k.ball(V(s * 1.75, k.top - 0.1, z), 0.4, color, NEON)
				k.tube(V(s * 1.75, k.top + 0.75, z), V(s * 1.75, k.top + 1.1, z), 0.21, white)
			end
			k.chain({ f * V(s * 1.6, 0.2, 0.4), f * V(s * 1.95, 1.4, 0.4), f * V(s * 1.5, 2.9, 0.4) }, 0.13, steel)
		end
		for i = 0, 2 do
			local a = math.rad(i * 120)
			local orb = k.piece("Orbit", V(0.55, 0.55, 0.55), CFrame.new(math.cos(a) * 2.7, k.top + 1.3, math.sin(a) * 2.7),
				({ acid, pink, rgb(90, 200, 255) })[i + 1], NEON, BALL, 0, true)
			orb:SetAttribute("OrbitAngle", i * 120)
			orb:SetAttribute("OrbitRadius", 2.7)
		end
		k.trail({ acid, pink }, 1.1, 0.7)
		k.light(acid, 12)
	end

	-- Трон директора: книжные колонны, пурпурный бархат, выпускная шапочка сверху и золотые часы
	function styles.throne(k)
		local gold, bright, purple, deep = rgb(255, 196, 45), rgb(255, 232, 130), rgb(110, 50, 190), rgb(75, 30, 145)
		k.wheels(gold, FOIL, gold, FOIL, bright)
		k.softSeat(2.9, 0.36, purple, FABRIC)
		k.chain({ V(-1.55, k.top - 0.5, -1.3), V(0, k.top - 0.66, -1.5), V(1.55, k.top - 0.5, -1.3), V(1.6, k.top - 0.5, 1.2), V(-1.6, k.top - 0.5, 1.2) }, 0.22, gold, FOIL, true)
		local f = k.backFrame(6, 1.0)
		for i = 1, 8 do
			k.roll(f, ({ 2.5, 2.5, 2.5, 2.5, 2.5, 2.4, 2.1, 1.6 })[i], 0.35 + (i - 1) * 0.5, 0, 0.35, i % 2 == 0 and deep or purple, FABRIC)
		end
		k.chain({ f * V(-1.45, 0, 0), f * V(-1.5, 3.2, 0), f * V(-1.0, 4.1, 0), f * V(0, 4.5, 0), f * V(1.0, 4.1, 0), f * V(1.5, 3.2, 0), f * V(1.45, 0, 0) }, 0.2, gold, FOIL)
		local covers = { rgb(230, 60, 60), rgb(60, 140, 240), rgb(255, 190, 50), rgb(70, 190, 110), rgb(240, 110, 190) }
		for _, s in ipairs({ -1, 1 }) do
			-- колонна из книг
			for i = 1, 5 do
				k.piece("Book", V(1.15, 0.52, 1.5), f * CFrame.new(s * 2.05, 0.1 + i * 0.56, 0.1) * CFrame.Angles(0, math.rad((i * 37) % 24 - 12), 0), covers[(i + (s == 1 and 2 or 0)) % 5 + 1])
				k.piece("Pages", V(1.0, 0.34, 1.54), f * CFrame.new(s * 2.05, 0.1 + i * 0.56, 0.1) * CFrame.Angles(0, math.rad((i * 37) % 24 - 12), 0), WHITE)
			end
			k.ball(f * V(s * 2.05, 3.55, 0.1), 0.8, bright, NEON)
			k.chain({ V(s * 1.75, k.top - 0.4, 0.8), V(s * 1.8, k.top + 0.85, 0.7), V(s * 1.8, k.top + 0.95, -0.9), V(s * 1.8, k.top + 0.4, -1.3) }, 0.18, gold, FOIL)
			k.ball(V(s * 1.8, k.top + 0.95, -0.95), 0.5, rgb(120, 220, 255), NEON)
		end
		-- выпускная шапочка с кисточкой
		local c = f * CFrame.new(0, 5.0, 0)
		k.egg(V(1.8, 0.9, 1.6), c * CFrame.new(0, -0.1, 0), deep)
		k.piece("CapTop", V(2.6, 0.16, 2.6), c * CFrame.new(0, 0.38, 0) * CFrame.Angles(0, math.rad(45), 0), purple)
		k.ball(c * V(0, 0.52, 0), 0.32, gold, FOIL)
		k.chain({ c * V(0, 0.5, 0), c * V(1.0, 0.46, 0.7), c * V(1.35, -0.4, 0.95) }, 0.07, bright, NEON)
		k.ball(c * V(1.35, -0.6, 0.95), 0.34, bright, NEON)
		-- часы на спине
		local clock = f * CFrame.new(0, 2.5, 0.5)
		k.egg(V(2.1, 2.1, 0.4), clock, gold, FOIL)
		k.egg(V(1.7, 1.7, 0.5), clock * CFrame.new(0, 0, 0.03), WHITE)
		k.tube(clock * V(0, 0, 0.32), clock * V(0, 0.6, 0.32), 0.07, rgb(40, 40, 60))
		k.tube(clock * V(0, 0, 0.32), clock * V(0.42, -0.1, 0.32), 0.07, rgb(230, 50, 60))
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = bright
		sparkles.Parent = k.model:FindFirstChildWhichIsA("BasePart")
		k.trail({ purple, gold, purple }, 0.9, 0.8)
		k.light(rgb(190, 130, 255), 14)
	end

	-- «Автобус-ракета» за Robux: жёлтый школьный автобус с двигателями, крыльями и мигалками
	function styles.bus(k)
		local yellow, dark, glass, red, star = rgb(255, 200, 30), rgb(40, 40, 55), rgb(120, 225, 255), rgb(255, 60, 70), rgb(255, 245, 160)
		k.hover(yellow, rgb(255, 120, 40), rgb(255, 230, 90))
		-- кузов: нос, борта и решётка с улыбкой
		k.egg(V(3.5, 1.7, 4.2), CFrame.new(0, k.top - 0.55, -0.2), yellow, PLASTIC, 0.05)
		k.egg(V(2.7, 0.6, 2.8), CFrame.new(0, k.top - 0.12, k.fz), dark)
		k.egg(V(2.9, 1.5, 1.5), CFrame.new(0, k.top - 0.35, -2.1), yellow, PLASTIC, 0.05)
		k.chain({ V(-0.75, k.top - 0.3, -2.75), V(-0.4, k.top - 0.62, -2.85), V(0.4, k.top - 0.62, -2.85), V(0.75, k.top - 0.3, -2.75) }, 0.1, dark)
		k.chain({ V(-1.75, k.top - 0.85, -1.6), V(-1.85, k.top - 0.85, 1.6), V(1.85, k.top - 0.85, 1.6), V(1.75, k.top - 0.85, -1.6) }, 0.13, dark)
		local f = k.backFrame(7, 1.15)
		-- спинка — задняя стенка автобуса с окнами
		k.egg(V(3.3, 4.6, 1.2), f * CFrame.new(0, 1.9, 0.15), yellow, PLASTIC, 0.05)
		k.egg(V(2.4, 3.2, 0.7), f * CFrame.new(0, 1.7, -0.3), dark)
		k.egg(V(1.5, 0.7, 0.5), f * CFrame.new(0, 3.1, -0.5), red)
		for _, s in ipairs({ -1, 1 }) do
			k.ball(V(s * 0.95, k.top - 0.05, -2.65), 0.62, star, NEON)
			k.piece("Window", V(1.0, 1.0, 0.2), f * CFrame.new(s * 0.68, 2.75, 0.68), glass, NEON)
			k.chain({ f * V(s * 1.55, 0.6, 0.35), f * V(s * 1.7, 2.0, 0.35), f * V(s * 1.45, 3.7, 0.35) }, 0.1, dark)
			-- мигалки
			k.ball(f * V(s * 1.05, 4.25, 0.15), 0.7, red, NEON)
			-- знак «стоп» сбоку
			k.tube(f * V(s * 1.6, 1.5, 0.2), f * V(s * 2.3, 1.7, 0.2), 0.08, dark)
			-- двигатели и крылья
			k.engine(V(s * 1.95, k.top + 0.05, 1.15), 0.52, red, star)
			for i = 0, 2 do
				local root = V(s * 2.3, k.top + 0.1 + i * 0.1, 0.9 + i * 0.25)
				local tip = V(s * (4.4 - i * 0.65), k.top + 0.7 + i * 0.75, 2.6 + i * 0.35)
				k.tube(root, tip, 0.2 - i * 0.035, ({ red, rgb(255, 140, 40), star })[i + 1], NEON)
				k.ball(tip, 0.42 - i * 0.06, ({ red, rgb(255, 140, 40), star })[i + 1], NEON)
			end
			k.chain({ V(s * 1.7, k.top + 0.75, 0.4), V(s * 1.7, k.top + 0.75, -0.9) }, 0.2, dark)
		end
		k.engine(f * V(0, 1.1, 1.0), 0.62, dark, rgb(255, 120, 40))
		k.star(f * CFrame.new(0, 4.75, 0.1), 0.62, star, WHITE)
		for i = 0, 4 do
			local a = math.rad(i * 72)
			local orb = k.piece("Orbit", V(0.42, 0.42, 0.42), CFrame.new(math.cos(a) * 3.0, k.top + 1.1, math.sin(a) * 3.0),
				({ star, red, glass, rgb(120, 255, 140), rgb(255, 120, 220) })[i + 1], NEON, BALL, 0, true)
			orb:SetAttribute("OrbitAngle", i * 72)
			orb:SetAttribute("OrbitRadius", 3.0)
		end
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = star
		sparkles.Parent = k.model:FindFirstChildWhichIsA("BasePart")
		k.trail({ red, rgb(255, 140, 40), star, rgb(255, 140, 40), red }, 0.8, 1.2)
		k.light(rgb(255, 190, 60), 16)
	end
end

----------------------------------------------------------------
-- ТРАССА. kit — инструменты ChairObbyServer: slab, hazard, newPart, старые ловушки и остальное.
-- Этап строится вдоль оси X от «курсора» (kit.at / kit.move), сервер потом сам ставит его на место.
-- Как двигается каждый вид (Kind), написано в ChairObbyClient, в разделе ТРАССА.
----------------------------------------------------------------
function School.Build(kit)
	local W, COLORS, VERTICAL, make = kit.W, kit.COLORS, kit.VERTICAL, kit.make
	local newPart, hazard, sign, slab, rgbPart = kit.newPart, kit.hazard, kit.sign, kit.slab, kit.rgbPart
	local movers, decor = kit.folders()
	local at, move = kit.at, kit.move
	local LEFT, RIGHT = kit.LEFT, kit.RIGHT
	-- в Школе всё своего цвета: парты светлее, лужи — краска
	COLORS.desk = rgb(225, 165, 95)
	COLORS.coffee = rgb(70, 110, 235)

	local function kind(part, name, attributes)
		part:SetAttribute("Kind", name)
		for k, v in pairs(attributes or {}) do
			part:SetAttribute(k, v)
		end
		return part
	end
	-- украшение без столкновений
	local function deco(name, size, cf, color, material, shape, parent)
		return newPart({ Name = name, Size = size, CFrame = cf, Color = color, Material = material or PLASTIC, Shape = shape, CanCollide = false }, parent or decor)
	end
	-- невидимая стена: чтобы препятствие нельзя было облететь
	local function invisible(name, size, cf, parent)
		return newPart({ Name = name, Size = size, CFrame = cf, Transparency = 1, CanQuery = false }, parent)
	end
	local add: any = {}

	-- ПРИМЕРЫ: на стене пример, на дверях ответы. Открывается только дверь с правильным ответом
	function add.quiz(rows, op)
		local startX, cy = at()
		slab(rows * 26 + 8)
		local colors = { rgb(255, 95, 120), rgb(70, 150, 255), rgb(255, 180, 40) }
		for r = 1, rows do
			local px = startX + r * 26 - 8
			local a, b = math.random(3, 9), math.random(3, 9)
			local answer = op == "×" and a * b or a + b
			local good = math.random(-1, 1)
			local shifts = math.random(2) == 1 and { 1, -1 } or { -2, 2 }
			for _, wall in ipairs({ { -W / 2, -21 }, { -11, -5 }, { 5, 11 }, { 21, W / 2 } }) do
				newPart({ Name = "DoorWall", Size = V(1.6, 9, wall[2] - wall[1]), CFrame = CFrame.new(px, cy + 4.5, (wall[1] + wall[2]) / 2), Color = rgb(250, 240, 215) })
			end
			newPart({ Name = "DoorWall", Size = V(1.6, 17, W), CFrame = CFrame.new(px, cy + 17.5, 0), Color = rgb(250, 240, 215) })
			-- школьная доска с примером
			local board = deco("Blackboard", V(0.5, 8, 26), CFrame.new(px - 1.1, cy + 15.2, 0), rgb(30, 95, 65))
			deco("BoardFrame", V(0.4, 9, 27), CFrame.new(px - 0.95, cy + 15.2, 0), rgb(170, 105, 55), WOOD)
			sign(board, Enum.NormalId.Left, string.format("%d %s %d = ?", a, op, b), rgb(255, 250, 220))
			local wrong = 0
			for k = -1, 1 do
				local value = answer
				if k ~= good then
					wrong += 1
					value = answer + shifts[wrong] * (op == "×" and a or 1)
				end
				local color = colors[(r + k) % 3 + 1]
				local door = kind(newPart({ Name = "Door", Size = V(0.9, 9, 10), CFrame = CFrame.new(px, cy + 4.5, k * 16), Color = color }, movers), "Door", { Real = k == good })
				local panel = deco("DoorPanel", V(1.1, 7.4, 8.4), CFrame.new(px, cy + 4.6, k * 16), color:Lerp(rgb(40, 40, 70), 0.35), nil, nil, door)
				sign(panel, Enum.NormalId.Left, tostring(value), WHITE)
			end
		end
	end

	-- ШКАФЧИКИ: ящик вылетает сбоку и уезжает обратно. style = "glove" — боксёрская перчатка.
	-- Каждый третий ряд выезжает сразу с двух сторон, проезд остаётся посередине
	function add.lockers(rows, step, period, style)
		local startX, cy = at()
		slab(rows * step + 10)
		local colors = { rgb(240, 80, 80), rgb(70, 140, 240), rgb(255, 185, 40), rgb(90, 195, 110) }
		for r = 1, rows do
			local px = startX + r * step - 3
			local both = r % 3 == 0
			for _, side in ipairs(both and { -1, 1 } or { r % 2 == 0 and 1 or -1 }) do
				local reach = both and 18.5 or 29
				local size = V(8, 8, reach + 1)
				local base = CFrame.new(px, cy + 4.1, side * (W / 2 + size.Z / 2 + 0.6))
				local color = style == "glove" and rgb(230, 45, 55) or colors[r % #colors + 1]
				local box = kind(hazard({ Name = "Piston", Size = size, CFrame = base, Color = style == "glove" and rgb(70, 75, 95) or color, Material = PLASTIC }), "Piston",
					{ Dist = reach, Forward = -side, Period = period, Phase = r * 0.37 % 1 })
				local front = base * CFrame.new(0, 0, -side * size.Z / 2)
				if style == "glove" then
					box.Size = V(3, 3, size.Z)
					deco("Glove", V(9, 8, 8), front * CFrame.new(0, 0, side * 2.6), color, nil, BALL, box)
					deco("GloveCuff", V(6, 6, 3), front * CFrame.new(0, 0, side * 6.4), WHITE, nil, nil, box)
					deco("GloveThumb", V(4, 4, 4), front * CFrame.new(-3.4, 2.2, side * 2.4), color, nil, BALL, box)
					kind(hazard({ Name = "PistonGlove", Shape = BALL, Size = V(8, 8, 8), CFrame = front * CFrame.new(0, 0, side * 2.6), Transparency = 1 }), "Piston",
						{ Dist = reach, Forward = -side, Period = period, Phase = r * 0.37 % 1 })
				else
					deco("LockerDoor", V(7, 7.2, 0.4), front, color:Lerp(WHITE, 0.3), METAL, nil, box)
					for y = 1, 2.6, 0.8 do
						deco("LockerVent", V(4, 0.3, 0.6), front * CFrame.new(0, y, 0), rgb(45, 50, 70), nil, nil, box)
					end
					deco("LockerHandle", V(0.7, 1.8, 1), front * CFrame.new(2.4, -0.8, 0), rgb(255, 225, 90), NEON, nil, box)
				end
			end
			-- красная полоса на полу: здесь ударит
			deco("Warning", V(8, 0.06, both and W or 30), CFrame.new(px, cy + 0.05, both and 0 or (r % 2 == 0 and 1 or -1) * (W / 2 - 15)), rgb(255, 120, 110))
		end
	end

	-- МЯЧИ скачут навстречу по четырём дорожкам: можно проехать под мячом, пока он наверху
	function add.balls(len, period, height, color)
		local startX, cy = at()
		slab(len)
		local travel = len - 6
		for lane = 0, 3 do
			for n = 0, 2 do
				local ball = kind(hazard({ Name = "Ball", Shape = BALL, Size = V(8, 8, 8), CFrame = CFrame.new(startX + len - 3, cy + 4.1, (lane - 1.5) * 12),
					Color = color or rgb(245, 125, 35), Material = PLASTIC }), "Bounce",
					{ Dist = travel, Amplitude = height, Rise = math.max(2, math.floor(travel / 26 + 0.5)), Period = period, Phase = n / 3 + lane * 2 % 4 * 0.09 })
				for _, turn in ipairs({ 0, 90 }) do
					deco("BallLine", V(0.5, 8.15, 8.15), ball.CFrame * CFrame.Angles(0, math.rad(turn), 0), rgb(70, 35, 20), nil, CYLINDER, ball)
				end
			end
		end
	end

	-- СОВА-УЧИТЕЛЬ: пока глаза зелёные — едешь, красные — замри, иначе поймает.
	-- blocks — сколько стеллажей расставить, чтобы нельзя было пролететь по прямой
	function add.watch(len, period, blocks)
		local startX, cy = at()
		slab(len)
		local timing = { Period = period, OnFraction = 0.46, Hold = 0.2 } -- зелёный, жёлтый, остальное красный
		kind(invisible("WatchZone", V(len - 16, 40, W + 20), CFrame.new(startX + len / 2 + 4, cy + 20, 0), movers), "Watcher", timing).CanCollide = false
		-- сова сидит над дорогой в конце этапа и смотрит на игрока
		local owl = CFrame.new(startX + len - 8, cy + 24, 0)
		deco("OwlBody", V(9, 17, 15), owl, rgb(150, 95, 60), nil, nil)
		deco("OwlBelly", V(1, 9, 9), owl * CFrame.new(-4.6, -3, 0), rgb(240, 215, 170))
		deco("OwlBeak", V(2, 2.4, 2), owl * CFrame.new(-5.2, 2.2, 0), rgb(255, 180, 40))
		deco("OwlHat", V(14, 0.9, 14), owl * CFrame.new(0, 9.6, 0) * CFrame.Angles(0, math.rad(45), 0), rgb(35, 40, 75))
		for _, s in ipairs({ -1, 1 }) do
			deco("OwlEar", V(5, 4, 3), owl * CFrame.new(-1, 8.4, s * 5.4), rgb(120, 72, 44))
			deco("OwlWing", V(7, 11, 2.4), owl * CFrame.new(0, -1.5, s * 8), rgb(120, 72, 44))
			deco("OwlEyeRing", V(1.2, 6.8, 6.8), owl * CFrame.new(-4.5, 4.4, s * 3.7), WHITE, nil, CYLINDER)
			kind(newPart({ Name = "WatchEye", Shape = CYLINDER, Size = V(1.8, 4.8, 4.8), CFrame = owl * CFrame.new(-4.7, 4.4, s * 3.7), Color = rgb(80, 230, 110), Material = NEON,
				CanCollide = false }, movers), "Watcher", timing)
			deco("OwlPupil", V(2.2, 1.8, 1.8), owl * CFrame.new(-4.9, 4.4, s * 3.5), rgb(25, 25, 40), nil, CYLINDER)
			deco("OwlPost", V(3, 34, 3), CFrame.new(startX + len - 8, cy + 15, s * (W / 2 + 3)), rgb(120, 72, 44))
		end
		deco("OwlBeam", V(4, 3, W + 9), CFrame.new(startX + len - 8, cy + 14.4, 0), rgb(120, 72, 44))
		-- фонари по краям дороги светят тем же цветом
		for x = startX + 14, startX + len - 20, 22 do
			for _, s in ipairs({ -1, 1 }) do
				deco("LampPost", V(0.9, 8, 0.9), CFrame.new(x, cy + 4, s * (W / 2 + 1)), rgb(60, 65, 95))
				kind(newPart({ Name = "WatchLamp", Shape = BALL, Size = V(3.4, 3.4, 3.4), CFrame = CFrame.new(x, cy + 9, s * (W / 2 + 1)), Color = rgb(80, 230, 110), Material = NEON,
					CanCollide = false }, movers), "Watcher", timing)
			end
		end
		for b = 1, blocks do
			local x = startX + 18 + (len - 40) * (b - 0.5) / blocks
			local z = (b % 2 == 0 and 1 or -1) * 9
			local shelf = CFrame.new(x, cy + 5, z)
			newPart({ Name = "Bookcase", Size = V(4, 10, W - 18), CFrame = shelf, Color = rgb(185, 120, 65), Material = WOOD })
			for row = 0, 2 do
				for i = -3, 3 do
					if (row + i + b) % 4 ~= 0 then
						deco("ShelfBook", V(4.4, 2.2, 2.6), shelf * CFrame.new(0, -3.2 + row * 3.1, i * 3.8), kit.PASTEL[(row * 2 + i + b + 8) % 5 + 1])
					end
				end
			end
		end
	end

	-- ТАНЦПОЛ: загорается один цвет, через пару секунд все остальные плитки проваливаются
	function add.disco(rows, period)
		slab(12)
		local step, size = 12, 11.4
		local x0, cy = at()
		for row = 1, rows do
			for c = 0, 3 do
				local index = (c + row * 2 + math.floor(row / 2)) % 4 + 1
				local cf = CFrame.new(x0 + (row - 0.5) * step, cy - 0.8, (c - 1.5) * step)
				local tile = kind(newPart({ Name = "Disco", Size = V(size, 1.6, size), CFrame = cf, Color = DISCO[index] }, movers), "Disco", { Zone = index, Period = period, OnFraction = 0.57 })
				deco("DiscoFrame", V(size + 0.3, 0.7, size + 0.3), cf * CFrame.new(0, -0.6, 0), rgb(45, 35, 90), nil, nil, tile)
			end
		end
		move(rows * step)
		slab(12)
	end

	-- ПУЗЫРИ поднимаются из-под пола: запрыгнул и поехал наверх
	function add.bubbles(climbs, rise, color)
		slab(14)
		for n = 1, climbs do
			local x, cy = at()
			for _, side in ipairs({ -1, 1 }) do
				for turn = 0, 1 do
					local cf = CFrame.new(x + 12, cy - 13, side * 12)
					local disc = kind(newPart({ Name = "Bubble", Shape = CYLINDER, Size = V(1.4, 18, 18), CFrame = cf * VERTICAL, Color = color, Material = PLASTIC, Transparency = 0.1 }, movers),
						"Bubble", { Rise = rise + 16, Period = 6.4, OnFraction = 0.84, Phase = turn / 2 + (side == 1 and 0.25 or 0) + n * 0.1 })
					deco("BubbleBall", V(15, 15, 15), cf * CFrame.new(0, -4.5, 0), color:Lerp(WHITE, 0.5), GLASS, BALL, disc).Transparency = 0.6
					deco("BubbleShine", V(2.4, 2.4, 2.4), cf * CFrame.new(-5.4, -1.4, -3), WHITE, NEON, BALL, disc)
				end
				deco("BubblePot", V(3, 21, 21), CFrame.new(x + 12, cy - 18, side * 12) * VERTICAL, rgb(95, 105, 130), nil, CYLINDER)
				deco("BubbleSoup", V(3.1, 18, 18), CFrame.new(x + 12, cy - 17.8, side * 12) * VERTICAL, color, NEON, CYLINDER)
			end
			make.coin(x + 12, cy + rise * 0.5, -12)
			make.coin(x + 12, cy + rise * 0.5, 12)
			move(24, rise)
			slab(22)
		end
	end

	-- СТРАНИЦЫ книги: немного лежат ровно, потом переворачиваются
	function add.pages(count, period, long)
		for k = 1, count do
			move(4)
			local x, cy = at()
			local cf = CFrame.new(x + long / 2, cy - 0.5, 0)
			local page = kind(newPart({ Name = "Page", Size = V(long, 1, 30), CFrame = cf, Color = rgb(255, 252, 238) }, movers), "Flip", { Period = period, OnFraction = 0.66, Phase = k * 0.41 % 1 })
			for _, y in ipairs({ -0.5, 0.5 }) do
				deco("PageEdge", V(1.2, 0.12, 30), cf * CFrame.new(-long / 2 + 1.4, y, 0), rgb(235, 80, 80), nil, nil, page)
				for line = 1, 3 do
					deco("PageLine", V(0.6, 0.12, 22 - line * 3), cf * CFrame.new(-long / 2 + 1.6 + line * (long - 3) / 3.4, y, -line * 1.5), rgb(90, 150, 235), nil, nil, page)
				end
			end
			move(long)
		end
		move(4)
	end

	-- ШКОЛЬНЫЙ АВТОБУС везёт через пропасть, по дороге знаки: объезжай и перепрыгивай.
	-- list — знаки по порядку: "L" закрыта левая половина, "R" правая, "J" низкий барьер
	function add.bus(list, speed)
		slab(16)
		local x, cy = at()
		local long, wide, step = 30, 20, 34
		local path = #list * step + 46
		local cf = CFrame.new(x + 1 + long / 2, cy - 1, 0)
		local bus = kind(newPart({ Name = "BusRoof", Size = V(long, 2, wide), CFrame = cf, Color = rgb(255, 200, 35) }, movers), "Ride", { Speed = speed, Dist = path - long - 2 })
		deco("BusBody", V(long - 1, 9, wide - 1), cf * CFrame.new(0, -5.4, 0), rgb(255, 185, 25), nil, nil, bus)
		deco("BusBelt", V(long - 0.6, 0.9, wide - 0.6), cf * CFrame.new(0, -7, 0), rgb(40, 40, 55), nil, nil, bus)
		deco("BusFront", V(0.6, 4, wide - 4), cf * CFrame.new(long / 2 - 0.3, -3.6, 0), rgb(130, 220, 255), NEON, nil, bus)
		for _, s in ipairs({ -1, 1 }) do
			for w = -1, 1 do
				deco("BusWindow", V(6, 3, 0.6), cf * CFrame.new(w * 8.6, -3.6, s * (wide / 2 - 0.4)), rgb(130, 220, 255), NEON, nil, bus)
			end
			for _, wx in ipairs({ -9, 9 }) do
				deco("BusWheel", V(2, 6, 6), cf * CFrame.new(wx, -10, s * (wide / 2 - 0.6)) * CFrame.Angles(0, math.rad(90), 0), rgb(40, 40, 50), nil, CYLINDER, bus)
			end
			deco("BusLight", V(0.8, 2, 2), cf * CFrame.new(long / 2, -7.6, s * 6), rgb(255, 250, 200), NEON, BALL, bus)
			deco("BusRail", V(long, 0.5, 0.6), cf * CFrame.new(0, 1.1, s * (wide / 2 - 0.3)), rgb(230, 60, 60), nil, nil, bus)
		end
		-- дорога далеко внизу, чтобы было видно, куда едем
		deco("Road", V(path, 1, wide + 8), CFrame.new(x + path / 2, cy - 15.5, 0), rgb(75, 80, 100))
		for d = 6, path - 6, 14 do
			deco("RoadLine", V(6, 0.1, 1), CFrame.new(x + d, cy - 14.95, 0), WHITE)
		end
		for i, what in ipairs(list) do
			local px = x + long + 8 + i * step - 14
			if what == "J" then
				hazard({ Name = "RoadBar", Size = V(1.6, 2.6, wide + 4), CFrame = CFrame.new(px, cy + 1.3, 0), Color = COLORS.danger, Material = PLASTIC })
				for z = -9, 9, 6 do
					deco("RoadBarStripe", V(1.8, 2.7, 2.4), CFrame.new(px, cy + 1.3, z), WHITE)
				end
				make.coin(px, cy + 7.5, 0)
			else
				local side = what == "L" and -1 or 1
				local plate = hazard({ Name = "RoadSign", Size = V(1.4, 10, wide / 2 + 3), CFrame = CFrame.new(px, cy + 5.4, side * (wide / 4 + 2)), Color = COLORS.danger, Material = PLASTIC })
				local text = deco("RoadSignText", V(0.3, 5, 9), plate.CFrame * CFrame.new(-0.8, 1, 0), WHITE)
				sign(text, Enum.NormalId.Left, "STOP", rgb(230, 40, 50))
				make.coin(px, cy + 2.8, -side * 6)
			end
			for _, s in ipairs({ -1, 1 }) do
				deco("RoadPost", V(1, 26, 1), CFrame.new(px, cy - 3, s * (wide / 2 + 3)), rgb(95, 100, 125))
			end
		end
		move(path)
		slab(20)
	end

	-- СТЕНА ИЗ КНИГ: пробить её может только рывок кресла с тараном. gap — сколько дороги между стенами
	local wallCount = 0
	function add.smash(count, gap)
		for _ = 1, count do
			local startX, cy = at()
			slab(gap)
			wallCount += 1
			local px, high = startX + gap - 6, 24
			local wall = kind(newPart({ Name = "RamWall", Size = V(3, high, W), CFrame = CFrame.new(px, cy + high / 2, 0), Color = rgb(150, 100, 60), Transparency = 1 }, movers), "Ram", { Zone = wallCount })
			local covers = { rgb(230, 65, 65), rgb(65, 135, 235), rgb(255, 190, 50), rgb(70, 185, 110), rgb(200, 100, 220) }
			for row = 0, 3 do
				for i = 0, 5 do
					local shift = row % 2 == 0 and 0 or 0.5
					local wide = W / 6
					local z = (i + 0.5 + shift - 3) * wide
					if row % 2 == 1 and i == 5 then
						z = -W / 2 + wide / 4
					end
					local w = row % 2 == 1 and (i == 5) and wide / 2 or wide
					if row % 2 == 1 and i == 4 then
						z, w = (4.5 + 0.5 - 3) * wide + wide / 4, wide * 1.5
					end
					local cf = CFrame.new(px, cy + (row + 0.5) * high / 4, z)
					deco("WallBook", V(4.2, high / 4 - 0.3, w - 0.3), cf, covers[(row * 2 + i) % #covers + 1], nil, nil, wall)
				end
			end
			for _, mark in ipairs({ { 5, 1.2, 9 }, { -5, 1.2, 9 } }) do -- трещина: сюда бить
				deco("WallCrack", V(0.3, mark[2], mark[3]), CFrame.new(px - 2.3, cy + 6, 0) * CFrame.Angles(math.rad(mark[1] * 9), 0, 0), rgb(255, 245, 150), NEON, nil, wall)
			end
			kind(invisible("RamBlock", V(3, 120, W + 60), CFrame.new(px, cy + 30, 0), movers), "Ram", { Zone = wallCount })
			make.chevron(CFrame.new(px - 12, cy + 0.06, 0), 8, rgb(255, 235, 90))
			make.chevron(CFrame.new(px - 18, cy + 0.06, 0), 8, rgb(255, 235, 90))
		end
	end

	-- ПОЛЁТ НА САМОЛЁТИКЕ: очень широкая пропасть, перелететь можно только планируя (держать прыжок).
	-- dist — ширина, drop — на сколько ниже другой берег
	function add.glide(count, dist, drop)
		slab(20)
		for n = 1, count do
			local x, cy = at()
			make.chevron(CFrame.new(x - 8, cy + 0.06, 0), 8, rgb(110, 200, 255))
			for i = 1, 3 do
				local t = i / 4
				local rx, ry = x + dist * t, cy - drop * t + 13 * (1 - t) + 3
				-- кольцо из звёздочек показывает путь
				for s = 0, 7 do
					local a = math.rad(s * 45)
					deco("Ring", V(1.1, 1.1, 1.1), CFrame.new(rx, ry + math.sin(a) * 7, math.cos(a) * 7), s % 2 == 0 and rgb(255, 230, 90) or WHITE, NEON, BALL)
				end
				make.coin(rx, ry, 0)
			end
			move(dist, -drop)
			local landing = slab(n == count and 26 or 30, { name = "Desk", color = COLORS.desk, material = WOOD })
			kit.deskLegs(landing)
		end
	end

	-- СТЕНЫ ИЗ МАТОВ: такие высокие, что нужен тройной прыжок
	function add.mats(count, height, gap)
		for n = 1, count do
			local startX, cy = at()
			slab(gap)
			local px = startX + gap - 9
			local mat = n % 2 == 0 and rgb(60, 130, 235) or rgb(235, 70, 70)
			newPart({ Name = "Mats", Size = V(9, height, W), CFrame = CFrame.new(px, cy + height / 2, 0), Color = mat })
			for y = 1, 3 do
				deco("MatSeam", V(9.3, 0.5, W + 0.3), CFrame.new(px, cy + height * y / 4, 0), WHITE)
			end
			for _, s in ipairs({ -1, 1 }) do
				invisible("MatBlock", V(9, height + 60, 34), CFrame.new(px, cy + height / 2, s * (W / 2 + 17)), movers)
				-- и под дорогой тоже: на планирующем кресле можно было бы проскочить снизу
				if s == 1 then
					invisible("MatBlock", V(9, 30, W), CFrame.new(px, cy - 17, 0), movers)
				end
				deco("MatStrap", V(9.4, height + 0.2, 1.2), CFrame.new(px, cy + height / 2, s * W / 4), rgb(255, 225, 90))
			end
			make.coin(px, cy + height + 3, (n % 3 - 1) * 12)
			make.coin(px - 7, cy + height * 0.6, (n % 3 - 1) * 12)
		end
		slab(12)
	end

	-- ЛАЗЕРНЫЕ СТЕНЫ одна за другой: нужно столько же зарядов щита, заряжает только первый круг
	function add.shields(count, spacing)
		local startX, cy = at()
		slab(30)
		deco("ChargerRing", V(0.5, 15, 15), CFrame.new(startX + 11, cy + 0.2, 0) * VERTICAL, WHITE, nil, CYLINDER)
		kind(newPart({ Name = "Charger", Shape = CYLINDER, Size = V(0.6, 13, 13), CFrame = CFrame.new(startX + 11, cy + 0.3, 0) * VERTICAL, Color = rgb(70, 150, 255), Material = NEON,
			CanCollide = false }, movers), "Charger")
		local wide, deep = W + 56, 32
		local colors = { rgb(255, 60, 170), rgb(160, 80, 255), rgb(60, 180, 255) }
		for n = 1, count do
			local wallX = startX + 25 + (n - 1) * spacing
			local color = colors[(n - 1) % 3 + 1]
			hazard({ Name = "Curtain", Size = V(0.6, 44 + deep, wide), CFrame = CFrame.new(wallX, cy + (44 - deep) / 2, 0), Color = color, Material = NEON, Transparency = 0.45 })
			for y = -deep + 2, 42, 5 do
				deco("CurtainBeam", V(0.8, 0.5, wide), CFrame.new(wallX, cy + y, 0), color:Lerp(WHITE, 0.6), NEON)
			end
			for _, s in ipairs({ -1, 1 }) do
				deco("CurtainPost", V(2.4, 46 + deep, 2.4), CFrame.new(wallX, cy + (46 - deep) / 2, s * (wide / 2 + 1)), rgb(35, 35, 55))
				invisible("CurtainBlock", V(2, 46 + deep, 44), CFrame.new(wallX, cy + (46 - deep) / 2, s * (wide / 2 + 22)), movers) -- вокруг не облететь
			end
			-- между стенами ещё и прыгать
			if n < count then
				move(11)
				slab(16)
				move(11)
				slab(spacing - 38)
			else
				slab(12)
			end
		end
	end

	-- ФОНТАН: струи поднимают вверх, как вентиляторы, только цвета другие. Берём готовую ловушку make.vents

	------------------------------------------------------------
	-- ЭТАПЫ: { что стоит на этапе, поворот после него }, как в Мире 1
	------------------------------------------------------------
	local hint = make.hint
	local function acid() -- в лаборатории вместо краски — зелёная кислота
		COLORS.coffee = rgb(90, 225, 80)
	end
	local STAGES = {
		-- ЗОНА 1 · КОРИДОР (золотой трон или сильнее)
		{ function() kit.straight(18); kit.gaps(2, 13, 20) end, RIGHT },                                         -- 1  парты
		{ function() hint("LOCKERS BITE!"); add.lockers(6, 15, 3.1) end },                                       -- 2  шкафчики
		{ function() hint("SOLVE IT!"); add.quiz(2, "+") end, LEFT },                                            -- 3  примеры на сложение
		{ function() hint("HOP ON THE BUS!"); add.bus({ "J", "L", "R" }, 27) end, LEFT },                        -- 4  школьный автобус
		{ function() kit.puddles(74, 5); kit.hurdles(28, 1) end, RIGHT },                                        -- 5  лужи краски
		{ function() make.slide(150, 42, 30, 5) end, RIGHT },                                                    -- 6  перила
		{ function() hint("RED EYES: FREEZE!"); add.watch(150, 4.2, 3) end },                                    -- 7  сова смотрит
		{ function() kit.conveyor(4, 14) end, LEFT },                                                            -- 8  лента с портфелями
		{ function() make.cannon(62, 10); make.cannon(56, 14) end },                                             -- 9  бумажные пушки
		{ function() kit.spinner(36, 105, 0, true); add.lockers(3, 17, 2.8) end },                               -- 10 турникеты и шкафчики
		-- ЗОНА 2 · КЛАСС (школьная парта: рывок пробивает стены)
		{ function() hint("DASH TO SMASH!"); add.smash(2, 52) end, LEFT },                                       -- 11 книжные стены
		{ function() add.pages(7, 3.4, 13) end },                                                                -- 12 страницы
		{ function() hint("SOLVE IT!"); add.quiz(3, "×") end, RIGHT },                                           -- 13 таблица умножения
		{ function() kit.pendulums(54, 3, 3) end, RIGHT },                                                       -- 14 глобусы
		{ function() hint("RUN AND SMASH!"); make.chase(25, 1, function()
			kit.hurdles(40, 2); add.smash(1, 44); kit.gaps(1, 16, 18); add.smash(1, 60)
		end) end, LEFT },                                                                                        -- 15 погоня сквозь стены
		{ function() make.keys(8, 0.5, true) end },                                                              -- 16 плитки проваливаются
		{ function() kit.zigzag(5, 17, 9, 13) end, LEFT },                                                       -- 17 линейки
		{ function() hint("RED EYES: FREEZE!"); add.watch(176, 3.8, 4) end, RIGHT },                             -- 18 контрольная
		{ function() make.wideGaps(2, 42, 22); add.smash(1, 40) end, RIGHT },                                    -- 19 прыжок и таран
		{ function() kit.crushers(52, 3, 2.6); add.smash(1, 46) end },                                           -- 20 прессы и стена
		-- ЗОНА 3 · ЛАБОРАТОРИЯ (бумажный самолётик: планировать)
		{ function() acid(); hint("HOLD JUMP TO GLIDE!"); add.glide(2, 70, 2) end, RIGHT },                      -- 21 первый полёт
		{ function() hint("RIDE A BUBBLE!"); add.bubbles(2, 20, rgb(110, 255, 150)) end },                       -- 22 пузыри
		{ function() kit.lasers(66, 4, 2.5) end, LEFT },                                                         -- 23 лазеры
		{ function() make.spiral(2.2, -1) end },                                                                 -- 24 вокруг колбы
		{ function() add.glide(1, 152, 46) end, LEFT },                                                          -- 25 спуск с высоты
		{ function() hint("CLIMB UP!"); make.flood(7, 9, 7, 15, 4.8) end, RIGHT },                               -- 26 кислота поднимается
		{ function() hint("REMEMBER THE CODE!"); make.memory(7) end },                                           -- 27 таблица элементов
		{ function() make.vents(5, 21, 4); add.glide(1, 66, 0) end, LEFT },                                      -- 28 пар и полёт
		{ function() kit.blinkers(9, 3, 1.95) end, RIGHT },                                                      -- 29 чашки Петри
		{ function() kit.pendulums(40, 2, 2.7); add.glide(1, 72, 4); kit.lasers(40, 2, 2.4) end },               -- 30 опыт удался
		-- ЗОНА 4 · СПОРТЗАЛ (баскетбольное кресло: тройной прыжок)
		{ function() hint("TRIPLE JUMP!"); add.mats(2, 26, 40) end, LEFT },                                      -- 31 стены из матов
		{ function() hint("WATCH THE BALLS!"); add.balls(96, 5.2, 13) end },                                     -- 32 мячи
		{ function() kit.bouncers(3, 17) end, RIGHT },                                                           -- 33 батуты
		{ function() add.lockers(5, 16, 2.6, "glove") end },                                                     -- 34 боксёрские перчатки
		{ function() make.stunt(84); make.cannon(66, 20) end, LEFT },                                            -- 35 разбег и полёт
		{ function() kit.ferry(5, 11, 4) end, LEFT },                                                            -- 36 канаты
		{ function() hint("RUN!"); make.chase(27, 0.9, function()
			kit.hurdles(46, 3); add.mats(1, 26, 44); kit.gaps(1, 22, 18); kit.spinner(34, 110, 0, true)
		end) end, RIGHT },                                                                                       -- 37 погоня через стену
		{ function() kit.rollers(80, 4.4); add.smash(1, 44) end },                                               -- 38 бочки и стена
		{ function() add.glide(1, 78, 0); add.mats(1, 26, 40) end, RIGHT },                                      -- 39 полёт и стена
		{ function() add.balls(84, 4.4, 14, rgb(120, 200, 60)); kit.crushers(40, 2, 2.4) end },                  -- 40 большой матч
		-- ЗОНА 5 · ВЫПУСКНОЙ (кресло химика: щит на три удара)
		{ function() hint("SHIELD ×3!"); add.shields(3, 66) end, LEFT },                                         -- 41 три лазерные стены
		{ function() hint("STAY ON THE BRIGHT COLOUR!"); add.disco(11, 3.6) end },                                -- 42 танцпол
		{ function() hint("HOP ON THE BUS!"); add.bus({ "L", "R", "J", "R", "L", "J" }, 36) end, RIGHT },        -- 43 ночной автобус
		{ function() add.pages(9, 2.7, 12) end, RIGHT },                                                         -- 44 быстрые страницы
		{ function() add.glide(2, 96, 0) end, LEFT },                                                            -- 45 дальний полёт
		{ function() hint("RED EYES: FREEZE!"); add.watch(190, 3.4, 5) end, LEFT },                              -- 46 сова-диджей
		{ function() make.slide(250, 72, 38, 8) end },                                                           -- 47 огромная горка
		{ function() COLORS.coffee = rgb(255, 110, 190); make.flood(9, 10, 8, 14, 6.2) end, RIGHT },             -- 48 розовый лимонад
		{ function() kit.lasers(54, 4, 2.1); add.shields(2, 66) end, RIGHT },                                    -- 49 лазеры и стены
		{ function() hint("LAST STAGE!"); make.chase(30, 0.9, function()
			kit.spinner(36, 130, 0, true); add.smash(1, 40); kit.gaps(1, 24, 20); add.mats(1, 26, 46); add.glide(1, 74, 0); kit.hurdles(46, 3)
		end) end },                                                                                              -- 50 последняя погоня и финиш
	}

	------------------------------------------------------------
	-- УКРАШЕНИЯ: большие вещи крутятся сбоку, мелкие стоят на площадках у дороги
	------------------------------------------------------------
	local GLOW, STEEL, CYL, ROUND = { Material = NEON }, { Material = METAL }, { Shape = CYLINDER }, { Shape = BALL }
	local GIANTS: any = {}
	function GIANTS.globe(m, c)
		rgbPart(m, "Globe", V(9, 9, 9), c * CFrame.new(0, 1, 0), 70, 160, 245, ROUND)
		for _, land in ipairs({ { 3, 3.4, 2.4, 4 }, { -3.2, 2, 2.6, 3.6 }, { 1.4, -1.4, -3.6, 4 }, { -2.4, 3.2, -2.6, 3.2 } }) do
			rgbPart(m, "Land", V(land[4], land[4], land[4]), c * CFrame.new(land[1] * 0.9, land[2], land[3] * 0.9), 95, 205, 100, ROUND)
		end
		rgbPart(m, "GlobeAxis", V(13, 0.6, 0.6), c * CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(68)), 255, 200, 60, CYL)
		rgbPart(m, "GlobeStand", V(3, 1.2, 1.2), c * CFrame.new(0, -5, 0) * VERTICAL, 170, 105, 55, CYL)
		rgbPart(m, "GlobeFoot", V(0.9, 7, 7), c * CFrame.new(0, -6.6, 0) * VERTICAL, 170, 105, 55, CYL)
	end
	function GIANTS.books(m, c)
		for i, col in ipairs({ { 230, 65, 65 }, { 65, 135, 235 }, { 255, 190, 50 } }) do
			local b = c * CFrame.new(0, -4.4 + i * 2.1, 0) * CFrame.Angles(0, math.rad(i * 25), 0)
			rgbPart(m, "BookCover", V(9, 2, 7), b, col[1], col[2], col[3])
			rgbPart(m, "BookPages", V(8.6, 1.4, 7.1), b * CFrame.new(0.5, 0, 0.2), 255, 252, 238)
		end
		rgbPart(m, "Apple", V(4, 4, 4), c * CFrame.new(0, 4.6, 0), 230, 45, 50, ROUND)
		rgbPart(m, "AppleLeaf", V(1.8, 0.4, 0.9), c * CFrame.new(0.8, 6.9, 0) * CFrame.Angles(0, 0, math.rad(25)), 90, 200, 90)
	end
	function GIANTS.backpack(m, c)
		rgbPart(m, "Bag", V(5, 9, 8), c, 235, 80, 80)
		rgbPart(m, "BagTop", V(8, 5, 5), c * CFrame.new(0, 4.2, 0) * CFrame.Angles(0, math.rad(90), 0), 235, 80, 80, CYL)
		rgbPart(m, "BagPocket", V(2, 4.6, 6.4), c * CFrame.new(-3, -1.6, 0), 255, 205, 70)
		rgbPart(m, "BagZip", V(0.4, 0.5, 5), c * CFrame.new(-4.1, 0, 0), 60, 60, 85)
		for _, z in ipairs({ -2.2, 2.2 }) do
			rgbPart(m, "BagStrap", V(1, 8, 1.3), c * CFrame.new(3, 0, z), 60, 80, 170)
		end
	end
	function GIANTS.bell(m, c)
		rgbPart(m, "Bell", V(6, 8, 8), c * VERTICAL, 255, 200, 50, { Shape = CYLINDER, Material = FOIL })
		rgbPart(m, "BellTop", V(8, 8, 8), c * CFrame.new(0, 3, 0), 255, 200, 50, { Shape = BALL, Material = FOIL })
		rgbPart(m, "BellRim", V(1.2, 10, 10), c * CFrame.new(0, -3, 0) * VERTICAL, 235, 165, 30, { Shape = CYLINDER, Material = FOIL })
		rgbPart(m, "BellTongue", V(2.6, 2.6, 2.6), c * CFrame.new(0, -4.4, 0), 120, 80, 40, ROUND)
		rgbPart(m, "BellHandle", V(1.4, 3, 3), c * CFrame.new(0, 7.6, 0), 170, 105, 55, CYL)
	end
	-- табличка с надписью: каждая следующая — новая
	local TEXTS = { "NO RUNNING!", "A+", "HURRY UP!", "HOMEWORK: WIN!", "BE COOL!", "2 + 2 = 4" }
	local textCount = 0
	function GIANTS.board(m, c)
		textCount += 1
		rgbPart(m, "BoardWood", V(0.8, 8, 14), c, 170, 105, 55)
		local plate = rgbPart(m, "BoardFace", V(1.1, 7, 13), c, 30, 100, 70)
		for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
			sign(plate, face, TEXTS[(textCount - 1) % #TEXTS + 1], rgb(255, 250, 215))
		end
		for _, z in ipairs({ -5, 5 }) do
			rgbPart(m, "BoardLeg", V(0.8, 7, 0.8), c * CFrame.new(0, -7, z), 170, 105, 55)
		end
	end
	function GIANTS.pencils(m, c)
		rgbPart(m, "Cup", V(6, 7, 7), c * CFrame.new(0, -2.4, 0) * VERTICAL, 90, 160, 250, CYL)
		for i, p in ipairs({ { -1.6, 0, 12, 255, 200, 40 }, { 1.5, 1.2, -10, 240, 80, 80 }, { 0.6, -1.6, 4, 95, 200, 110 } }) do
			local body = c * CFrame.new(p[1], 3.4, p[2]) * CFrame.Angles(math.rad(p[3] * 0.6), 0, math.rad(p[3]))
			rgbPart(m, "Pencil", V(8, 1.7, 1.7), body * VERTICAL, p[4], p[5], p[6], CYL)
			rgbPart(m, "PencilTip", V(1.5, 1.5, 1.5), body * CFrame.new(0, 4.2, 0), 235, 195, 145, ROUND)
		end
	end
	function GIANTS.flask(m, c)
		rgbPart(m, "Flask", V(9, 9, 9), c * CFrame.new(0, -1.4, 0), 200, 245, 255, { Shape = BALL, Transparency = 0.5 })
		rgbPart(m, "FlaskAcid", V(7.6, 7.6, 7.6), c * CFrame.new(0, -1.9, 0), 90, 240, 110, { Shape = BALL, Material = NEON })
		rgbPart(m, "FlaskNeck", V(6, 2.8, 2.8), c * CFrame.new(0, 5, 0) * VERTICAL, 200, 245, 255, { Shape = CYLINDER, Transparency = 0.35 })
		rgbPart(m, "FlaskRim", V(0.8, 3.8, 3.8), c * CFrame.new(0, 8, 0) * VERTICAL, 245, 250, 255, CYL)
		for i, b in ipairs({ { 0.4, 9.8, 0.3, 1.6 }, { -0.8, 12, 0.5, 1.2 }, { 0.6, 13.8, -0.4, 0.9 } }) do
			rgbPart(m, "FlaskBubble", V(b[4], b[4], b[4]), c * CFrame.new(b[1], b[2], b[3]), 200, 255, i % 2 == 0 and 255 or 170, { Shape = BALL, Material = NEON })
		end
	end
	function GIANTS.atom(m, c)
		rgbPart(m, "Core", V(3.6, 3.6, 3.6), c, 255, 90, 120, { Shape = BALL, Material = NEON })
		for ring = 0, 2 do
			local plane = c * CFrame.Angles(math.rad(ring * 60), 0, 0) * CFrame.Angles(0, 0, math.rad(20))
			for i = 0, 9 do
				local a = math.rad(i * 36)
				rgbPart(m, "Orbit", V(0.5, 0.5, 4.5), plane * CFrame.Angles(0, a, 0) * CFrame.new(7, 0, 0), 120, 190, 255)
			end
			rgbPart(m, "Electron", V(1.8, 1.8, 1.8), plane * CFrame.new(7, 0, 0), 255, 230, 90, { Shape = BALL, Material = NEON })
		end
	end
	function GIANTS.microscope(m, c)
		rgbPart(m, "MicroBase", V(8, 1.4, 6), c * CFrame.new(0, -5.4, 0), 70, 80, 120)
		rgbPart(m, "MicroArm", V(1.8, 9, 2.4), c * CFrame.new(2.6, -1, 0), 70, 80, 120)
		rgbPart(m, "MicroStage", V(5.4, 0.8, 5), c * CFrame.new(-0.6, -2.2, 0), 190, 200, 220, STEEL)
		rgbPart(m, "MicroTube", V(9, 2.4, 2.4), c * CFrame.new(-0.4, 3, 0) * CFrame.Angles(0, 0, math.rad(68)), 245, 245, 250, CYL)
		rgbPart(m, "MicroEye", V(1.4, 3, 3), c * CFrame.new(1.4, 7.4, 0) * CFrame.Angles(0, 0, math.rad(68)), 60, 200, 255, { Shape = CYLINDER, Material = NEON })
	end
	function GIANTS.ball(m, c)
		rgbPart(m, "Basketball", V(10, 10, 10), c, 245, 125, 35, ROUND)
		for _, turn in ipairs({ CFrame.new(), CFrame.Angles(0, math.rad(90), 0), VERTICAL }) do
			rgbPart(m, "BallSeam", V(0.5, 10.15, 10.15), c * turn, 70, 35, 20, CYL)
		end
	end
	function GIANTS.trophy(m, c)
		rgbPart(m, "TrophyBase", V(6, 2, 6), c * CFrame.new(0, -6, 0), 120, 75, 45)
		rgbPart(m, "TrophyLeg", V(4, 1.6, 1.6), c * CFrame.new(0, -3.4, 0) * VERTICAL, 255, 200, 50, { Shape = CYLINDER, Material = FOIL })
		rgbPart(m, "TrophyCup", V(6, 7, 7), c * CFrame.new(0, 2, 0) * VERTICAL, 255, 200, 50, { Shape = CYLINDER, Material = FOIL })
		rgbPart(m, "TrophyBottom", V(7, 7, 7), c * CFrame.new(0, -0.6, 0), 255, 200, 50, { Shape = BALL, Material = FOIL })
		rgbPart(m, "TrophyInside", V(0.3, 6, 6), c * CFrame.new(0, 5, 0) * VERTICAL, 190, 130, 20, CYL)
		for _, z in ipairs({ -1, 1 }) do
			rgbPart(m, "TrophyHandle", V(1, 1, 2.6), c * CFrame.new(0, 4, z * 4.4), 255, 220, 110)
			rgbPart(m, "TrophyHandle", V(1, 4, 1), c * CFrame.new(0, 2.4, z * 5.4), 255, 220, 110)
			rgbPart(m, "TrophyHandle", V(1, 1, 2.6), c * CFrame.new(0, 0.4, z * 4.4), 255, 220, 110)
		end
	end
	function GIANTS.dumbbell(m, c)
		local body = c * CFrame.Angles(0, 0, math.rad(18))
		rgbPart(m, "DumbBar", V(11, 1.2, 1.2), body, 200, 205, 220, { Shape = CYLINDER, Material = METAL })
		for _, s in ipairs({ -1, 1 }) do
			rgbPart(m, "DumbPlate", V(1.6, 8, 8), body * CFrame.new(s * 4.2, 0, 0), 230, 60, 60, CYL)
			rgbPart(m, "DumbPlate", V(1.4, 6, 6), body * CFrame.new(s * 5.8, 0, 0), 60, 65, 85, CYL)
		end
	end
	function GIANTS.disco(m, c)
		rgbPart(m, "DiscoBall", V(10, 10, 10), c, 205, 215, 240, { Shape = BALL, Material = FOIL, Reflectance = 0.25 })
		for i = 0, 11 do
			local a, y = math.rad(i * 60), (i // 6 == 0) and 2.6 or -2.2
			local r = math.sqrt(25 - y * y) - 0.1
			local color = DISCO[i % 4 + 1]
			rgbPart(m, "DiscoSpot", V(1.8, 1.8, 1.8), c * CFrame.new(math.cos(a) * r, y, math.sin(a) * r), color.R * 255, color.G * 255, color.B * 255, { Shape = BALL, Material = NEON })
		end
		rgbPart(m, "DiscoString", V(9, 0.4, 0.4), c * CFrame.new(0, 9, 0) * VERTICAL, 200, 205, 220, CYL)
	end
	function GIANTS.cap(m, c)
		rgbPart(m, "CapHead", V(3.4, 8, 8), c * CFrame.new(0, -1.6, 0) * VERTICAL, 60, 40, 130, CYL)
		rgbPart(m, "CapTop", V(12, 0.8, 12), c * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, math.rad(45), 0), 85, 55, 175)
		rgbPart(m, "CapButton", V(1.4, 1.4, 1.4), c * CFrame.new(0, 1.2, 0), 255, 205, 60, ROUND)
		rgbPart(m, "CapString", V(6, 0.4, 0.4), c * CFrame.new(3, 1.1, 0), 255, 205, 60, CYL)
		rgbPart(m, "CapTassel", V(4, 1.2, 1.2), c * CFrame.new(6, -1, 0) * VERTICAL, 255, 205, 60, { Shape = CYLINDER, Material = NEON })
	end
	function GIANTS.balloons(m, c)
		for i, b in ipairs({ { 0, 4, 0, 255, 90, 150 }, { -3.4, 2, 2, 90, 200, 255 }, { 3.2, 1.8, 1.8, 255, 215, 70 }, { 0.4, 1, -3.6, 130, 235, 130 }, { -0.4, 7.4, 1.4, 200, 120, 255 } }) do
			rgbPart(m, "Balloon", V(5, 5, 5), c * CFrame.new(b[1], b[2], b[3]), b[4], b[5], b[6], ROUND)
			rgbPart(m, "BalloonString", V(0.2, 8, 0.2), c * CFrame.new(b[1] * 0.5, b[2] - 6, b[3] * 0.5) * CFrame.Angles(math.rad(b[3] * 3), 0, math.rad(-b[1] * 3)), 235, 235, 245)
			if i == 1 then
				rgbPart(m, "BalloonWeight", V(2.4, 1.6, 2.4), c * CFrame.new(0, -7, 0), 255, 200, 50)
			end
		end
	end

	local PROPS = {
		function(c) -- ряд шкафчиков
			for k = -1, 1 do
				local r, g, b = ({ 235, 70, 255 })[k + 2], ({ 80, 140, 190 })[k + 2], ({ 80, 240, 45 })[k + 2]
				rgbPart(decor, "Locker", V(3.6, 11, 3.8), c * CFrame.new(0, 5.5, k * 4), r, g, b)
				rgbPart(decor, "LockerVent", V(0.3, 1.6, 2.2), c * CFrame.new(-1.8, 9, k * 4), 45, 50, 75)
				rgbPart(decor, "LockerKnob", V(0.4, 1.4, 0.5), c * CFrame.new(-1.9, 5.4, k * 4 + 1.2), 255, 235, 150, GLOW)
			end
		end,
		function(c) -- парта со стулом
			rgbPart(decor, "TableTop", V(4.4, 0.5, 8), c * CFrame.new(-0.6, 4, 0), 240, 190, 120)
			for _, z in ipairs({ -3.4, 3.4 }) do
				rgbPart(decor, "TableLeg", V(3.6, 3.8, 0.4), c * CFrame.new(-0.6, 1.9, z), 70, 140, 230)
			end
			rgbPart(decor, "SchoolBook", V(1.8, 0.6, 2.4), c * CFrame.new(-0.6, 4.5, 1.6), 230, 70, 70)
			rgbPart(decor, "SchoolBook", V(1.7, 0.6, 2.2), c * CFrame.new(-0.5, 5.1, 1.5) * CFrame.Angles(0, math.rad(18), 0), 255, 200, 60)
			rgbPart(decor, "StoolSeat", V(2.6, 0.5, 3), c * CFrame.new(3, 2.6, 0), 240, 190, 120)
			rgbPart(decor, "StoolBack", V(0.5, 3.2, 3), c * CFrame.new(4.2, 4.6, 0), 240, 190, 120)
			rgbPart(decor, "StoolLeg", V(0.6, 2.4, 0.6), c * CFrame.new(3, 1.2, 0), 70, 140, 230)
		end,
		function(c) -- лабораторный стол с пробирками
			rgbPart(decor, "LabTable", V(5, 4, 11), c * CFrame.new(0, 2, 0), 245, 250, 255)
			rgbPart(decor, "LabTop", V(5.6, 0.5, 11.6), c * CFrame.new(0, 4.2, 0), 60, 70, 105)
			for k = -2, 2 do
				local r, g, b = ({ 255, 90, 110, 255, 190 })[k + 3], ({ 90, 230, 190, 220, 100 })[k + 3], ({ 180, 110, 255, 80, 255 })[k + 3]
				rgbPart(decor, "TestTube", V(2.4 + (k % 2), 1.3, 1.3), c * CFrame.new(-0.6, 5.8, k * 2) * VERTICAL, r, g, b, { Shape = CYLINDER, Material = NEON })
				rgbPart(decor, "TestRim", V(0.4, 1.7, 1.7), c * CFrame.new(-0.6, 7 + (k % 2) / 2, k * 2) * VERTICAL, 240, 250, 255, CYL)
			end
		end,
		function(c) -- баскетбольный щит
			rgbPart(decor, "HoopPole", V(1.2, 13, 1.2), c * CFrame.new(3, 6.5, 0), 70, 75, 100)
			rgbPart(decor, "HoopBoard", V(0.5, 6, 9), c * CFrame.new(2, 13, 0), 250, 250, 255)
			rgbPart(decor, "HoopSquare", V(0.6, 2.6, 3.6), c * CFrame.new(1.9, 12.4, 0), 235, 60, 60)
			for i = 0, 7 do
				local a = math.rad(i * 45)
				rgbPart(decor, "HoopRing", V(0.5, 0.5, 1.8), c * CFrame.new(-0.4, 11, 0) * CFrame.Angles(0, a, 0) * CFrame.new(2, 0, 0), 255, 110, 40, GLOW)
			end
			rgbPart(decor, "SpareBall", V(3, 3, 3), c * CFrame.new(-1.5, 1.5, 3.6), 245, 125, 35, ROUND)
		end,
		function(c) -- колонки и прожектор
			for _, z in ipairs({ -3.6, 3.6 }) do
				rgbPart(decor, "Speaker", V(5, 11, 5), c * CFrame.new(0, 5.5, z), 40, 38, 66)
				rgbPart(decor, "SpeakerBig", V(0.5, 4, 4), c * CFrame.new(-2.5, 3.4, z), 255, 90, 190, { Shape = CYLINDER, Material = NEON })
				rgbPart(decor, "SpeakerSmall", V(0.5, 2.4, 2.4), c * CFrame.new(-2.5, 8, z), 80, 220, 255, { Shape = CYLINDER, Material = NEON })
			end
			rgbPart(decor, "PartyLight", V(2.6, 2.6, 2.6), c * CFrame.new(0, 12.4, 0), 255, 230, 90, { Shape = BALL, Material = NEON })
		end,
	}

	return {
		Stages = STAGES,
		Giants = GIANTS,
		Props = PROPS,
		ZoneGiants = {
			{ "backpack", "books", "bell", "board" },
			{ "globe", "pencils", "books", "board" },
			{ "flask", "atom", "microscope", "board" },
			{ "ball", "trophy", "dumbbell", "board" },
			{ "disco", "cap", "balloons", "board" },
		},
		City = false, -- вместо небоскрёбов облака и на последней зоне
	}
end

return School
