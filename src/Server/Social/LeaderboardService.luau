--!strict
-- Highest-stage leaderboard and leaderstats (Stage, Rebirths). Roblox runtime; the rules are LeaderboardLogic.
--
--   * leaderstats: a "leaderstats" folder per player with Stage and Rebirths IntValues, refreshed every 2 s from the
--     saved data (read-only through DataService.get).
--   * OrderedDataStore "HighestStage_v1": one packed score per player (stage * 1000 + rebirths), written when it rises
--     (at most once a minute, and once more when the player leaves), never lowered.
--   * Board: the hub model tagged Leaderboard with attribute Board = "HighestStage". A SurfaceGui is drawn on it and
--     redrawn every few minutes. A DataStore failure keeps the last good rows on the board and backs the refresh off;
--     it never errors into other systems.

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Contracts = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts")
local World = require(Contracts:WaitForChild("World"))

local DataService = require(script.Parent.Parent:WaitForChild("Data"):WaitForChild("DataService"))
local Logic = require(script.Parent.LeaderboardLogic)

local LeaderboardService = {}

local STORE_NAME = "HighestStage_v1"
local BOARD_NAME = "HighestStage"
local STAGE_WORD = "Stage"

local store: OrderedDataStore? = nil
local started = false
local lastWritten: { [Player]: number } = {}
local lastWriteAt: { [Player]: number } = {}
local lastGood: { Logic.Row }? = nil
local names: { [number]: string } = {}
local boards: { [Instance]: { gui: SurfaceGui, rows: { { left: TextLabel, right: TextLabel } }, status: TextLabel } } = {}
local failures = 0
local probed = false -- Studio only: the one probe of the ordered store has run
local offline = false -- the probe failed: no store call is made for the rest of the session (no repeating 502s)
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, msg: string)
	if not warned[key] then
		warned[key] = true
		warn("Social: " .. msg)
	end
end

local function getStore(): OrderedDataStore?
	if offline then
		return nil
	end
	if store then
		return store
	end
	local ok, res = pcall(function()
		return DataStoreService:GetOrderedDataStore(STORE_NAME)
	end)
	if ok then
		store = res :: OrderedDataStore
	else
		warnOnce("store", "ordered store unavailable: " .. tostring(res))
		return nil
	end
	-- Studio without API access: probe once, say so once, then stay quiet (the way StoreAdapter does)
	if Logic.shouldProbe(RunService:IsStudio(), probed) then
		probed = true
		local probeOk, probeErr = pcall(function()
			return (store :: OrderedDataStore):GetSortedAsync(false, 1):GetCurrentPage()
		end)
		if not probeOk then
			offline = true
			store = nil
			warnOnce("offline", "leaderboard offline in Studio, no DataStore access (" .. tostring(probeErr) .. ")")
		end
	end
	return store
end

------------------------------------------------------------------------ leaderstats
local function ensureStats(player: Player): (IntValue, IntValue)
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
	end
	local function value(name: string): IntValue
		local v = (folder :: Instance):FindFirstChild(name)
		if not v then
			v = Instance.new("IntValue")
			v.Name = name
			v.Parent = folder
		end
		return v :: IntValue
	end
	return value("Stage"), value("Rebirths")
end

------------------------------------------------------------------------ writes
-- One UpdateAsync with a small retry. Returns true when stored.
local function write(player: Player, score: number): boolean
	local s = getStore()
	if not s then
		return false
	end
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			s:UpdateAsync(tostring(player.UserId), function(old: any)
				return Logic.merge(old, score)
			end)
		end)
		if ok then
			return true
		end
		warnOnce("write", "leaderboard write failed: " .. tostring(err))
		if attempt < 3 then
			task.wait(2 ^ attempt)
		end
	end
	return false
end

local function maybeWrite(player: Player, force: boolean)
	local data = DataService.get(player)
	if not data then
		return
	end
	local stage, rebirths = Logic.stats(data)
	local score = Logic.encode(stage, rebirths)
	if Logic.shouldWrite(lastWritten[player], score, lastWriteAt[player], os.clock(), force) then
		lastWriteAt[player] = os.clock() -- set first so a slow write is not repeated by the next tick
		if write(player, score) then
			lastWritten[player] = score
		end
	end
