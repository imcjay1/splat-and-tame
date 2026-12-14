# Audio

Sound keys for Splat and Tame. `sounds.json` maps each key to `rbxassetid://<id>` for wiring.

## Rules used
- Only Roblox's own uploads (creator `Roblox`) or Roblox's licensed libraries: APM Music tracks (`APMOfficial`, "Courtesy of APM Music") and Pro Sound Effects SFX (`ProSoundEffects`, "Courtesy of Pro Sound Effects"). Every asset is free on the Creator Store. Nothing paid, nothing from other creators.
- Roblox's own SFX on the store are few (the `Roblox_UI_*` set and a handful of classic sounds), so the rest come from the Pro Sound Effects library Roblox licensed for all experiences. **Orchestrator: confirm Pro Sound Effects is acceptable under the rule.** If not, those keys need replacing.
- Chosen on name, description, category and duration only. Nobody has listened to them yet; check them all in Studio before Test 2 (18 Dec).
- Durations come from the asset descriptions where given. Roblox's own uploads list none; their durations are bands taken from the store's duration filter.

| key | asset id | name | creator | duration | why |
| --- | --- | --- | --- | --- | --- |
| **UI** | | | | | |
| uiClick | 15675032796 | Roblox_UI_Small_Click | Roblox | under 1 s | Short, quiet click from Roblox's own UI set; will not tire on repeat. |
| uiOpen | 15675024286 | Roblox_UI_Whoosh_01 | Roblox | about 1 s | Light whoosh for a panel sliding in. |
| uiClose | 15675037413 | Roblox_UI_Paper_Swipe | Roblox | about 1 s | Softer swipe than uiOpen, so open and close read as a pair. |
| toast | 9119802009 | Synth Chime Single Synth Tone 3 | ProSoundEffects | 1.6 s | Single friendly notify chime (UI category), not alarming. |
| coinTick | 9126073064 | Synth Sparkle Tone High Pitch Bell Tone Ding 3 | ProSoundEffects | 1.1 s | Bright bell ding for a single coin; pitch it up slightly per tick. |
| coinBurst | 9113704271 | Candy Machine Coin Drops Insert Vending 7 | ProSoundEffects | 1.3 s | Cascade of coins dropping; reads as a pile landing. |
| upgradeBuy | 9040476898 | Early Bird - Hit1 | APMOfficial | 2 s | Bouncy, quirky musical hit (melodica and mallets); rewarding without being a fanfare. |
| denied | 15675075163 | Roblox_UI_Delete | Roblox | about 1 s | Roblox's own negative UI cue; clearer than a harsh buzzer for kids. |
| goalDone | 9045808250 | High Five Happy (sting) | APMOfficial | 3 s | Happy brass sting for a finished goal. |
| **Cinematic** | | | | | |
| splatPop | 12222152 | splat.wav | Roblox | under 1 s | Classic Roblox splat; exactly the paint-splat moment. |
| tameCommon | 15675055424 | Roblox_UI_Cute_Pop | Roblox | about 1 to 3 s | Cute pop for an everyday tame; small, so Rare and up can go bigger. |
| flashStinger | 15675043410 | Roblox_UI_Tonal_Stinger | Roblox | about 1 s | Tonal stinger to punctuate the white flash. |
| freezeSuck | 9120768247 | Wind Suck Backwards Swooshing Build Up 4 | ProSoundEffects | 2.5 s | Reverse whoosh with a cold, howling gust: an icy breath-in before the freeze. |
| riser | 9119816710 | Synth Power Up Multi Tone Wind Ups Rise 2 | ProSoundEffects | 2.9 s | Multi-tone rising wind-up for the build to a reveal. |
| impact | 9113551983 | Boom Thump Rattling Impacts Light Crunch 4 | ProSoundEffects | 1.6 s | Punchy thump with a light crunch; heavy but not violent. |
| orbitWhoosh | 15675012262 | Roblox_UI_Whoosh_04 | Roblox | under 1 s | Short whoosh for the camera orbit; loop or re-trigger per pass. |
| skyRumble | 9120018172 | Thunder Distant Boom Thud Rapid Hits 20 | ProSoundEffects | 4.5 s | Distant rolling thunder: sky takeover without a jump scare. |
| bannerRare | 9038514384 | Halfway to Rio (sting b) | APMOfficial | 4 s | Celebratory nu-jazz sting for the server banner. |
| flockWarning | 9113652301 | Buzz Click Sci Fi Alert 2 | ProSoundEffects | 1.2 s | Short alert buzz that cuts through music for 'flock incoming'. |
| flockStart | 9120769674 | Wing Flaps 2 | ProSoundEffects | 3.7 s | Several birds flapping past: the flock arrives. |
| **Gameplay** | | | | | |
| blasterFire | 9119669618 | Suction Pop 6 | ProSoundEffects | 0.5 s | Classic toy pop gun / cork pop: cartoony, not a real gun. |
| paintHit | 9120589933 | Water Splash Splashes Splats Light 5 | ProSoundEffects | 0.5 s | Light wet splat for paint landing on a creature. |
| creatureFlee | 9119198140 | Slide Whistle 4 | ProSoundEffects | 1.4 s | Classic cartoon slide-whistle riff for a creature bolting away. |
| bubbleLaunch | 9112872239 | Small Bubbles Water Surface Float Up Pop 5 | ProSoundEffects | 1.2 s | Bubbles floating up and popping: the creature leaving in a bubble. |
| penIncomeTick | 15675059323 | Roblox_UI_Bright_Click | Roblox | under 1 s | Very short bright tick for the pen's steady income; quieter than coinTick so it can repeat. |
| **World FX** (reuse proven assets; pitch and trim live in `Sounds.profiles`) | | | | | |
| muzzlePop | 15675055424 | Roblox_UI_Cute_Pop (same asset as tameCommon) | Roblox | about 1 to 3 s | Played at 1.6x speed and half volume as a tiny pop under blasterFire. Unheard: if it is too cute or too long, swap it (see To source). |
| bubblePop | 9112872239 | Small Bubbles Water Surface Float Up Pop 5 (same asset as bubbleLaunch) | ProSoundEffects | 1.2 s | 1.35x speed, so the pop reads as a short burst of bubbles bursting. |
| fleePuff | 15675012262 | Roblox_UI_Whoosh_04 (same asset as orbitWhoosh) | Roblox | under 1 s | 1.5x speed at half volume: an airy puff for the creature vanishing. |
| thunder | 9120018172 | Thunder Distant Boom Thud Rapid Hits 20 (same asset as skyRumble) | ProSoundEffects | 4.5 s | 0.95x speed and trimmed to 0.85; one strike per 4 s at most, so it does not need its own asset. |
| rainLoop | 9112854469 | Rain On Water 1 (SFX) | ProSoundEffects | 61 s | Outdoor rain on water, loop. Storm island only, volume 0.25. Loaded in Studio. |
| flockSparkle | 9120750073 | Wind Chimes 3 (SFX) | ProSoundEffects | 41 s | Glass and ceramic clinks, loop under the Golden Flock at 0.2. Loaded in Studio. |
| chestOpen | 9116421639 | Magic Transformation 8 (SFX) | ProSoundEffects | 1.5 s (measured in Studio) | Cartoon category, short shimmering boinks with a fluttering decay: a sparkly chest reveal. Unheard. |
| petLevelUp | 9116424101 | Magic Transformation 36 (SFX) | ProSoundEffects | 1.5 s (measured in Studio) | Same family as chestOpen (a different take), bright and bouncy for a level-up. Unheard; if the two sound too alike, swap petLevelUp for another Magic Transformation take. |
| **Music** | | | | | |
| musicMeadow | 1839993539 | Happy Daze (b) | APMOfficial | 141 s | Easy, happy-go-lucky folk with acoustic guitar: sunny meadow. |
| musicCandy | 1842373862 | A Little Mischief | APMOfficial | 194 s | 'Bouncy, playful theme' from a children's album: sweets and mischief. |
| musicCrystal | 9046743045 | Dancing Snowflakes | APMOfficial | 90 s or more (search filter; no listed duration) | Light winter title; fits the ice island. |
| musicStorm | 9039705206 | Flashing Sparks - No Strings | APMOfficial | 90 s or more (search filter; no listed duration) | Electric title for the Storm island; the no-strings mix should be lighter. |
| **Pass 9** (14 Dec; data now in `src/Shared/Config/Sounds.luau`, see `docs/audio9.md`) | | | | | |
| uiTab | 15675085146 | Roblox_UI_Indicator | Roblox | under 1 s | Small tick for a tab change, distinct from a button press. |
| uiToggle | 15675059323 | Roblox_UI_Bright_Click | Roblox | under 1 s | Switch click; played at 1.12x for on and 0.9x for off. |
| levelUpFanfare | 9039637427 | Full of Wonder (sting a) | APMOfficial | 6 s | "Uplifting jazz pop sting with horn section melody": the player's level-up. |
| jingleNote | 9119802009 | Synth Chime Single Synth Tone 3 | ProSoundEffects | 1.6 s | One clean tone, pitched up a major arpeggio: one note per rarity rank. |
| jingleEpic | 9045119921 | Mascot Party - Mnemonic1 | APMOfficial | 3 s | Quirky kitsch brass and synth mnemonic to finish an Epic tame. |
| jingleLegendary | 1846147732 | Hot Fanfare C | APMOfficial | 5 s | "Brass bridge" fanfare to finish Legendary, Mythic and Secret tames. |
| hatchCrack | 9113959343 | Crack Egg Crunchy 11 (SFX) | ProSoundEffects | 1.1 s | Real egg crack, played 1.15x and climbing 2 semitones a crack (UI/Hatch). |
| hatchBurst | 9116420738 | Magic Transformation 1 (SFX) | ProSoundEffects | 2.4 s | Shimmering bursts with small impacts: the pod bursting. |
| hatchDrop | 15675028888 | Roblox_UI_Whoosh_02 | Roblox | about 1 s | The pod dropping in, 1.1x. |
| hatchWobble | 15675032796 | Roblox_UI_Small_Click (uiClick's asset) | Roblox | under 1 s | A soft tock per wobble at 0.75x. |
| hatchRiser | 9119816710 | Synth Power Up Multi Tone Wind Ups Rise 2 (riser's asset) | ProSoundEffects | 2.9 s | The Legendary+ / Shiny / Gold pause. |
| hatchNew | 15675016548 | Roblox_UI_Piano_Hello | Roblox | about 1 s | A friendly piano phrase for the NEW tag. |
| hatchRevealCommon, hatchRevealUncommon | 15675055424 | Roblox_UI_Cute_Pop | Roblox | about 1 s | Small reveal (Uncommon 1.12x). |
| hatchRevealRare | 9116422765 | Magic Transformation 23 (SFX) | ProSoundEffects | 1.5 s | Shimmering boinks. |
| hatchRevealEpic | 9045119921 | Mascot Party - Mnemonic1 | APMOfficial | 3 s | Quirky brass mnemonic. |
| hatchRevealLegendary | 1846147732 | Hot Fanfare C | APMOfficial | 5 s | Brass fanfare. |
| hatchRevealMythic, hatchRevealSecret | 9038514384 | Halfway to Rio (sting b) | APMOfficial | 4 s | Celebratory sting (Secret 0.9x). |
| fuseSuccess | 9116426727 | Magic Transformation Oscillating Flutter 2 (SFX) | ProSoundEffects | 3.2 s | Big airy gusty burst for a fuse. |
| rebirthSwell | 9116426815 | Magic Transformation Oscillating Flutter 3 (SFX) | ProSoundEffects | 4.2 s | Longer take of the same family under the rebirth stack. |
| rareSpawn | 9116422765 | Magic Transformation 23 (SFX) | ProSoundEffects | 1.5 s | Cartoon shimmering boinks at a Rare+ creature (3D). |
| petAttack | 15674975792 | Roblox_UI_Whoosh_03 | Roblox | under 1 s | Airy flick at 1.4x and low volume for your pet's hits (3D). |
| coinPickup | 9126073064 | Synth Sparkle Tone High Pitch Bell Tone Ding 3 (coinTick's asset) | ProSoundEffects | 1.1 s | 1.2x and climbing for chest coins landing on you. |
| bedHub | 9112832288 | Mountain Birds 1 (SFX) | ProSoundEffects | 31.5 s loop | Light, distant birds: the calm hub. |
| bedMeadow | 9112779471 | Field Birds Tweeting 1 (SFX) | ProSoundEffects | 36 s loop | Field, cicadas and birds: Puffmeadow. |
| bedCandy | 9112832297 | Mountain Birds 2 (SFX) | ProSoundEffects | 40.2 s loop | Light birds, a different take: Sugar Shelf. |
| bedCrystal | 9112761455 | Convict Lake 1 (SFX) | ProSoundEffects | 36 s loop | Quiet winter air, light birds: Glassreach. The description mentions a very distant snow plough; check it is inaudible. |
| bedStorm | 9125443744 | Clouds Swirl Swirling Steamy Rumble Churning (SFX) | ProSoundEffects | 36 s | Churning cloud rumble under the rain: Thunderhead. |
| waterfallLoop | 9120552418 | Waterfall Small 1 (SFX) | ProSoundEffects | 27 s | Small, distant, airy waterfall for the 3D emitters (toffee falls at 0.8x). |
| musicHub | 9038622067 | Lakefront Days (Ukulele Version) | APMOfficial | 138 s | Calm hub track (moved here from Ambient/AmbientAudio.extraIds). |
| reward | 9116422179 | Magic Transformation 15 (SFX) | ProSoundEffects | 1.6 s | Cartoon shimmer for a redeemed code. |
| achievementDone | 9043507891 | Clock Tower (sting) | APMOfficial | 5 s | "Playful clarinet and twinkly celeste sting": an achievement completes. |
| teamTame | 9045808250 | High Five Happy (sting) (goalDone's asset) | APMOfficial | 3 s | 1.08x and quieter for the Team Tame toast. |
| stampThud | 9119909107 | Table Hit Hand Smacks On Wood Table 10 (SFX) | ProSoundEffects | 0.8 s | Open-palm smack on wood at 0.9x: the Stage Stamp slam. |
| gateHold | 9119816710 | Synth Power Up Multi Tone Wind Ups Rise 2 (riser's asset) | ProSoundEffects | 2.9 s | Sped up so it peaks as "Hold to open" completes; stopped if the hold is let go. |
| giftOpen | 9116422213 | Magic Transformation 17 (SFX) | ProSoundEffects | 1.7 s | Reserved for retention9's gift. |
| spinTick | 15675032796 | Roblox_UI_Small_Click (uiClick's asset) | Roblox | under 1 s | Reserved for retention9's spin ticks, 1.3x. |
| spinWin, eventStart | (none) | fall back to jingleEpic / gateFanfare | | | Reserved for retention9. |
| tameBurstBig | 9116420738 | Magic Transformation 1 (SFX) (hatchBurst's asset) | ProSoundEffects | 2.4 s | Rare+ tame burst (Combat.feelSounds). |
| newSpeciesStamp | 9119909107 | Table Hit Hand Smacks On Wood Table 10 (SFX) (stampThud's asset) | ProSoundEffects | 0.8 s | NEW SPECIES stamp slam. |
| teamTameStamp | 9119909107 | Table Hit Hand Smacks On Wood Table 10 (SFX) (stampThud's asset) | ProSoundEffects | 0.8 s | TEAM TAME stamp slam at 1.1x. |
| comboStep | 9119802009 | Synth Chime Single Synth Tone 3 (toast's asset) | ProSoundEffects | 1.6 s | Combo step; the caller climbs its pitch. |
| critStop, tameSpin, tameBurst, comboCoins, comboBreak | (none) | fall back to impact, orbitWhoosh, splatPop, coinBurst, uiClose | | | Feel moments kept on their chosen sounds. |
| gateShatter | 9114592102 | Glass Breaks 11 (SFX) | ProSoundEffects | 2.2 s | Glass breaks with debris shards, 1.15x and trimmed: the gate barrier shattering. |
| gatePath | 15675046931 | Roblox_UI_Sweep | Roblox | about 1 s | Sweep as the path opens. |
| gateConfetti | 15675055424 | Roblox_UI_Cute_Pop (tameCommon's asset) | Roblox | about 1 s | 1.25x pop under the confetti. |

## To source
- **bounceBoing** (still empty; falls back to bubbleLaunch): a cartoon spring boing under 1 s from Roblox, APMOfficial or ProSoundEffects. Nothing suitable found in search_asset. Suggestion from a creator not on the list, not used: RBLXEssentials "SS_rubberduck_variety_spring_02_b3f15606" (111237552536869, free, 1.3 s, too long and creator not accepted).
Both are loops, so the clip must be seamless (no click or level change at the seam). Roblox-owned, APMOfficial or ProSoundEffects only. Put the id in `Sounds.ids` and `sounds.json` (same change) and add a row above; nothing else needs touching, because `Audio.loop` already handles them and is a silent no-op while the id is "".

- **rainLoop** (Thunderhead rain bed, played at 0.25 with a 1.5 s fade): 10 s or longer, steady medium rain on foliage or a roof with no thunder, no voices, no dog or car in it, soft enough to sit under music. Search: "rain loop", "rain medium steady", "rain ambience", "light rain on leaves", "rain on roof loop". Avoid anything labelled "storm" (it has thunder in it) or "heavy rain" (too loud and harsh at phone speakers).
- **flockSparkle** (golden flock bed, played at 0.2 while the golden flock is on screen): 3 to 6 s loop of soft magical shimmer: high airy glints and chimes, sparse and gentle, no melody and no strong beat, steady level with no big transient. Search: "magic shimmer loop", "sparkle loop", "fairy dust ambience", "chime twinkle loop", "wind chimes soft loop". Avoid risers, impacts and anything that sounds like a coin (the coin ticks play at the same time).

Optional upgrades if the reused sounds disappoint in Studio (each is a one-id change): **muzzlePop** wants a tiny dry cork or bubble pop, 0.1 to 0.3 s ("pop small", "cork pop", "bubble pop short"); **fleePuff** wants a soft smoke puff or poof, 0.3 to 0.6 s ("poof", "smoke puff", "cartoon vanish"); **thunder** is fine if skyRumble sounds right in the Storm.

## Mix and variation
All of this lives in `Sounds.profiles` and `Sounds.mix` (one place to tune), driven by the pure `AudioMix` and `SoundLimit` modules (tests: `tests/ui_audio_mix.spec.luau`).
- Variation: blasterFire, paintHit, coinTick, uiClick, penIncomeTick, creatureFlee, bubblePop and fleePuff get a random pitch (up to 8 percent) and volume dip (up to 15 percent) per play. A jittered play is never louder than the level the caller chose.
- Rising pitch: coinTick climbs half a semitone per tick while ticks arrive less than 0.4 s apart (a roll-up), up to nine steps (about 1.3x, the README range below), then drops back after a gap. paintHit climbs the same way over a streak of hits (window 1.1 s, six steps).
- Ducking: the music drops 40 percent (to 0.6) for the whole of a cinematic (CinematicStarted to CinematicEnded plus a 0.4 s tail) and for rare reveals (bannerRare, riser, impact, freezeSuck, skyRumble hold it for their length). It drops in about 0.2 s and returns over about 0.8 s. Overlapping holds do not stack. Nothing ducks while sound effects are off.
- Concurrency: each key has a `maxActive` cap (one for big cinematic sounds, two to four for repeats), on top of the 8-per-second limit. A sound that never ends cannot lock its key for more than 10 s.
- Trims: impact 0.8, skyRumble 0.75, riser 0.85, coinBurst and upgradeBuy 0.85, flockWarning 0.8 and so on multiply whatever volume the caller passes. They are guesses from the descriptions; nobody has listened. Turn any key that is loud in Studio down by editing its `trim`.

## API (client)
- `Audio.play(key, volume?, minGap?)`: one-shot with the key's variation, trim, combo and cap.
- `Audio.loop(key, volume?, fadeIn?)`: returns a handle `{ stop(fadeTime?), setVolume(volume, fadeTime?), isPlaying() }` (fields, call with a dot). Fades in over 1.5 s, stops with a 1.5 s fade, pauses while the sfx setting is off, and is a no-op handle while the key has no id. Mirrored as `Sfx.loop(key, volume?, fadeIn?)` for the Blaster code.
- `Audio.duckMusic(seconds, depth?)`, `Audio.comboReset(key)`, `Audio.musicDuck()` (Music reads this every frame).

## Notes for wiring
- The music is full library tracks, not seamless loops. Set `Looped = true` and fade at the seam, or crossfade on loop.
- Suggested volumes: music 0.3; UI 0.5; coinTick and penIncomeTick 0.35 (both repeat a lot); cinematic 0.7 to 0.9.
- coinTick: raise PlaybackSpeed slightly (1.0 to 1.3) over a run of ticks so a counter feels like it is climbing.
