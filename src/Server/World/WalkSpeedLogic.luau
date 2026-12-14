--!strict
-- Pure: walk speed from the summed Speed pet buff (0.25 = +25%). DataService.getPetBuffs is already
-- capped by Config.Pets.caps; the cap is applied again here so a bad value can never make a player
-- fast enough to skip a gate barrier.

local WalkSpeedLogic = {}

WalkSpeedLogic.BASE = 16 -- Roblox default. Superseded 14 Dec by Config.Movement.baseWalkSpeed (MovementLogic.resolve)

function WalkSpeedLogic.speed(base: number, buff: any, cap: number): number
	local b = 0
	if type(buff) == "number" and buff == buff then
		b = math.clamp(buff, 0, cap)
	end
	return math.floor(base * (1 + b) * 10 + 0.5) / 10
end

function WalkSpeedLogic.needsUpdate(current: number, target: number): boolean
	return math.abs(current - target) > 0.05
end

return WalkSpeedLogic
