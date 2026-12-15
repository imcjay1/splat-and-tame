--!strict
-- Builds a paint blaster Model (pass 9, blasters9). Roblox runtime, shared: the server's BlasterRig puts it in the
-- player's hand (and replicates it), the Blasters panel draws it in a ViewportFrame.
--
--   local model = BlasterBuild.fromBoxes("W_Sprinkler", Color3.fromHex("2FE6C8"), 0.55, false)
--
-- The model: PrimaryPart "Handle" (invisible, 0.2 studs, at the grip point, oriented as the blaster: nozzle toward
-- -Z, up +Y), every art part welded to it, and an Attachment "Muzzle" in the Handle at the nozzle mouth (paint
-- shots leave from there: BlasterController finds it by name). The art comes from BlasterArt (generated from the
-- W_ voxel defs): one Part per merged box, the glow boxes Neon in the tier's paint colour. The server swaps these
-- for the uploaded MeshParts when the manifest has them (BlasterRig).

local BlasterArt = require(script.Parent.BlasterArt)

local BlasterBuild = {}

local function hexColour(n: number): Color3
	return Color3.fromRGB(bit32.extract(n, 16, 8), bit32.extract(n, 8, 8), bit32.extract(n, 0, 8))
end

function BlasterBuild.piece(kitId: string): BlasterArt.Piece?
	return BlasterArt[kitId]
end

-- Piece-local studs (around the bottom-centre pivot, as built) of a socket, scaled.
function BlasterBuild.socket(kitId: string, name: string, scale: number): Vector3
	local p = BlasterArt[kitId]
	local s = p and (p.sockets :: any)[name]
	if not s then
		return Vector3.zero
	end
	return Vector3.new(s[1], s[2], s[3]) * scale
end

-- A Handle with the Muzzle attachment, for a model whose art is already at its scaled piece-local place.
function BlasterBuild.handle(kitId: string, scale: number, model: Model): BasePart
	local grip = BlasterBuild.socket(kitId, "grip", scale)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.2, 0.2, 0.2)
	handle.Transparency = 1
	handle.CFrame = CFrame.new(grip)
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.CastShadow = false
	handle.Parent = model
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = BlasterBuild.socket(kitId, "muzzle", scale) - grip
	muzzle.Parent = handle
	model.PrimaryPart = handle
	return handle
end

-- Every BasePart but the Handle welded to it (offsets as they stand now); parts made non-colliding, massless and (unless anchored) free.
function BlasterBuild.weld(model: Model, anchored: boolean)
	local handle = model.PrimaryPart
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.Anchored = anchored
			if d ~= handle and handle and not anchored then
				-- a classic Weld holds its offset whatever the parts' CFrames are when it lands in the world (a
				-- WeldConstraint would take whatever they happen to be then)
				local w = Instance.new("Weld")
				w.Part0 = handle
				w.Part1 = d
				w.C0 = handle.CFrame:Inverse() * d.CFrame
				w.Parent = d
			end
		end
	end
end

-- The blaster from merged boxes. The grip point lands at the model origin.
function BlasterBuild.fromBoxes(kitId: string, paintColour: Color3, scale: number, anchored: boolean): Model
	local p = BlasterArt[kitId]
	assert(p, "BlasterBuild: no art for " .. kitId)
	local model = Instance.new("Model")
	model.Name = "Blaster"
	model:SetAttribute("KitId", kitId)
	local v = p.voxel * scale
	local W, D = p.size[1], p.size[3]
	local grip = BlasterBuild.socket(kitId, "grip", scale)
	local colours: { Color3 } = {}
	for i, hex in p.colours do
		colours[i] = hexColour(hex)
	end
	local b = p.boxes
	for i = 1, #b, 7 do
		local x0, y0, z0, x1, y1, z1, c = b[i], b[i + 1], b[i + 2], b[i + 3], b[i + 4], b[i + 5], b[i + 6]
		local part = Instance.new("Part")
		part.Name = if c == p.glow then "Tank" else "Art"
		part.Size = Vector3.new((x1 - x0) * v, (y1 - y0) * v, (z1 - z0) * v)
		local centre = Vector3.new(((x0 + x1) / 2 - W / 2) * v, ((y0 + y1) / 2) * v, ((z0 + z1) / 2 - D / 2) * v)
		part.CFrame = CFrame.new(centre)
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		if c == p.glow then
			part.Material = Enum.Material.Neon
			part.Color = paintColour
		else
			part.Material = Enum.Material.SmoothPlastic
			part.Color = colours[c] or Color3.new(0.6, 0.6, 0.6)
		end
		part.CastShadow = false
		part.Parent = model
	end
	-- grip at the origin: shift the art so the handle sits at (0, 0, 0)
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame - grip
		end
	end
	local handle = BlasterBuild.handle(kitId, scale, model)
	handle.CFrame = CFrame.new()
	BlasterBuild.weld(model, anchored)
	return model
end

return BlasterBuild
