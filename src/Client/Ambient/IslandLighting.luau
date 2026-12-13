--!strict
-- Island lighting, sky, clouds and the cloud sea (world spec 2.4 and 2.6). Client-local. Follows AmbientZone
-- (CurrentStage first, Config.Islands bounds as fallback) and crossfades Lighting, Atmosphere, Bloom,
-- ColorCorrection, SunRays and Clouds between the Config.Lighting presets: 2.0 s between islands, 1.5 s for
-- a stage tweak. Pure maths in LightingModel. Roblox runtime.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AmbientZone = require(script.Parent.AmbientZone)
local LightingModel = require(script.Parent.LightingModel)
local Blaster = script.Parent.Parent:WaitForChild("Blaster")
local FxAssets = require(Blaster:WaitForChild("FxAssets"))
local FxSettings = require(Blaster:WaitForChild("FxSettings"))

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cfg = require(Shared:WaitForChild("Config"):WaitForChild("Lighting")) :: any

local IslandLighting = {}

-- Studio-only check hook: set this attribute on the LocalPlayer to a StageId (or "Home") to preview a look
-- without travelling; clear it to go back to the real CurrentStage.
local DEV_ATTR = "DevAmbientStage"
-- Client-local attribute on Lighting with the key of the look being shown, for Studio checks.
local LOOK_ATTR = "SplatLook"

type Fx = {
	atmosphere: Atmosphere,
	sky: Sky,
	bloom: BloomEffect,
	grade: ColorCorrectionEffect,
	rays: SunRaysEffect,
	clouds: Clouds?,
	sea: Part?,
	seaLayers: { Decal },
}

local fx: Fx
local fade: LightingModel.Fade
local presetNow: string? = nil
local skyNow: string? = nil
local placeSkyFaces: { [string]: string } = {}
local started = false
local seaTransparency = 0 -- the look's seaTransparency, applied on top of each layer's own

local function c3(c: LightingModel.RGB): Color3
	return Color3.new(c.r, c.g, c.b)
end

local function findOrMake(parent: Instance, class: string, name: string, accept: ((Instance) -> boolean)?): any
	for _, ch in parent:GetChildren() do
		if ch:IsA(class) and (accept == nil or accept(ch)) then
			return ch
		end
	end
	local n = Instance.new(class)
	n.Name = name
	n.Parent = parent
	return n
end

-- Other client systems add their own short-lived ColorCorrections (lightning flash, sky takeover, cinematic
-- grade, all named Splat*). The island grade adopts a place-made one only if it is not one of those.
local function notScripted(inst: Instance): boolean
	return string.sub(inst.Name, 1, 5) ~= "Splat" or inst.Name == "SplatIslandGrade"
end

local function applyGlobals()
	local g = Cfg.global
	pcall(function()
		(Lighting :: any).Technology = (Enum.Technology :: any)[g.technology]
	end)
	pcall(function()
		Lighting.GlobalShadows = g.globalShadows
		Lighting.ShadowSoftness = g.shadowSoftness
		Lighting.EnvironmentDiffuseScale = g.environmentDiffuseScale
		Lighting.EnvironmentSpecularScale = g.environmentSpecularScale
	end)
end

local FACE_PROPS = { bk = "SkyboxBk", dn = "SkyboxDn", ft = "SkyboxFt", lf = "SkyboxLf", rt = "SkyboxRt", up = "SkyboxUp" }

local function applySky(key: string)
	if key == skyNow then
		return
	end
	skyNow = key
	local s = Cfg.skies[key]
	if not s then
		return
	end
	local sky = fx.sky
	for face, prop in FACE_PROPS do
		local id = s.faces[face]
		;(sky :: any)[prop] = if id ~= "" then id else placeSkyFaces[prop]
	end
	sky.StarCount = s.starCount
	sky.SunAngularSize = s.sunAngularSize
	sky.MoonAngularSize = s.moonAngularSize
	sky.CelestialBodiesShown = s.celestialBodiesShown
end

-- Cloud sea (render3, 13 Dec 2026): a soft disc, not a tile. The part itself is invisible (Transparency 1); its top
-- face carries Decals of the radial soft-glow image, stretched over the whole face, so the sea fades out to nothing
-- well inside the part's square: no edges, no corners. Decals stretch the image over the face, so a radially
-- symmetric image needs no UV orientation; stacking two layers broadens the opaque middle. It follows the camera in
-- x and z (a disc has no pattern to slide) at Cfg.cloudSea.y, far under the islands.
local function buildSea()
	local sc = Cfg.cloudSea
	if not sc.enabled then
		return
	end
	local p = Instance.new("Part")
	p.Name = "SplatCloudSea"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Material = Enum.Material.SmoothPlastic
	p.Size = Vector3.new(sc.size, 1, sc.size)
	p.Position = Vector3.new(0, sc.y, 0)
	local layers = {}
	local image = (FxAssets :: any)[sc.image] or FxAssets.glow_soft
	for i, l in sc.layers do
		local d = Instance.new("Decal")
		d.Name = "SeaLayer" .. i
		d.Face = Enum.NormalId.Top
		d.Texture = image
		d.Transparency = l.transparency
		d.ZIndex = i
		d.Parent = p
		table.insert(layers, d)
	end
	p.Parent = Workspace
	fx.sea = p
	fx.seaLayers = layers
