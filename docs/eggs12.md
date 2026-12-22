# eggs12: pods, podiums, idle shows and the hatch (premium12, 22 Dec 2026)

Every pod the game sells is its own 3D egg on its island's podium, plays its own idle story, notices the player, and is the
egg that cracks on the hatch screen. Look: `assets/kit/previews/contact_eggs12.png` (all pods), `contact_eggs12_motion_*.png`
(the idle stories) and `contact_eggs12_hatch*.png` (the hatch). They are drawn from the game's own numbers (section 6).

## 1. The pods

Rank shows in the outline: 1 one simple idea, 2 richer, 3 a moving feature that travels, 4 crowned.
Period = seconds of the story; knock = seconds between knocks when someone is near. No two pods share a pair.

| Pod | Rank | One line | Layers, in order | Period / knock | When you come near |
| --- | --- | --- | --- | --- | --- |
| Meadow (hub) | 1 | A clover on top leans after the ladybird that laps the egg | ladybird runs in three dashes, waddling; clover follows 0.35 s late; hiccup: gather, jump, clover springs, bug hops | 8 / 3.1 | rocks side to side, clover whips |
| Windmill (Meadow 5) | 1 | A plaster mill whose sails catch a gust | sails wind back, three turns, overrun; cap turns to the wind and creaks home; mill leans and shudders | 9 / 3.4 | jumps on the spot, sails kick |
| Orchard (10) | 2 | A tree whose apple drops and grows back | leaves rustle; apple swings, falls, bounces, winks out, grows with a spring; worm looks down, then up | 10 / 2.9 | crown shakes as if kicked; worm stays out to look |
| Bluff (15) | 3 | A cliff whose top lifts off for a look round | waterfall never stops; two islets orbit and bob; top works loose, floats, turns right round with eyes under it, thumps down, islets jump | 12 / 3.6 | lid claps from below |
| Crown (20) | 4 | A pearl in a flower, crowned by its own bloom | petals ripple, fold and tremble; crown sinks and is worn; bloom flings it up; eyes peep | 12 / 4.2 | petals flutter in turn, pearl hops |
| Candy (hub, Candy 1) | 1 | A wrapped sweet that winds itself up | twists click tighter three times; egg squeezed tall and thin; lets go, wings flare | 8.5 / 3.2 | tugs left and right, wings flap |
| Gumdrop (5) | 1 | A gumdrop whose little hat somersaults | crouch; bounce; hat flips a full turn and lands; both squash, the big one late | 7 / 2.6 | double bulge, hat hops |
| Jelly (10) | 2 | A clear jelly with a gummy bear swimming in it | bear's figure of eight; steady wobble; bear bumps the wall; foot wobbles, cream follows late | 9 / 2.8 | wobble starts again, bear comes up |
| Fizz (15) | 3 | A shaken bottle of pop | five bubbles climb and pop; shudder grows, cap rattles; foam throws the cap; it spins, rides down, clinks | 10 / 3 | pops against the cap |
| Sugarloaf (20) | 4 | A cake with a galloping carousel | carousel turns, winds back, gallops; top tier rises and turns against it; cherry thrown twice; candles flicker, lean, flare | 14 / 4 | tiers jump bottom to top |
| Crystal (hub, Crystal 1) | 1 | A cut-ice egg that grows | three clusters push out in turn, each rocking the egg; hum together; draw back at once | 9.5 / 3.3 | a hard, glassy tick; peeps out |
| Frost (5) | 1 | Wrapped up and shivering | two bouts of shivers; hat slides over the brow; a wait; one shrug; scarf flies | 8 / 2.7 | teeth chatter |
| Glass (10) | 2 | A gold lantern with two hoops and a prism | hoops swing on two axes, fall into one plane; prism floats, turns, flares | 11 / 3.5 | swings like a lantern on a hook, hoops answer late |
| Quarry (15) | 3 | Rock with a railway round its waist | cart laps, sways, brakes nose-down; face trembles, drops open on glowing ore; two lumps land; face slams | 12 / 3.8 | something heavy shifts, the face jumps |
| Crown Shard (20) | 4 | A broken crown that puts itself back | six shards on six orbits spiral in, click home one by one; gem drops into the ring; eyes; scatter | 14 / 4.4 | bows its head, shards jump |
| Storm (hub, Storm 1) | 1 | Armour held on by lightning | four plates drift off in turn, tilt, tremble; seam light murmurs, flickers; flash claps them home | 8 / 3 | plates ripple, light rises |
| Squall (5) | 1 | Ducks under its hat from its own angry cloud | cloud prowls, stops, stamps; rain never stops; egg ducks; hat blows off and drops back | 10 / 2.5 | flips its brim up at you |
| Anvil (10) | 2 | An egg being forged | slow climb, wait, blow, two small bounces; egg rings fast and long; hot seam flares and cools | 6 / 2.2 | clanks from inside, seam glows, peeps |
| Nimbus (15) | 3 | A sleepy egg that flaps off its bed | breath in; wing beats; rises, one slow turn; halo tips after it; bed gives; three puffs orbit | 12 / 4 | rolls over |
| Thunder (20) | 4 | The thunder drummer | 24-stroke roll round six drums, faster and faster; egg nods in time, holds its breath; everything at once, two bolts, jump; ring moves on one drum | 12 / 3.7 | stamps; drums ripple |
| Prism (hub rare) | 4 | A rainbow puzzle that solves itself | three clicks spoil it; it tilts its head; three clicks solve it; star jumps, spins, flares; three motes orbit | 12 / 3.4 | twists left, right, home |
| Masterpiece (store) | 4 | A painting that is not finished | gloved brush dabs one corner, then the other; something leans on the canvas and the brush flinches; frame slips; nudged straight | 11 / 3.6 | brush waves, canvas bulges |

