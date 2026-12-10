# Rare pet presentation: style brief for Splat and Tame

Researched 10 Dec 2026. UK English.

**How to read this.** Lines marked [S] are sourced facts, with the URL next to them. Lines marked [D] are design recommendations I drew from those facts; they are not claims about any game. I did not open YouTube, TikTok or the game pages in a browser this pass, so nothing here comes from me watching clips. Guide sites mostly list odds and multipliers and rarely describe visuals, so the visual notes are thinner than the numbers. Check visual details in-game before locking the art bible.

---

## 0. Market snapshot (why these games matter)

- [S] Snipe For Animals (Marde Studios) came out in November 2026. It has reached an all-time peak of 867K players (December 2026), 87.9M visits and a 96.2% like ratio. https://rowatcher.com/games/10776692342/snipe-for-animals
- [S] Throw Food For Animals (Goofy Chupacabra) was created on 18 Sep 2026. It peaked at 2.4M CCU with 620.8M visits, but its 7-day average CCU is down 46.3% and its average session is 14.7 min. https://www.rotrends.com/game/10766972131/Throw-Food-For-Animals
- [S] Steal a Brainrot hit 25.4M concurrent users on 7 Oct 2025. https://www.pocketgamer.biz/robloxs-steal-a-brainrot-becomes-first-game-to-surpass-25m-concurrent-players
- [S] "Brainrot"-named games fell to about 137,900 combined concurrent players in Nov 2026, down 49% on October. Steal a Brainrot averaged about 223,700 in May and 67,100 in November. Since September, 1,042 new game names have used "egg", against 62 for "brainrot". https://rolearn.dev/trend-reports/roblox-youtube-tiktok-content-trends-2026
- [D] The current hit formula is "shoot or throw at animals → an RNG roll reveal → put them on your plot for passive cash". Splat and Tame sits right inside it, so its presentation has to stand out from Snipe For Animals in particular.

---

## 1. What makes the rarest pets look "insane"

### What the hits do
- **Scale as a rarity tier.**
  - [S] PS99 Titanics are "massive blocky creatures", bigger than Huge pets and rideable. https://thenerdstash.com/how-to-get-titanic-pets-in-pet-simulator-99/
  - [S] Snipe For Animals size ladder: Normal (1x), Big, Large, Huge, Massive, Gigantic, Colossal, Titanic (40x cash). https://progameguides.com/roblox/complete-snipe-for-animals-beginners-guide/
  - [S] Grow a Garden's Mega mutation is "gigantic in appearance" and its Tiny mutation is "very tiny". https://progameguides.com/roblox/all-pet-mutations-and-buffs-in-grow-a-garden/
- **Material and finish variants on top of species rarity.**
  - [S] PS99 Rainbow pets "glow with rainbow colors". You make one from 10 golden pets (100 copies in total), and it is about 20% stronger than golden. Shiny chances rise with luck. https://twinfinite.net/guides/rainbow-pets-pet-simulator-99/
  - [S] Adopt Me Neon is a glowing version that uses a single colour shade. Mega Neon swaps that for a rainbow effect. https://www.destructoid.com/how-to-get-a-neon-pet-in-adopt-me-tips-and-requirements/
  - [S] A Mega Neon cycles colours and takes 16 fully grown pets to make. https://www.adoptmevalues.app/blog/neon-and-mega-neon-pets-explained
  - [S] Steal a Brainrot mutations: Gold 1.25x, Diamond 1.5x, Bloodrot 2x, Candy 4x, Rainbow 10x. https://www.destructoid.com/how-to-get-secret-and-brainrot-god-brainrots-in-steal-a-brainrot/
  - [S] Steal a Brainrot also has Galaxy and seasonal mutations. https://allthings.how/steal-a-brainrot-brainrots-rarities-and-prices-full-list/
  - [S] Snipe For Animals mutations run from Silver (1.5x) to Frost (15x). Its dice tiers are Normal, Golden, Rainbow, Void and Glitch. https://progameguides.com/roblox/complete-snipe-for-animals-beginners-guide/