end

------------------------------------------------------------------------ board drawing
local INK = Color3.fromRGB(32, 26, 22) -- panel behind the text: the face never depends on the colour of the part under it
local CREAM = Color3.fromRGB(255, 243, 214)
local GOLD = Color3.fromRGB(242, 184, 75)

local function textLabel(parent: Instance, name: string, size: UDim2, pos: UDim2, align: Enum.TextXAlignment, bold: boolean): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.TextXAlignment = align
	l.Font = if bold then Enum.Font.FredokaOne else Enum.Font.GothamBold
	l.TextColor3 = if bold then GOLD else CREAM
	l.TextStrokeColor3 = Color3.new(0, 0, 0)
	l.TextStrokeTransparency = 0.6
	l.TextScaled = true
	l.Text = ""
	l.Parent = parent
	return l
end

-- Where the face goes: a part of the model called "LeaderboardScreen" if the art has one, else an invisible plate
-- on the front face (H_Leaderboard's plate socket: 11 x 6.5 studs, centred 4.75 up, model pivot at bottom centre).
local function screenPart(model: Instance): BasePart?
	local named = model:FindFirstChild("Screen", true) or model:FindFirstChild("LeaderboardScreen", true)
	if named and named:IsA("BasePart") then
		return named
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

local nameOf: (number) -> string -- defined below; buildBoard uses it for the saved rows
local drawBoard: (any, { Logic.Row }, string) -> () -- defined below, after nameOf

local function buildBoard(model: Instance)
	if boards[model] then
		return
	end
	local part = screenPart(model)
	if not part then
		warnOnce("screen:" .. model:GetFullName(), "leaderboard " .. model:GetFullName() .. " has no usable face")
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BoardGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 100 -- 11 x 6.5 studs: 1100 x 650 px, so ten rows stay about 50 px tall
	gui.LightInfluence = 0.05
	gui.Brightness = 1.6
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.MaxDistance = 250
	gui.Parent = part
	local backing = Instance.new("Frame")
	backing.Name = "Panel"
	backing.Size = UDim2.fromScale(1, 1)
	backing.BackgroundColor3 = INK
	backing.BorderSizePixel = 0
	backing.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 6
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = backing
	local title = textLabel(backing, "Title", UDim2.fromScale(0.9, 0.14), UDim2.fromScale(0.05, 0.02), Enum.TextXAlignment.Center, true)
	title.Text = "Highest Stage"
	local rows: { { left: TextLabel, right: TextLabel } } = {}
	local rowH = 0.068
	for i = 1, Logic.ROWS do
		local y = 0.18 + (i - 1) * (rowH + 0.004)
		rows[i] = {
			left = textLabel(backing, "Name" .. i, UDim2.fromScale(0.58, rowH), UDim2.fromScale(0.06, y), Enum.TextXAlignment.Left, false),
			right = textLabel(backing, "Stage" .. i, UDim2.fromScale(0.3, rowH), UDim2.fromScale(0.64, y), Enum.TextXAlignment.Right, false),
		}
	end
	local status = textLabel(backing, "Status", UDim2.fromScale(0.9, 0.06), UDim2.fromScale(0.05, 0.915), Enum.TextXAlignment.Center, false)
	status.TextTransparency = 0.35
	boards[model] = { gui = gui, rows = rows, status = status }
	model.Destroying:Once(function()
		boards[model] = nil
	end)
	status.Text = "Loading..."
	task.spawn(function()
		local b = boards[model]
		if b then
			drawBoard(b, lastGood or {}, if lastGood then "" else "Loading...")
		end
	end)
end

function nameOf(userId: number): string
	local cached = names[userId]
	if cached then
		return cached
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		names[userId] = p.Name
		return p.Name
	end
	local ok, n = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	names[userId] = if ok and type(n) == "string" then n else "Player"
	return names[userId]
end

-- The players in this server, from their leaderstats (kept fresh every 2 s by onPlayer): the board shows them even when the
-- store is empty, offline or failing, so it is never a blank face.
local function liveRows(): { Logic.Live }
	local out: { Logic.Live } = {}
	for _, p in Players:GetPlayers() do
		local ls = p:FindFirstChild("leaderstats")
		local st = ls and ls:FindFirstChild("Stage")
		local rb = ls and ls:FindFirstChild("Rebirths")
		if st and st:IsA("IntValue") and st.Value > 0 then
			table.insert(out, { userId = p.UserId, stage = st.Value, rebirths = if rb and rb:IsA("IntValue") then rb.Value else 0 })
		end
	end
	return out
end

function drawBoard(b: any, rows: { Logic.Row }, status: string)
	local merged = Logic.mergeRows(rows, liveRows(), Logic.ROWS)
	for i, line in b.rows do
		local r = merged[i]
		if r then
			line.left.Text, line.right.Text = Logic.rowText(r, nameOf(r.userId), STAGE_WORD)
		else
			line.left.Text, line.right.Text = "", ""
		end
	end
	b.status.Text = if #merged == 0 and status == "" then Logic.EMPTY_NOTE else status
end

local lastStatus = ""
local function paint(rows: { Logic.Row }, status: string)
	lastStatus = status
	for _, b in boards do
		drawBoard(b, rows, status)
	end
end

-- One refresh. Returns true when the store answered.
local function refresh(): boolean
	local s = getStore()
	if not s then
		if offline then
			paint({}, Logic.OFFLINE_NOTE)
		end
		return false
	end
	local ok, res = pcall(function()
		local pages = s:GetSortedAsync(false, Logic.ROWS * 2) -- a few spare for junk keys
		return pages:GetCurrentPage()
	end)
	if not ok then
		warnOnce("read", "leaderboard read failed: " .. tostring(res))
		if lastGood then
			paint(lastGood, "Last update shown")
		else
			paint({}, "Board is resting. Back soon.")
		end
		return false
	end
	local entries: { Logic.Entry } = {}
	for _, e in res :: any do
		table.insert(entries, { key = tostring(e.key), value = e.value })
	end
	lastGood = Logic.rows(entries, Logic.ROWS)
	paint(lastGood, "")
	return true
end

------------------------------------------------------------------------ start
function LeaderboardService.start()
	if started then
		return
	end
	started = true

	local function onPlayer(player: Player)
		task.spawn(function()
			local data = DataService.waitForData(player)
			if not data or player.Parent == nil then
				return
			end
			local stage, rebirths = ensureStats(player)
			while player.Parent ~= nil do
				local d = DataService.get(player)
				if d then
					local st, rb = Logic.stats(d)
					if stage.Value ~= st then
						stage.Value = st
					end
					if rebirths.Value ~= rb then
						rebirths.Value = rb
					end
					maybeWrite(player, false)
				end
				task.wait(2)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
	Players.PlayerRemoving:Connect(function(player)
		maybeWrite(player, true)
		lastWritten[player] = nil
		lastWriteAt[player] = nil
	end)
	game:BindToClose(function()
		if RunService:IsStudio() then
			return
		end
		for _, p in Players:GetPlayers() do
			maybeWrite(p, true)
		end
	end)

	local function hook(inst: Instance)
		if inst:GetAttribute("Board") == BOARD_NAME then
			buildBoard(inst)
		else
			inst:GetAttributeChangedSignal("Board"):Once(function()
				if inst:GetAttribute("Board") == BOARD_NAME then
					buildBoard(inst)
				end
			end)
		end
	end
	for _, m in CollectionService:GetTagged(World.Tags.Leaderboard) do
		hook(m)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.Leaderboard):Connect(hook)

	task.spawn(function()
		while true do
			task.wait(10) -- joins and stage ups show without a store read
			paint(lastGood or {}, lastStatus)
		end
	end)

	task.spawn(function()
		task.wait(5) -- let the world and the boards appear
		while true do
			if refresh() then
				failures = 0
			else
				failures += 1
			end
			task.wait(if offline then Logic.OFFLINE_RETRY else Logic.nextDelay(failures))
		end
	end)
end

return LeaderboardService