On all of them: a small breath; a turn to face the player (hesitates, then goes); more knock and more light for someone near;
more again, plus a hop or a flare, for someone who **can pay** (`keen`). Far away, on Low effects past the cap and under
Reduce motion, each shows one still, finished pose (`EggSpec` `rest`).

## 2. Podiums

`E_Podium_<Island>_A` standard (stages 1 and 5, 6 studs), `_B` grand (10 and 15, 6.5), `_C` summit (20, about 9.5; the summit
layouts have 12 studs clear). Meadow: turf on stone, a stump with toadstools, a root throne. Candy: a cupcake, a two-tier
cake, a cake stand on canes. Crystal: cut stone under snow, the same with corner spires, a crown of spires. Storm: a
boiler with lit vents, one wound in copper, a tower of lightning rods in cloud. Hub: `_Hub_Tin`, an upturned paint tin, and
`_Hub_Star`, the gold one on steps for the rare slot. All wear a puddle of wet paint that is its own part and takes the
pod's colour (`paint`), as do the lamps, which brighten with the egg's mood.

## 3. Files

| File | What |
| --- | --- |
| `src/Client/World/Eggs/EggSpec.luau` | pure: one entry per pod (kit, idea, rank, podium, colours, joints), podium seat heights |
| `src/Client/World/Eggs/EggLogic.luau` | pure: every motion. `STORY[eggId]`, or `plain` for a pod without one |
| `src/Client/World/Eggs/EggRig.luau` | puts those numbers on parts; shared by the world and the hatch |
| `src/Client/World/Eggs/EggShow.luau` | runtime: altars and hub slots, through ShowLoop; `EggShow.place` for anyone else |
| `src/Client/UI/HatchEggModel.luau` | pure: the hatch (crack, light, burst, signature, tear) on `HatchModel.plan`'s clock |
| `src/Client/UI/HatchEgg.luau` | runtime: the egg in a ViewportFrame |
| `tools/studio/world/EggsBuild.luau` | Edit-mode tool: `check()`, `run()`, `undo()` |
| `tools/voxel/palettes/pods.json` | the one palette, so one 1024 atlas, for all pods and podiums |
| `tools/voxel/defs/eggs/` | the models; `_film.py` draws sheets and filmstrips; `_luau2lua.py` runs our pure Luau under texlua |

## 4. The hatch

`HatchModel.plan` is still the only clock: no beat moved, so no hatch is slower (pinned in `eggs12_hatch.spec`). The pod's story is
wound back so its big moment **is** the burst: the hammer lands, the bloom opens, the plates clap. The seam opens a step
at each crack with light and droplets in the colour of the rarity; from Epic the shell falls into shadow round that light.
At the burst the lid goes over backwards, loose parts fly off, and the island's burst crosses the screen: petals,
sprinkles, shards, lightning; stars for Prism, paint for Masterpiece. Skip, Auto, Faster, hold, 3-up and grid are untouched.
**Low effects, or a pod with no template in the place: the old 2D pod plays exactly as before.** Reduce motion: no droplets,
no flecks, no somersaults, a third of the travel.

`ReplicatedStorage.EggTemplates`: 176 instances (1 folder, 22 models, 153 MeshParts), one texture.

## 5. Adding a pod, and the store's API

1. Model it: `tools/voxel/defs/eggs/E_Pod_<Kit>.py` with `META = meta(["Low", "Up", ...])` and one `Egg(g, ...)`. Copy a rank 1 def.
2. One entry in `Spec.PODS` under its egg id. `premium = true` if it is not in `Config.Eggs`. `open = "tear"` is Masterpiece's only.
3. Build, upload, manifest, `EggsBuild.run()`.

That is all: it idles with `EggLogic.plain`, hatches, and can be placed. A story of its own is one function,
`EggLogic.STORY[eggId]`, that starts and ends at rest and has its big moment at `beat.at`; `eggs12_motion.spec` then checks it.

**Show a pod anywhere** (the store podium): `local pod = EggShow.place("MasterpiecePod", cframe, parent)`; `cframe` is its base
centre, front -Z. `pod.setKeen(bool)`, `pod.remove()`. Returns nil while the templates are not in the place.

**Hatch a store animal:** call once the server has answered.

```lua
Hatch.playExclusive({
	name = "Astrotter",          -- on the card
	template = "Astrotter",      -- ReplicatedStorage.CreatureModels.<template>
	colour = 0xFF9A3C,           -- the light in the canvas, the beam, the card's edge (default gold)
	label = "Exclusive",         -- optional: the word under the name
	line = "Earns 2.5x your best animal", -- optional
	gold = false,                -- optional: its Gold version, with the extra sparkle
	eggId = "MasterpiecePod",    -- default
}, function() end)               -- optional: runs when the hatch screen has closed
```

No `Config.Creatures` row is read. It queues with other hatches, holds the centre, can be skipped, and always takes a
Legendary's plan, so neither its length nor the canvas hints at the result. `colour` does show in the tear, on purpose: pass
the same colour for all three if even that should stay secret. It sends no `HatchShown` event and does not mark the pen: the store
counts its own. States: shut, ready, sign, tear, empty (`HatchEggModel.stateOf`).

## 6. Proof without Studio

`python3 tools/voxel/defs/eggs/_film.py sheet|film|hatch|podiums out.png [pods]` loads `EggSpec`, `EggLogic`, `HatchModel` and
`HatchEggModel` themselves (not a copy) and poses the built meshes with them. `_luau2lua.py --test tests/eggs12_*.spec.luau` runs the
specs. What it cannot show: Roblox lighting, Neon bloom, real transparency, frame rate, streaming.