- **Species rarity drives the silhouette.**
  - [S] Snipe For Animals' top tiers are themed monsters, not cute animals: Mythic Werewolf and Lava Bull, Secret Spider Queen and Fire Demon, Ancient Bone Dragon, Divine Vampire. https://allthings.how/snipe-for-animals-guide-rarities-sizes-and-mutations/
  - [S] Grow a Garden's first Prismatic pet is a nine-tailed Kitsune. https://beebom.com/grow-a-garden-kitsune-pet-guide

### Rules for our Mythic and Secret creatures [D]
1. **Silhouette first.** A Mythic must read at 40 px on a phone. Give each one a single oversized feature: huge wings, a halo ring, multiple tails or a long ribbon body. Common creatures stay round and compact. The higher the tier, the more the outline breaks out of a sphere.
2. **Scale.** Common to Epic sit at 0.6–1x player height. Legendary is about 1.5x, Mythic about 2.5x, and Secret 4x or more, so it hovers over the island and casts a shadow on the player. Do not copy Huge and Titanic as size words: scale is our tier, not a separate roll (see section 4).
3. **Material ladder** (our own names, sky and paint themed): matte paint → gloss → **Wet Paint** (animated drips, specular) → **Prism** (iridescent shift) → **Aurora** (slow colour flow plus emissive seams) → **Stormglass** (translucent body with lightning inside). Use SurfaceAppearance for the base, emissive Neon-material inlays for seams, and a Highlight outline only at Mythic and above.
4. **Animated parts.** Mythic and above always have at least one independently animated element: orbiting paint droplets, flowing tail ribbons (Beams), wing flaps with a trail, or a slowly turning halo.
5. **Aura budget.** Epic gets a faint ground ring. Legendary gets a soft particle haze. Mythic gets the full aura plus a trail when moving. Secret gets an aura, a trail, a sky-tint takeover around it and an ambient sound loop.

---

## 2. Reveal and hatch cinematics that work

### What the hits do
- **Dice or luck roll before the reveal.**
  - [S] In Snipe For Animals, a hit starts a dice mini-game that sums to a luck multiplier from x1,728 to x108,000, with a CLICK TO SKIP button. A Ruby result can trigger a "RUBY EMPEROR!" cutscene before the egg opens. https://allthings.how/snipe-for-animals-guide-rarities-sizes-and-mutations/
  - [S] Three dice spin across the screen and the counter climbs from "Luck x1". https://allthings.how/snipe-for-animals-guide-how-luck-rolls-and-range-training-work/
- **Result banner with exact odds plus a hype tag.**
  - [S] Example banner: "YOU CAUGHT SILVER MASSIVE WEREWOLF 1 in 7,827", followed by a "NICE LUCK!", "AMAZING LUCK!" or "INSANE LUCK!" tag. https://allthings.how/snipe-for-animals-guide-rarities-sizes-and-mutations/
  - [S] The result card shows name, size, rarity, odds in brackets "[1 in 60]" and cash per second. https://allthings.how/snipe-for-animals-guide-how-luck-rolls-and-range-training-work/
- **Server-wide notices.**
  - [S] Rare spawns trigger messages such as "An Eternal Antenna Elk is spawning in Alien Planet!" https://allthings.how/snipe-for-animals-guide-rarities-sizes-and-mutations/
- **How the camera-locked hatch is built (community guesses, unconfirmed).**
  - [S] Developers think PS99 lerps pets to object-space CFrames in front of the camera each frame, or uses billboards with a camera-space module. They do not think it uses ViewportFrames. https://devforum.roblox.com/t/how-does-pet-simulator-do-it/2779392
  - [S] Suggested technique: bind `egg.CFrame = camera.CFrame * offset` per frame and layer the tween on top. https://devforum.roblox.com/t/how-to-keep-an-egg-in-front-of-the-camera-during-hatch-animations/3637194

### Our tame cinematic spec [D]
These timings are recommendations; no source gives clip lengths.

| Tier | Length | Beats |
|---|---|---|
| Common–Rare | 0.8–1.5 s, no camera take-over | Splat pop, creature pops out, small card |
| Epic | about 2.5 s | Short zoom, colour flash, card |
| Legendary | about 4 s | Camera pull-in, 0.3x slow-motion moment, stinger, card with odds |
| Mythic | 6–8 s | Full sequence below |
| Secret | 8–10 s | Full sequence plus sky takeover plus server banner |

