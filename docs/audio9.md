# Audio, pass 9

One sound system for the whole client. Every sound is a key in `src/Shared/Config/Sounds.luau`; every play goes through `src/Client/Audio/SoundService.luau`. `UI.Audio` and `Blaster.Sfx` are now thin wrappers over it, so all existing calls share one pool, one set of limits and the four mix groups.

## For other agents: how to play a sound

```lua
local SoundService = require(<Client>.Audio.SoundService)
SoundService.play("coinPickup")                                   -- config volume, variation, combo, cooldown
SoundService.play("rareSpawn", { position = part.Position })      -- 3D at a point (pooled attachment)
SoundService.play("hatchCrack", { volume = 0.5, pitch = 1.2, delay = 0.3 })
SoundService.play("petAttack", { parent = somePart })             -- 3D on a part (dies with it)
local bed = SoundService.loop("bedMeadow", 0.35)                  -- handle.stop(fade?), handle.setVolume(v, fade?), handle.isPlaying()
SoundService.duck(2)                                              -- hold the music down for a centre moment
SoundService.toggle(on)                                           -- the switch click, brighter for on
SoundService.jingle(rank, at?)                                    -- the rarity jingle
SoundService.isKey(key), SoundService.keys(), SoundService.onPlayed(fn)
```

Without a require: `Events.client:emit(Events.Names.PlaySound, { key = "fuseSuccess", volume = 0.8, pitch = 1, position = v3 })`.

The old calls keep working unchanged: `Audio.play(key, volume?, minGap?)`, `Audio.loop`, `Audio.duckMusic`, `Sfx.play(key, position?, volume?, pitchVariation?, pitchMul?)`, `Sfx.cue`, `Sfx.loop`, Notify's `sound = "<key>"`.

Adding a sound: add a row to `Config.Sounds.keys` (id, group, volume, variation, cooldown), add the id to `assets/audio/sounds.json` and a row to `assets/audio/README.md`. `Schema.validateSounds` and `tests/audio9_logic.spec.luau` fail on an unknown key named anywhere in `src/Client`, a bad id, a bad group or wild variation.

## Rules every play follows (SoundLogic, Lune-tested)
- Key validation: an unknown key plays nothing (one warning in Studio). A key with no id plays its `fallback` (one level).
- Per-key cooldown (`cooldown` seconds), at most 8 plays a second, at most `maxActive` live copies.
- Pitch variance: speed is `pitch x caller pitch x (1 +- pitchVar)`; volume only dips (`volVar`), never louder than asked.
- Combo climb: `comboStep` semitones per play while plays keep coming inside `comboWindow`, capped at `comboMax` (coin count-up, paint hits, coin pickups).
- Ducking: `duck` seconds hold the music down 40 percent (0.2 s down, 0.8 s back); cinematics hold it for their whole length. Holds do not stack.
- Pool: finished one-shots return to a per-key pool (6 idle per key); positional plays reuse attachments on one invisible anchored part.

## Groups and Settings
Four SoundGroups under SoundService: `SplatMusic` (Music), `SplatSfx` (SFX), `SplatUi` (UI), `SplatAmbient` (Ambient).

- Switches (unchanged): `settings.music` mutes Music; `settings.sfx` mutes SFX, UI and Ambient.
- Levels (new, PlayerData settings, additive, no version bump per the pass 9 rule): `settings.volMusic`, `volSfx`, `volUi`, `volAmbient`, 0 to 1 in quarters, default 1. Saved with the `SetVolume` remote.
- Settings panel: four full-width tiles under the switch tiles (Music volume, Effects volume, Menu sounds, World sounds), each with a 44 pt "-" button, a four-block meter (lit blocks, unlit outlines) and a 44 pt "+" button. Narrow tiles (portrait phone) drop the icon tile. Layout: `src/Client/Audio/VolumeRows.luau`, walked by `tests/audio9_volume_rows.spec.luau` at every screen size. No first-time card: they are settings rows.

## Key list (94)

