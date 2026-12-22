--!strict
-- Orchestrator tool, run in Studio's command context (Edit mode) through the Studio MCP.
-- Builds ReplicatedStorage.CreatureModels.<Id> from the licensed pack template (which lives only
-- in the place file, synced by Rojo from the Mac) plus the art lead's <Id>_roblox.json add-on parts.
-- Paste SPECS from assets/creatures/ours/<Id>/<Id>_roblox.json (Mac only) and texture asset ids
-- once the recoloured atlases are uploaded. texture = nil keeps the pack base texture.
-- Never commit pack data or pack-derived atlases; this file holds only ids and offsets.

local CS = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

type PartSpec = { name: string, parentPart: string, offset: { number }, size: { number }, colour: string, material: string }
type Spec = { id: string, animal: string, texture: string?, height: number?, parts: { PartSpec } }

-- Texture ids are IMAGE ids (resolved from the uploaded decals with InsertService:LoadAsset; a decal id
-- will not work as a TextureID). Uploaded 10 Dec 2026 to Cameron's account (the experience owner).
local IMAGE_IDS = {
	PuffBun = 123774415930552, Mudlet = 115274092509501, -- Mudlet v2 (paler, 11 Dec; v1 was 109597875539534)
	Glimmerhorn = 101086187297274,
	-- v2 recolours, uploaded 11 Dec 2026. v1 ids: Emberbrush 86883402032397 (Tex_Base; meshes carried 90475140364063),
	-- Voltstripe 73715424051990, Nimbusneck 120595164444579, Thunderpaw 133207027413517.
	Emberbrush = 75107618343112, Voltstripe = 98955568486133, Nimbusneck = 101818788819904, Thunderpaw = 136549960305275,
	Sherbet = 71962360206495, Gumdrop = 131897056919569, Sugarflick = 125627143994323, Taffycat = 138069919008308,
	-- world-spec species, uploaded 11 Dec 2026 (approved turntables); built into CreatureModels and saved (place v65)
	Hopsprout = 80416567391938, Pebblit = 109546275289445, Burrowpup = 98704816320188, Mossloth = 139590680442194,
	Bloomtrunk = 120949004080740, Jellybob = 123564210720098, Mallowseal = 88640108911212, Swirlpus = 128107527415427,
	Sugarsphinx = 82710125579965, Glintpip = 89343383361602, Spiralshell = 121126354140805, Lanternfin = 123723357445071,
	Geodeback = 79887612182780, Zapwing = 119706009228400, Rumblecrab = 99782017614195, Gustfin = 115271015085805,
	Thunderback = 118499056691154,
}
-- Pack template per creature (Meadow and Candy, approved 10 Dec). Add-on parts come from the art lead's
-- <Id>_roblox.json on the Mac; paste them into SPECS below when rebuilding.
local SOURCE_ANIMAL = {
	PuffBun = "Bunny", Mudlet = "Piglet", Emberbrush = "Fox", Glimmerhorn = "Stag",
	Sherbet = "Chick", Gumdrop = "Capuchin", Sugarflick = "FennecFox", Taffycat = "Caracal",
}
local _ = IMAGE_IDS, SOURCE_ANIMAL

