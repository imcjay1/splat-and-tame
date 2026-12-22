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

-- Small plants, sweets, crystals and reeds in little clusters where a stage is bare. They are clones of pieces already
-- on the island (no new meshes to load), sit in the stage's own streamed quadrants, never collide and cast no shadow.
Finish.WANT = 46 -- props a stage should have
Finish.MOST = 26 -- the most this adds to one
local PLANTS = {
	Meadow = { "N_Flower_Daisy_A", "N_Flower_Daisy_C", "N_Flower_Bell_C", "N_Flowers_Patch_A", "N_Flowers_Patch_B", "N_GrassTuft_C", "N_Bush_S_B", "N_Mushroom_S_A" },
	Candy = { "C_GumdropBush_S_A", "C_GumdropBush_S_B", "C_GumdropBush_S_C", "C_SprinkleScatter_A", "C_SprinkleScatter_B", "C_SprinkleScatter_C", "C_Lollipop_M_A", "C_Lollipop_M_C" },
	Crystal = { "X_CrystalBush_A", "X_CrystalBush_B", "X_CrystalFlower_A" },
	Storm = { "St_MarshReeds_A", "St_MarshReeds_B", "St_CloudWisp_A", "St_CloudWisp_C", "N_GrassTuft_C" },
}
function Finish.plant(): string
	local rng = Random.new(12)
	local total, stages = 0, 0
	for id, names in PLANTS do
		local isl = Workspace.Islands:FindFirstChild(id) :: Instance
		local anywhere: { [string]: Model } = {}
		for _, d in isl:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("Planted") then
				d:Destroy()
			end
		end
		for _, d in isl:GetDescendants() do
			local kit = d:IsA("Model") and d:GetAttribute("KitId")
			if kit and table.find(names, kit) then
				anywhere[kit :: string] = d :: Model
			end
		end
		for _, st in (isl :: any).Stages:GetChildren() do
			local here: { [string]: Model }, props = {}, 0
			local avoid: { { p: Vector3, r: number } } = {}
			for _, d in st:GetDescendants() do
				local kit = d:IsA("Model") and d:GetAttribute("KitId")
				if type(kit) == "string" then
					local p = (d :: Model):GetPivot().Position
					if table.find(names, kit) then
						here[kit] = d :: Model
					end
					if string.find(kit, "^T_Path") or string.find(kit, "Tile") then
						table.insert(avoid, { p = p, r = 12 })
					elseif string.find(kit, "^O_") or string.find(kit, "^G_") then
						table.insert(avoid, { p = p, r = 13 })
					elseif not string.find(kit, "Ground") and not string.find(kit, "^T_") then
						props += 1
						table.insert(avoid, { p = p, r = 5 })
					end
				elseif d:IsA("BasePart") and (d.Name == "Waypoint" or d.Name == "Barrier" or d:HasTag("IslandPortal")) then
					table.insert(avoid, { p = d.Position, r = 14 })
				end
			end
			local zone = st:FindFirstChild("StageZone", true) :: BasePart?
			local want = math.min(Finish.MOST, Finish.WANT - props)
			if zone and want > 3 then
				local ray = RaycastParams.new()
				ray.FilterType = Enum.RaycastFilterType.Include
				ray.FilterDescendantsInstances = { (st :: any).Collision }
				local function ground(x: number, z: number): number?
					local hit = Workspace:Raycast(Vector3.new(x, zone.Position.Y + 28, z), Vector3.new(0, -60, 0), ray)
					return if hit and hit.Instance.Name == "Ground" and hit.Normal.Y > 0.99 then hit.Position.Y else nil
				end
				local added, tries = 0, 0
				while added < want and tries < 160 do
					tries += 1
					local cx, cz = zone.Position.X + rng:NextNumber(-54, 54), zone.Position.Z + rng:NextNumber(-zone.Size.Z / 2 + 3, zone.Size.Z / 2 - 3)
					local kind = names[rng:NextInteger(1, #names)]
					for _ = 1, rng:NextInteger(3, 5) do
						local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.5)
						local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
						local y = ground(x, z)
						local ok = y ~= nil and added < want
						if ok then
							for _, o in { { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 } } do
								local e = ground(x + o[1], z + o[2])
								if not e or math.abs(e - (y :: number)) > 0.1 then
									ok = false -- on an edge
								end
							end
							for _, v in avoid do
								if (v.p.X - x) ^ 2 + (v.p.Z - z) ^ 2 < v.r * v.r then
									ok = false
									break
								end
							end
						end
						local name = if rng:NextNumber() < 0.7 then kind else names[rng:NextInteger(1, #names)]
						local src = here[name] or anywhere[name]
						if ok and src then
							local c = src:Clone()
							c:SetAttribute("Planted", true)
							c:PivotTo(CFrame.new(x, y :: number, z) * CFrame.Angles(0, rng:NextInteger(0, 3) * math.pi / 2, 0))
							for _, p in c:GetDescendants() do
								if p:IsA("BasePart") then
									p.CastShadow, p.CanCollide, p.CanTouch, p.CanQuery = false, false, false, false
								end
							end
							local quad = (if z < zone.Position.Z then "N" else "S") .. (if x < zone.Position.X then "W" else "E")
							c.Parent = (st :: any).Art:FindFirstChild(quad) or (st :: any).Art
							table.insert(avoid, { p = Vector3.new(x, 0, z), r = 2.6 })
							added += 1
						end
					end
				end
				total += added
				stages += 1
			end
		end
		task.wait()
	end
	return string.format("planted %d small props across %d stages", total, stages)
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
	table.insert(out, Finish.plant())
	table.insert(out, Finish.tune())
	return table.concat(out, "\n")
end

return Finish
