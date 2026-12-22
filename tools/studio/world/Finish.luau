--!strict
-- Orchestrator Studio tool (Edit mode only): everything that goes on top of a BuildStages build. Run it after any
-- island, shell, landmark or hub rebuild, or the old landmarks, shut fall barriers and full shadows come back.
--   loadstring(game.ServerStorage.WorldTools.Finish.Source)().run()          -- the lot
--   ... .tune()  -- only the shadow savings

local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Finish = {}

local function tool(name: string): any
	return (loadstring :: any)(((ServerStorage :: any).WorldTools:FindFirstChild(name) :: any).Source)()
end

-- Shadows only where a player would miss them. Island undersides and rims shade empty sky, and a flat tile or a
-- knee-high flower costs a shadow draw as dear as a tree's. (RenderFidelity stays Automatic: Performance smears the
-- shared texture atlas into stripes, seen in Studio.)
Finish.LOW = 2.6 -- studs: flatter than this, no shadow
Finish.SMALL = 5.5 -- studs: nothing about it longer than this, no shadow
function Finish.tune(): string
	local off = 0
	for _, isl in Workspace.Islands:GetChildren() do
		for _, d in isl:GetDescendants() do
			if d:IsA("MeshPart") and d.CastShadow then
				local s = d.Size
				local shell = d:FindFirstAncestor("Shell")
				local under = shell and d:FindFirstAncestor("Underside")
				local rim = shell and d:FindFirstAncestor("Rim")
				if under or rim or s.Y < Finish.LOW or math.max(s.X, s.Y, s.Z) < Finish.SMALL then
					d.CastShadow = false
					off += 1
				end
			end
		end
	end
	for _, d in Workspace.Hub:GetDescendants() do
		if d:IsA("MeshPart") and d.CastShadow and (d:FindFirstAncestor("Underside") or d.Size.Y < Finish.LOW) then
			d.CastShadow = false
			off += 1
		end
	end
	return string.format("shadows off on %d pieces", off)
end

function Finish.run(): string
	local out = {}
	local pieces, roads = tool("Centrepieces"), tool("Skyways")
	for _, id in { "Meadow", "Candy", "Crystal", "Storm" } do
		pieces.retire(id)
		local _, s = pieces.build(id)
		table.insert(out, s)
	end
	table.insert(out, roads.buildAll())
	table.insert(out, "trees moved " .. roads.clearGates())
	roads.balloons()
	table.insert(out, Finish.tune())
	return table.concat(out, "\n")
end

return Finish
