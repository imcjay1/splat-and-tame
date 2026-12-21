--!strict
-- Read-only view of the few client-state fields the blaster needs (upgrade levels, settings, islands).
-- Uses UI.ClientState when it exists; until then it keeps its own copy from StatePatch and a snapshot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Contracts"):WaitForChild("Net")) :: any
local FeatureGate = require(Shared:WaitForChild("Logic"):WaitForChild("FeatureGate"))

local StateView = {}

local clientFolder = script.Parent.Parent
local clientState: any = nil
local fallback: any = nil -- ClientState-shaped table filled from StatePatch / RequestSnapshot
local started = false

local function resolveClientState(): any
	if clientState then
		return clientState
	end
	local ui = clientFolder:FindFirstChild("UI")
	local mod = ui and ui:FindFirstChild("ClientState")
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok then
			clientState = m
		end
	end
	return clientState
end

local function current(): any
	local cs = resolveClientState()
	if cs then
		local ok, s = pcall(cs.get)
		if ok and s then
			return s
		end
	end
	return fallback
end

local function applyPatch(path: { string }, value: any)
	if not fallback then
		fallback = {}
	end
	local node = fallback
	for i = 1, #path - 1 do
		local nextNode = node[path[i]]
		if type(nextNode) ~= "table" then
			nextNode = {}
			node[path[i]] = nextNode
		end
		node = nextNode
	end
	node[path[#path]] = value
end

function StateView.start()
	if started then
		return
	end
	started = true
	Net.onEvent("StatePatch", function(patches: any)
		for _, p in patches do
			if type(p) == "table" and type(p.path) == "table" then
				applyPatch(p.path, p.value)
			end
		end
	end)
	-- Only ask for a snapshot ourselves if the UI's ClientState has not appeared.
	task.spawn(function()
		task.wait(3)
		if resolveClientState() then
			return
		end
		for _ = 1, 5 do
			local result = Net.invoke("RequestSnapshot")
			if result.ok and type(result.data) == "table" then
				fallback = result.data
				return
			end
			task.wait(2)
		end
	end)
end

function StateView.upgradeLevel(id: string): number
	local s = current()
	local level = s and s.upgrades and s.upgrades[id]
	return if type(level) == "number" then level else 1
end

function StateView.lowEffects(): boolean
	local s = current()
	return s ~= nil and s.settings ~= nil and s.settings.lowEffects == true
end

-- Pets caught on this account. Missing counts as a veteran's, so nothing is taught to someone whose save is still loading.
function StateView.tames(): number
	local s = current()
	local v = s and s.stats and s.stats.tames
	return if type(v) == "number" then v else math.huge
end

-- The wordless tutorial is over (Logic/FeatureGate): the combo card and the sprint tile wait for it.
function StateView.tutorialDone(): boolean
	local s = current()
	return s ~= nil and FeatureGate.tutorialDone(s)
end

-- aim11: the Settings "Auto fire" row (touch fires by itself while a pet is locked). Missing counts as ON.
function StateView.autoFire(): boolean
	local s = current()
	return s == nil or s.settings == nil or s.settings.autoFire ~= false
end

-- Reach pet buff (0.25 = +25% blaster range). Missing counts as 0.
function StateView.petReach(): number
	local s = current()
	local v = s and s.petBuffs and s.petBuffs.Reach
	return if type(v) == "number" then v else 0
end

-- Coins per second the pen earns now (0 when unknown).
function StateView.incomePerSecond(): number
	local s = current()
	local v = s and s.incomePerSecond
	return if type(v) == "number" then v else 0
end

-- The Settings "Reduce motion" row (settings.reducedMotion once the contract lands). Missing counts as off.
function StateView.reducedMotion(): boolean
	local s = current()
	return s ~= nil and s.settings ~= nil and s.settings.reducedMotion == true
end

-- Pass 9: the blaster tier in the player's hand (Config.Blasters id; nil before the state arrives).
function StateView.blasterTier(): string?
	local s = current()
	local b = s and s.blasters
	return if type(b) == "table" and type(b.equipped) == "string" then b.equipped else nil
end

-- Unknown state counts as unlocked: the server is the real gate, this only hides pointless aiming.
function StateView.islandUnlocked(id: string): boolean
	local s = current()
	if not s or not s.islands then
		return true
	end
	return s.islands[id] == true
end

return StateView
