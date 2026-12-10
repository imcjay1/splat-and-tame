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
| **Music** | | | | | |
| musicMeadow | 1839993539 | Happy Daze (b) | APMOfficial | 141 s | Easy, happy-go-lucky folk with acoustic guitar: sunny meadow. |
| musicCandy | 1842373862 | A Little Mischief | APMOfficial | 194 s | 'Bouncy, playful theme' from a children's album: sweets and mischief. |
| musicCrystal | 9046743045 | Dancing Snowflakes | APMOfficial | 90 s or more (search filter; no listed duration) | Light winter title; fits the ice island. |
| musicStorm | 9039705206 | Flashing Sparks - No Strings | APMOfficial | 90 s or more (search filter; no listed duration) | Electric title for the Storm island; the no-strings mix should be lighter. |

## Notes for wiring
- The music is full library tracks, not seamless loops. Set `Looped = true` and fade at the seam, or crossfade on loop.
- Suggested volumes: music 0.3; UI 0.5; coinTick and penIncomeTick 0.35 (both repeat a lot); cinematic 0.7 to 0.9.
- coinTick: raise PlaybackSpeed slightly (1.0 to 1.3) over a run of ticks so a counter feels like it is climbing.
