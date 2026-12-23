--!strict
-- Pure rules for WorldLife: which kit pieces move, how, and how many at once. No requires, no Roblox globals.

local Logic = {}

Logic.RADIUS = { desktop = 150, tablet = 120, phone = 90, low = 55 } -- studs from the camera
Logic.CAP = { desktop = 110, tablet = 70, phone = 40, low = 12 } -- pieces moving at once

-- first match wins
local KINDS: { { string } } = {
	{ "^O_Windmill_Sails", "sails" }, { "^C_CandyWindmill_Sails", "sails" }, { "^D_Pinwheel", "twist" },
	{ "^N_Tree_Dead", "" }, { "^N_Tree_Oak_XL", "" }, { "^N_Tree", "tree" }, { "^C_CottonCandyTree", "tree" }, { "^X_FrostPine", "tree" },
	{ "^X_GlassTree", "pulse" }, { "^St_CloudTree", "tree" },
	{ "^N_Sunflower", "reed" }, { "^N_Cattail", "reed" }, { "^N_Reeds", "reed" }, { "^N_Flower_", "reed" }, { "^N_Fern", "reed" },
	{ "^St_MarshReeds", "reed" }, { "^C_LicoriceReeds", "reed" }, { "^N_Bush", "bush" }, { "^C_GumdropBush", "jelly" }, { "^C_JellyCube", "jelly" },
	{ "^C_Lollipop", "twist" }, { "^D_Flag", "flag" }, { "^St_WindSock", "flag" }, { "^St_WeatherVane", "flag" }, { "^D_Windchime", "bush" },
	{ "^N_LilyPad", "float" }, { "^C_LemonSliceRaft", "float" }, { "^St_CloudWisp", "drift" }, { "^X_StarSparkle", "spin" }, { "^St_CycloneRing", "spin" },
	{ "^X_Crystal_[MLX]", "pulse" }, { "^X_CrystalLamp", "pulse" }, { "^X_CrystalFlower", "pulse" }, { "^X_Prism", "pulse" }, { "^X_Aurora", "pulse" },
	{ "^St_Pylon", "pulse" }, { "^St_TeslaCoil", "pulse" }, { "^St_LightningRod", "pulse" }, { "^D_LampString", "pulse" }, { "^D_StoneLantern", "pulse" },
	{ "^O_Lantern_Post", "pulse" }, { "^N_Mushroom_XL", "bush" }, { "^N_Mushroom_L", "bush" },
}

function Logic.kindOf(kitId: any): string?
	if type(kitId) ~= "string" then
		return nil
	end
	for _, k in KINDS do
		if string.find(kitId, k[1]) then
			return if k[2] ~= "" then k[2] else nil
		end
	end
	return nil
end

-- Kinds that go all the way round: they turn about the middle of what is drawn, never about the pivot under it.
-- "all" = the middle in every direction (sails face you), "flat" = the middle seen from above (rings).
Logic.HUB = { sails = "all", spin = "flat" } :: { [string]: string }

local sin, cos = math.sin, math.cos

-- lift (studs) and turns (radians, about x, y, z) of a piece about its foot (or its HUB)
function Logic.pose(kind: string, t: number, seed: number): (number, number, number, number)
	local gust = 0.75 + 0.25 * sin(t * 0.23 + seed * 0.1) -- the whole wood breathes together
	if kind == "tree" then
		return 0, 0.022 * gust * sin(t * 1.1 + seed), 0, 0.028 * gust * sin(t * 0.9 + seed * 1.7)
	elseif kind == "reed" then
		return 0, 0.09 * gust * sin(t * 1.9 + seed), 0, 0.11 * gust * sin(t * 1.5 + seed * 1.3)
	elseif kind == "bush" then
		return 0, 0.03 * gust * sin(t * 1.6 + seed), 0, 0.03 * gust * cos(t * 1.4 + seed)
	elseif kind == "jelly" then
		local k = math.max(0, sin(t * 0.7 + seed)) ^ 8 -- a wobble now and then
		return 0, 0.07 * k * sin(t * 13), 0, 0.07 * k * cos(t * 13)
	elseif kind == "twist" then
		return 0, 0, 0.5 * sin(t * 0.8 + seed), 0
	elseif kind == "flag" then
		return 0, 0, 0.22 * sin(t * 1.7 + seed) + 0.07 * sin(t * 4.1 + seed), 0
	elseif kind == "float" then
		return 0.18 * sin(t * 1.2 + seed), 0, 0.12 * sin(t * 0.4 + seed), 0.02 * sin(t * 0.9 + seed)
	elseif kind == "drift" then
		return 0.6 + 0.6 * sin(t * 0.6 + seed), 0, 0.15 * sin(t * 0.3 + seed), 0
	elseif kind == "spin" then
		return 0.4 + 0.4 * sin(t + seed), 0, (t * 0.8 + seed) % 6.2831853, 0
	elseif kind == "sails" then
		return 0, 0, 0, (t * 0.7) % 6.2831853
	end
	return 0, 0, 0, 0
end

-- Balloon i's place at time t: slow loops through the gaps between the islands. x, y, z, yaw.
local LOOPS = {
	-- ring12: one in each corner between two islands
	{ 285, 150, -290, 62, 62, 420 }, { 285, 195, 330, 62, 62, 520 }, { -285, 170, 330, 62, 62, 560 }, { -300, 215, -290, 60, 60, 600 },
}
function Logic.balloon(i: number, t: number): (number, number, number, number)
	local l = LOOPS[(i - 1) % #LOOPS + 1]
	local a = 2 * math.pi * (t / l[6]) + i * 1.7
	return l[1] + l[4] * cos(a), l[2] + 9 * sin(t * 0.35 + i), l[3] + l[5] * sin(a), t * 0.05 + i
end

return Logic
