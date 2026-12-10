# Rare-creature reference study

10 Dec 2026. UK English. Art lead, Splat and Tame. Extends `docs/research/rare-pet-presentation.md`, which holds the ladder, odds and Beam/Particle build notes, so none of that is repeated here.

**How to read this.** [S] is a sourced fact with its URL. [D] is my recommendation. Limits: search returned links only, so I read five guide pages as text. I did not watch any game footage or TikTok clips, and the guide sites rarely describe how things look. Every visual claim about other games below is therefore thin. Check in-game before the art bible is locked.

## 1. What I found

- [S] Snipe For Animals ranks its top tiers as themed creatures. Mythic includes Yeti, Star Jelly, Werewolf, Skeleton King and Mountain Ram. Secret includes World Serpent, Kraken, Leviathan, Pterodactyl, Spider Queen and Paper Tiger. Ancient includes Balloon Hydra and Unicorn. The page gives no visual descriptions. https://beebom.com/all-animals-in-snipe-for-animals/
- [S] Snipe's reveal is a dice roll, a result banner with exact odds, and server notices for rare spawns. https://allthings.how/snipe-for-animals-guide-rarities-sizes-and-mutations/
- [S] Grow a Garden's Divine pets are described by ability (Raiju summons lightning, Griffin summons a Cyclone), not by look; hatch pages give timers and odds only. https://www.gamezebo.com/walkthroughs/grow-a-garden-divine-pets/
- [S] Adopt Me Neon pets have "glowing lights" in one colour, and Mega Neon adds a rainbow effect. They are made by stacking four pets on a pedestal, so the reveal is a crafting beat, not a roll. https://www.destructoid.com/how-to-get-a-neon-pet-in-adopt-me-tips-and-requirements/
- [S] Steal a Brainrot Secrets turn up on a ramp roughly every 1 to 2 hours, about every 45 minutes on max-luck servers. I found no description of an announcement or effect. https://www.sportskeeda.com/roblox-news/how-often-secrets-spawn-steal-brainrot
- [S] PS99 Titanics are "massive blocky creatures", so size is the signal there. https://thenerdstash.com/how-to-get-titanic-pets-in-pet-simulator-99/
- [S] A TikTok strategy guide says most scroll-past decisions happen before 3 s, recommends opening on the peak moment, and says raw, lightly edited clips with face cam beat cinematic edits. Its view-range table is the author's own and unverified. https://rolearn.dev/guidance/roblox-tiktok-content-strategy-viral

## 2. Patterns (inferences, [D])

1. The hits differentiate the top tier by theme swap (demons, dragons, vampires) and by number size. Almost none sells a distinct silhouette in motion. A sky creature with a moving outline is open ground.
2. Reveal weight sits in the UI (dice, banner, odds), not in the creature. Our paint-hardens-into-the-creature beat is ours alone.
3. Guides describe rare creatures by what they do. So the clip has to show the look and the motion, because text will not.
4. Clips are won in the first 3 s and favour raw footage. Put the money shot (flash plus creature) inside 3 to 4 s of the Mythic sequence, keep it readable in 9:16, and let players skip. The creature must look good unedited at phone size.
5. Name clashes to avoid: "Mountain Ram" (Mythic) and "Leviathan" (Secret) are live Snipe names.

## 3. Concept briefs

Shared rules: voxels in the pack style, eyes navy `#2A2340` with a white highlight, per-voxel jitter, nothing smooth. Voxel size scales with the rarity multiplier (Mythic 2.5x, Secret 4x). All four need Idle, Walk or Fly, Eat, Celebrate, Spawn and a Reveal clip.

### Mythic: Ribbon Kite (keep)
- **Silhouette at 40 px:** a tall diamond with a vertical ribbon fan below it. No other creature is a diamond, and it reads from any angle.
- **Voxels:** 35 tall including ribbons, head about 45 percent of the body block. Body is a folded-paper diamond about 18 wide.
- **Palette:** paper `#F6EBD6`, `#E3D2B3`, fold shade `#C9B591`; ribbons coral `#FF6B5E`, sun `#FFC93C`, teal `#2EC4B6`, mythic pink `#FF4FA3`; halo `#FFE9A8`.
- **Animated:** 4 Beam ribbon tails with TextureSpeed paint flow; paper wings fold at a hinge; 3 paint moons orbit with Trails; slow halo turn.
- **Aura:** full aura, Highlight rim, ribbon trail in flight.
- **Signature pose:** a vertical loop-the-loop that ends hovering, ribbons spiralling.
- **Beat:** the paint hit lands as a flat white sheet, folds open in four crisp steps, then colour floods down the ribbons. Vertical, so it suits 9:16.

