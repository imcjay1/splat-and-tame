--!strict
-- Where the HUD's buttons are right now, so the coach bubble and the edge arrow keep clear of every one of them
-- (QA ui7b N7). Roblox runtime. Read live from the HUD (the phone HUD is re-laid out per device, so nothing here is
-- hard-coded): every visible button in the HUD ScreenGui, the HudSlots tiles and the XP bar. Screen px in the
-- CoreUISafeInsets space (the HUD's own AbsolutePosition space). Refreshed at most twice a second.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local UI = script.Parent.Parent:WaitForChild("UI")

local HudRects = {}

export type Rect = { x: number, y: number, w: number, h: number }

local cache: { Rect } = {}
local cachedAt = -math.huge
local HUD_GUI = "SplatUI"

local function shown(g: GuiObject): boolean
	local node: Instance? = g
	while node and node:IsA("GuiObject") do
		if not (node :: GuiObject).Visible then
			return false
		end
		node = node.Parent
	end
	if node and node:IsA("ScreenGui") and not node.Enabled then
		return false
	end
	return g.AbsoluteSize.X > 12 and g.AbsoluteSize.Y > 12
end

local function rectOf(g: GuiObject): Rect
	local p, s = g.AbsolutePosition, g.AbsoluteSize
	return { x = p.X, y = p.Y, w = s.X, h = s.Y }
end

local function collect(): { Rect }
	local out: { Rect } = {}
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	if not pg then
		return out
	end
	local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	local hud = pg:FindFirstChild(HUD_GUI)
	if hud then
		for _, d in hud:GetDescendants() do
			if d:IsA("GuiButton") and shown(d) then
				local r = rectOf(d)
				-- full-screen tap catchers and backdrops are not buttons a bubble must avoid
				if r.w < vp.X * 0.5 and r.h < vp.Y * 0.5 then
					table.insert(out, r)
				end
			end
		end
	end
	-- onb1: the coin plate is not a button, so the behind-you arrow and the coach's tick both sat on the coins
	local plateRoot = hud and hud:FindFirstChild("Root")
	local plate = plateRoot and plateRoot:FindFirstChild("Coins")
	local pill = plate and plate:FindFirstChild("Pill", true)
	if pill and pill:IsA("GuiObject") and shown(pill) then
		table.insert(out, rectOf(pill))
	end
	-- HudSlots tiles (their holders are a little larger than the button faces)
	local mod = UI:FindFirstChild("HudSlots")
	if mod and mod:IsA("ModuleScript") then
		local ok, slots = pcall(require, mod)
		if ok and type(slots) == "table" and type((slots :: any).list) == "function" then
			local okL, list = pcall((slots :: any).list)
			if okL and type(list) == "table" then
				for _, e in list do
					local h = e.holder or e.button
					if typeof(h) == "Instance" and h:IsA("GuiObject") and shown(h) then
						table.insert(out, rectOf(h))
					end
				end
			end
		end
	end
	-- the touch Sprint and Auto-run tiles (Movement/TouchButtons: the HUD's own inset space and scale)
	-- QA pass 10, v150: their SLOTS, shown or not. Auto-run appears only after a few seconds of walking, and the edge
	-- arrow had settled on its empty slot. TouchButtons places both tiles before it decides which show; on a device
	-- without touch they are never placed, so they are skipped there.
	local move = pg:FindFirstChild("SplatMovement")
	if move and UserInputService.TouchEnabled then
		for _, d in move:GetDescendants() do
			if d:IsA("Frame") and (d.Name == "SprintTile" or d.Name == "AutoRunTile") and d.AbsoluteSize.X > 12 then
				table.insert(out, rectOf(d))
			end
		end
	end
	local xp = pg:FindFirstChild("XpBar", true)
	if xp and xp:IsA("GuiObject") and shown(xp) then
		table.insert(out, rectOf(xp))
	end
	-- QA ui8: the centre of the view is a keep-out for the coach too (its tip pill had risen into it). The HUD's
	-- centre box (Layout: x 25 to 75 %, y 22 to 85 % on phones) in this same screen space.
	local root = hud and hud:FindFirstChild("Root")
	local hudMod = UI:FindFirstChild("Hud")
	if root and root:IsA("GuiObject") and hudMod and hudMod:IsA("ModuleScript") then
		local ok, Hud = pcall(require, hudMod)
		local rects = if ok and type(Hud) == "table" and type((Hud :: any).rects) == "function" then (Hud :: any).rects() else nil
		local sc = root:FindFirstChildOfClass("UIScale")
		local k = if sc then sc.Scale else 1
		local o = root.AbsolutePosition
		if type(rects) == "table" and rects.centre then
			local c = rects.centre
			table.insert(out, { x = o.X + c.x * k, y = o.Y + c.y * k, w = c.w * k, h = c.h * k, centre = true } :: any)
		end
		-- QA pass 9 (phone): the gate direction arrow sat on the fire button. The touch keep-outs (thumbstick, jump and
		-- fire zone) and the fire button itself are keep-outs for the edge arrow and the coach too.
		if type(rects) == "table" then
			local zones: { any } = {}
			for _, z in (rects.keepOuts or {}) :: { any } do
				table.insert(zones, z)
			end
			if rects.fire then
				table.insert(zones, rects.fire)
			end
			for _, z in zones do
				if z.w > 0 and z.h > 0 then
					table.insert(out, { x = o.X + z.x * k, y = o.Y + z.y * k, w = z.w * k, h = z.h * k })
				end
			end
		end
	end
	return out
end

-- A rect in the HUD's design px (Layout.hud) in this module's screen space: through the HUD root's position and
-- UIScale, as the centre box above. nil while the HUD is not built. (QA pass 9, v144: the coach's tip lane was
-- placed from Layout's design px straight into the coach layer, whose scale differs, and ran off a 667x375 screen.)
function HudRects.fromHud(r: Rect): Rect?
	local pg = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local hud = pg and pg:FindFirstChild(HUD_GUI)
	local root = hud and hud:FindFirstChild("Root")
	if not (root and root:IsA("GuiObject")) then
		return nil
	end
	local sc = root:FindFirstChildOfClass("UIScale")
	local k = if sc then sc.Scale else 1
	local o = root.AbsolutePosition
	return { x = o.X + r.x * k, y = o.Y + r.y * k, w = r.w * k, h = r.h * k }
end

-- HUD rects in screen px (CoreUISafeInsets space).
function HudRects.list(): { Rect }
	local now = os.clock()
	if now - cachedAt > 0.5 then
		cachedAt = now
		local ok, res = pcall(collect)
		cache = if ok then res else {}
	end
	return cache
end

-- The same rects divided by the UI scale (design px, for the scaled coach layer).
function HudRects.design(scale: number): { Rect }
	local s = math.max(scale, 0.01)
	local out: { Rect } = {}
	for i, r in HudRects.list() do
		out[i] = { x = r.x / s, y = r.y / s, w = r.w / s, h = r.h / s }
	end
	return out
end

return HudRects
