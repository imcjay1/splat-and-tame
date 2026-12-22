# machines12: podiums, stands and machines (premium12)

Owner: machines agent. Models `tools/voxel/defs/machines/` (KitIds `M_*`), motion `src/Client/World/Machines/`,
placement `tools/studio/world/MachinesBuild.luau`. Written before the first model; "As built" at the end is the truth.

## Three findings that shape everything

1. **Players stand behind the old props.** An upgrade stand's board faces +Z, toward the path, and its themed prop sits
   on the other side. From the path every stand is the same brown board with a gold cube on it. So each machine now
   performs ABOVE the board (y 9.5 to 14), with a themed body showing under and beside it. The plate stays where it was:
   7 x 4 studs, centre (0, 7, 3), facing +Z.
2. **The atlas is already uploaded.** Pieces use the shared atlas and only the colour roles already in
   `atlas_slots.json`, so nothing but meshes is uploaded, and one mesh wears each island's colours. Roles that are the
   same everywhere (`orange`, `jelly`, `jelly_blue`, `jelly_lime`, `sky`, `berry`, `gold`) carry a machine's own
   colour; `stone`, `wood` and `roof` carry the island's.
3. **Growth without extra parts.** A machine grows with its level by sliding out something that was tucked inside it
   (a longer barrel, a third weight, a wider fence). No transparency, no swaps, no second mesh.

## How it moves

`t` is the shared server clock. A machine is a story of `P` seconds with a rest in it. On top of that: `near` (0 to 1,
the player is close: it wakes up), `use` (seconds since the player bought or used it: the performance), `grow` (1 to 3)
and `on` (a state: gift ready, chest open, pod ready). All curves live in `MachineLogic.luau`, pure.

## Upgrade stands (10 wide, 15 to 17 tall)

| Kind | One idea | The loop | Close by | On buying |
| --- | --- | --- | --- | --- |
| FireRate, orange | A paint gatling racing its own record: it fires blobs into a bucket faster and faster, then has to cool down | 8 s. Blobs hop from muzzle to bucket at a shortening interval; the barrel spins up with it; each shot kicks the gun; each hit knocks the bucket; then the vent lid pops and flaps | Spins faster | Barrel shakes, a burst of five, bucket jumps |
| BlasterRange, blue and brass | A telescope that keeps stretching until it finds what it is looking for | 9 s. Two tubes slide out one after the other with a stop and overshoot; it scans up and down; spots; snaps shut. A crank turns as they go | Lifts its nose | Shoots out past its stop and rings like a spring |
| PaintStrength, pink | A press that squeezes a fat blob of paint out sideways | 6 s. Slow lift, tremble at the top, slam, paint squirts out left and right, creeps back | Lifts higher | Double slam, the last one deep |
| PenSpace, lime and wood | A pen that is always one animal too small: the pup bumps the fence and the fence gives way | 8 s. Pup hops to one side, bumps, that fence slides out; other side; happy jump; the fences creep home | Hops higher | Both fences fly out, the pup does a full flip |
| PetPower, purple | A big paw doing bench presses | 6 s. Dip, drive up, lock out with a tremble, slow lower, clank | Another rep, quicker | Throws the bar up and catches it |
| PetRange, red and white | A scout pup in a watchtower whose ring pings out over the lawn | 7 s. Head sweeps, ears prick, ring drops and spreads, spring-back; the head turns to where it heard something | Looks at you | Two rings and a full turn of the head |

Growth 1, 2, 3: longer barrel; longer reach; weights on the press; wider pen; more weights on the bar; wider ring.

## Hub

| Kind | One idea | The loop | Close by | On use |
| --- | --- | --- | --- | --- |
| Forge, 12 x 10 x 15 | Two arms drop two colours in a pot, the ram stamps, one star comes out | 10 s. Arms swing in out of step, balls fall, ram winds up and stamps three times (each harder), star pops out, hangs, spins, sinks back in | Ram idles higher | Four stamps, the star flies |
| Skill Shrine, 12 x 12 x 28 | Three rings of stars turning like a combination lock; when they line up the crown jumps | 12 s. Each ring turns by its own whole number of notches, clicks home in order, crown leaps and settles, rest | The heart rises | Every ring spins once, crown leaps |
| Top players podium | A 1-2-3 podium with two paint cannons that cannot wait | 9 s. Cannons shiver, crouch and pop one after the other; a flag runs up each pole and slides back | Cannons salute | n/a |
| Portal, Puffmeadow | A stone arch with a sunflower that opens when you come | Petals breathe, two rings against each other in clicks; vine doors hang open | Flower opens wide | |
| Portal, Sugar Shelf | A cake arch run by a music box: lollipops wind up, a cherry hops when they let go | 8 s | Hops higher | |
| Portal, Glassreach | An ice arch that is in pieces, and pulls itself together when you come | Seven shards float apart, breathing out of step | They snap into an arch | |
| Portal, Thunderhead | A riveted gate under pressure: coils squeeze, a needle climbs a dial into the red, two valves lift | 9 s | Pressure builds faster | |

