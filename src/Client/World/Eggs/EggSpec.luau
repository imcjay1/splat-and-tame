--!strict
-- Every pod's model and podium, in one place (premium12 eggs). Pure data: no requires, no Roblox globals. Read by the
-- world runtime (EggShow), the hatch screen (UI/HatchEgg), the Studio tool (EggsBuild) and the tests.
--
-- ADD A POD (a premium egg for the Robux store, say): one entry in Spec.PODS under its egg id, plus its models
-- E_Pod_<kit>_<part>. No code changes: without a motion of its own in EggLogic.STORY it gets the shared one
-- (EggLogic.plain). docs/eggs12.md walks through it.
--
-- Units: studs from the egg's base centre, front is -Z. All parts of a pod are built on one grid, so each sits right at
-- the egg's own CFrame; `joint` is only where a part turns. A part's place in the world is
--   base x turn to the player x egg motion x (the part it rides `on`) x its copy's turn x its own motion about `joint`
-- `free` parts skip the egg's own motion (a cloud does not hop with the egg it follows).
-- copies: the same mesh several times, turned about the upright axis (yaw) or about the front axis (roll) at `centre`.

local Spec = {}

export type Copy = { yaw: number?, roll: number? }
export type Part = {
	id: string, -- KitId E_Pod_<kit>_<id>
	joint: { number },
	on: string?, -- rides on this part (Up, mostly), one level deep
	free: boolean?,
	copies: { Copy }?,
	centre: { number }?, -- what copies turn about (default 0, 0, 0)
	neon: number?, -- colour of its glowing cells, over the palette's
}
export type Pod = {
	kit: string,
	idea: string, -- the one line this pod is made from
	island: string,
	rank: number, -- 1 simple (stage 5, hub), 2 richer (10), 3 with a moving feature (15), 4 crowned (20)
	podium: string, -- KitId
	period: number, -- seconds of its idle story
	rest: number?, -- the moment of it that far-off pods and Reduce motion show (default 0)
	knock: number, -- seconds between knocks when a player is near
	seam: number, -- height where it opens
	radius: number, -- of the egg at its widest
	height: number, -- of the egg itself, for the camera and the crack line
	reach: number, -- how far the moving parts go from the middle (camera framing, clearance)
	paint: number, -- the paint on its podium
	glow: number, -- the light inside it
	burst: string, -- what flies when it hatches: petals, sprinkles, shards, lightning, stars, paint
	open: string?, -- how it opens: nil the two shells, "tear" a canvas that is signed and torn
	premium: boolean?, -- sold in the store, not in Config.Eggs
	eyes: { number }?, -- y, z of the pair of eyes when they peep; nil: something else lives in it
	beat: { at: number, y: number }?, -- the story's big moment: a few sparks of `paint`
	parts: { Part },
}

local function yaws(n: number, from: number?): { Copy }
	local out: { Copy } = {}
	for i = 1, n do
		out[i] = { yaw = (from or 0) + (i - 1) * 360 / n }
	end
	return out
end
local function rolls(n: number, from: number?): { Copy }
	local out: { Copy } = {}
	for i = 1, n do
		out[i] = { roll = (from or 0) + (i - 1) * 360 / n }
	end
	return out
end

Spec.EYES = "E_PodEyes" -- the one pair of eyes every pod shares
Spec.PALETTE = "pods" -- one atlas for all of them

