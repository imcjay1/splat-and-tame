--!strict
-- Alias for the pass-4 FX library (docs/pass4_design.md row vfx4 names it Vfx). Everything lives in
-- src/Client/Fx; this only re-exports it with the Vfx.play(name, target, opts) shape.
--   local Vfx = require(<Client>.Vfx.Vfx)
--   Vfx.play("levelUpBurst", player)            Vfx.play("fuseBurst", nil, { action = "Gold" })
--   Vfx.play("unlockBeam", forgeModel)           Vfx.applyVariant(petModel, "Shiny")
--   local guide = Vfx.guideBeam(targetPart)      guide.setTarget(nextPart); guide.destroy()

local Fx = require(script.Parent.Parent:WaitForChild("Fx"):WaitForChild("Fx"))

local Vfx = {}

function Vfx.play(name: string, target: any?, opts: any?)
	Fx.playAt(name, target, opts)
end

Vfx.fx = Fx
Vfx.petShot = Fx.petShot
Vfx.applyVariant = Fx.applyVariant
Vfx.clearVariant = Fx.clearVariant
Vfx.petTrail = Fx.petTrail
Vfx.setStars = Fx.setStars
Vfx.guideBeam = Fx.guideBeam
Vfx.styleGuideBeam = Fx.styleGuideBeam
Vfx.stats = Fx.stats
Vfx.has = Fx.has

return Vfx