## Plots

| Kind | One idea | The loop | State |
| --- | --- | --- | --- |
| Rebirth Shrine | An hourglass of paint that turns itself over: start again, with more | 10 s. Leans back, turns over with overshoot, a star halo ticks round | Rebirth: three turns |
| Daily gift | The gift that cannot wait: something inside keeps pushing the lid up | 5 s. Shuffle, peek, peek, burst up, snap shut | Not ready: shut, asleep, slow breaths. Claimed: lid flies up |
| Luck trophy | A clover wheel of fortune that slows, ticks past, and lands; a coin jumps | 8 s | Bought: long spin, three coins |
| Index | A big book that turns its own pages | 7 s. A page lifts, hangs, falls over; ribbon swings | |
| Paint Nest | A nest that rocks as if something inside is dreaming | 6 s. Three rocks and a rest | Pod ready: rocks hard |
| Showcase | A turning stage with a rim in the animal's rarity colour and four lamps that bow to it | 12 s a turn, lamps nod in a wave | Your best pet stands on it |
| Spawn pad | A splat whose gold ring ripples | 6 s | |

## Stages (light: they repeat 80 times)

| Kind | One motion |
| --- | --- |
| Paint chest | The lid lifts a crack, paint bubbles up, it drops shut. Opened: stays open for you |
| Waypoint pad | The rune ring lifts, turns one notch, settles |
| Bounce pad | The cushion sinks, holds, springs. Under your feet: a deep one |

## Store podiums

`M_StoreA`: hero, 14 x 14 studs, slot up to 14 studs tall, turning stage, two lamps sweeping light over the item, paint
drops drifting up round it. `M_StoreB`: 8 x 8 studs, turning stage and one ring of drops, for a row of three. Both have a
`Mount` joint in the spec (the item stands on it and turns with the stage).

## Decisions passed on by the orchestrator (22 Dec)

1. Stands and Index: we make the object; the signs agent draws the faces at the old sockets. The faces have not moved:
   stand plate 7 x 4 at (0, 7, 3) facing +Z; Index plate 8 x 5 at (0, 8.5, -3) facing -Z.
2. The 3D island names stand on the hub portals from y 29.5. Nothing of ours passes y 29, moving parts included
   (measured with `_film.py --reach`: Meadow 29.0, Candy 28.9, Crystal 26.7, Storm 28.5).
3. No cloud and no bolt on the Thunderhead portal (the sign has the lightning), no crown on the podium (the sign has
   three). Instead: Thunderhead is a **gate under pressure** (the coils squeeze, a needle climbs a dial into the red, two
   valves lift and it sighs), and on the podium a **flag runs up each pole** after its cannon fires.
4. Clear of the sign posts: Forge reaches x 61 (sign 62.5); Skill shrine reaches x 96.4 and z 22 plus or minus 6.8 (sign
   posts x 97.5, z plus or minus 11.5); nothing of ours is near the Pet Pods sign.

## As built

- 25 machines, 110 KitIds, all on the shared atlas. `assets/kit/previews/contact_machines12.png` (models),
  `contact_machines12_motion.png` (every loop and every performance).
- One def file per machine: META variants are its parts, MACHINE holds joints, parents, spots. `_spec.py` writes
  `MachineSpec.luau`: run it after touching a MACHINE table.
- `_film.py` runs the real `MachineLogic.luau` through a small translator, so a strip shows what ships. Keep that file to
  locals, arithmetic, `if` and `return`. `--reach` measures how far each machine gets, moving.
- Growth: size 2 from a quarter of the levels, size 3 from two thirds (`MachineState.size`).
- A machine asleep (far away, Reduce motion) stands in its pose at t = 0; the Studio tool builds it in that pose.
- Showcase: your own rarest pet stands on it, on your own plot only (nothing on the client says what others have). It is
  a client-side copy. The rim takes the rarity colour.
- Podium: the three best players **on this server** by stage, then rebirths (leaderstats), as metal statues with their
  names. The boards behind it rank other things; the all-time lists live on the server only.
- Store: `M_Podium_Store_A` at (20, 0, 46) facing the fountain, `_B1` and `_B2` 13.5 studs either side. Moved in from
  (30, 0, 40) because a lantern stands exactly there. Tag `StorePodium`, attributes `StoreItem` (`MachinesBuild.STORE_ITEMS`), `Hero` and `StoreSlot`
  (1 hero, 2, 3). Store code stands a client model on one with
  `require(Client.World.Machines.Machines).show(podium, model)`: it is put on the stage and turns with it; `show(podium,
  nil)` lets go of it (the caller destroys it). Slot sizes: 14 studs tall on A, about 7 on B.
- `MachinesBuild.run()` replaces only visible parts of the old pieces; prompts, pads, tags, attributes, pivots and
  collision stay. `undo()` puts the old art back.
