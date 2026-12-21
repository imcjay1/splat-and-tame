--!strict
-- clean11 (Cameron 21 Dec 18:15, "random ghost block in lobby area"): a hidden world thing must draw NOTHING. Before,
-- StandGate only set LocalTransparencyModifier on BaseParts; anything else under a hidden stand still drew: decals and
-- textures (their own LocalTransparencyModifier), a Highlight (it outlines and fills the parts' shape even when they
-- are see-through: a pale translucent block), handle adornments and selection boxes, lights, trails and fire.
-- WorldHide.set(inst, hidden) switches every one of them, and remembers what it changed so showing puts it back.
-- Works on any Instance-like object (IsA, GetDescendants, Get/SetAttribute), so tests/clean11_hud.spec.luau drives it
-- with the headless rbxmock runtime.

local WorldHide = {}

-- class -> how it is hidden. "ltm": LocalTransparencyModifier 1; "enabled": Enabled false; "visible": Visible false.
-- Order matters: a subclass before its base (Decal is a FaceInstance...). Every class Roblox draws in the world.
WorldHide.RULES = {
	{ class = "BasePart", how = "ltm" },
	{ class = "Decal", how = "ltm" }, -- Texture is a Decal subclass
	{ class = "Highlight", how = "enabled" },
	{ class = "SelectionBox", how = "visible" },
	{ class = "SelectionSphere", how = "visible" },
	{ class = "HandleAdornment", how = "visible" }, -- Box/Cylinder/Sphere/Cone/LineHandleAdornment, ImageHandleAdornment
	{ class = "BillboardGui", how = "enabled" },
	{ class = "SurfaceGui", how = "enabled" },
	{ class = "ParticleEmitter", how = "enabled" },
	{ class = "Beam", how = "enabled" },
	{ class = "Trail", how = "enabled" },
	{ class = "Fire", how = "enabled" },
	{ class = "Smoke", how = "enabled" },
	{ class = "Sparkles", how = "enabled" },
	{ class = "Light", how = "enabled" }, -- PointLight, SpotLight, SurfaceLight
	{ class = "ProximityPrompt", how = "enabled" },
} :: { { class: string, how: string } }

function WorldHide.ruleFor(inst: any): string?
	for _, r in WorldHide.RULES do
		if inst:IsA(r.class) then
			return r.how
		end
	end
	return nil
end

local SAVED = "WhSaved" -- the value we replaced, so showing restores what the builder set (a light that was off stays off)

local function apply(d: any, hidden: boolean)
	local how = WorldHide.ruleFor(d)
	if how == nil then
		if d:IsA("ClickDetector") then
			if hidden then
				if d:GetAttribute(SAVED) == nil then
					d:SetAttribute(SAVED, d.MaxActivationDistance)
				end
				d.MaxActivationDistance = 0
			elseif d:GetAttribute(SAVED) ~= nil then
				d.MaxActivationDistance = d:GetAttribute(SAVED)
				d:SetAttribute(SAVED, nil)
			end
		end
		return
	end
	if how == "ltm" then
		d.LocalTransparencyModifier = if hidden then 1 else 0
		if d:IsA("BasePart") then
			if hidden then
				if d:GetAttribute("FgCanQuery") == nil then
					d:SetAttribute("FgCanQuery", d.CanQuery)
					d:SetAttribute("FgCanTouch", d.CanTouch)
				end
				d.CanQuery, d.CanTouch = false, false
			elseif d:GetAttribute("FgCanQuery") ~= nil then
				d.CanQuery = d:GetAttribute("FgCanQuery") == true
				d.CanTouch = d:GetAttribute("FgCanTouch") == true
				d:SetAttribute("FgCanQuery", nil)
				d:SetAttribute("FgCanTouch", nil)
			end
		end
		return
	end
	local prop = if how == "visible" then "Visible" else "Enabled"
	if hidden then
		if d:GetAttribute(SAVED) == nil then
			d:SetAttribute(SAVED, d[prop] == true)
		end
		d[prop] = false
	elseif d:GetAttribute(SAVED) ~= nil then
		d[prop] = d:GetAttribute(SAVED) == true
		d:SetAttribute(SAVED, nil)
	end
end

-- Hides (or shows again) `inst` and everything under it. A BillboardGui or Highlight that sits elsewhere but adorns
-- this stand (Adornee) is the caller's to switch: pass it in `extra`.
function WorldHide.set(inst: any, hidden: boolean, extra: { any }?)
	local all = inst:GetDescendants()
	table.insert(all, inst)
	for _, d in extra or {} do
		table.insert(all, d)
	end
	for _, d in all do
		apply(d, hidden)
	end
end

-- Test helper: the descendants of `inst` that would still draw (empty when it is fully hidden).
function WorldHide.stillDrawn(inst: any): { any }
	local out = {}
	local all = inst:GetDescendants()
	table.insert(all, inst)
	for _, d in all do
		local how = WorldHide.ruleFor(d)
		if how == "ltm" then
			if d.LocalTransparencyModifier < 1 and (d:IsA("Decal") or d.Transparency < 1) then
				table.insert(out, d)
			end
		elseif how == "visible" then
			if d.Visible then
				table.insert(out, d)
			end
		elseif how == "enabled" then
			if d.Enabled then
				table.insert(out, d)
			end
		end
	end
	return out
end

return WorldHide
