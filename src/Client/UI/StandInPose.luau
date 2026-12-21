--!strict
-- live11 (21 Dec, seen in Studio: "a headless white body with splayed arms" beside the pod basket). The pure half of
-- StandIn: turning a copied creature Model into a complete, upright, still one. No services and no Roblox globals, so
-- Lune drives it with real CFrames (tests/live11.spec.luau).
--
-- Root cause: 7 of the 86 creature templates (Puff Bun among them) reach the client with no PrimaryPart. The old
-- copies set it to the FIRST BasePart, an ear for Puff Bun; the ear carries its own rotated pivot, so PivotTo laid
-- the whole animal on its back with its head in the ground. The primary part is the rig's "Root" (its PivotOffset is
-- the point on the floor between the feet), never just any part.

local StandInPose = {}

-- Things the server or the client hangs on a caught creature that are not the creature.
StandInPose.EXTRAS = { TameBubble = true, ReservedRing = true, TameGlow = true } :: { [string]: boolean }

-- Where else to stand when the catch spot is taken: rings round it, nearest first.
StandInPose.ROOM = 1.5 -- studs of free space wanted round the body
StandInPose.SPOTS = (function(): { { number } }
	local out: { { number } } = {}
	for _, r in { 2.5, 4, 6, 8.5, 11 } do
		for k = 0, 11 do
			local a = k * math.pi / 6
			table.insert(out, { math.sin(a) * r, math.cos(a) * r })
		end
	end
	return out
end)()

-- Does a body `side` wide and `height` tall standing at a point (px, py, pz: the floor point in a piece's own box
-- space) touch that box of half sizes h?
function StandInPose.touches(px: number, py: number, pz: number, hx: number, hy: number, hz: number, side: number, height: number): boolean
	local r = side / 2
	return math.abs(px) < hx + r and math.abs(pz) < hz + r and py < hy - 0.3 and py + height > -hy
end

-- A reward or egg pet has no wild spot: it stands beside the player, further off the bigger it is, and a giant is
-- shown at BESIDE_MAX studs (a 30-stud Mythic at full size swallowed the player and the whole view).
StandInPose.BESIDE_MAX = 8
function StandInPose.besideScale(extent: number): number
	return math.min(1, StandInPose.BESIDE_MAX / math.max(extent, 0.1))
end
-- wide: a sideways screen has room to stand it clear of the player; a small pet was hidden behind their back.
function StandInPose.besideOffset(extent: number, wide: boolean?): (number, number)
	if wide then
		return 5 + extent / 2, 3
	end
	return 3 + extent / 2, 4 + extent / 2 -- studs right, studs ahead
end

-- The part the model turns about: its own PrimaryPart, else "Root", else the only sensible fallback, the "Body".
-- nil = keep the model's own world pivot (never pick an arbitrary limb).
function StandInPose.primary(m: any): any
	if m.PrimaryPart then
		return m.PrimaryPart
	end
	for _, name in { "Root", "HumanoidRootPart", "Body" } do
		local p = m:FindFirstChild(name)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	return nil
end

-- Every part back to the rig's rest pose, walking the joints out from `root` (a copy taken mid-animation, mid-spin
-- or mid-flight otherwise keeps whatever limb positions it had). Returns how many parts were posed.
function StandInPose.rest(m: any, root: any): number
	type Link = { other: any, kind: string, offset: any }
	local links: { [any]: { Link } } = {}
	local function link(a: any, b: any, offset: any)
		links[a] = links[a] or {}
		table.insert(links[a], { other = b, kind = "", offset = offset })
	end
	for _, j in m:GetDescendants() do
		if j:IsA("JointInstance") then
			local a, b = j.Part0, j.Part1
			if a and b then
				link(a, b, j.C0 * j.C1:Inverse())
				link(b, a, j.C1 * j.C0:Inverse())
			end
		elseif j:IsA("WeldConstraint") then
			local a, b = j.Part0, j.Part1
			if a and b then
				link(a, b, a.CFrame:Inverse() * b.CFrame)
				link(b, a, b.CFrame:Inverse() * a.CFrame)
			end
		end
	end
	local done: { [any]: boolean } = { [root] = true }
	local open = { root }
	local n = 0
	while #open > 0 do
		local p = table.remove(open) :: any
		for _, l in links[p] or {} do
			if not done[l.other] then
				done[l.other] = true
				l.other.CFrame = p.CFrame * l.offset
				n += 1
				table.insert(open, l.other)
			end
		end
	end
	return n
end

-- The first half of prepare on its own: what does not belong to the animal goes, its joints stay, so they can still be
-- read (Fx/RareSetClip.capture) before prepare turns it into loose anchored parts.
function StandInPose.strip(m: any)
	for _, d in m:GetDescendants() do
		if StandInPose.EXTRAS[d.Name] or d:IsA("LuaSourceContainer") or d:IsA("LayerCollector") or d:IsA("Sound") or d:IsA("Highlight") then
			d:Destroy()
		end
	end
	local root = StandInPose.primary(m)
	if root then
		m.PrimaryPart = root
	end
end

-- Strips code, GUIs, sounds, effects that belong to the catch and attributes; anchors every part, no collisions, no
-- queries (camera casts and the blaster never hit it); sets the primary part and the rest pose. false = no parts.
function StandInPose.prepare(m: any): boolean
	for _, d in m:GetDescendants() do
		if StandInPose.EXTRAS[d.Name] or d:IsA("LuaSourceContainer") or d:IsA("LayerCollector") or d:IsA("Sound") or d:IsA("Highlight") then
			d:Destroy()
		end
	end
	local root = StandInPose.primary(m)
	if root then
		m.PrimaryPart = root
	end
	local parts = 0
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	if parts == 0 then
		return false
	end
	for a in m:GetAttributes() do
		m:SetAttribute(a, nil)
	end
	if root then
		StandInPose.rest(m, root)
	end
	-- posed and anchored: from here it is a statue. A joint, an animator or a tag left on it let other code move single
	-- parts (seen in Studio: the Aurora Ray's root turned to the camera while its body turned the other way)
	for _, d in m:GetDescendants() do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") or d:IsA("AnimationController") or d:IsA("KeyframeSequence") then
			d:Destroy()
		end
	end
	for _, tag in m:GetTags() do
		m:RemoveTag(tag)
	end
	return true
end

return StandInPose
