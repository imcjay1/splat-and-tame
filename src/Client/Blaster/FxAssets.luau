--!strict
-- Image ids for world FX (spec 6.1 and 6.2). The orchestrator uploads the PNGs in assets/vfx and fills the ids.
-- An id of "" means "not uploaded yet": callers use the engine's default particle look, so nothing is blank.

local FxAssets = {
	glow_soft = "rbxassetid://104232649234650",
	sparkle_4pt = "rbxassetid://83192469847470",
	vfx_paint_droplet = "rbxassetid://101862432438231",
	vfx_splat_decal_1 = "rbxassetid://75914334995831",
	vfx_splat_decal_2 = "rbxassetid://85354293910326",
	vfx_splat_decal_3 = "rbxassetid://93800767852487",
	vfx_splat_decal_4 = "rbxassetid://92555052898080",
	vfx_splat_burst = "rbxassetid://87205148359759",
	vfx_muzzle_star = "rbxassetid://112502444230924",
	vfx_paint_streak = "rbxassetid://133008465933849",
	vfx_smoke_puff = "rbxassetid://83241854516944",
	vfx_sweat_drop = "rbxassetid://84251650167045",
	vfx_ring = "rbxassetid://75522847875581",
	vfx_speed_lines = "rbxassetid://98064841212781",
	vfx_bubble_swirl = "rbxassetid://116327490185849",
	vfx_aurora_ribbon = "rbxassetid://72465618148443",
}

return FxAssets