**Mythic and Secret sequence (6–10 s):**
- 0.0–1.0 s: the paint hit freezes. Time drops to 0.2x and the splat hangs in the air.
- 1.0–3.0 s: the paint "fights back". The colour cycles through tiers like a fake-out (Common grey → blue → purple) while a riser builds, with a small camera shake.
- 3.0–4.0 s: the tier lands. Full-screen white-to-tier-colour flash, a deep impact sound and a burst of radial paint.
- 4.0–7.0 s: the camera orbits the creature (TweenService on a CFrame value, applied per frame relative to the creature). The creature does a signature pose.
- 7.0–10.0 s: a banner with the name, tier and exact odds ("1 in 250,000"), plus a luck tag. SAVE CLIP / SKIP buttons. The server banner fires at the same time.

**Built to be clipped:**
- Keep the reveal readable in a 9:16 crop.
- Put the name and odds in the centre third.
- Make sure the sound sting works with the phone on silent, by flashing the colour on the beat.
- Add the player name and server-luck multiplier to the banner so viewers can see who pulled it.
- Always offer a skip for repeats. Snipe For Animals shows the pattern with CLICK TO SKIP.

---

## 3. Odds, rarity ladders and why rare-pet chasing works

### Ladders used by the hits
- [S] Snipe For Animals: Common, Uncommon, Rare, Epic, Legendary, Mythic, Secret, Ancient, Divine. Sample odds run from 1 in 60 (Large) to 1 in 11,137 (Rainbow Huge Fire Demon). https://allthings.how/snipe-for-animals-guide-rarities-sizes-and-mutations/
- [S] Steal a Brainrot: Common, Rare, Epic, Legendary, Mythic, Brainrot God, Secret, OG. Its pity spawns give a Legendary every 5 min and a Mythic every 15 min in public servers. https://allthings.how/steal-a-brainrot-brainrots-rarities-and-prices-full-list/
- [S] Throw Food For Animals has 16 food tiers, from Common to Cosmic. They include Secret, Divine, Celestial, Eternal and Cosmic. https://progameguides.com/roblox/complete-throw-food-for-animals-beginners-guide-roblox/
- [S] Grow a Garden: the Kitsune is Prismatic with a 0.08% hatch rate. https://beebom.com/grow-a-garden-kitsune-pet-guide
- [S] Grow a Garden: the Raccoon is Divine at about 1% from Night Eggs, and Premium Night Eggs cost 1,990 Robux for 10. https://www.sportskeeda.com/roblox-news/how-get-raccoon-grow-garden
- [S] PS99: the Titanic Emoji Corgi has a 0.05% chance from a 400-Robux Emoji Egg. https://thenerdstash.com/how-to-get-titanic-pets-in-pet-simulator-99/

### Levers that drive session length and spending
- **Timed luck windows.**
  - [S] PS99 Huge Party boosts Huge odds by 3x, 6x or 12x the closer it gets to the update. https://progameguides.com/roblox/what-is-a-huge-party-in-pet-simulator-99-roblox/
  - [S] Lucky Dice III gives +1,000% luck for 5 min. Luck chests give 2-min buffs. https://www.sportskeeda.com/roblox-news/news-pet-simulator-99-rng-event-part-2-new-titanic-pets-fire-dice-rng-merchant
- **Paid server luck.**
  - [S] Steal a Brainrot's Server Luck stacks 5 times, and the maximum costs 999 Robux per 15 min. The guide estimates one Secret every 30–45 min at maximum luck. https://www.destructoid.com/how-to-get-secret-and-brainrot-god-brainrots-in-steal-a-brainrot/
- **Guaranteed floors.**
  - [S] Snipe For Animals' Lucky Snipes guarantee a Gold-or-better mutation and at least Huge size. https://progameguides.com/roblox/complete-snipe-for-animals-beginners-guide/
- **Income multipliers make rare equal rich.**
  - [S] Size goes up to 40x and mutations up to 15x (Snipe For Animals, same source). Rainbow is 10x in Steal a Brainrot (destructoid link above).
