--!strict
-- The real egg on the hatch screen (premium12): the pod's own model from ReplicatedStorage.EggTemplates in a
-- ViewportFrame, cracking along its real seam, with light and paint in the colour of what is inside, and its island's
-- burst. Roblox runtime; Hatch.luau's one clock steps it, every number is HatchEggModel's or EggLogic's.
--
--   local egg = HatchEgg.new(holder, eggId, podPx, glow, { reduced, step })   -- nil: no template, or Low effects;
--                                                                              -- Hatch then shows the 2D pod as before
--   egg.step(plan, lt)     lt: HatchModel seconds for this pod
--   egg.destroy()

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Eggs = script.Parent.Parent:WaitForChild("World"):WaitForChild("Eggs")
local Spec = require(Eggs:WaitForChild("EggSpec")) :: any
local Logic = require(Eggs:WaitForChild("EggLogic")) :: any
local EggRig = require(Eggs:WaitForChild("EggRig")) :: any
local Model = require(script.Parent.HatchEggModel) :: any
local Motion = require(script.Parent.Motion)

local HatchEgg = {}

local SCALE = 2.6 -- the stage is this many pod widths across, so wings, crowns and flying shells are never cut off
local FOV = 30
local CALM = { near = 0, keen = 0, yaw = 0 }
local TEX = { petals = "amb_petal", sprinkles = "amb_sprinkle", lightning = "amb_lightning_bolt", stars = "sparkle_4pt", paint = "vfx_splat_burst" } :: { [string]: string }

local function textures(): any
	local ok, fx = pcall(function()
		return (require :: any)(ReplicatedStorage.Shared.Config.Fx)
	end)
	return if ok and type(fx) == "table" then fx.textures or {} else {}
end

local function set(part: BasePart, cf: CFrame)
	part.CFrame = cf
end

local function block(parent: Instance, name: string, size: number, colour: Color3, neon: boolean): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Color = colour
	p.Size = Vector3.one * size
	p.Transparency = 1
	p.Parent = parent
	return p
end

export type Egg = { step: (plan: any, lt: number) -> (), destroy: () -> (), frame: ViewportFrame }

