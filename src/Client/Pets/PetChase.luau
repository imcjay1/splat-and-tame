--!strict
-- Pets that go to the animal (Cameron, 23 Dec: "they should spread out more and travel to the animal when shooting and
-- return when done"). Where each pet stands round the target, how fast it gets there and when it comes home. Pure: no
-- requires, no Roblox globals (tests/pets_chase.spec.luau). PetController moves the models; the damage is the server's and
-- does not wait for the picture.

local PetChase = {}

PetChase.LINGER = 2.4 -- seconds after the team's last shot at it before the pets go home (one pet fires every 1.8 s)
PetChase.RUN = 62 -- studs a second at most on the way out: 60 studs in about a second
PetChase.HOME = 54 -- and on the way back
PetChase.ARRIVE = 7 -- 1/s, how softly it stops
PetChase.CLEAR = 2.5 -- studs of air between the animal's side and a pet's
PetChase.LOST = 260 -- further than this from the owner a pet is not walked home, it is put there
PetChase.HOME_NEAR = 4 -- this close to its slot it is following again

-- Degrees round the animal from the side its owner is on. The owner's own line of fire (within 40 degrees) stays open, and
-- the first pets take the flanks, where the player can see them.
PetChase.ANGLES = { 75, -75, 130, -130, 180, 45, -45, 105, -105, 155, -155 }

-- The spot for pet `i`: cx, cz the animal, ox, oz the owner, radius the animal's half width, own the pet's.
function PetChase.spot(i: number, cx: number, cz: number, ox: number, oz: number, radius: number, own: number): (number, number)
	local dx, dz = ox - cx, oz - cz
	local base = if dx * dx + dz * dz > 1e-4 then math.atan2(dz, dx) else 0
	local a = base + math.rad(PetChase.ANGLES[(i - 1) % #PetChase.ANGLES + 1])
	local r = math.max(0, radius) + PetChase.CLEAR + math.max(0, own)
	return cx + math.cos(a) * r, cz + math.sin(a) * r
end

-- One frame towards (tx, tz): full speed, then easing in. Returns the new place and the distance still to go.
function PetChase.step(x: number, z: number, tx: number, tz: number, dt: number, speed: number): (number, number, number)
	local dx, dz = tx - x, tz - z
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 1e-3 or dt <= 0 then
		return x, z, d
	end
	local go = math.min(d * (1 - math.exp(-dt * PetChase.ARRIVE)), speed * dt)
	return x + dx / d * go, z + dz / d * go, d - go
end

-- Still fighting: the team shot at it a moment ago and it is still there to be shot at.
function PetChase.fighting(now: number, lastShot: number, alive: boolean): boolean
	return alive and now - lastShot <= PetChase.LINGER
end

return PetChase
