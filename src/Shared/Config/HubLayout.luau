--!strict
-- hub13 (Cameron, 22 Dec: "each person just has their plot of land ... one area where they can upgrade their stats, one
-- area for anything else, machines into one section, a little portal area ... easy to navigate from the front to the
-- back"). Where everything on the main island stands, in studs. Pure data: tools/studio/world/Hub13.luau builds the
-- place from it, tests/hub13.spec.luau checks it, HubRoute reads the bounds.
--
-- North is -z. The street runs north to south, the avenue east to west, the fountain is where they cross:
--
--        SHOP (north west)      |  bridge  |     MACHINES (north east)
--        pens 5 1               |  street  |     pens 6 2
--        UPGRADES (west avenue) | fountain |     PORTALS (gate on the east avenue, portals on its landing)
--        pens 3 7               |  street  |     pens 4 8
--                               | TOP PLAYERS on the south landing
--
-- face: the way a thing's front looks, as { x, z }.

export type Spot = { id: string, x: number, z: number, face: { number } }
export type Portal = { id: string, x: number, z: number, face: { number }, scale: number }

local S, N, E, W = { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 }

local HubLayout = {
	street = { x = 30 }, -- half width
	avenue = { z0 = 4, z1 = 40, x = 136 },
	fountain = { x = 0, z = 22, r = 12 },
	bounds = 212, -- further out than this from the middle is not the hub any more

	-- side: -1 west, 1 east. z: the middle of the plot. The nearest to the four areas come first: DataService hands
	-- them out in this order, so a quiet server has everyone in the middle.
	plots = {
		{ side = -1, z = -22 }, { side = 1, z = -22 }, { side = -1, z = 66 }, { side = 1, z = 66 },
		{ side = -1, z = -74 }, { side = 1, z = -74 }, { side = -1, z = 118 }, { side = 1, z = 118 },
	},
	-- in front of every pen: the pad on the street, looking at the pen, and the first animals between the two
	padX = 16, zoneX = 30, zoneSize = { 12, 10 }, -- across the street, along it
	-- first10: along the street from the pad, so the player's own body never hides the first animal; +1 is their right
	zoneSide = 9,
	penX = 47, -- the pen's front fence; Logic/PetStage says how wide and how deep

	upgrades = {
		{ id = "FireRate", x = -48, z = 8, face = S }, { id = "PaintStrength", x = -62, z = 8, face = S },
		{ id = "BlasterRange", x = -76, z = 8, face = S }, { id = "Luck", x = -90, z = 8, face = S },
		{ id = "PenSpace", x = -48, z = 36, face = N }, { id = "PetPower", x = -62, z = 36, face = N },
		{ id = "PetRange", x = -76, z = 36, face = N },
	} :: { Spot },
	-- Cameron, 22 Dec: "they are opposite each other so close they are hard to read". A horseshoe on the east landing,
	-- open to the avenue: every name faces whoever walks up, in island order from left to right. The back two stand
	-- either side of the bridge, bigger because they are further off; the front two are small enough not to cover them.
	portals = {
		{ id = "Meadow", x = 155, z = -7, face = { -1, 0.8 }, scale = 0.7 }, { id = "Candy", x = 197, z = -0.5, face = W, scale = 0.9 },
		{ id = "Crystal", x = 197, z = 44.5, face = W, scale = 0.9 }, { id = "Storm", x = 155, z = 51, face = { -1, -0.8 }, scale = 0.7 },
	} :: { Portal },
	shop = {
		{ id = "Pods", x = -62, z = -131, face = S }, { id = "Nest", x = -40, z = -122, face = S },
		{ id = "Gift", x = -91, z = -126, face = S }, { id = "Store", x = -116, z = -123, face = S },
	} :: { Spot },
	machines = {
		{ id = "Index", x = 46, z = -130, face = S }, { id = "Forge", x = 70, z = -130, face = S },
		{ id = "Rebirth", x = 94, z = -130, face = S }, { id = "Skill", x = 119, z = -130, face = S },
	} :: { Spot },
	top = { boards = { x = -31, z = 172, face = E }, podium = { x = 29, z = 164, face = W }, group = { x = 30, z = 192, face = W } },

	-- one sign an area, the same shape everywhere; colour also paints the ground of the area
	signs = {
		{ id = "Upgrades", text = "UPGRADES", icon = "upgrade", colour = 0xFF8A1F, x = -36, z = 22, y = 13, wide = 28, face = E },
		{ id = "Portals", text = "PORTALS", icon = "island", colour = 0x19A7E0, x = 36, z = 22, y = 13, wide = 28, face = W },
		{ id = "Shop", text = "SHOP", icon = "shop", colour = 0xFF4FA3, x = -62, z = -118, y = 11, wide = 26, face = S },
		{ id = "Machines", text = "MACHINES", icon = "fuse", colour = 0x8B5CF6, x = 82, z = -138, y = 20, wide = 30, face = S },
	},
	-- the painted ground of each area: x0, z0, x1, z1
	floors = {
		Upgrades = { -98, 4, -32, 40 }, Portals = { 145, -13, 205, 57 }, Shop = { -132, -140, -32, -102 }, Machines = { 32, -140, 132, -102 },
	},
	-- painted the same colour: the way from an area's gate to the area
	paths = { Portals = { 32, 4, 145, 40 } } :: { [string]: { number } },
	-- the way home from an island: beside where the player lands on its first stage, in that pad's own frame
	-- Thunderhead's portal back to Glassreach stands where the others have room: 4 studs from it, going home carried you there
	home = { x = -15, z = 4, scale = 0.55, at = { Storm = { 4, -20 } } :: { [string]: { number } } },
}

-- where an island's way home stands, in its first pad's frame
function HubLayout.homeAt(id: string): (number, number)
	local a = HubLayout.home.at[id]
	return if a then a[1] else HubLayout.home.x, if a then a[2] else HubLayout.home.z
end

function HubLayout.pad(i: number): (number, number)
	local p = HubLayout.plots[i]
	return p.side * HubLayout.padX, p.z
end

return HubLayout
