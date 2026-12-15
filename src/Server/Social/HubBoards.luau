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
local AloneLogic = require(Shared:WaitForChild("Logic"):WaitForChild("Alone"))

local HubBoards = {}

local A: any = Config.Achievements
local TEXT = Logic.TEXT
local TITLE_STORE = "HubTitles_v1" -- userId -> title id, so a top-3 player who is not here still shows their title

local Icons7 = require(Shared:WaitForChild("Ui"):WaitForChild("Icons7")) :: any

local function hex(n: number): Color3
	return Color3.fromRGB((n // 65536) % 256, (n // 256) % 256, n % 256)
end

-- Paintbox (the values of Client/UI/Theme7, which the server cannot require)
local INK = hex(0x1B1D42)
local INK_SOFT = hex(0x4A4F7A)
local PAPER = hex(0xFFF8EA)
local CARD = hex(0xFFFFFF)
local WELL = hex(0xF3E7CE)
local WHITE = hex(0xFFFFFF)
local MEDALS = { { hex(0xFFC928), hex(0xB86E00) }, { hex(0xC7CBDD), hex(0x555A7A) }, { hex(0xFF8A1F), hex(0xA84300) } } -- gold, silver, bronze: fill, edge
local HEAD = Enum.Font.FredokaOne
local BODY = Enum.Font.GothamBold

type BigLine = { frame: Frame, medal: Frame, rank: TextLabel, avatar: ImageLabel, name: TextLabel, tag: Frame, tagText: TextLabel, score: TextLabel, open: TextLabel, rects: Logic.BigRow }
type SmallLine = { frame: Frame, rank: TextLabel, name: TextLabel, score: TextLabel }
type Face = {
	board: any, layout: Logic.BoardLayout, note: TextLabel,
	big: { BigLine }, small: { SmallLine }, hint: Frame, empty: Frame, footer: Frame, marks: { Frame }, markText: { TextLabel },
	shown: string?,
}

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

-- A title is drawn on an ink plate, so it takes its rarity's on-dark tone.
local function rarityColour(rarity: string): Color3
	return hex(Logic.ON_DARK[rarity] or 0xFFFFFF)
end

------------------------------------------------------------------------ drawing
-- Everything is placed in real pixels on a canvas sized from the mount (SurfaceGui PixelsPerStud), by
-- HubBoardLogic.layout. Text has a fixed size and only shrinks when a long name would not fit its box.
local function place(inst: GuiObject, r: Logic.Rect, origin: Logic.Rect?)
	local ox: number, oy: number = if origin then origin.x else 0, if origin then origin.y else 0
	inst.Position = UDim2.fromOffset(r.x - ox, r.y - oy)
	inst.Size = UDim2.fromOffset(r.w, r.h)
end

local function frame(parent: Instance, name: string, colour: Color3, radius: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = colour
	f.BorderSizePixel = 0
	f.Parent = parent
	if radius then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, radius)
		c.Parent = f
	end
	return f
end

local function outline(inst: Instance, thickness: number, colour: Color3?)
	local s = Instance.new("UIStroke")
	s.Color = colour or INK
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
end

local function label(parent: Instance, name: string, size: number, align: Enum.TextXAlignment, colour: Color3, font: Enum.Font): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.TextXAlignment = align
	l.Font = font
	l.TextColor3 = colour
	l.TextScaled = true -- capped below: the text is `size` px and only shrinks to fit a long name
	l.Text = ""
	l.Parent = parent
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = math.clamp(size, 8, 100)
	cap.MinTextSize = math.min(12, math.clamp(size, 8, 100))
	cap.Parent = l
	return l
end

local function image(parent: Instance, name: string, id: string): ImageLabel
	local i = Instance.new("ImageLabel")
	i.Name = name
	i.BackgroundTransparency = 1
	i.ScaleType = Enum.ScaleType.Fit
	i.Image = id
	i.Parent = parent
	return i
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
	local old = part:FindFirstChild("HubBoardGui")
	if old then
		old:Destroy()
	end
	local pps = Logic.pixelsPerStud(part.Size.Y)
	local w, h = math.floor(part.Size.X * pps), math.floor(part.Size.Y * pps)
	local L = Logic.layout(w, h, A.boardRows)
	local look = Logic.LOOK[board.id] or Logic.LOOK.TotalTames
	local iconId: string = Icons7.ids[look.icon] or ""
	local headInk = if look.ink then INK else WHITE

	local gui = Instance.new("SurfaceGui")
	gui.Name = "HubBoardGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pps
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.MaxDistance = 300
	gui.Parent = part

	-- the sign: paper with the ink outline
	local panel = frame(gui, "Panel", PAPER)
	panel.Size = UDim2.fromOffset(w, h)
	panel.ClipsDescendants = true
	local edge = frame(gui, "Outline", PAPER)
	edge.BackgroundTransparency = 1
	edge.Size = UDim2.fromOffset(w, h)
	edge.ZIndex = 20
	outline(edge, L.border)

	-- header band in the board's colour: icon, title, and a note on the right (the weekly reset)
	local band = frame(panel, "Header", hex(look.base))
	place(band, L.header)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(hex(look.top), hex(look.base))
	grad.Parent = band
	band.BackgroundColor3 = WHITE
	local under = frame(panel, "HeaderEdge", hex(look.edge))
	under.Position = UDim2.fromOffset(0, L.header.h)
	under.Size = UDim2.fromOffset(w, math.max(4, math.floor(L.border * 0.8)))
	local icon = image(band, "Icon", iconId)
	place(icon, L.icon)
	local title = label(band, "Title", L.titleSize, Enum.TextXAlignment.Left, headInk, HEAD)
	place(title, L.title)
	title.Text = TEXT.titles[board.id] or board.id
	if not look.ink then
		local s = Instance.new("UIStroke")
		s.Color = hex(look.edge)
		s.Thickness = math.max(2, math.floor(L.titleSize * 0.06))
		s.Parent = title
	end
	local note = label(band, "Note", L.noteSize, Enum.TextXAlignment.Right, headInk, BODY)
	place(note, L.note)

	-- the podium: three large rows
	local big: { BigLine } = {}
	for i, r in L.podium do
		local f = frame(panel, "Top" .. i, CARD, math.floor(r.rect.h * 0.2))
		place(f, r.rect)
		outline(f, math.max(3, math.floor(L.border * 0.5)))
		local medal = frame(f, "Medal", MEDALS[i][1], r.medal.w)
		place(medal, r.medal, r.rect)
		outline(medal, math.max(3, math.floor(L.border * 0.45)), MEDALS[i][2])
		local rank = label(medal, "Rank", math.floor(r.medal.h * 0.62), Enum.TextXAlignment.Center, INK, HEAD)
		rank.Size = UDim2.fromScale(1, 0.8)
		rank.Position = UDim2.fromScale(0, 0.1)
		rank.Text = tostring(i)
		local avatar = image(f, "Avatar", "")
		place(avatar, r.avatar, r.rect)
		avatar.BackgroundTransparency = 0
		avatar.BackgroundColor3 = WELL
		local ac = Instance.new("UICorner")
		ac.CornerRadius = UDim.new(0, math.floor(r.avatar.h * 0.22))
		ac.Parent = avatar
		outline(avatar, math.max(2, math.floor(L.border * 0.4)))
		local name = label(f, "Name", r.nameSize, Enum.TextXAlignment.Left, INK, HEAD)
		place(name, r.name, r.rect)
		-- the title: an ink plate with the title in its rarity colour
		local tag = frame(f, "TitleTag", INK, math.floor(r.tag.h * 0.35))
		place(tag, r.tag, r.rect)
		local tagText = label(tag, "Text", r.tagSize, Enum.TextXAlignment.Center, WHITE, HEAD)
		tagText.Size = UDim2.new(1, -math.floor(r.tag.h * 0.5), 0.86, 0)
		tagText.Position = UDim2.new(0, math.floor(r.tag.h * 0.25), 0.07, 0)
		local score = label(f, "Score", r.scoreSize, Enum.TextXAlignment.Right, INK, HEAD)
		place(score, r.score, r.rect)
		-- an open spot: the medal and an invitation, so a short list is never a blank panel
		local open = label(f, "Open", r.tagSize + 4, Enum.TextXAlignment.Left, INK_SOFT, BODY)
		open.Position = UDim2.fromOffset(r.avatar.x - r.rect.x, r.nameAlone.y - r.rect.y)
		open.Size = UDim2.fromOffset(r.rect.w - (r.avatar.x - r.rect.x) - 12, r.nameAlone.h)
		open.Text = TEXT.open
		big[i] = { frame = f, medal = medal, rank = rank, avatar = avatar, name = name, tag = tag, tagText = tagText, score = score, open = open, rects = r }
	end

	-- rows 4 and on, in two columns
	local small: { SmallLine } = {}
	for i, r in L.small do
		local f = frame(panel, "Row" .. (i + 3), WELL, math.floor(r.rect.h * 0.3))
		place(f, r.rect)
		local rank = label(f, "Rank", r.textSize, Enum.TextXAlignment.Center, INK_SOFT, HEAD)
		place(rank, r.rank, r.rect)
		rank.Text = tostring(i + 3)
		local name = label(f, "Name", r.textSize, Enum.TextXAlignment.Left, INK, BODY)
		place(name, r.name, r.rect)
		local score = label(f, "Score", r.textSize, Enum.TextXAlignment.Right, INK, HEAD)
		place(score, r.score, r.rect)
		small[i] = { frame = f, rank = rank, name = name, score = score }
	end
	-- a short list: where rows 4 and on would be, how to get on the board
	local hint = frame(panel, "Hint", WELL, math.floor(L.smallArea.h * 0.12))
	place(hint, L.smallArea)
	local hintIcon = image(hint, "Icon", iconId)
	local hi = math.floor(L.smallArea.h * 0.6)
	hintIcon.AnchorPoint = Vector2.new(0, 0.5)
	hintIcon.Position = UDim2.new(0, math.floor(L.smallArea.h * 0.2), 0.5, 0)
	hintIcon.Size = UDim2.fromOffset(hi, hi)
	local hintText = label(hint, "Text", L.hintSize, Enum.TextXAlignment.Left, INK, HEAD)
	hintText.Position = UDim2.new(0, math.floor(L.smallArea.h * 0.3) + hi, 0.2, 0)
	hintText.Size = UDim2.new(1, -(math.floor(L.smallArea.h * 0.5) + hi), 0.6, 0)
	hintText.Text = TEXT.hint[board.id] or ""

	-- the empty state: a big icon on a sunburst disc, the headline, what to do
	local empty = frame(panel, "Empty", PAPER)
	place(empty, L.body)
	local disc = frame(empty, "Disc", hex(look.top), L.emptyIcon.w)
	place(disc, L.emptyIcon, L.body)
	outline(disc, math.max(4, math.floor(L.border * 0.7)))
	local bigIcon = image(disc, "Icon", iconId)
	bigIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	bigIcon.Position = UDim2.fromScale(0.5, 0.5)
	bigIcon.Size = UDim2.fromScale(0.7, 0.7)
	local emptyTitle = label(empty, "Title", L.emptyTitleSize, Enum.TextXAlignment.Center, INK, HEAD)
	place(emptyTitle, L.emptyTitle, L.body)
	emptyTitle.Text = TEXT.emptyTitle
	local emptyLine = label(empty, "Line", L.emptyLineSize, Enum.TextXAlignment.Center, INK_SOFT, BODY)
	place(emptyLine, L.emptyLine, L.body)
	emptyLine.Text = TEXT.emptyLine[board.id] or TEXT.empty

	-- footer: a dot for each page, the one showing as an ink pill with its name
	local footer = frame(panel, "Pages", PAPER)
	footer.BackgroundTransparency = 1
	place(footer, L.footer)
	local marks: { Frame } = {}
	local markText: { TextLabel } = {}
	for i, page in board.pages do
		local m = frame(footer, "Page" .. page, INK, L.pill.h)
		m.AnchorPoint = Vector2.new(0, 0.5)
		local tl = label(m, "Text", L.pillSize, Enum.TextXAlignment.Center, WHITE, HEAD)
		tl.Size = UDim2.new(1, -L.pill.h, 0.8, 0)
		tl.Position = UDim2.new(0, math.floor(L.pill.h / 2), 0.1, 0)
		tl.Text = TEXT.pages[page] or page
		marks[i], markText[i] = m, tl
	end

	faces[model] = { board = board, layout = L, note = note, big = big, small = small, hint = hint, empty = empty, footer = footer, marks = marks, markText = markText }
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
	local note = if page == "Week" then TEXT.weekNote else ""
	return Logic.merge(stored[key], liveRows(metric), limit), note
end

local function draw(face: Face, page: string)
	local board = face.board
	local L = face.layout
	local rows, note = rowsFor(board, page)
	local metric: string = if page == "Week" then board.weekMetric else board.metric
	local scoreMetric = if metric == "weekTames" then "tames" else metric
	face.note.Text = note

	-- footer marks
	local active = table.find(board.pages, page) or 1
	for i, mark in Logic.dots(#board.pages, active, L.footer.w, L.dot, L.dotGap, L.pill.w) do
		local m = face.marks[i]
		m.Position = UDim2.new(0, mark.x, 0.5, 0)
		m.Size = UDim2.fromOffset(mark.w, if mark.on then L.pill.h else L.dot)
		m.BackgroundColor3 = if mark.on then INK else WELL
		m.BackgroundTransparency = 0
		face.markText[i].Visible = mark.on
	end

	local none = #rows == 0
	face.empty.Visible = none
	face.hint.Visible = not none and #rows <= 3
	for i, line in face.big do
		local r = rows[i]
		line.frame.Visible = not none
		local has = r ~= nil
		line.avatar.Visible, line.name.Visible, line.score.Visible = has, has, has
		line.open.Visible = not has
		line.frame.BackgroundColor3 = if has then CARD else WELL
		line.frame.BackgroundTransparency = if has then 0 else 0.35
		line.tag.Visible = false
		if r then
			local title = titleOf(r.userId)
			line.avatar.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", r.userId)
			line.name.Text = nameOf(r.userId)
			line.score.Text = Logic.scoreText(scoreMetric, r.score)
			-- with no title the name sits in the middle of the row
			place(line.name, if title then line.rects.name else line.rects.nameAlone, line.rects.rect)
			if title then
				line.tag.Visible = true
				line.tagText.Text = title.name
				line.tagText.TextColor3 = rarityColour(title.rarity)
			end
		end
	end
	for i, line in face.small do
		local r = rows[i + 3]
		line.frame.Visible = r ~= nil
		if r then
			line.name.Text = nameOf(r.userId)
			line.score.Text = Logic.scoreText(scoreMetric, r.score)
		end
	end
end

local function drawAll()
	local clock = os.clock()
	-- pass 10: a server of three or fewer shows only the all-time global tops (the ordered stores, cached), so the
	-- boards are never a short list of the one or two players here
	local mode = AloneLogic.boardMode(#Players:GetPlayers(), Config.Alone)
	for _, face in faces do
		-- with no DataStore (Studio) the board stays on "This server", drawn from the players here
		local pages = AloneLogic.pagesFor(Logic.pagesShown(face.board.pages, offline), mode)
		local ok, err = pcall(draw, face, Logic.pageAt(pages, clock, A.boardPageSeconds))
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
			local every = A.boardRefreshSeconds
			if AloneLogic.boardMode(#Players:GetPlayers(), Config.Alone) == "Global" then
				every = math.max(every, Config.Alone.boards.refreshSeconds) -- small server: read the tops every 5 minutes
			end
			task.wait(Logic.nextDelay(every, failures))
		end
	end)
end

return HubBoards