- [D] **Proposed Splat and Tame ladder.** Base odds per tame are below. The odds shown on screen are the result after luck.

  | Tier | Base odds per tame |
  |---|---|
  | Common | 60% |
  | Uncommon | 25% |
  | Rare | 10% |
  | Epic | 4% |
  | Legendary | 1 in 125 |
  | Mythic | 1 in 5,000 |
  | Secret | 1 in 250,000 |

  Then add a separate **finish roll** (Wet Paint, Prism, Aurora, Stormglass) as the multiplier layer. Add a pity counter so a Legendary is guaranteed every N tames, and show it on the HUD. Add a weather or "Paint Storm" server-luck event. Never sell direct odds on Secret; sell time-limited luck instead.

---

## 4. Clichés to avoid, and fresh angles for sky and paint

**Overused, so avoid copying these directly [D, based on the sources above]:**
- The size words Huge, Titanic, Massive and Colossal (used by PS99 and Snipe For Animals).
- The material names Gold, Rainbow, Shiny and Diamond (used by PS99, Steal a Brainrot and Snipe For Animals).
- Three spinning dice with a "Luck x" counter (Snipe For Animals).
- "NICE / AMAZING / INSANE LUCK" tags (Snipe For Animals).
- Monster-swap top tiers such as demons, dragons and vampires (Snipe For Animals).
- Brainrot meme characters, a naming trend now in decline (ROLearn).
- A generic rainbow colour-cycle as the top finish (Adopt Me Mega Neon, PS99 Rainbow).
- An egg hatch in front of the camera with no tie to how you caught the creature.

**Fresh angles that suit the theme [D]:**
- **The catch is the reveal.** No egg: the paint splat is the cocoon. The creature literally hardens into its colour, and the tier is the colour the paint settles on.
- **Weather tiers.** Secret creatures arrive with their own weather, such as a rain cloud, an aurora sheet or a lightning front, which tints the whole server sky.
- **Paint-coverage reveal.** On a Mythic tame, paint spreads across the creature's surface until it is fully coloured, using animated texture or decal offsets. This beat is unique to us and reads well in a 9:16 crop.
- **Sky creature silhouettes:** manta-rays, kites, cloud whales, origami birds, comet jellyfish, balloon serpents. Avoid land monsters.
- **Island-scale presence.** A Secret changes your floating island itself (rainbow waterfall, floating paint pools), so other players see it from across the server.

---

## 5. Ten visual ideas for Mythic and Secret creatures, ranked

Ranked by wow factor per build hour. All of these are buildable with standard Roblox features.

- [S] Beams use two Attachments, CurveSize0 and CurveSize1, Texture and Width0 and Width1. https://create.roblox.com/docs/effects/beams
- [S] ParticleEmitter supports flipbooks up to 30 fps, Squash, LightEmission (1 = additive), ZOffset, Drag and lifetimes up to 20 s. https://create.roblox.com/docs/effects/particle-emitters
- [S] The Highlight docs say up to 255 simultaneous Highlights display on the client. They support FillColor, OutlineColor and DepthMode (AlwaysOnTop or Occluded). https://create.roblox.com/docs/effects/highlighting
- [S] Older DevForum threads cite a limit of 31, so test on device before relying on more. https://devforum.roblox.com/t/workarounds-for-highlight-limit-of-31/2944970

1. **Freeze-Splat Fake-Out (cinematic, Mythic and Secret).** The paint ball hangs mid-air at 0.2x speed. The splat colour cycles through the lower tiers before snapping to gold-white (Mythic) or black-to-prism (Secret).
   - Build: SoundService riser, colour tween on the splat's MeshPart, ColorCorrection flash, camera FOV punch 70→55.
   - Best value for clips because it gives a suspense beat every time.
2. **Paint-Coverage Reveal (Mythic).** The creature starts as a white "unpainted" mesh, and paint floods across it in 1.5 s.
   - Build: two stacked MeshParts with a dissolve via tweened transparency, or a SurfaceAppearance swap, plus drip particles with Squash on.
3. **Sky-Takeover (Secret).** For 10 s the server's Atmosphere and Sky tint to the creature's palette, and a banner reads "[Player] tamed STORM LEVIATHAN, 1 in 250,000".
   - Build: Lighting and Atmosphere tweened on all clients through a RemoteEvent. Players far away see a vertical Beam pillar at the owner's island.