Spec.PODS = {
	------------------------------------------------------------------ Puffmeadow
	MeadowPod = {
		kit = "Meadow", idea = "a four-leaf clover on top leans after the ladybird that runs laps of the egg",
		island = "Meadow", rank = 1, podium = "E_Podium_Meadow_A", period = 8, knock = 3.1,
		seam = 2.5, radius = 2, height = 5, reach = 2.6, paint = 0x8FD84F, glow = 0xFFF0A0, burst = "petals", eyes = { 2.5, -0.95 },
		beat = { at = 6, y = 5.6 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.5, 0 } },
			{ id = "Sprout", joint = { 0, 4.9, 0 }, on = "Up" }, { id = "Bug", joint = { 0, 2.75, -2.2 } },
		},
	},
	WindmillPod = {
		kit = "Windmill", idea = "a little plaster mill whose sails wind back, catch a gust and overrun",
		island = "Meadow", rank = 1, podium = "E_Podium_Meadow_A", period = 9, knock = 3.4,
		seam = 3, radius = 2, height = 5, reach = 2.9, paint = 0xFF8A4C, glow = 0xFFE08A, burst = "petals", eyes = { 3, -0.7 },
		beat = { at = 1.7, y = 3.4 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 3, 0 } },
			{ id = "Sails", joint = { 0, 3.25, -2.9 }, on = "Up" },
		},
	},
	OrchardPod = {
		kit = "Orchard", idea = "a tree-shaped egg: its apple drops, bounces, vanishes and grows back while the worm in the knot-hole watches",
		island = "Meadow", rank = 2, podium = "E_Podium_Meadow_B", period = 10, knock = 2.9,
		seam = 2.75, radius = 2.25, height = 5.5, reach = 3.2, paint = 0xF2464E, glow = 0xFFE9A0, burst = "petals", eyes = nil,
		beat = { at = 3.4, y = 4.5 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.75, 0 } },
			{ id = "Apple", joint = { 1.25, 3.75, -2.75 } }, { id = "Worm", joint = { -1.1, 1.75, -1.4 }, on = "Low" },
		},
	},
	BluffPod = {
		kit = "Bluff", idea = "a cloudberry cliff with a waterfall that never stops; its top lifts off, looks round and lands with a thump",
		island = "Meadow", rank = 3, podium = "E_Podium_Meadow_B", period = 12, knock = 3.6,
		seam = 3.25, radius = 2.4, height = 5.5, reach = 4.1, paint = 0x55C6F5, glow = 0xFFC46B, burst = "petals", eyes = { 3.2, -1.0 },
		beat = { at = 8.1, y = 3.2 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 3.25, 0 } }, { id = "Falls", joint = { 0, 0, -2.4 }, on = "Low" },
			{ id = "Islet", joint = { 0, 3.5, -3.5 }, free = true, copies = yaws(2, 70) },
		},
	},
	CrownPod = {
		kit = "Crown", idea = "a pearl in a flower: the petals shut, the crown sinks on to its head, then the bloom flings it up",
		island = "Meadow", rank = 4, podium = "E_Podium_Meadow_C", period = 12, knock = 4.2,
		seam = 3.25, radius = 2.4, height = 6, reach = 4, paint = 0xFF9CC6, glow = 0xFFE27C, burst = "petals", eyes = { 3.2, -1.0 },
		beat = { at = 7.2, y = 6.6 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 3.25, 0 } },
			{ id = "Petal", joint = { 0, 0.3, -2.1 }, free = true, copies = yaws(6, 30) },
			{ id = "Crown", joint = { 0, 6.5, 0 }, free = true },
		},
	},
	------------------------------------------------------------------ Sugar Shelf
	CandyPod = {
		kit = "Candy", idea = "a wrapped sweet: the twists wind up click by click, squeeze the egg, and let go",
		island = "Candy", rank = 1, podium = "E_Podium_Candy_A", period = 8.5, knock = 3.2,
		seam = 2.5, radius = 2, height = 5, reach = 3.9, paint = 0x74DDBB, glow = 0xFFC9E6, burst = "sprinkles", eyes = { 2.5, -0.95 },
		beat = { at = 4.3, y = 2.5 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.5, 0 } },
			{ id = "WrapL", joint = { -1.9, 2.5, 0 }, on = "Low" }, { id = "WrapR", joint = { 1.9, 2.5, 0 }, on = "Low" },
		},
	},
	GumdropPod = {
		kit = "Gumdrop", idea = "a fat gumdrop bounces and the little one on its head turns a somersault",
		island = "Candy", rank = 1, podium = "E_Podium_Candy_A", period = 7, knock = 2.6,
		seam = 2, radius = 2.25, height = 4.25, reach = 2.7, paint = 0xB093F2, glow = 0xFFD0F0, burst = "sprinkles", eyes = { 2, -1.0 },
		beat = { at = 3.55, y = 4.6 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2, 0 } }, { id = "Hat", joint = { 0, 4.25, 0 }, on = "Up" },
		},
	},
	JellyPod = {
		kit = "Jelly", idea = "a see-through jelly that wobbles for real, with a gummy bear swimming inside who bumps the wall",
		island = "Candy", rank = 2, podium = "E_Podium_Candy_B", period = 9, knock = 2.8,
		seam = 2.75, radius = 2.25, height = 5, reach = 2.7, paint = 0xFF5C97, glow = 0xFFB0D0, burst = "sprinkles", eyes = nil,
		beat = { at = 5.2, y = 5.4 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.75, 0 } }, { id = "Bear", joint = { 0, 2, 0 } },
		},
	},
	FizzPod = {
		kit = "Fizz", idea = "a shaken bottle of pop: it shudders, the cap rattles, foam throws it up and it lands back on the neck",
		island = "Candy", rank = 3, podium = "E_Podium_Candy_B", period = 10, knock = 3,
		seam = 3.25, radius = 2.25, height = 5.25, reach = 3.2, paint = 0xFFB23E, glow = 0xFFF3B0, burst = "sprinkles", eyes = { 3.1, -0.9 },
		beat = { at = 4.6, y = 5.6 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 3.25, 0 } }, { id = "Foam", joint = { 0, 4.6, 0 }, on = "Up" },
			{ id = "Cap", joint = { 0, 5.4, 0 }, on = "Up" }, { id = "Bubble", joint = { 0, 1, -3 }, free = true, copies = yaws(5, 20) },
		},
	},
	SugarloafPod = {
		kit = "Sugarloaf", idea = "a cake with a candy-cane carousel that breaks into a gallop while the top tier rises and juggles its cherry",
		island = "Candy", rank = 4, podium = "E_Podium_Candy_C", period = 14, knock = 4,
		seam = 3.75, radius = 2.5, height = 6.25, reach = 3.8, paint = 0xFFAED2, glow = 0xFFE88C, burst = "sprinkles", eyes = { 3.6, -0.7 },
		beat = { at = 9.2, y = 6.4 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 3.75, 0 } }, { id = "Canes", joint = { 0, 0, 0 }, free = true },
			{ id = "Cherry", joint = { 0, 6.1, 0 }, on = "Up" },
			{ id = "Flame", joint = { 0.98, 6.25, -0.98 }, on = "Up", copies = yaws(4), neon = 0xFFD23E },
		},
	},
	------------------------------------------------------------------ Glassreach
	CrystalPod = {
		kit = "Crystal", idea = "a cut-ice egg that grows: three clusters push out one after another, chime, and slip back in",
		island = "Crystal", rank = 1, podium = "E_Podium_Crystal_A", period = 9.5, rest = 5.5, knock = 3.3,
		seam = 2.5, radius = 2, height = 5, reach = 3.4, paint = 0x8FD8FF, glow = 0xBFF4FF, burst = "shards", eyes = { 2.6, -0.95 },
		beat = { at = 3.6, y = 5.2 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.5, 0 } },
			{ id = "ShardA", joint = { -0.6, 3.6, 0 }, on = "Up" }, { id = "ShardB", joint = { 1.0, 2.7, 0 }, on = "Up" },
			{ id = "ShardC", joint = { 0, 0.8, -1.2 }, on = "Low" },
		},
	},
	FrostPod = {
		kit = "Frost", idea = "bundled in a scarf, it shivers until its snow cap slides over its brow, then shrugs it back",
		island = "Crystal", rank = 1, podium = "E_Podium_Crystal_A", period = 8, knock = 2.7,
		seam = 2.75, radius = 2, height = 5, reach = 2.9, paint = 0xF05A62, glow = 0xD6F1FF, burst = "shards", eyes = { 2.6, -0.95 },
		beat = { at = 5.35, y = 5.2 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.75, 0 } }, { id = "Snowcap", joint = { 0, 4.1, 0 }, on = "Up" },
			{ id = "Scarf", joint = { 1, 2.3, -2.3 }, on = "Low" },
		},
	},
	GlassPod = {
		kit = "Glass", idea = "a gold lantern: two hoops swing round a floating prism until all three line up and it flares",
		island = "Crystal", rank = 2, podium = "E_Podium_Crystal_B", period = 11, rest = 2, knock = 3.5,
		seam = 3, radius = 2.25, height = 5.5, reach = 3.8, paint = 0xD5C4FF, glow = 0xF3E8FF, burst = "shards", eyes = nil,
		beat = { at = 6.5, y = 3 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 3, 0 } }, { id = "Prism", joint = { 0, 2.9, 0 }, neon = 0xFFF3B0 },
			{ id = "HoopA", joint = { 0, 3.5, 0 }, free = true }, { id = "HoopB", joint = { 0, 3.5, 0 }, free = true },
		},
	},
	QuarryPod = {
		kit = "Quarry", idea = "cracked rock with a railway round its waist: the ore cart brakes at the front, the rock face drops open and fills it",
		island = "Crystal", rank = 3, podium = "E_Podium_Crystal_B", period = 12, rest = 4.2, knock = 3.8,
		seam = 2.75, radius = 2.25, height = 5.5, reach = 3.6, paint = 0xFFC632, glow = 0x9CF5E8, burst = "shards", eyes = nil,
		beat = { at = 5.1, y = 4 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.75, 0 }, neon = 0x7FF5E4 }, { id = "Face", joint = { 0, 3.2, -2.1 }, on = "Up" },
			{ id = "Cart", joint = { 0, 1.25, -2.75 }, on = "Low" },
		},
	},
	CrownShardPod = {
		kit = "CrownShard", idea = "its crown is broken: six shards wander, find their places, lock together, and scatter again",
		island = "Crystal", rank = 4, podium = "E_Podium_Crystal_C", period = 14, rest = 7.6, knock = 4.4,
		seam = 3.25, radius = 2.4, height = 6, reach = 4.2, paint = 0x5C9BF2, glow = 0xD5C4FF, burst = "shards", eyes = { 3.2, -1.0 },
		beat = { at = 6.9, y = 6.6 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 3.25, 0 } },
			{ id = "Shard", joint = { 0, 5.6, -1.9 }, free = true, copies = yaws(6) }, { id = "Gem", joint = { 0, 8, 0 }, free = true },
		},
	},
	------------------------------------------------------------------ Thunderhead
	StormPod = {
		kit = "Storm", idea = "armour held on by lightning: the plates drift off the dark egg until a flash claps them back",
		island = "Storm", rank = 1, podium = "E_Podium_Storm_A", period = 8, knock = 3,
		seam = 2.5, radius = 1.9, height = 5, reach = 3.3, paint = 0xFFE14D, glow = 0xFFF0A0, burst = "lightning", eyes = { 2.5, -0.7 },
		beat = { at = 5.2, y = 3 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.5, 0 } },
			{ id = "Plate", joint = { 0, 2.5, -2.2 }, copies = yaws(4) },
		},
	},
	SquallPod = {
		kit = "Squall", idea = "an egg in a sou'wester that ducks whenever its own small angry rain cloud stops overhead",
		island = "Storm", rank = 1, podium = "E_Podium_Storm_A", period = 10, rest = 3.7, knock = 2.5,
		seam = 2.5, radius = 2, height = 5, reach = 4, paint = 0x26C6B4, glow = 0xC6FFF2, burst = "lightning", eyes = { 2.5, -0.95 },
		beat = { at = 5.6, y = 5.8 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.5, 0 } }, { id = "Hat", joint = { 0, 4, 0.6 }, on = "Up" },
			{ id = "Cloud", joint = { 0, 6.2, -3.2 }, free = true }, { id = "Rain", joint = { 0, 6, -3.2 }, free = true },
		},
	},
	AnvilPod = {
		kit = "Anvil", idea = "an iron egg on the forge: the hammer climbs, waits, strikes the anvil on its head and the whole egg rings",
		island = "Storm", rank = 2, podium = "E_Podium_Storm_B", period = 6, knock = 2.2,
		seam = 2.6, radius = 2.1, height = 5.5, reach = 3.8, paint = 0xFF7A3C, glow = 0xFFB52E, burst = "lightning", eyes = { 2.4, -0.95 },
		beat = { at = 3.62, y = 5.6 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.6, 0 } }, { id = "Heat", joint = { 0, 2.4, 0 }, on = "Low", neon = 0xFF8A2E },
			{ id = "Hammer", joint = { -3.4, 6.2, 0 }, free = true },
		},
	},
	NimbusPod = {
		kit = "Nimbus", idea = "a sleepy cloud egg: small wings flap it up off its bed, it turns once under its halo and sinks back",
		island = "Storm", rank = 3, podium = "E_Podium_Storm_B", period = 12, knock = 4,
		seam = 2.6, radius = 2.1, height = 5.25, reach = 4, paint = 0x97C2FF, glow = 0xFFF3C0, burst = "lightning", eyes = { 2.6, -0.95 },
		beat = { at = 9.4, y = 0.8 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Up", joint = { 0, 2.6, 0 } },
			{ id = "WingL", joint = { -2, 3, 0.2 }, on = "Low" }, { id = "WingR", joint = { 2, 3, 0.2 }, on = "Low" },
			{ id = "Halo", joint = { 0, 6.75, 0 }, free = true, neon = 0xFFF0A8 }, { id = "Bed", joint = { 0, 0, 0 }, free = true },
			{ id = "Puff", joint = { 0, 3.5, -3.5 }, free = true, copies = yaws(3, 50) },
		},
	},
	ThunderPod = {
		kit = "Thunder", idea = "the thunder drummer: a roll runs round the ring of drums, faster and faster, until everything goes off at once",
		island = "Storm", rank = 4, podium = "E_Podium_Storm_C", period = 12, knock = 3.7,
		seam = 3.25, radius = 2.4, height = 6, reach = 4.6, paint = 0xFFE14D, glow = 0xFFF6C8, burst = "lightning", eyes = { 3.2, -1.0 },
		beat = { at = 7.6, y = 4.5 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 }, neon = 0xFFE14D }, { id = "Up", joint = { 0, 3.25, 0 } }, { id = "Hoop", joint = { 0, 4.5, 2.5 }, free = true },
			{ id = "Drum", joint = { 0, 7.9, 2.3 }, free = true, copies = rolls(6, 0), centre = { 0, 4.5, 0 } },
			{ id = "Bolt", joint = { 3.2, 3.1, -1.2 }, free = true, copies = yaws(2), neon = 0xFFE14D },
		},
	},
	------------------------------------------------------------------ the hub's rare slot
	PrismPod = {
		kit = "Prism", idea = "a puzzle egg: its rings twist the rainbow out of line, solve it again, and the star flares",
		island = "Hub", rank = 4, podium = "E_Podium_Hub_Star", period = 12, knock = 3.4,
		seam = 3.75, radius = 2.25, height = 5.75, reach = 3.9, paint = 0xFFC632, glow = 0xFFFFFF, burst = "stars", eyes = { 3.7, -0.7 },
		beat = { at = 8.3, y = 7.6 },
		parts = {
			{ id = "Low", joint = { 0, 0, 0 } }, { id = "Mid", joint = { 0, 2.75, 0 } }, { id = "Up", joint = { 0, 3.75, 0 } },
			{ id = "Star", joint = { 0, 7.6, 0 }, free = true, neon = 0xFFE66E }, { id = "Mote", joint = { 0, 3.75, -3.5 }, free = true, copies = yaws(3, 40) },
		},
	},
	------------------------------------------------------------------ the Robux store
	MasterpiecePod = {
		kit = "Masterpiece", idea = "a painting that is not finished: something leans on the canvas from behind while a brush keeps touching up the frame",
		island = "Hub", rank = 4, podium = "E_Podium_Hub_Star", period = 11, knock = 3.6,
		seam = 2.6, radius = 2, height = 6, reach = 4, paint = 0xFFC632, glow = 0xFFF1C9, burst = "paint", open = "tear", premium = true, eyes = nil,
		beat = { at = 6.6, y = 4.6 },
		parts = {
			{ id = "Body", joint = { 0, 0, 0 } }, { id = "Frame", joint = { 0, 3, -1.6 } },
			{ id = "Canvas_L", joint = { -1.9, 3, -1.9 }, on = "Frame" }, { id = "Canvas_R", joint = { 1.9, 3, -1.9 }, on = "Frame" },
			{ id = "Brush", joint = { 3.4, 4.4, -2.9 }, free = true },
		},
	},
} :: { [string]: Pod }