| key | group | asset id | asset | creator | used for |
| --- | --- | --- | --- | --- | --- |
| uiClick | UI | 15675032796 | Roblox_UI_Small_Click | Roblox | every kit button |
| uiOpen | UI | 15675024286 | Roblox_UI_Whoosh_01 | Roblox | panel, card and popup open |
| uiClose | UI | 15675037413 | Roblox_UI_Paper_Swipe | Roblox | panel and popup close |
| uiTab | UI | 15675085146 | Roblox_UI_Indicator | Roblox | **new**: panel tab change |
| uiToggle | UI | 15675059323 | Roblox_UI_Bright_Click | Roblox | **new**: Settings switches (and `SoundService.toggle`) |
| toast | UI | 9119802009 | Synth Chime Single Synth Tone 3 | ProSoundEffects | toasts |
| denied | UI | 15675075163 | Roblox_UI_Delete | Roblox | errors, refused buttons |
| coinTick | UI | 9126073064 | Synth Sparkle Tone High Pitch Bell Tone Ding 3 | ProSoundEffects | coin count-up (climbs) |
| penIncomeTick | UI | 15675059323 | Roblox_UI_Bright_Click | Roblox | pen income tick |
| flockTick | UI | 15675059323 | Roblox_UI_Bright_Click | Roblox | golden flock countdown |
| upgradeBuy | UI | 9040476898 | Early Bird - Hit1 | APMOfficial | upgrades, stat nodes |
| levelUpFanfare | SFX | 9039637427 | Full of Wonder (sting a), 6 s | APMOfficial | **new**: the player's level-up celebration (ducks 4 s) |
| reward | SFX | 9116422179 | Magic Transformation 15 (cartoon shimmer), 1.6 s | ProSoundEffects | **new**: a redeemed code (BoostRows already called `reward`, which was silent) |
| achievementDone | SFX | 9043507891 | Clock Tower (sting), playful clarinet and celeste, 5 s | APMOfficial | **new**: achievement complete (ducks 3 s) |
| teamTame | SFX | 9045808250 | High Five Happy (sting) (goalDone's asset) at 1.08x, quieter | APMOfficial | **new**: the Team Tame toast |
| stampThud | SFX | 9119909107 | Table Hit Hand Smacks On Wood Table 10, 0.8 s, 0.9x | ProSoundEffects | **new**: the Stage Stamp slam (StampMoment, was impact + splatPop) |
| gateHold | SFX | 9119816710 | Synth Power Up Rise 2 (riser's asset), sped to peak as the hold ends | ProSoundEffects | **new**: "Hold to open" charge; stops if let go |
| critStop, tameSpin, tameBurst, comboCoins, comboBreak | SFX | (none) | fall back to impact, orbitWhoosh, splatPop, coinBurst, uiClose | | feel/juice9 moments (Combat.feelSounds), declared so the scan and Settings groups cover them |
| tameBurstBig | SFX | 9116420738 | Magic Transformation 1 (hatchBurst's asset) | ProSoundEffects | **new asset**: Rare+ tame burst (was flashStinger) |
| newSpeciesStamp | SFX | 9119909107 | Table Hit Hand Smacks 10 (stampThud's asset) | ProSoundEffects | **new asset**: NEW SPECIES stamp (was goalDone) |
| teamTameStamp | SFX | 9119909107 | Table Hit Hand Smacks 10 (stampThud's asset) at 1.1x | ProSoundEffects | **new**: the TEAM TAME stamp (Combat.feelSounds.teamTame; was the flockSparkle fallback) |
| comboStep | SFX | 9119802009 | Synth Chime Single Synth Tone 3 | ProSoundEffects | **new asset**: combo step (climbs by the caller's pitch; was coinTick, which the coin count-up also uses) |
| giftOpen | SFX | 9116422213 | Magic Transformation 17 | ProSoundEffects | **new**: a playtime gift pays out (GiftsState) |
| spinTick | UI | 15675032796 | Roblox_UI_Small_Click at 1.3x | Roblox | **new**: the daily wheel's slice ticks (GiftsPanel) |
| spinWin | SFX | (none) | falls back to jingleEpic | | **new**: the wheel lands (GiftsPanel; was coinBurst) |
| eventStart | SFX | (none) | falls back to gateFanfare | | **new**: a server event starts (ServerEvent) |
| goalDone | SFX | 9045808250 | High Five Happy (sting) | APMOfficial | goals, claims |
| coinBurst | SFX | 9113704271 | Candy Machine Coin Drops 7 | ProSoundEffects | coin rewards |
| jingleNote | SFX | 9119802009 | Synth Chime Single Synth Tone 3 | ProSoundEffects | **new**: tame jingle notes |
| jingleEpic | SFX | 9045119921 | Mascot Party - Mnemonic1, 3 s | APMOfficial | **new**: Epic tame sting |
| jingleLegendary | SFX | 1846147732 | Hot Fanfare C (brass), 5 s | APMOfficial | **new**: Legendary, Mythic, Secret sting |
| hatchDrop | SFX | 15675028888 | Roblox_UI_Whoosh_02 at 1.1x | Roblox | **new**: egg pod drops in (UI/Hatch) |
| hatchWobble | SFX | 15675032796 | Roblox_UI_Small_Click at 0.75x | Roblox | **new**: pod wobble tock |
| hatchCrack | SFX | 9113959343 | Crack Egg Crunchy 11, 1.1 s, 1.15x, climbs 2 semitones per crack | ProSoundEffects | **new**: hatch cracks |
| hatchRiser | SFX | 9119816710 | Synth Power Up Wind Ups Rise 2 (riser's asset) | ProSoundEffects | **new**: Legendary+ / Shiny / Gold pause |
| hatchBurst | SFX | 9116420738 | Magic Transformation 1 (shimmering bursts), 2.4 s | ProSoundEffects | **new**: the pod bursts |
| hatchNew | SFX | 15675016548 | Roblox_UI_Piano_Hello | Roblox | **new**: NEW species tag |
| hatchRevealCommon / Uncommon | SFX | 15675055424 | Roblox_UI_Cute_Pop (1x / 1.12x) | Roblox | **new**: hatch reveal by rarity |
| hatchRevealRare | SFX | 9116422765 | Magic Transformation 23 | ProSoundEffects | **new** |
| hatchRevealEpic | SFX | 9045119921 | Mascot Party - Mnemonic1 | APMOfficial | **new** (ducks 3 s) |
| hatchRevealLegendary | SFX | 1846147732 | Hot Fanfare C | APMOfficial | **new** (ducks 5 s) |
| hatchRevealMythic / Secret | SFX | 9038514384 | Halfway to Rio (sting b) (Secret at 0.9x) | APMOfficial | **new** (ducks 4 to 5 s) |
| fuseSuccess | SFX | 9116426727 | Magic Transformation Oscillating Flutter 2, 3.2 s | ProSoundEffects | **new**: fuse success |
| rebirthSwell | SFX | 9116426815 | Magic Transformation Oscillating Flutter 3, 4.2 s | ProSoundEffects | **new**: rebirth |
| rareSpawn | SFX | 9116422765 | Magic Transformation 23, 1.5 s | ProSoundEffects | **new**: Rare+ creature appears near you (3D) |
| gateShatter | SFX | 9114592102 | Glass Breaks 11 (debris shards), 2.2 s, played 1.15x at 0.7 trim | ProSoundEffects | **new**: gate barrier shatters (GateFxBeat shatter) |
| gatePath | SFX | 15675046931 | Roblox_UI_Sweep | Roblox | **new**: gate path sweeps open (GateFxBeat path) |
| gateConfetti | SFX | 15675055424 | Roblox_UI_Cute_Pop at 1.25x | Roblox | **new**: gate confetti (GateFxBeat confetti) |
| petAttack | SFX | 15674975792 | Roblox_UI_Whoosh_03 | Roblox | **new**: your pet's hit lands (3D) |
| coinPickup | SFX | 9126073064 | Synth Sparkle Tone ... Ding 3 (coinTick's asset at 1.2x) | ProSoundEffects | **new**: chest coins landing on you (climbs) |
| blasterFire | SFX | 9119669618 | Suction Pop 6 | ProSoundEffects | blaster shot |
| muzzlePop | SFX | 15675055424 | Roblox_UI_Cute_Pop at 1.6x | Roblox | shot layer |
| paintHit | SFX | 9120589933 | Water Splash Splats Light 5 | ProSoundEffects | paint hit (climbs over a streak) |
| splatPop | SFX | 12222152 | splat.wav | Roblox | crit (Combat), cinematic splat |
| bubbleLaunch, bubblePop | SFX | 9112872239 | Small Bubbles Float Up Pop 5 | ProSoundEffects | tame bubble |
| creatureFlee | SFX | 9119198140 | Slide Whistle 4 | ProSoundEffects | flee cry |
| fleePuff | SFX | 15675012262 | Roblox_UI_Whoosh_04 at 1.5x | Roblox | dodge puff |
| tameCommon | SFX | 15675055424 | Roblox_UI_Cute_Pop | Roblox | Pop cinematic |
| flashStinger | SFX | 15675043410 | Roblox_UI_Tonal_Stinger | Roblox | Flash cinematic, rebirth |
| freezeSuck, riser, impact, orbitWhoosh, skyRumble | SFX | see README | ProSoundEffects / Roblox | big reveals |
| bannerRare | SFX | 9038514384 | Halfway to Rio (sting b) | APMOfficial | server rare banner |
| flockWarning, flockStart, flockSparkle (loop) | SFX | see README | ProSoundEffects | golden flock |
| gateFanfare | SFX | 1844584907 | Glamour Fanfare 7 | APMOfficial | gate unlock |
| stageBanner | SFX | 1848287311 | The Little Things - Hit | APMOfficial | stage banner |
| chestOpen, petLevelUp | SFX | 9116421639, 9116424101 | Magic Transformation 8 / 36 | ProSoundEffects | chest, pet level |
| gliderWhoosh | SFX | 9114156829 | Doppler Whooshes 2 | ProSoundEffects | glider |
| bounceBoing | SFX | (none) | falls back to bubbleLaunch | | bounce pads |
| bedHub | Ambient | 9112832288 | Mountain Birds 1 (light, distant), 31.5 s loop | ProSoundEffects | **new**: hub bed |
| bedMeadow | Ambient | 9112779471 | Field Birds Tweeting 1, 36 s loop | ProSoundEffects | **new**: Puffmeadow bed |
| bedCandy | Ambient | 9112832297 | Mountain Birds 2, 40.2 s loop | ProSoundEffects | **new**: Sugar Shelf bed |
| bedCrystal | Ambient | 9112761455 | Convict Lake 1 (quiet winter air, light birds), 36 s loop | ProSoundEffects | **new**: Glassreach bed |
| bedStorm | Ambient | 9125443744 | Clouds Swirl Swirling Steamy Rumble Churning 1, 36 s | ProSoundEffects | **new**: Thunderhead bed (under the rain) |
| waterfallLoop | Ambient | 9120552418 | Waterfall Small 1 (distant, airy), 27 s | ProSoundEffects | **new**: waterfall emitters (3D) |
| rainLoop, thunder | Ambient | 9112854469, 9120018172 | Rain On Water 1 / Thunder Distant Boom 20 | ProSoundEffects | Thunderhead weather |
| musicHub | Music | 9038622067 | Lakefront Days (Ukulele Version) | APMOfficial | hub (calm) |
| musicMeadow, musicCandy, musicCrystal, musicStorm | Music | 1839993539, 1842373862, 9046743045, 9039705206 | Happy Daze (b), A Little Mischief, Dancing Snowflakes, Flashing Sparks | APMOfficial | island adventure tracks |

All new ids (marked **new**) came from read-only `search_asset` Creator Store searches on 14 Dec 2026, filtered to free; each result showed its creator as `Roblox`, `APMOfficial` or `ProSoundEffects` (the last two are the APM Music and Pro Sound Effects libraries Roblox licensed for all experiences, "Courtesy of ..." in their descriptions). Nobody has listened to them yet.

## Moments and their triggers

| moment | key(s) | trigger |
| --- | --- | --- |
| tame success by rarity | jingleNote x rank (major arpeggio), jingleEpic / jingleLegendary | `CinematicStarted` (now carries `plan` and `phases`); lands on the Flash, Card or Pop phase |
| egg hatch build-up and reveal | hatchDrop, hatchWobble, hatchCrack (climbing), hatchRiser, hatchBurst, hatchReveal<Rarity>, hatchNew | UI/Hatch's own sequence (ui9/hatch) plays these by name; pass 9 audio gives them real assets (before, each fell back to an older key) |
| fuse success | fuseSuccess | Notify `PetFused` |
| coin pickup | coinPickup cascade (3 to 8, climbing) | Notify `ChestFound`, 0.55 s after the chest burst |
| pet attack | petAttack (3D) | `PetShotFx` from your own pets |
| rebirth | rebirthSwell (+ the existing flashStinger) | `rebirths` going up in ClientState |
| rare spawn | rareSpawn (3D; louder from Legendary) | World VFX's `RareSpawnSeen` (first sight, by Uid) within 180 studs; falls back to watching `LiveCreature` if that event is missing |
| gate opening | gateShatter, gatePath, gateConfetti (+ the existing gateFanfare) | World VFX's `GateFxBeat` beats |
| level-up fanfare | levelUpFanfare | Notify's staged player level-up popup |
| achievement complete | achievementDone | `AchievementDone` remote |
| Team Tame | teamTame | Notify `TeamTame` |
| Stage Stamp | stampThud | UI/StampMoment's slam |
| gate "Hold to open" | gateHold (stops on release) | ProximityPromptService hold began / ended, prompts with a hold |
| redeemed code | reward | BoostRows (existing call) |
| playtime gift | giftOpen | `GiftsState` with a granted gift |
| daily spin | spinTick per slice, spinWin on landing | GiftsPanel (two key swaps) |
| server event start | eventStart | `ServerEvent` with a new event id (not the join message) |
| tab | uiTab | Panels tab select |
| toggle | uiToggle | Settings switch tiles |
| ambient beds | bed* | AmbientZone island (Home = hub), 2.5 s crossfade |
| waterfalls | waterfallLoop (3D) | `KitPiece` with KitId containing Waterfall or ToffeeFall (frozen falls silent); 3 nearest within 110 studs |
| music | music* | unchanged: UI.Music, crossfade on island change, ducking under cinematics and keyed moments |

Coverage of the brief's list: 28 of 29 moments have a sound. Footsteps are left to Roblox's default character sounds (optional in the brief). Coin pickup covers chest coins; other coin rewards already play coinBurst or coinTick.

## Contract changes (pass 9)
- `Config/Sounds.luau` (new file, in Config/init and Schema.validateSounds).
- `PlayerData` (additive, VERSION stays 4): `settings.volMusic`, `volSfx`, `volUi`, `volAmbient` (default 1, filled by fillMissing, cleaned to quarters in normalise), `VOLUME_KEYS`, `cleanVolume`.
- `Remotes.SetVolume` (C2S, key: string, value: number); `Server/Data` Engine.setVolume and its handler.
- `Events.Names.PlaySound` (client bus) and `CinematicStarted` payload gains `plan` and `phases`.
- `Analytics.Custom.VolumeChanged` (client-reported).

## Untested (needs Studio)
Everything audible: levels, trims and whether each new asset sounds right; the jingle's timing against the card; the egg build-up against the hatch; waterfall placement and roll-off; bed loops' seams; the volume rows on device. `UI.Sounds` now builds from Config at require time.