-- World-spec species and Mudlet v2 (approved by Cameron 11 Dec; atlases uploaded 11 Dec as Image assets).
-- height = target template height in studs (world spec 4.3; in-world = height x Rarities.scale).
local SPECS: { Spec } = {
{id="Hopsprout",animal="TreeFrog",texture="rbxassetid://80416567391938",height=3.4,parts={{name="SproutStem_1",parentPart="Head",offset={-0.0,0.985,0.211},size={0.169,0.422,0.169},colour="#4FA24F",material="SmoothPlastic"},{name="SproutLeafL_1",parentPart="Head",offset={-0.253,1.267,0.211},size={0.422,0.225,0.197},colour="#7BC96F",material="SmoothPlastic"},{name="SproutLeafR_1",parentPart="Head",offset={0.253,1.337,0.211},size={0.422,0.225,0.197},colour="#7BC96F",material="SmoothPlastic"},{name="PaintDab_1",parentPart="Body",offset={-0.774,0.985,0.352},size={0.141,0.281,0.281},colour="#FF9F6B",material="SmoothPlastic"}}},
{id="Pebblit",animal="Gecko",texture="rbxassetid://109546275289445",height=3.4,parts={{name="PaintDab_1",parentPart="Body",offset={-0.125,0.686,0.187},size={0.249,0.125,0.249},colour="#FFD166",material="SmoothPlastic"}}},
{id="Burrowpup",animal="GuardDog",texture="rbxassetid://98704816320188",height=3.8,parts={{name="PaintDab_1",parentPart="Body",offset={-0.446,-0.122,-0.284},size={0.081,0.243,0.081},colour="#7BC96F",material="SmoothPlastic"},{name="PaintDab_2",parentPart="Body",offset={-0.446,-0.081,-0.203},size={0.081,0.162,0.081},colour="#7BC96F",material="SmoothPlastic"}}},
{id="Mossloth",animal="Sloth",texture="rbxassetid://139590680442194",height=4.0,parts={{name="ClawGlowL_1",parentPart="ArmL",offset={0.436,-0.8,-1.018},size={0.157,0.594,0.157},colour="#FFE06A",material="Neon"},{name="ClawGlowL_2",parentPart="ArmL",offset={0.145,-0.8,-1.018},size={0.157,0.594,0.157},colour="#FFE06A",material="Neon"},{name="ClawGlowL_3",parentPart="ArmL",offset={-0.145,-0.8,-1.018},size={0.157,0.594,0.157},colour="#FFE06A",material="Neon"},{name="ClawGlowR_1",parentPart="ArmR",offset={0.145,-0.8,-1.018},size={0.157,0.594,0.157},colour="#FFE06A",material="Neon"},{name="ClawGlowR_2",parentPart="ArmR",offset={-0.145,-0.8,-1.018},size={0.157,0.594,0.157},colour="#FFE06A",material="Neon"},{name="ClawGlowR_3",parentPart="ArmR",offset={-0.436,-0.8,-1.018},size={0.157,0.594,0.157},colour="#FFE06A",material="Neon"},{name="PaintDab_1",parentPart="Body",offset={-1.091,0.218,1.091},size={0.145,0.291,0.436},colour="#FFD166",material="SmoothPlastic"},{name="PaintDab_2",parentPart="Body",offset={-1.091,0.0,1.091},size={0.145,0.145,0.145},colour="#FFD166",material="SmoothPlastic"}}},
{id="Bloomtrunk",animal="Elephant",texture="rbxassetid://120949004080740",height=5.4,parts={{name="Blossom1_1",parentPart="Trunk2",offset={-0.82,-0.603,-0.844},size={0.53,0.53,0.53},colour="#FF9DB8",material="Neon"},{name="Blossom2_1",parentPart="Trunk1",offset={0.82,-0.603,-0.121},size={0.53,0.53,0.53},colour="#FFF1A0",material="Neon"},{name="Blossom3_1",parentPart="Trunk1",offset={-0.82,0.603,0.121},size={0.53,0.53,0.53},colour="#FF9DB8",material="Neon"},{name="Blossom4_1",parentPart="Head",offset={-3.038,1.447,0.723},size={0.53,0.53,0.53},colour="#FF9DB8",material="Neon"},{name="Blossom5_1",parentPart="Head",offset={3.038,0.964,0.723},size={0.53,0.53,0.53},colour="#FF9DB8",material="Neon"},{name="Blossom6_1",parentPart="Head",offset={-3.038,-0.482,0.723},size={0.53,0.53,0.53},colour="#FFF1A0",material="Neon"},{name="Blossom7_1",parentPart="Head",offset={3.038,-0.723,0.723},size={0.53,0.53,0.53},colour="#FFF1A0",material="Neon"},{name="PaintDab_1",parentPart="Body",offset={-3.014,-0.121,2.049},size={0.241,0.241,0.241},colour="#7BC96F",material="Neon"},{name="PaintDab_2",parentPart="Body",offset={-3.014,-0.844,2.29},size={0.241,0.241,0.241},colour="#7BC96F",material="Neon"}}},
{id="Mudlet",animal="Piglet",texture="rbxassetid://115274092509501",height=3.0,parts={{name="PaintDab_1",parentPart="Body",offset={-0.938,-0.188,0.125},size={0.125,0.375,0.125},colour="#FFD166",material="SmoothPlastic"},{name="PaintDab_2",parentPart="Body",offset={-0.938,-0.125,0.25},size={0.125,0.25,0.125},colour="#FFD166",material="SmoothPlastic"}}},
{id="Jellybob",animal="Jellyfish",texture="rbxassetid://123564210720098",height=3.4,parts={{name="PaintDab_1",parentPart="Body",offset={-8.71,1.548,0.387},size={0.387,0.774,0.774},colour="#8FF0D0",material="SmoothPlastic"}}},
{id="Mallowseal",animal="Seal",texture="rbxassetid://88640108911212",height=3.8,parts={{name="PaintDab_1",parentPart="BodyBack",offset={-0.292,0.758,0.058},size={0.117,0.117,0.35},colour="#8FF0D0",material="SmoothPlastic"},{name="PaintDab_2",parentPart="BodyBack",offset={-0.408,0.758,0.117},size={0.117,0.117,0.233},colour="#8FF0D0",material="SmoothPlastic"}}},
{id="Swirlpus",animal="Octopus",texture="rbxassetid://128107527415427",height=4.0,parts={{name="TentTip1_1",parentPart="Tent1",offset={5.358,-0.804,1.072},size={0.579,3.257,2.722},colour="#FF4FA8",material="Neon"},{name="TentTip1_2",parentPart="Tent1",offset={5.358,1.607,0.804},size={0.579,1.65,2.186},colour="#FF4FA8",material="Neon"},{name="TentTip2_1",parentPart="Tent2",offset={4.286,-4.018,0.268},size={0.579,3.257,2.722},colour="#FF4FA8",material="Neon"},{name="TentTip3_1",parentPart="Tent3",offset={1.607,-5.893,-0.536},size={3.257,0.579,2.722},colour="#FF4FA8",material="Neon"},{name="TentTip4_1",parentPart="Tent4",offset={1.072,-6.161,-1.339},size={2.186,0.579,2.186},colour="#FF4FA8",material="Neon"},{name="TentTip4_2",parentPart="Tent4",offset={0.268,-6.161,0.268},size={2.722,0.579,1.115},colour="#FF4FA8",material="Neon"},{name="TentTip4_3",parentPart="Tent4",offset={-0.536,-6.161,-1.072},size={1.115,0.579,1.65},colour="#FF4FA8",material="Neon"},{name="TentTip5_1",parentPart="Tent5",offset={-0.536,-6.161,-1.072},size={3.257,0.579,1.65},colour="#FF4FA8",material="Neon"},{name="TentTip5_2",parentPart="Tent5",offset={-0.268,-6.161,0.268},size={2.722,0.579,1.115},colour="#FF4FA8",material="Neon"},{name="TentTip5_3",parentPart="Tent5",offset={-1.072,-6.161,-2.143},size={2.186,0.579,0.579},colour="#FF4FA8",material="Neon"},{name="TentTip6_1",parentPart="Tent6",offset={-1.607,-5.893,-0.536},size={3.257,0.579,2.722},colour="#FF4FA8",material="Neon"},{name="TentTip7_1",parentPart="Tent7",offset={-4.286,-4.018,0.268},size={0.579,3.257,2.722},colour="#FF4FA8",material="Neon"},{name="TentTip8_1",parentPart="Tent8",offset={-5.358,-0.804,1.072},size={0.579,3.257,2.722},colour="#FF4FA8",material="Neon"},{name="TentTip8_2",parentPart="Tent8",offset={-5.358,1.607,0.804},size={0.579,1.65,2.186},colour="#FF4FA8",material="Neon"},{name="Cherry_1",parentPart="Crown",offset={-0.0,6.215,0.0},size={1.714,1.714,1.714},colour="#FF4F7A",material="SmoothPlastic"},{name="CherryStalk_1",parentPart="Crown",offset={-0.321,7.5,0.0},size={0.429,1.179,0.429},colour="#4FA24F",material="SmoothPlastic"},{name="PaintDab_1",parentPart="Body",offset={-7.768,2.143,2.947},size={0.536,1.072,1.607},colour="#FF8FC7",material="SmoothPlastic"},{name="PaintDab_2",parentPart="Body",offset={-7.768,1.339,2.947},size={0.536,0.536,0.536},colour="#FF8FC7",material="SmoothPlastic"}}},
{id="Sugarsphinx",animal="SandSphinx",texture="rbxassetid://82710125579965",height=5.4,parts={{name="SugarGem1_1",parentPart="Headdress",offset={-0.0,1.132,-1.721},size={0.679,0.679,0.226},colour="#8FF0D0",material="Neon"},{name="SugarGem2_1",parentPart="ScarabCharm",offset={-0.0,-0.0,-0.362},size={0.679,0.679,0.226},colour="#FF8FC7",material="Neon"},{name="SugarGem3_1",parentPart="Headdress",offset={-2.627,-0.679,-0.226},size={0.226,0.453,0.453},colour="#8FF0D0",material="Neon"},{name="SugarGem4_1",parentPart="Headdress",offset={2.627,-0.679,-0.226},size={0.226,0.453,0.453},colour="#8FF0D0",material="Neon"},{name="IcingDrip1_1",parentPart="Headdress",offset={-2.604,-2.378,-1.132},size={0.226,0.679,0.226},colour="#FFF6EC",material="SmoothPlastic"},{name="IcingDrip2_1",parentPart="Headdress",offset={-2.604,-2.265,0.226},size={0.226,0.453,0.226},colour="#FFF6EC",material="SmoothPlastic"},{name="IcingDrip3_1",parentPart="Headdress",offset={2.604,-2.378,-1.132},size={0.226,0.679,0.226},colour="#FFF6EC",material="SmoothPlastic"},{name="IcingDrip4_1",parentPart="Headdress",offset={2.604,-2.265,0.226},size={0.226,0.453,0.226},colour="#FFF6EC",material="SmoothPlastic"},{name="IcingDrip5_1",parentPart="Headdress",offset={-1.359,-1.699,-1.699},size={0.226,0.453,0.226},colour="#FFF6EC",material="SmoothPlastic"},{name="IcingDrip6_1",parentPart="Headdress",offset={1.359,-1.699,-1.699},size={0.226,0.453,0.226},colour="#FFF6EC",material="SmoothPlastic"},{name="PaintDab_1",parentPart="Body",offset={-1.925,0.34,1.699},size={0.226,0.226,0.453},colour="#FF8FC7",material="Neon"},{name="PaintDab_2",parentPart="Body",offset={-1.925,-0.113,1.812},size={0.226,0.679,0.226},colour="#FF8FC7",material="Neon"},{name="PaintDab_3",parentPart="Body",offset={-1.925,-0.0,2.038},size={0.226,0.453,0.226},colour="#FF8FC7",material="Neon"},{name="PaintDab_4",parentPart="Body",offset={-1.925,-0.34,2.265},size={0.226,0.226,0.226},colour="#FF8FC7",material="Neon"}}},
{id="Glintpip",animal="Penguin",texture="rbxassetid://89343383361602",height=3.4,parts={{name="PaintDab_1",parentPart="Scarf",offset={-0.364,0.061,-1.214},size={0.243,0.243,0.121},colour="#7FE6FF",material="SmoothPlastic"}}},
{id="Spiralshell",animal="Nautilus",texture="rbxassetid://121126354140805",height=3.4,parts={{name="PaintDab_1",parentPart="Body",offset={-3.643,2.357,4.501},size={0.429,0.857,0.857},colour="#7FE6FF",material="SmoothPlastic"}}},
{id="Lanternfin",animal="Anglerfish",texture="rbxassetid://123723357445071",height=4.0,parts={{name="LanternGlow_1",parentPart="Spinner",offset={-0.0,0.0,0.0},size={2.143,2.143,2.143},colour="#BFF6FF",material="Neon"},{name="PaintDab_1",parentPart="Body",offset={-3.482,0.0,8.036},size={0.536,1.071,1.607},colour="#C9B6FF",material="SmoothPlastic"},{name="PaintDab_2",parentPart="Body",offset={-3.482,-0.804,8.036},size={0.536,0.536,0.536},colour="#C9B6FF",material="SmoothPlastic"}}},
{id="Geodeback",animal="GiantIsopod",texture="rbxassetid://79887612182780",height=5.0,parts={{name="GeodeTip_1",parentPart="Crystals",offset={-0.0,16.982,-10.956},size={4.47,1.184,3.375},colour="#FFB0EE",material="Neon"},{name="GeodeTip_2",parentPart="Crystals",offset={-0.0,18.078,-10.956},size={2.279,1.184,3.375},colour="#FFB0EE",material="Neon"},{name="GeodeTip_3",parentPart="Crystals",offset={-0.0,19.173,-10.956},size={2.279,1.184,1.184},colour="#FFB0EE",material="Neon"},{name="GeodeTip_4",parentPart="Crystals",offset={-0.0,16.982,1.096},size={2.279,1.184,1.184},colour="#FFB0EE",material="Neon"},{name="PaintDab_1",parentPart="Body",offset={-14.791,4.93,1.096},size={1.096,4.382,1.096},colour="#7FE6FF",material="SmoothPlastic"},{name="PaintDab_2",parentPart="Body",offset={-14.791,5.478,2.739},size={1.096,3.287,2.191},colour="#7FE6FF",material="SmoothPlastic"},{name="PaintDab_3",parentPart="Body",offset={-14.791,3.287,3.287},size={1.096,1.096,1.096},colour="#7FE6FF",material="SmoothPlastic"}}},
{id="Zapwing",animal="Meganeura",texture="rbxassetid://119706009228400",height=3.4,parts={{name="PaintDab_1",parentPart="Body",offset={-1.207,0.464,0.0},size={0.186,0.371,0.371},colour="#FFE14D",material="SmoothPlastic"}}},
{id="Rumblecrab",animal="Crab",texture="rbxassetid://99782017614195",height=3.4,parts={{name="PaintDab_1",parentPart="Body",offset={-4.95,1.2,2.1},size={0.3,0.6,0.6},colour="#FFE14D",material="SmoothPlastic"}}},
{id="Gustfin",animal="Barracuda",texture="rbxassetid://115271015085805",height=3.8,parts={{name="PaintDab_1",parentPart="Body",offset={-4.233,1.743,1.992},size={0.498,1.494,0.498},colour="#FFE14D",material="SmoothPlastic"},{name="PaintDab_2",parentPart="Body",offset={-4.233,1.992,2.49},size={0.498,0.996,0.498},colour="#FFE14D",material="SmoothPlastic"}}},
{id="Thunderback",animal="Silverback",texture="rbxassetid://118499056691154",height=5.0,parts={{name="BackBoltL_1",parentPart="Body",offset={-1.343,1.343,0.733},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltL_2",parentPart="Body",offset={-0.855,0.855,1.343},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltL_3",parentPart="Body",offset={-1.343,0.489,1.954},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltL_4",parentPart="Body",offset={-0.855,-0.0,2.565},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltL_5",parentPart="Body",offset={-1.343,-0.489,3.053},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltR_1",parentPart="Body",offset={1.343,1.343,0.733},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltR_2",parentPart="Body",offset={0.855,0.855,1.343},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltR_3",parentPart="Body",offset={1.343,0.489,1.954},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltR_4",parentPart="Body",offset={0.855,-0.0,2.565},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="BackBoltR_5",parentPart="Body",offset={1.343,-0.489,3.053},size={0.537,0.635,0.537},colour="#FFE14D",material="Neon"},{name="PaintDab_1",parentPart="Body",offset={-2.565,0.122,1.954},size={0.244,0.977,0.244},colour="#3FE0D0",material="SmoothPlastic"},{name="PaintDab_2",parentPart="Body",offset={-2.565,0.244,2.321},size={0.244,0.733,0.489},colour="#3FE0D0",material="SmoothPlastic"},{name="PaintDab_3",parentPart="Body",offset={-2.565,-0.244,2.443},size={0.244,0.244,0.244},colour="#3FE0D0",material="SmoothPlastic"}}},
}

