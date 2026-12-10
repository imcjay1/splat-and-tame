--!strict
-- Image ids for world FX (spec 6.1 and 6.2). The orchestrator uploads the PNGs in assets/vfx and fills the ids.
-- An id of "" means "not uploaded yet": callers use the engine's default particle look, so nothing is blank.

local FxAssets = {
	glow_soft = "",
	sparkle_4pt = "",
	vfx_paint_droplet = "",
	vfx_splat_decal_1 = "",
	vfx_splat_decal_2 = "",
	vfx_splat_decal_3 = "",
	vfx_splat_decal_4 = "",
	vfx_splat_burst = "",
	vfx_muzzle_star = "",
	vfx_paint_streak = "",
	vfx_smoke_puff = "",
	vfx_sweat_drop = "",
	vfx_ring = "",
	vfx_speed_lines = "",
	vfx_bubble_swirl = "",
	vfx_aurora_ribbon = "",
}

return FxAssets
