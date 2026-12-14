--!strict
-- Pure: the auto-run state machine (14 Dec movement). No requires, no Roblox globals (tests/move_logic.spec.luau).
--
--   Off      -- toggle -->  Running
--   Running  -- toggle -->  Off
--   Running  -- a panel or centre moment opens (blocked) -->  Paused
--   Paused   -- it closes -->  Running
--   Paused   -- toggle -->  Off
--   Running  -- grounded, not steering, slower than wallSpeedFraction x WalkSpeed for wallSeconds -->  Off ("Wall")
--   any      -- stop(reason) (death, respawn) -->  Off
--
-- step returns the command for this frame: "Forward" (run along the camera's flat forward), "Steer" (the player's
-- own stick or keys move the character; auto-run stays on) or "None".

local AutoRunLogic = {}

export type Mode = "Off" | "Running" | "Paused"
export type State = { mode: Mode, wallTime: number, reason: string? }
export type Input = {
	blocked: boolean, -- a panel, popup, centre moment or cinematic is up
	steering: boolean, -- move vector past the stick deadzone
	grounded: boolean,
	speed: number, -- horizontal speed, studs/s
	walkSpeed: number,
	dt: number,
}
export type Cfg = { wallSeconds: number, wallSpeedFraction: number, stickDeadzone: number }

function AutoRunLogic.new(): State
	return { mode = "Off", wallTime = 0, reason = nil }
end

function AutoRunLogic.isOn(s: State): boolean
	return s.mode ~= "Off"
end

function AutoRunLogic.toggle(s: State)
	if s.mode == "Off" then
		s.mode = "Running"
		s.reason = nil
	else
		s.mode = "Off"
		s.reason = "Toggle"
	end
	s.wallTime = 0
end

function AutoRunLogic.stop(s: State, reason: string)
	if s.mode ~= "Off" then
		s.mode = "Off"
		s.reason = reason
	end
	s.wallTime = 0
end

-- Length of a 2D move vector past the deadzone counts as steering.
function AutoRunLogic.steering(x: number, z: number, deadzone: number): boolean
	return x * x + z * z > deadzone * deadzone
end

function AutoRunLogic.step(s: State, i: Input, cfg: Cfg): string
	if s.mode == "Off" then
		return "None"
	end
	if i.blocked then
		s.mode = "Paused"
		s.wallTime = 0
		return "None"
	end
	if s.mode == "Paused" then
		s.mode = "Running"
	end
	if i.steering then
		s.wallTime = 0
		return "Steer"
	end
	if i.grounded then
		if i.speed < i.walkSpeed * cfg.wallSpeedFraction then
			s.wallTime += math.max(0, i.dt)
			if s.wallTime > cfg.wallSeconds then
				AutoRunLogic.stop(s, "Wall")
				return "None"
			end
		else
			s.wallTime = 0
		end
	end
	return "Forward"
end

return AutoRunLogic
