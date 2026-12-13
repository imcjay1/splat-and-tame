--!strict
-- 3D guidance: a beam from the player to a target plus a bobbing arrow above it. Used for the Sky Ladder
-- pad and the Pen Space stand. Client-only parts under Workspace.SplatGuide. Roblox runtime.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GuideModel = require(script.Parent.GuideModel)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local Guide = {}

type Entry = { target: Instance, anchor: Part, beam: Beam, glow: Beam, a1: Attachment, arrow: GuiObject, hideWithin: number, glowBase: number, style: string }
local entries: { [string]: Entry } = {}
local folder: Folder
-- While the onboarding flow runs it owns the guidance (Onboarding/GuidePath): these beams stay hidden so the player
-- follows one thing at a time. They come back the moment the flow ends.
local suppressed = false
local playerAtt: Attachment? = nil
local playerRoot: BasePart? = nil

local function pivotOf(inst: Instance): Vector3?
	if inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function ensurePlayerAttachment(): Attachment?
	local char = Players.LocalPlayer.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return nil
	end
	if root ~= playerRoot or not playerAtt or playerAtt.Parent ~= root then
		playerRoot = root
		local att = root:FindFirstChild("GuideAttachment")
		if not att then
			att = Instance.new("Attachment")
			att.Name = "GuideAttachment"
			att.Parent = root
		end
		playerAtt = att :: Attachment
		for _, e in entries do
			e.beam.Attachment0 = playerAtt
			e.glow.Attachment0 = playerAtt
		end
	end
	return playerAtt
end

function Guide.clear(key: string)
	local e = entries[key]
	if e then
		e.anchor:Destroy()
		entries[key] = nil
	end
end

-- Points at `target` (Model or BasePart). Replaces any existing guide with the same key. `style` is "bright"
-- (default) or "dim" (GuideModel.styles): a dim beam says "that way, when you are ready".
function Guide.set(key: string, target: Instance, colour: number, hideWithin: number?, style: string?)
	local look = GuideModel.styles[style or "bright"] or GuideModel.styles.bright
	local existing = entries[key]
	if existing and existing.target == target and existing.style == (style or "bright") then
		return -- same target, same look: keep the live beam instead of rebuilding it every second
	end
	Guide.clear(key)
	local pos = pivotOf(target)
	if not pos then
		return
	end
	local anchor = Ui.anchor(folder, pos + Vector3.new(0, 2, 0), "Guide_" .. key)
	local a1 = Instance.new("Attachment")
	a1.Parent = anchor
	local beam = Ui.make("Beam", {
		Attachment0 = ensurePlayerAttachment(), Attachment1 = a1, Width0 = 0.5, Width1 = 0.5,
		Color = ColorSequence.new(Ui.rgb(colour)), LightEmission = 1, FaceCamera = true,
		Segments = 1, Transparency = NumberSequence.new(look.beam),
	}, anchor)
	-- soft wide glow beam under the crisp one, so the line reads against bright sky and grass
	local glow = Ui.make("Beam", {
		Attachment0 = ensurePlayerAttachment(), Attachment1 = a1, Width0 = 1.6, Width1 = 1.6,
		Color = ColorSequence.new(Ui.rgb(colour)), LightEmission = 1, FaceCamera = true,
		Segments = 1, Transparency = NumberSequence.new(look.glow),
	}, anchor)
	local gui = Ui.make("BillboardGui", { Size = UDim2.fromOffset(64, 64), StudsOffset = Vector3.new(0, 5, 0), AlwaysOnTop = true, MaxDistance = 400, LightInfluence = 0 }, anchor)
	-- ink-outlined arrow glyph in the accent colour; the bob runs from Heartbeat so it follows the anchor
	local arrow = Ui.icon("arrowDown", math.floor(56 * look.arrowScale), colour, gui)
	if arrow:IsA("ImageLabel") then
		arrow.ImageTransparency = look.arrowAlpha
	end
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.fromScale(0.5, 0.5)
	entries[key] = { target = target, anchor = anchor, beam = beam, glow = glow, a1 = a1, arrow = arrow, hideWithin = hideWithin or 8, glowBase = look.glow, style = style or "bright" }
end

-- The onboarding flow hides these beams while it runs (see `suppressed`).
function Guide.setSuppressed(on: boolean)
	suppressed = on
end

function Guide.isSuppressed(): boolean
	return suppressed
end

function Guide.has(key: string): boolean
	return entries[key] ~= nil
end

function Guide.init()
	folder = Instance.new("Folder")
	folder.Name = "SplatGuide"
	folder.Parent = Workspace
	RunService.Heartbeat:Connect(function()
		local att = ensurePlayerAttachment()
		local t = os.clock()
		for key, e in entries do
			if not e.target.Parent then
				Guide.clear(key)
			else
				local pos = pivotOf(e.target)
				if pos then
					e.anchor.Position = pos + Vector3.new(0, 2, 0)
					local near = playerRoot ~= nil and (playerRoot.Position - pos).Magnitude < e.hideWithin
					e.beam.Enabled = att ~= nil and not near and not suppressed
					e.glow.Enabled = e.beam.Enabled
					e.arrow.Visible = not suppressed
					-- 0.6 s sine bob, 8 px; the glow beam breathes in step
					local ph = math.sin(t * (2 * math.pi / 1.2))
					e.arrow.Position = UDim2.new(0.5, 0, 0.5, ph * 8)
					e.glow.Transparency = NumberSequence.new(math.min(1, e.glowBase + ph * 0.08))
				end
			end
		end
	end)
end

return Guide