function HatchEgg.new(holder: Frame, eggId: string?, podPx: number, glow: number, opts: { reduced: boolean, step: number, z: number? }): Egg?
	if Motion.isLowEffects() or not eggId then
		return nil
	end
	local pod = Spec.PODS[eggId]
	local model = if pod then EggRig.clone(eggId) else nil
	if not model then
		return nil
	end
	local bound = EggRig.bind(eggId, model, CFrame.identity)
	if not bound then
		model:Destroy()
		return nil
	end
	local z = opts.z or 4
	local tear = pod.open == "tear"
	local light = EggRig.c3(glow)
	local paint = EggRig.c3(pod.paint)

	local vp = Instance.new("ViewportFrame")
	vp.Name = "Egg"
	vp.BackgroundTransparency = 1
	vp.AnchorPoint = Vector2.new(0.5, 0.5)
	vp.Size = UDim2.fromOffset(podPx * SCALE, podPx * SCALE)
	vp.Position = UDim2.fromScale(0.5, -1.5)
	vp.ZIndex = z
	vp.LightDirection = Vector3.new(0.45, -1, 0.7) -- from the front and above (we look along +Z)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.Ambient = Color3.fromRGB(168, 168, 176)
	local cam = Instance.new("Camera")
	cam.FieldOfView = FOV
	cam.Parent = vp
	vp.CurrentCamera = cam
	model.Parent = vp
	vp.Parent = holder

	-- the light inside, and the paint that gets out
	local seam = if tear then 3 else pod.seam
	local core = block(vp, "Core", 1, light, true)
	core.Shape = Enum.PartType.Ball
	local drops: { Part } = {}
	if not opts.reduced then
		for i = 1, Model.DROPS do
			drops[i] = block(vp, "Drop", 0.3, if i % 3 == 0 then paint else light, false)
		end
	end
	-- the signature: dabs of wet gold that belong to the half of the canvas they were painted on
	local ink: { any } = {}
	if tear then
		for i = 1, Model.INK do
			local x, y = Model.signature((i - 0.5) / Model.INK)
			local side = if -x < 0 then "Canvas_L" else "Canvas_R"
			local canvas = bound.byId[side]
			if canvas then
				local dab = block(vp, "Ink", 0.15, Color3.fromRGB(43, 39, 66), false)
				dab.Size = Vector3.new(0.14, 0.14, 0.1)
				local bone = {
					part = dab, def = canvas.def, copy = 1, turn = CFrame.identity, joint = canvas.joint,
					relPos = Vector3.new(-x, 3 + y, -2.05) - canvas.joint, relRot = CFrame.identity, size = dab.Size, neon = false, base = 0, w = 1, h = 1, lit = 1,
				}
				table.insert(bound.bones, bone)
				ink[i] = dab
			end
		end
	end

	local span = pod.height / 0.95 * SCALE
	local dist = span / 2 / math.tan(math.rad(FOV / 2))
	local focus = Vector3.new(0, pod.height / 2, 0)
	local yaw = if tear then 0.1 else 0.3
	local flecks: { GuiObject } = {}
	local flecksUp = false
	local done = false

	local function burst()
		flecksUp = true
		local n = Model.fleckCount(opts.step, opts.reduced, false)
		local tex = textures()
		local kind = pod.burst
		local id = tex[TEX[kind] or ""]
		local tints = { light, paint, Color3.new(1, 1, 1) }
		for i = 1, n do
			local f: GuiObject
			if type(id) == "string" and id ~= "" then
				local img = Instance.new("ImageLabel")
				img.BackgroundTransparency = 1
				img.Image = id
				img.ImageColor3 = tints[(i - 1) % 3 + 1]
				img.ScaleType = Enum.ScaleType.Fit
				f = img
			else -- shards: cut slivers, bright down one side
				local bar = Instance.new("Frame")
				bar.BorderSizePixel = 0
				bar.BackgroundColor3 = tints[(i - 1) % 2 + 1]
				local edge = Instance.new("Frame")
				edge.BorderSizePixel = 0
				edge.BackgroundColor3 = Color3.new(1, 1, 1)
				edge.Size = UDim2.fromScale(0.4, 1)
				edge.ZIndex = z + 3
				edge.Parent = bar
				f = bar
			end
			f.Name = "Fleck"
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			f.Visible = false
			f.ZIndex = z + 3 -- over the animal: it has just burst out from behind them
			f.Parent = holder
			flecks[i] = f
		end
	end
	local function stepFlecks(k: number)
		if not flecksUp then
			burst()
		end
		local n = #flecks
		for i, f in flecks do
			local p = Model.fleck(pod.burst, i, n, k)
			f.Visible = p.alpha > 0.01
			if f.Visible then
				local px = p.size * podPx
				f.Position = UDim2.new(0.5, p.x * podPx, 0.5, p.y * podPx)
				f.Rotation = p.turn
				if f:IsA("ImageLabel") then
					f.Size = UDim2.fromOffset(px, px)
					f.ImageTransparency = 1 - p.alpha
				else
					f.Size = UDim2.fromOffset(math.max(3, px * 0.3), px)
					f.BackgroundTransparency = 1 - p.alpha
					local edge = f:FindFirstChildWhichIsA("Frame")
					if edge then
						edge.BackgroundTransparency = 1 - p.alpha
					end
				end
			end
		end
	end

	local egg = { frame = vp } :: any
	function egg.step(plan: any, lt: number)
		if done then
			return
		end
		local s = Model.at(plan, lt, opts.reduced)
		if s.out > 0 then
			stepFlecks(s.out)
		end
		if s.out > Model.GONE and not tear then
			vp.Visible = false
			if s.out > 1.6 then
				done = true
			end
			return
		end
		local rig = bound.rig
		local base = CFrame.Angles(0, yaw, 0)
		local lift: ((string) -> CFrame?)? = nil
		if tear then
			Logic.clear(rig)
			local t = Model.tear(plan, lt, opts.reduced)
			local parts = rig.parts
			parts.Canvas_L[1].ry, parts.Canvas_R[1].ry = t.left, t.right
			local b = parts.Brush[1]
			b.x, b.y, b.z, b.rx, b.ry, b.rz = t.brush.x, t.brush.y, t.brush.z, t.brush.rx, t.brush.ry, t.brush.rz
			parts.Frame[1].w, parts.Frame[1].h = 1 + t.frame, 1 + t.frame
			base = CFrame.new(0, 0, 3.5 * t.back) * base
			vp.ImageColor3 = Color3.new(1, 1, 1):Lerp(Color3.new(0.55, 0.53, 0.62), t.back)
			local shown = Model.signed(plan, lt) * Model.INK
			for i, dab in ink do
				dab.Transparency = if i <= shown then 0 else 1
			end
			if s.out > 0.7 then
				parts.Brush[1].w, parts.Brush[1].h = 0.02, 0.02
			end
		else
			-- its own story, timed so that its big beat lands on the burst; then the hatch takes over
			Logic.pose(eggId, pod, rig, Model.storyTime(pod, plan, math.min(lt, plan.burst)), CALM)
			if s.size < 1 then
				for _, list in rig.parts do
					for _, o in list do
						o.w *= math.max(0.02, s.size)
						o.h *= math.max(0.02, s.size)
					end
				end
			end
			lift = function(id: string): CFrame?
				local bone = bound.byId[id]
				if not bone or (bone.def.on and s.out <= 0) or (s.out <= 0 and id ~= "Up") then
					return nil
				end
				if bone.def.on then
					return nil -- it leaves with what it rides on
				end
				local at = bone.def.joint
				local p = Model.shell(id, s, at, #id * 7 + at[2] * 3, opts.reduced)
				local j = Vector3.new(at[1], at[2], at[3])
				return CFrame.new(j + Vector3.new(p.x, p.y, p.z)) * CFrame.Angles(p.rx, p.ry, p.rz) * CFrame.new(-j)
			end
		end
		if s.light > 0.12 then
			rig.eyes.lit = 0
		end
		local r = rig.root
		r.w *= s.w
		r.h *= s.h
		local steady = if tear then 0.22 else 1 -- nobody can sign a canvas that rocks
		r.rz += s.tilt * steady
		r.rx += s.nod * steady
		EggRig.apply(bound, base, set, 0.004, lift)
		-- light through the seam: seen before the lid has really moved, and white hot at the burst
		local bright = s.light
		core.Transparency = 1 - math.clamp(bright * 1.4, 0, 1)
		local girth = pod.radius * (1.1 + 0.5 * s.open) * (if s.out > 0 then 1 + 5 * s.out else 1)
		core.Size = Vector3.one * girth
		core.CFrame = base * CFrame.new(0, seam * s.h, if tear then -0.4 else 0)
		for i, d in drops do
			local x, y, dz, size = Model.drop(i, Model.DROPS, plan, lt, seam, if tear then 1.9 else pod.radius)
			if size > 0 then
				d.Transparency = 0
				d.Size = Vector3.one * math.max(0.05, size)
				d.CFrame = base * CFrame.new(x, y, dz) * CFrame.Angles(lt * 7 + i, lt * 5, 0)
			else
				d.Transparency = 1
			end
		end
		-- Epic and better: the shell falls into shadow so the light in the crack is the brightest thing on screen
		local a = 168 - 95 * s.dark
		vp.Ambient = Color3.fromRGB(a, a, a + 8)
		vp.LightColor = Color3.new(1, 1, 1):Lerp(light, 0.5 * s.dark)
		vp.Position = UDim2.fromScale(0.5, s.y)
		local jolt = s.jolt * 0.12
		local d = dist * s.zoom
		local from = focus + Vector3.new(jolt * math.sin(lt * 90), d * 0.17 + jolt * math.cos(lt * 70), -d * 0.985)
		cam.CFrame = CFrame.lookAt(from, focus)
	end
	function egg.destroy()
		done = true
		vp:Destroy()
		for _, f in flecks do
			f:Destroy()
		end
	end
	return egg
end

return HatchEgg
