--!strict
-- The unlock spec of any creature id, looked up once and kept. Pulls together the hand-made rows (RareSetSpec.pets and
-- every module in RevealData), the colour table (RareSetLooks) and Config.
--
-- Adding pets: put a ModuleScript in src/Client/Fx/RevealData (Set3.luau, Set4.luau, ...) that returns
--   { [CreatureId] = RareSetSpec.Row }
-- A missing folder, a module that errors or a bad field never stops a reveal: the derived spec stands in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Looks = require(script.Parent.RareSetLooks)
local Spec = require(script.Parent.RareSetSpec)

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")) :: any

local RareSetData = {}

local extra: { [string]: any } = {}
local cache: { [string]: Spec.Spec } = {}

local function load()
	local folder = script.Parent:FindFirstChild("RevealData")
	if not folder then
		return
	end
	for _, m in folder:GetChildren() do
		if m:IsA("ModuleScript") then
			local ok, rows = pcall(require, m)
			if ok and type(rows) == "table" then
				for id, row in rows :: any do
					if type(id) == "string" and type(row) == "table" then
						extra[id] = row
					end
				end
			else
				warn("RareSetData: " .. m.Name .. " did not load: " .. tostring(rows))
			end
		end
	end
end
load()

function RareSetData.get(id: any): Spec.Spec
	local key = tostring(id)
	local have = cache[key]
	if have then
		return have
	end
	local def = Config.CreatureById[key]
	local island = if def and def.island then Config.IslandById[def.island] else nil
	local spec = Spec.build(def, Looks, extra, if island then island.palette else nil)
	cache[key] = spec
	return spec
end

return RareSetData