local folder = RS:FindFirstChild("CreatureModels") or Instance.new("Folder")
folder.Name = "CreatureModels"
folder.Parent = RS

local function find(animal: string): Model?
	for _, d in (RS:FindFirstChild("CatchingAnimalsPack") or game.ServerStorage.CatchingAnimalsPack).Animals:GetDescendants() do
		if d:IsA("Model") and d:GetAttribute("AnimalId") == animal then
			return d
		end
	end
	return nil
end

local function build(spec: Spec): Model
	local old = folder:FindFirstChild(spec.id)
	if old then
		old:Destroy()
	end
	local src = find(spec.animal)
	assert(src, "pack template missing: " .. spec.animal)
	local m = src:Clone()
	m.Name = spec.id
	-- our finishes replace the pack's mutations, so strip them
	for _, a in { "Tex_Golden", "Tex_Crystal", "Tex_Fossil", "DisplayName" } do
		m:SetAttribute(a, nil)
	end
	m:SetAttribute("CreatureId", spec.id)
	m:SetAttribute("SourceAnimal", spec.animal)
	for _, d in m:GetDescendants() do
		if d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
	if spec.texture then
		m:SetAttribute("Tex_Base", spec.texture)
		for _, d in m:GetDescendants() do
			if d:IsA("MeshPart") then
				d.TextureID = spec.texture
			end
		end
	end
	for _, p in spec.parts do
		local parent = m:FindFirstChild(p.parentPart, true) :: BasePart
		local part = Instance.new("Part")
		part.Name = p.name
		part.Size = Vector3.new(p.size[1], p.size[2], p.size[3])
		part.Color = Color3.fromHex(p.colour)
		part.Material = (Enum.Material :: any)[p.material]
		part.CanCollide, part.CanQuery, part.CanTouch, part.Massless, part.Anchored = false, false, false, true, false
		part.CFrame = parent.CFrame * CFrame.new(p.offset[1], p.offset[2], p.offset[3])
		local w = Instance.new("WeldConstraint")
		w.Part0 = parent
		w.Part1 = part
		w.Parent = part
		part.Parent = parent
	end
	if spec.height then
		-- add-on offsets are authored at the template's default size, so scale only after welding
		m:ScaleTo(m:GetScale() * spec.height / m:GetExtentsSize().Y)
	end
	assert(CS:HasTag(m, "VoxelAnimal"), "template lost its VoxelAnimal tag")
	m.Parent = folder
	return m
end

for _, spec in SPECS do
	build(spec)
end
return #SPECS
