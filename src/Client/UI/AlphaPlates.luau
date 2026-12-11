--!strict
-- Alpha nameplate: a billboard over any live creature the server marks Alpha = true, reading "Alpha" and the species
-- name in the creature's rarity colour, with a slow light pulse so it can be found across a stage. Billboards are
-- parented to the creature model, so they vanish when it is tamed or despawns. Roblox runtime.

local Workspace = game:GetService("Workspace")

local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Motion = require(script.Parent.Motion)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.UiKit)

local AlphaPlates = {}

local Config = Deps.Config
local Attr = Deps.World.CreatureAttributes

local function partOf(model: Model): BasePart?
	if model.PrimaryPart then
		return model.PrimaryPart
	end
	return model:FindFirstChildWhichIsA("BasePart", true)
end

local function attach(model: Model)
	if model:FindFirstChild("AlphaPlate") then
		return
	end
	task.spawn(function()
		local part: BasePart? = nil
		for _ = 1, 40 do -- the model streams in part by part
			part = partOf(model)
			if part then
				break
			end
			task.wait(0.25)
		end
		if not part or not model.Parent or model:FindFirstChild("AlphaPlate") then
			return
		end
		local creatureId = model:GetAttribute(Attr.CreatureId)
		local def = if type(creatureId) == "string" then Config.CreatureById[creatureId] else nil
		local rarityId = model:GetAttribute(Attr.Rarity)
		local colour = Theme.rarityText(if type(rarityId) == "string" then rarityId else nil)
		local height = model:GetExtentsSize().Y
		local bb = Ui.make("BillboardGui", {
			Name = "AlphaPlate", Adornee = part, Size = UDim2.fromOffset(190, 62), StudsOffsetWorldSpace = Vector3.new(0, height / 2 + 2.5, 0),
			AlwaysOnTop = false, MaxDistance = 220, LightInfluence = 0, Active = false,
		}, model)
		-- soft pulse behind the text
		local glow = Ui.make("Frame", { Name = "Pulse", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 0.9), BackgroundColor3 = Ui.rgb(colour), BackgroundTransparency = 0.8, BorderSizePixel = 0, Active = false }, bb)
		Ui.pill(glow)
		Motion.loop(glow, 0.9, "sine", { BackgroundTransparency = 0.45 }, true)
		Ui.text({
			Name = "Kicker", text = string.upper(Copy.alpha.plate), font = "heavy", size = 16, colour = Theme.grad.gold.top,
			Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 6), ZIndex = 3,
		}, bb)
		Ui.text({
			Name = "Species", text = if def then def.displayName else "", font = "display", size = 26, colour = colour, fit = true, minSize = 14,
			Size = UDim2.new(1, -12, 0, 30), Position = UDim2.fromOffset(6, 26), ZIndex = 3,
		}, bb)
	end)
end

local function watch(folder: Instance)
	local function consider(inst: Instance)
		if inst:IsA("Model") then
			if inst:GetAttribute(Attr.Alpha) == true then
				attach(inst)
			end
			inst:GetAttributeChangedSignal(Attr.Alpha):Connect(function()
				if inst:GetAttribute(Attr.Alpha) == true then
					attach(inst)
				end
			end)
		end
	end
	for _, ch in folder:GetChildren() do
		consider(ch)
	end
	folder.ChildAdded:Connect(consider)
end

function AlphaPlates.init()
	task.spawn(function()
		watch(Workspace:WaitForChild(Deps.World.Folders.Creatures))
	end)
end

return AlphaPlates
