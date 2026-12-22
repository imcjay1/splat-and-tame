--!strict
-- What everybody can see of VIP: gold paint, and the Player attribute the chat tag reads (Client/UI/Store/VipTag).
-- Both follow the pass live, trial included, and go back when it ends. Until robux12 the pass was sold with these and
-- nothing in the game did them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any
local Config = require(Shared:WaitForChild("Config")) :: any

local VipLook = {}

local A = World.PlayerAttributes
local ownColour: { [Player]: number } = {} -- the paint colour the server picked for them on join

function VipLook.apply(player: Player, ds: any)
	if player.Parent == nil or ds.get(player) == nil then
		return
	end
	local on = ds.hasPass(player, "VIP") == true
	if on == (player:GetAttribute(A.VIP) == true) then
		return
	end
	player:SetAttribute(A.VIP, on)
	if on then
		local now = player:GetAttribute(A.PaintColour)
		if type(now) == "number" then
			ownColour[player] = now
		end
		player:SetAttribute(A.PaintColour, Config.Store.vip.paint)
	elseif ownColour[player] ~= nil then
		player:SetAttribute(A.PaintColour, ownColour[player])
		ownColour[player] = nil
	end
end

function VipLook.start()
	Players.PlayerRemoving:Connect(function(player)
		ownColour[player] = nil
	end)
end

return VipLook
