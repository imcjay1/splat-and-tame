--!strict
-- Blendle melts away but for his eyes and grin, and comes back in a new coat. One module for everywhere his clips play:
-- Fx/RareSetClip calls it for the anchored copies (the unlock, the podium, the shop's 3D view), Pen/PenController for
-- the one in the pen.
--   local veil = Veil.bind(model)      nil for every animal whose RevealData row has no `veil`
--   veil.at(clip, t)                   each frame while a clip plays; any clip without a veil makes him whole again
--   veil.clear()                       the clip stopped for some other reason: he is whole again
-- bind before a copy's attributes are stripped: his coats are attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logic = require(script.Parent.VeilLogic)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config")) :: any
local World = require(Shared:WaitForChild("Contracts"):WaitForChild("World")) :: any

local Veil = {}

export type Veil = { at: (clip: string?, t: number) -> (), clear: () -> () }

local rows: { [string]: any }? = nil
local function rowOf(model: Model): Logic.Row?
	local all = rows
	if all == nil then
		all = {}
		local folder = script.Parent:FindFirstChild("RevealData")
		local mod = folder and folder:FindFirstChild("Store12")
		if mod and mod:IsA("ModuleScript") then
			local ok, got = pcall(require, mod)
			if ok and type(got) == "table" then
				all = got
			end
		end
		rows = all
	end
	local row = (all :: any)[model.Name]
	return if row then row.veil else nil
end

-- The coats fit his own skin only: a Gold or Shiny one keeps its look.
local function plain(model: Model): boolean
	local finish = model:GetAttribute("Finish")
	return finish == nil or finish == "None"
end

function Veil.bind(model: Model): Veil?
	local row = rowOf(model)
	if row == nil then
		return nil
	end
	local place: { [string]: number } = {}
	for i, name in row.order do
		place[name] = i
	end
	local pieces: { { part: BasePart, i: number, now: number } } = {}
	local skin: { MeshPart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			local i = place[d.Name]
			if i then
				table.insert(pieces, { part = d, i = i, now = 0 })
			end
			if d:IsA("MeshPart") and d.TextureID ~= "" then
				table.insert(skin, d)
			end
		end
	end
	local coats: { [string]: string } = {}
	for _, name in Logic.COATS do
		local id = model:GetAttribute("Coat_" .. name)
		if type(id) == "string" then
			coats[name] = id
		end
	end
	local bare = plain(model)
	local veiled, dressed = false, false

	local function clear()
		dressed = false
		if veiled then
			veiled = false
			for _, p in pieces do
				p.now = 0
				p.part.Transparency = 0
			end
		end
	end
	local function newCoat()
		local colour = Players.LocalPlayer:GetAttribute(World.PlayerAttributes.PaintColour)
		local id = if bare and type(colour) == "number" then coats[Logic.COATS[Logic.nearest(colour, Config.Economy.paintColours)]] else nil
		if id then
			for _, part in skin do
				part.TextureID = id
			end
		end
	end
	return {
		at = function(clip: string?, t: number)
			local phase = if clip ~= nil then row[clip] else nil
			if phase == nil then
				clear()
				return
			end
			veiled = true
			for _, p in pieces do
				local want = Logic.at(row, clip, t, p.i)
				if math.abs(want - p.now) > 0.01 or (want ~= p.now and (want == 0 or want == 1)) then
					p.now = want
					p.part.Transparency = want
				end
			end
			if phase.newCoat and t < phase.newCoat then
				dressed = false
			elseif phase.newCoat and not dressed then
				dressed = true -- while nobody can see him change
				newCoat()
			end
		end,
		clear = clear,
	}
end

return Veil