4. **Ribbon-Tail Beams (Mythic).** Three to five long, curving tails, each a textured Beam between bone Attachments. TextureSpeed scrolls the paint flow and LightEmission is set to 1.
   - It reads beautifully in motion and is cheap to build.
5. **Orbiting Paint Moons (Mythic).** Three to six glossy paint droplets orbit the creature on tilted rings, each leaving a short Trail.
   - Build: MeshParts on a client-side rotation loop.
6. **Halo Ring plus Highlight Rim (Mythic and Secret).** A slowly turning Neon-material ring above the creature, plus a Highlight with a tier-coloured outline, outline only and no fill.
   - Use DepthMode Occluded on islands. Switch to AlwaysOnTop only during the cinematic.
7. **Stormglass Body (Secret).** A translucent glass shell (Transparency about 0.4) with a flipbook lightning ParticleEmitter inside it, locked to the part. Add an occasional thunder SFX and a PointLight flicker.
8. **Cloud Wake (Secret, while flying).** The creature trails cloud puffs as a flipbook smoke emitter with Drag, so it leaves a visible contrail across the sky that other players can follow.
9. **Island Imprint (Mythic and Secret).** Owning one changes the home island: a paint waterfall (Beams down the cliff), creature-coloured grass, and floating paint pools.
   - This gives a persistent flex and shows up in screenshots and Shorts.
10. **Orbit-Cam Signature Pose (all Mythic and Secret).** A 3 s 180° orbit (TweenService on a NumberValue angle, applied per RenderStep relative to the creature, following the DevForum per-frame method above). The camera ends on a hero 3/4 angle with the name card.
    - Add a one-tap "Record pose" replay from the creature's menu, so players can re-show it to friends or record it.

**Performance guardrails [D]:**
- Keep particles under about 200 live particles per Mythic.
- Show only one cinematic per client at a time. Queue the rest.
- Cap Highlights in the world to the owner's two best pets.
- Give mobile a "low effects" path that drops Beams and trails before it drops the reveal.

---

## Source list
- https://rowatcher.com/games/10776692342/snipe-for-animals
- https://www.rotrends.com/game/10766972131/Throw-Food-For-Animals
- https://allthings.how/snipe-for-animals-guide-rarities-sizes-and-mutations/
- https://allthings.how/snipe-for-animals-guide-how-luck-rolls-and-range-training-work/
- https://progameguides.com/roblox/complete-snipe-for-animals-beginners-guide/
- https://progameguides.com/roblox/complete-throw-food-for-animals-beginners-guide-roblox/
- https://thenerdstash.com/how-to-get-titanic-pets-in-pet-simulator-99/
- https://twinfinite.net/guides/rainbow-pets-pet-simulator-99/
- https://progameguides.com/roblox/what-is-a-huge-party-in-pet-simulator-99-roblox/
- https://www.sportskeeda.com/roblox-news/news-pet-simulator-99-rng-event-part-2-new-titanic-pets-fire-dice-rng-merchant
- https://www.adoptmevalues.app/blog/neon-and-mega-neon-pets-explained
- https://www.destructoid.com/how-to-get-a-neon-pet-in-adopt-me-tips-and-requirements/
- https://progameguides.com/roblox/all-pet-mutations-and-buffs-in-grow-a-garden/
- https://beebom.com/grow-a-garden-kitsune-pet-guide
- https://www.sportskeeda.com/roblox-news/how-get-raccoon-grow-garden
- https://www.destructoid.com/how-to-get-secret-and-brainrot-god-brainrots-in-steal-a-brainrot/
- https://allthings.how/steal-a-brainrot-brainrots-rarities-and-prices-full-list/
- https://www.pocketgamer.biz/robloxs-steal-a-brainrot-becomes-first-game-to-surpass-25m-concurrent-players
- https://rolearn.dev/trend-reports/roblox-youtube-tiktok-content-trends-2026
- https://devforum.roblox.com/t/how-does-pet-simulator-do-it/2779392
- https://devforum.roblox.com/t/how-to-keep-an-egg-in-front-of-the-camera-during-hatch-animations/3637194
- https://create.roblox.com/docs/effects/beams
- https://create.roblox.com/docs/effects/particle-emitters
- https://create.roblox.com/docs/effects/highlighting
- https://devforum.roblox.com/t/workarounds-for-highlight-limit-of-31/2944970