end

local function build()
	fx = {
		atmosphere = findOrMake(Lighting, "Atmosphere", "SplatAtmosphere"),
		sky = findOrMake(Lighting, "Sky", "SplatSky"),
		bloom = findOrMake(Lighting, "BloomEffect", "SplatIslandBloom", notScripted),
		grade = findOrMake(Lighting, "ColorCorrectionEffect", "SplatIslandGrade", notScripted),
		rays = findOrMake(Lighting, "SunRaysEffect", "SplatIslandRays", notScripted),
		clouds = nil,
		sea = nil,
		seaLayers = {},
	}
	for _, prop in FACE_PROPS do
		placeSkyFaces[prop] = (fx.sky :: any)[prop]
	end
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		-- Clouds is a sky layer, not Terrain voxels (spec 2.7 forbids only voxels)
		local ok, clouds = pcall(findOrMake, terrain, "Clouds", "SplatClouds")
		if ok then
			fx.clouds = clouds
		end
	end
	buildSea()
end

local function write(look: LightingModel.Look)
	Lighting.ClockTime = look.clockTime
	Lighting.Brightness = look.brightness
	Lighting.ExposureCompensation = look.exposure
	Lighting.Ambient = c3(look.ambient)
	Lighting.OutdoorAmbient = c3(look.outdoorAmbient)
	Lighting.ColorShift_Top = c3(look.shiftTop)
	Lighting.ColorShift_Bottom = c3(look.shiftBottom)
	Lighting.FogColor = c3(look.fogColor) -- ignored while an Atmosphere exists; kept for the no-Atmosphere fallback

	local a = fx.atmosphere
	a.Density = look.atmoDensity
	a.Offset = look.atmoOffset
	a.Color = c3(look.atmoColor)
	a.Decay = c3(look.atmoDecay)
	a.Glare = look.atmoGlare
	a.Haze = look.atmoHaze

	local low = FxSettings.low()
	local g = fx.grade
	g.Saturation = look.ccSaturation
	g.Contrast = look.ccContrast
	g.Brightness = look.ccBrightness
	g.TintColor = c3(look.ccTint)

	local b = fx.bloom
	b.Intensity = if low then look.bloomIntensity * 0.6 else look.bloomIntensity
	b.Size = look.bloomSize
	b.Threshold = look.bloomThreshold

	local r = fx.rays
	r.Intensity = look.raysIntensity
	r.Spread = look.raysSpread
	r.Enabled = not low

	local clouds = fx.clouds
	if clouds then
		clouds.Cover = look.cloudCover
		clouds.Density = look.cloudDensity
		clouds.Color = c3(look.cloudColor)
		clouds.Enabled = not low
	end

	if fx.sea then
		-- layer 1 is the sea colour, the layers over it the lighter puff colour
		local sea, puff = c3(look.seaColor), c3(look.seaPuff)
		for i, d in fx.seaLayers do
			d.Color3 = if i == 1 then sea else puff
		end
		seaTransparency = look.seaTransparency
	end

	applySky(look.sky)
end

local function stepSea(_dt: number)
	local sea = fx.sea
	local cam = Workspace.CurrentCamera
	if not sea or not cam then
		return
	end
	local sc = Cfg.cloudSea
	local low = FxSettings.low()
	local p = cam.CFrame.Position
	local x, z = LightingModel.seaCentre(p.X, p.Z, sc.tile)
	if sea.Position.X ~= x or sea.Position.Z ~= z then
		sea.Position = Vector3.new(x, sc.y, z)
	end
	for i, d in fx.seaLayers do
		local on = not low or i <= sc.lowEffectsLayers
		d.Transparency = if on then LightingModel.seaLayerTransparency(sc.layers[i].transparency, seaTransparency) else 1
	end
end

local function lookFor(place: any): LightingModel.Look
	return LightingModel.target(Cfg, place.preset, place.area, place.lighting, place.stageId)
end

local function onPlace(place: any)
	local duration = LightingModel.fadeFor(Cfg, presetNow, place.preset)
	presetNow = place.preset
	LightingModel.retarget(fade, lookFor(place), duration)
	Lighting:SetAttribute(LOOK_ATTR, place.key)
end

function IslandLighting.start()
	if started then
		return
	end
	started = true
	applyGlobals()
	build()
	local place = AmbientZone.get()
	presetNow = place.preset
	fade = LightingModel.newFade(lookFor(place))
	write(fade.to)
	Lighting:SetAttribute(LOOK_ATTR, place.key)
	AmbientZone.onChanged(function(p)
		onPlace(p)
	end)

	local player = Players.LocalPlayer
	if RunService:IsStudio() and player then
		player:GetAttributeChangedSignal(DEV_ATTR):Connect(function()
			local v = player:GetAttribute(DEV_ATTR)
			AmbientZone.devOverride(if type(v) == "string" and v ~= "" then v else nil)
		end)
	end

	local lowWas = FxSettings.low()
	RunService.RenderStepped:Connect(function(dt)
		local running = LightingModel.step(fade, dt)
		local low = FxSettings.low()
		if running or low ~= lowWas then
			lowWas = low
			write(LightingModel.current(fade))
		end
		stepSea(dt)
	end)
end

return IslandLighting
