--!strict
-- Bounce pads: Parts tagged BouncePad with a LaunchVelocity (Vector3) attribute. The server launches
-- the character that touches one. It trusts nothing about the touch: the velocity is clamped, the
-- root must really be over the pad, and each player has a short cooldown. Roblox runtime.
--
-- Note: the server writes the velocity of a character the client simulates. That replicates to the
-- owner, but with a ping-sized delay; the Studio play-test should confirm it feels right.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local World = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Contracts"):WaitForChild("World"))

local BounceLogic = require(script.Parent.BounceLogic)
local Cooldown = require(script.Parent.Cooldown)
local Teleport = require(script.Parent.Teleport)
local WorldLookup = require(script.Parent.WorldLookup)

local BouncePads = {}

local ATTR = "LaunchVelocity"
local cooldown = Cooldown.new(BounceLogic.COOLDOWN)
local hooked: { [Instance]: boolean } = {}
local started = false

local function onTouched(pad: BasePart, hit: BasePart)
	local char = hit:FindFirstAncestorOfClass("Model")
	local player = char and Players:GetPlayerFromCharacter(char)
	if not player then
		return
	end
	local liveChar, root = Teleport.liveRoot(player)
	if not liveChar or not root or char ~= liveChar then
		return
	end
	local raw = pad:GetAttribute(ATTR)
	if typeof(raw) ~= "Vector3" then
		WorldLookup.warnOnce("bounce:" .. pad:GetFullName(), "bounce pad " .. pad:GetFullName() .. " has no Vector3 LaunchVelocity")
		return
	end
	local v = BounceLogic.sanitise({ x = raw.X, y = raw.Y, z = raw.Z })
	if not v then
		return
	end
	local rp, pp, ps = root.Position, pad.Position, pad.Size
	if not BounceLogic.onPad({ x = pp.X, y = pp.Y, z = pp.Z }, { x = ps.X, y = ps.Y, z = ps.Z }, { x = rp.X, y = rp.Y, z = rp.Z }) then
		return
	end
	if not (Cooldown.try(cooldown, player.UserId, os.clock())) then
		return
	end
	local hum = liveChar:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.Freefall) -- so ground friction does not eat the launch
	end
	root.AssemblyLinearVelocity = Vector3.new(v.x, v.y, v.z)
end

local function hookPad(pad: Instance)
	if hooked[pad] then
		return
	end
	if not pad:IsA("BasePart") then
		WorldLookup.warnOnce("bouncekind:" .. pad:GetFullName(), "BouncePad " .. pad:GetFullName() .. " must be a Part")
		return
	end
	hooked[pad] = true
	pad.Touched:Connect(function(hit)
		onTouched(pad, hit)
	end)
end

function BouncePads.start()
	if started then
		return
	end
	started = true
	for _, pad in CollectionService:GetTagged(World.Tags.BouncePad) do
		hookPad(pad)
	end
	CollectionService:GetInstanceAddedSignal(World.Tags.BouncePad):Connect(hookPad)
	Players.PlayerRemoving:Connect(function(player)
		Cooldown.forget(cooldown, player.UserId)
	end)
end

return BouncePads