-- Podiums: the height an egg sits at, by KitId. Four island families (A standard, B grand, C summit) and the hub's own.
Spec.SEAT = {
	E_Podium_Meadow_A = 2, E_Podium_Meadow_B = 2.5, E_Podium_Meadow_C = 3,
	E_Podium_Candy_A = 2, E_Podium_Candy_B = 2.5, E_Podium_Candy_C = 3,
	E_Podium_Crystal_A = 2, E_Podium_Crystal_B = 2.5, E_Podium_Crystal_C = 3,
	E_Podium_Storm_A = 2, E_Podium_Storm_B = 2.5, E_Podium_Storm_C = 3,
	E_Podium_Hub_Tin = 2, E_Podium_Hub_Star = 3,
} :: { [string]: number }
Spec.HUB_PODIUM = "E_Podium_Hub_Tin" -- hub slots 1 to 3: an upturned paint tin, painted in the pod's colour
Spec.HUB_STAR_SLOT = 4

function Spec.kitId(pod: Pod, part: string): string
	return "E_Pod_" .. pod.kit .. "_" .. part
end

-- Every model the hatch screen needs: the shells and moving parts of each pod, and the eyes.
function Spec.allKits(): { string }
	local out: { string } = { Spec.EYES }
	for _, pod in Spec.PODS do
		for _, p in pod.parts do
			table.insert(out, Spec.kitId(pod, p.id))
		end
	end
	table.sort(out)
	return out
end

return Spec