### Mythic: Halo Ram (keep, differentiate)
- **Silhouette at 40 px:** a round cloud body under a bright ring and two big curled horns. The ring is the read.
- **Voxels:** 34 tall including the ring; head 50 percent; the fleece is the largest mass, stepped in 3-voxel puffs.
- **Palette:** fleece `#F4F1EC`, `#D9DEE8`, shadow `#B8C2D6`; horns `#E8C98A`, `#C9A15C`; face `#F3D3BC`; hooves `#4A4F6B`; halo `#FF4FA3` with core `#FFD1E8`; Wet Paint drips `#3FE0D0`.
- **Animated:** halo turns and pulses; Wet Paint drips fall from the fleece and bloom into small cloud puffs on the ground; hooves leave puff steps.
- **Aura:** full aura. The halo is the light source.
- **Signature pose:** rears and stamps; the halo flares into a ring shockwave.
- **Beat:** cloud puffs burst from the splat, the ram drops in with a pillow bounce, and the halo ignites last.
- **Risk:** Snipe has a Mythic "Mountain Ram". Ours is cloud wool with a halo, so the clash is mild. Cameron may prefer a swap (see below).

### Secret: Storm Leviathan (keep the creature, rename it)
- **Name:** "Leviathan" is a live Snipe Secret. Suggest **Tempest Whale** (needs an orchestrator change to Creatures.luau).
- **Silhouette at 40 px:** a long whale with a raised tail fluke and a cloud wake. A horizontal bar with a fluke, nothing else in the game is that shape.
- **Voxels:** 30 tall, about 56 long. This is the one place I want to exceed the length rule (decision 3 in the style sheet). Head 40 percent of length.
- **Palette:** slate `#3C4A5C`, `#2B3645`; belly `#8FA3B8`; lightning teal `#3FE0D0` and yellow `#FFE14D`; wake `#E8EEF5`, `#B7C4D4`. Eyes sit in a pale patch `#DCE6F0` so the navy reads on dark slate.
- **Animated:** lightning veins flicker inside the Stormglass body; fluke sweeps slowly; cloud wake emitter; fins rock.
- **Aura:** weather. A lightning front rolls over the island, with sky tint and a thunder loop.
- **Signature pose:** a slow barrel roll showing the lit belly, then fluke up.
- **Beat:** the screen darkens and a shadow crosses the camera before the whale breaches through the cloud floor. Lightning runs through the body to the eye on the tier flash.

### Secret: Aurora Ray (keep)
- **Silhouette at 40 px:** a wide diamond manta with a long thin tail and a curtain hanging off the wings. The widest outline in the game.
- **Voxels:** 26 tall, about 50 wingspan. This also exceeds the length rule. Head 45 percent of the body block.
- **Palette:** back `#2B2D6E`, `#1E1F52`; belly `#D8F5EC`; aurora gradient `#52F2A0`, `#3FE0D0`, `#9B6BFF`, `#FF6BD6`.
- **Animated:** wing ripple; aurora sheet is a Beam fan scrolling along the wings; sparkles in the tail.
- **Aura:** weather. Server sky tints green-violet for 10 s while it is tamed or in view.
- **Signature pose:** a banking pass straight over the camera so the belly lights up.
- **Beat:** the sky fades to green-violet and the sheet unrolls behind the ray as it glides across the screen.

## 4. Replacements I would consider
- **Halo Ram swap:** a **Comet Jelly** (balloon-bell jellyfish, trailing paint streamers). Reason: no ram clash, and a bell-and-tentacle silhouette beats a ram's at 40 px. Costs one more rig family (floater). Recommendation: keep the ram unless Cameron minds the Snipe overlap.
- Everything else stands.
