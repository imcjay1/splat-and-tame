--!strict
-- The hub leaderboards (pass 9; Roblox runtime; rules in HubBoardLogic, data in Config.Achievements.boards).
--
--   * Mounts: any hub model tagged World.Tags.Leaderboard with attribute Board = "TopIncome", "TotalTames" or
--     "Rebirths" (Board = "HighestStage" stays LeaderboardService's). A SurfaceGui is drawn on its "Screen" part,
--     or on an invisible plate on its front face.
--   * Pages: each board turns through its pages every few seconds: "This server" (the players here now, no store),
--     "All time" (an OrderedDataStore, scores only rise) and, for tames, "This week" (a store per week, so it
--     resets on Monday with the weekly quests). A new player can always place on the server page.
--   * The top 3 rows show the player's avatar and the title they wear.
--   * Stores are read every 60 s and each player's score is written at most once a minute when it rose. A store
--     failure keeps the last good rows and backs the reads off; in Studio with no API access it probes once and
--     stays quiet. Nothing here can error into another system.

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Rules = require(Shared:WaitForChild("Logic"):WaitForChild("Achievements"))

local Bridge = require(script.Parent.SocialBridge)
local Logic = require(script.Parent.HubBoardLogic)

local HubBoards = {}

local A: any = Config.Achievements
local TEXT = Logic.TEXT
local TITLE_STORE = "HubTitles_v1" -- userId -> title id, so a top-3 player who is not here still shows their title

local INK = Color3.fromRGB(27, 29, 66)
local PAPER = Color3.fromRGB(255, 248, 234)
local WELL = Color3.fromRGB(243, 231, 206)
local GOLD = Color3.fromRGB(255, 201, 40)

type Face = { board: any, title: TextLabel, page: TextLabel, note: TextLabel, rows: { { frame: Frame, rank: TextLabel, avatar: ImageLabel, name: TextLabel, tag: TextLabel, score: TextLabel } } }

local started = false
local offline = false
local probed = false
local warned: { [string]: boolean } = {}
local stores: { [string]: OrderedDataStore } = {}
local titleStore: DataStore? = nil
local faces: { [Instance]: Face } = {}
local stored: { [string]: { Logic.Row } } = {} -- "<boardId>:<page>" -> last good rows
local lastWritten: { [Player]: { [string]: number } } = {}
local lastWriteAt: { [Player]: { [string]: number } } = {}
local live: { [Player]: { [string]: number } } = {} -- metric -> score, refreshed with the write loop
local names: { [number]: string } = {}
local titles: { [number]: string } = {}
local titleAsked: { [number]: boolean } = {}
local failures = 0

local function warnOnce(key: string, msg: string)
	if not warned[key] then
		warned[key] = true
		warn("Social: " .. msg)
	end
end

local function getStore(name: string): OrderedDataStore?
	if offline then
		return nil
	end
	local s = stores[name]
	if not s then
		local ok, res = pcall(function()
			return DataStoreService:GetOrderedDataStore(name)
		end)
		if not ok then
			warnOnce("store", "hub board store unavailable: " .. tostring(res))
			return nil
		end
		s = res :: OrderedDataStore
		stores[name] = s
	end
	-- Studio without API access: probe once, say so once, then stay quiet
	if RunService:IsStudio() and not probed then
		probed = true
		local ok, err = pcall(function()
			return (s :: OrderedDataStore):GetSortedAsync(false, 1):GetCurrentPage()
		end)
		if not ok then
			offline = true
			warnOnce("offline", "hub boards offline in Studio, no DataStore access (" .. tostring(err) .. ")")
			return nil
		end
	end
	return s
end

local function week(): number
	return Rules.weekOf(os.time())
end

------------------------------------------------------------------------ names and titles
local function nameOf(userId: number): string
	local cached = names[userId]
	if cached then
		return cached
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		names[userId] = p.DisplayName
		return p.DisplayName
	end
	names[userId] = "Player"
	task.spawn(function()
		local ok, n = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		if ok and type(n) == "string" then
			names[userId] = n
		end
	end)
	return names[userId]
end

-- The title a board row shows: the live attribute for a player who is here, else the last one they wore (asked
-- for once, in the background; the row fills in on the next redraw).
local function titleOf(userId: number): any?
	local p = Players:GetPlayerByUserId(userId)
	local id: any = if p then p:GetAttribute(World.PlayerAttributes.Title) else titles[userId]
	if not p and id == nil and not titleAsked[userId] and not offline then
		titleAsked[userId] = true
		task.spawn(function()
			local ok, v = pcall(function()
				titleStore = titleStore or DataStoreService:GetDataStore(TITLE_STORE)
				return (titleStore :: DataStore):GetAsync(tostring(userId))
			end)
			titles[userId] = if ok and type(v) == "string" then v else ""
		end)
	end
	if type(id) ~= "string" or id == "" then
		return nil
	end
	for _, t in A.titles do
		if t.id == id then
			return t
		end
	end
	return nil
end

local function rarityColour(rarity: string): Color3
	local r = Config.RarityById[rarity]
	local hex: number = if r and type(r.colour) == "number" then r.colour else 0xFFFFFF
	return Color3.fromRGB((hex // 65536) % 256, (hex // 256) % 256, hex % 256)
end

------------------------------------------------------------------------ drawing
local function label(parent: Instance, name: string, size: UDim2, pos: UDim2, align: Enum.TextXAlignment, colour: Color3, font: Enum.Font): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.TextXAlignment = align
	l.Font = font
	l.TextColor3 = colour
	l.TextScaled = true
	l.Text = ""
	l.Parent = parent
	return l
end

local function screenPart(model: Instance): BasePart?
	local named = model:FindFirstChild("Screen", true) or model:FindFirstChild("LeaderboardScreen", true)
	if named and named:IsA("BasePart") then
		return named
	end
	if model:IsA("BasePart") then
		return model
	end
	if not model:IsA("Model") then
		return nil
	end
	local _, size = model:GetBoundingBox()
	local plate = Instance.new("Part")
	plate.Name = "LeaderboardScreen"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.CastShadow = false
	plate.Transparency = 1
	plate.Size = Vector3.new(math.min(11, size.X * 0.78), 6.5, 0.1)
	plate.CFrame = model:GetPivot() * CFrame.new(0, size.Y * 0.34, -(size.Z / 2 + 0.06))
	plate.Parent = model
	return plate
end

local function buildFace(model: Instance, board: any)
	if faces[model] then
		return
	end
	local part = screenPart(model)
	if not part then
		warnOnce("screen:" .. model:GetFullName(), "hub board " .. model:GetFullName() .. " has no usable face")
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "HubBoardGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 100
	gui.LightInfluence = 0.05
	gui.Brightness = 1.4
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.MaxDistance = 250
	gui.Parent = part
	-- Paintbox: a paper face with the ink outline, a coloured slab for the title, rows as wells
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = PAPER
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = INK
	stroke.Thickness = 10
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = panel
	local slab = Instance.new("Frame")
	slab.Name = "Slab"
	slab.Size = UDim2.fromScale(1, 0.17)
	slab.BackgroundColor3 = GOLD
	slab.BorderSizePixel = 0
	slab.Parent = panel
	local title = label(slab, "Title", UDim2.fromScale(0.56, 0.8), UDim2.fromScale(0.04, 0.1), Enum.TextXAlignment.Left, INK, Enum.Font.FredokaOne)
	title.Text = TEXT.titles[board.id] or board.id
	local page = label(slab, "Page", UDim2.fromScale(0.34, 0.56), UDim2.fromScale(0.62, 0.22), Enum.TextXAlignment.Right, INK, Enum.Font.GothamBold)
	local rows = {}
	local n: number = A.boardRows
	local top, bottom = 0.19, 0.08
	local rowH = (1 - top - bottom) / n
	for i = 1, n do
		local f = Instance.new("Frame")
		f.Name = "Row" .. i
		f.Position = UDim2.fromScale(0.03, top + (i - 1) * rowH + rowH * 0.06)
		f.Size = UDim2.fromScale(0.94, rowH * 0.88)
		f.BackgroundColor3 = WELL
		f.BackgroundTransparency = if i <= A.boardTop then 0 else 0.55
		f.BorderSizePixel = 0
		f.Parent = panel
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.25, 0)
		corner.Parent = f
		local rank = label(f, "Rank", UDim2.fromScale(0.07, 0.8), UDim2.fromScale(0.01, 0.1), Enum.TextXAlignment.Center, INK, Enum.Font.FredokaOne)
		local avatar = Instance.new("ImageLabel")
		avatar.Name = "Avatar"
		avatar.BackgroundTransparency = 1
		avatar.Position = UDim2.fromScale(0.09, 0.04)
		avatar.Size = UDim2.fromScale(0.07, 0.92)
		avatar.ScaleType = Enum.ScaleType.Fit
		avatar.Visible = false
		avatar.Parent = f
		local name = label(f, "Name", UDim2.fromScale(0.42, 0.56), UDim2.fromScale(0.17, 0.04), Enum.TextXAlignment.Left, INK, Enum.Font.GothamBold)
		local tag = label(f, "TitleTag", UDim2.fromScale(0.42, 0.36), UDim2.fromScale(0.17, 0.6), Enum.TextXAlignment.Left, INK, Enum.Font.FredokaOne)
		local tagStroke = Instance.new("UIStroke")
		tagStroke.Color = INK
		tagStroke.Thickness = 2
		tagStroke.Parent = tag
		local score = label(f, "Score", UDim2.fromScale(0.36, 0.7), UDim2.fromScale(0.62, 0.15), Enum.TextXAlignment.Right, INK, Enum.Font.FredokaOne)
		rows[i] = { frame = f, rank = rank, avatar = avatar, name = name, tag = tag, score = score }
	end
	local note = label(panel, "Note", UDim2.fromScale(0.94, 0.055), UDim2.fromScale(0.03, 0.935), Enum.TextXAlignment.Center, INK, Enum.Font.GothamBold)
	note.TextTransparency = 0.3
	faces[model] = { board = board, title = title, page = page, note = note, rows = rows }
	model.Destroying:Once(function()
		faces[model] = nil
	end)
end

local function liveRows(metric: string): { Logic.Row }
	local out: { Logic.Row } = {}
	for player, m in live do
		if player.Parent ~= nil and (m[metric] or 0) > 0 then
			table.insert(out, { userId = player.UserId, score = m[metric] })
		end
	end
	return out
end

local function rowsFor(board: any, page: string): ({ Logic.Row }, string)
	local limit: number = A.boardRows
	if page == "Server" then
		return Logic.serverRows(liveRows(board.metric), limit), ""
	end
	local metric: string = if page == "Week" then board.weekMetric else board.metric
	local key = board.id .. ":" .. page
	local note = if page == "Week" then TEXT.weekNote elseif offline then TEXT.offline else ""
	return Logic.merge(stored[key], liveRows(metric), limit), note
end

local function draw(face: Face, page: string)
	local board = face.board
	local rows, note = rowsFor(board, page)
	local metric: string = if page == "Week" then board.weekMetric else board.metric
	face.page.Text = TEXT.pages[page] or page
	for i, line in face.rows do
		local r = rows[i]
		if not r then
			line.frame.Visible = false
			continue
		end
		line.frame.Visible = true
		line.rank.Text = tostring(i)
		line.score.Text = Logic.scoreText(if metric == "weekTames" then "tames" else metric, r.score)
		local top = i <= A.boardTop
		local title = if top then titleOf(r.userId) else nil
		line.avatar.Visible = top
		if top then
			line.avatar.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", r.userId)
		end
		line.name.Text = nameOf(r.userId)
		-- with no title the name takes the whole row height
		line.name.Size = UDim2.fromScale(if top then 0.42 else 0.5, if title then 0.56 else 0.8)
		line.name.Position = UDim2.fromScale(if top then 0.17 else 0.09, if title then 0.04 else 0.1)
		line.tag.Visible = title ~= nil
		if title then
			line.tag.Text = title.name
			line.tag.TextColor3 = rarityColour(title.rarity)
		end
	end
	face.note.Text = if #rows == 0 then TEXT.empty else note
end

local function drawAll()
	local clock = os.clock()
	for _, face in faces do
		local ok, err = pcall(draw, face, Logic.pageAt(face.board.pages, clock, A.boardPageSeconds))
		if not ok then
			warnOnce("draw", "hub board draw failed: " .. tostring(err))
		end
	end
end

------------------------------------------------------------------------ store reads and writes
local function readAll(): boolean
	local okAll = true
	for _, board in A.boards do
		for _, page in board.pages do
			if page ~= "Server" then
				local s = getStore(Logic.storeName(board.store, page, week()))
				if not s then
					okAll = false
					continue
				end
				local ok, res = pcall(function()
					return s:GetSortedAsync(false, A.boardRows * 2):GetCurrentPage()
				end)
				if ok then
					local entries: { Logic.Entry } = {}
					for _, e in res :: any do
						table.insert(entries, { key = tostring(e.key), value = e.value })
					end
					stored[board.id .. ":" .. page] = Logic.rows(entries, A.boardRows)
				else
					okAll = false
					warnOnce("read", "hub board read failed: " .. tostring(res))
				end
			end
		end
	end
	return okAll
end

local function writeOne(player: Player, board: any, page: string, score: number, force: boolean)
	local name = Logic.storeName(board.store, page, week())
	local w, at = lastWritten[player], lastWriteAt[player]
	if not w or not at or not Logic.shouldWrite(w[name], score, at[name], os.clock(), A.boardWriteGapSeconds, force) then
		return
	end
	local s = getStore(name)
	if not s then
		return
	end
	at[name] = os.clock() -- set first so a slow write is not repeated by the next tick
	local ok, err = pcall(function()
		s:UpdateAsync(tostring(player.UserId), function(old: any)
			return Logic.keepHighest(old, score)
		end)
	end)
	if ok then
		w[name] = score
	else
		warnOnce("write", "hub board write failed: " .. tostring(err))
	end
end

-- Reads a player's scores from their save (and their income from Economy), keeps the weekly baseline on this
-- week, and writes whatever rose.
local function sample(player: Player, force: boolean)
	local d = Bridge.data(player)
	if not d then
		return
	end
	local tames: number = if type(d.stats) == "table" and type(d.stats.tames) == "number" then d.stats.tames else 0
	local _, changed = Rules.weekBaseline(d.weekBoard, week(), tames)
	if changed then
		Bridge.mutate(player, {}, function(data: any)
			local fresh = Rules.weekBaseline(data.weekBoard, week(), tames)
			data.weekBoard = fresh
			return true
		end)
		d = Bridge.data(player) or d
	end
	local m = Rules.metrics(d, Bridge.incomePerSecond(player))
	local scores: { [string]: number } = {}
	for _, board in A.boards do
		scores[board.metric] = Rules.boardScore(board.metric, m)
		if board.weekMetric then
			scores[board.weekMetric] = Rules.boardScore(board.weekMetric, m)
		end
	end
	live[player] = scores
	for _, board in A.boards do
		for _, page in board.pages do
			if page == "AllTime" then
				writeOne(player, board, page, scores[board.metric], force)
			elseif page == "Week" then
				writeOne(player, board, page, scores[board.weekMetric], force)
			end
		end
	end
end

-- Remembers the title a player wears, so their row on an all-time board shows it when they are not here.
local savedTitle: { [Player]: string } = {}
local function saveTitle(player: Player)
	local id = player:GetAttribute(World.PlayerAttributes.Title)
	if type(id) ~= "string" or savedTitle[player] == id or offline then
		return
	end
	savedTitle[player] = id
	task.spawn(function()
		pcall(function()
			local store: DataStore = titleStore or DataStoreService:GetDataStore(TITLE_STORE)
			titleStore = store
			store:SetAsync(tostring(player.UserId), id)
		end)
	end)
end

------------------------------------------------------------------------ start
function HubBoards.start()
	if started then
		return
	end
	started = true

	local boardById: { [string]: any } = {}
	for _, b in A.boards do
		boardById[b.id] = b
	end
	local function hook(inst: Instance)
		local function try()
			local b = boardById[inst:GetAttribute("Board") :: any]
			if b then
				buildFace(inst, b)
			end
		end
		try()
		inst:GetAttributeChangedSignal("Board"):Connect(try)
	end
	for _, m in CollectionService:GetTagged(World.Tags.Leaderboard) do
		hook(m)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.Leaderboard):Connect(hook)

	local function onPlayer(player: Player)
		lastWritten[player], lastWriteAt[player] = {}, {}
		task.spawn(function()
			if not Bridge.waitForData(player) or player.Parent == nil then
				return
			end
			while player.Parent ~= nil do
				local ok, err = pcall(sample, player, false)
				if not ok then
					warnOnce("sample", "hub board sample failed: " .. tostring(err))
				end
				saveTitle(player)
				task.wait(10)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		pcall(sample, player, true)
		live[player], lastWritten[player], lastWriteAt[player], savedTitle[player] = nil, nil, nil, nil
	end)

	-- the faces: redrawn every second or so (page turns, joins, scores rising need no store read)
	task.spawn(function()
		while true do
			drawAll()
			task.wait(2)
		end
	end)
	-- the stores: read every Config.Achievements.boardRefreshSeconds
	task.spawn(function()
		task.wait(6)
		while true do
			if next(faces) ~= nil then
				failures = if readAll() then 0 else failures + 1
			end
			task.wait(Logic.nextDelay(A.boardRefreshSeconds, failures))
		end
	end)
end

return HubBoards
