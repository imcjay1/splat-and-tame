--!strict
-- Pass 4 follower-pet dressing data, mirrored from assets/creatures/pass4_variants.json and PASS4_VARIANTS.md (the
-- client cannot read JSON at runtime). tests/ui_pets4_variants.spec.luau reads the JSON and fails if a number here
-- drifts from it. Pure: no requires, no Roblox globals (colours are 0xRRGGBB numbers; PetDress turns them into
-- Color3).
--
-- Attributes on a follower Model: PetController stamps Shared/Logic/PetMath.lookAttributes (PetUid, PetVariant,
-- FuseTier, FuseScale, Star, PetPower), so the client, the server and Client/Fx agree. PetDress reads
--   PetVariant  "None" | "Shiny" | "Gold" | "Aurora" | "Stormglass"  (lookOf: Shiny, or the Gold look)
--   FuseTier    1 | 2 | 3   (tier 2 from 2 stars, tier 3 from 4 stars; fuseTier below is the same rule)
--   FuseScale   the tier's model scale (falls back to tiers[n].scale)
--
-- Atlas swap: atlasIds[<CreatureId>] = { Shiny = "rbxassetid://...", Gold = "rbxassetid://..." } once the upload
-- agent has uploaded <Id>_Shiny.png and <Id>_Gold.png. Until an id is there, the documented no-upload fallback runs:
-- Shiny = the Base texture plus a tinted Highlight (equipped pets only: Roblox draws at most 31 Highlights), Gold =
-- TextureID cleared, Colour E6AE2E, Material Metal.

local VariantSpec = {}

VariantSpec.version = 1 -- pass4_variants.json "version"

VariantSpec.shiny = {
	shinyTint = { Meadow = 0x9AF0FF, Candy = 0xB8A6FF, Crystal = 0xFFB8E8, Storm = 0x7FF4FF, Hub = 0x9AF0FF },
	highlight = { fillTransparency = 0.72, outline = 0xFFFFFF, outlineTransparency = 0.55 }, -- DepthMode Occluded
	neonHueShift = 0.42, -- Neon add-on parts rotate hue by this much of a turn
	light = { colour = 0xFFFFFF, brightness = 0.6, range = 7, pulseTo = 1.2, pulseEvery = 3.5, pulseSeconds = 0.5 },
	sparkle = {
		texture = "rbxasset://textures/particles/sparkles_main.dds",
		colours = { 0xFFFFFF, 0xBFF6FF },
		lightEmission = 1,
		size = { { 0, 0 }, { 0.15, 0.35 }, { 1, 0 } },
		lifetime = { 0.6, 1.0 },
		rate = 6, phoneRate = 4, lowEffectsRate = 2,
		speed = { 0.4, 0.8 },
		spread = { 180, 180 },
	},
}

VariantSpec.gold = {
	metal = 0xE6AE2E, -- fallback body colour, Material Metal
	neon = 0xFFD86A, -- Neon add-ons
	reflectance = 0.15, -- MeshParts wearing the gold atlas
	light = { colour = 0xFFD86A, brightness = 0.8, range = 8 },
	shine = {
		texture = "rbxasset://textures/particles/sparkles_main.dds",
		colours = { 0xFFF4C4, 0xFFD86A },
		lightEmission = 0.8,
		size = { { 0, 0 }, { 0.2, 0.45 }, { 1, 0 } },
		lifetime = { 0.4, 0.7 },
		rate = 3, phoneRate = 2, lowEffectsRate = 1,
		speed = { 0, 0.2 },
	},
	sweep = { every = 4, seconds = 0.35, width = 0.15, colour = 0xFFFFFF, transparency = 0.35 },
}

-- Uploaded atlas ids per species, mirrored from assets/creatures/pass4_assets.json ("live", "original", "pass4"; the
-- test pins the copy). A species missing here, or an id that is not rbxassetid://<digits>, gets the fallback.
VariantSpec.atlasIds = {
	Swatchtail = { Shiny = "rbxassetid://89911896671279", Gold = "rbxassetid://129588074398610" },
	Sledgehog = { Shiny = "rbxassetid://103898433407186", Gold = "rbxassetid://90579341328631" },
	Rollodillo = { Shiny = "rbxassetid://117383189879676", Gold = "rbxassetid://70840318771219" },
	Dribbles = { Shiny = "rbxassetid://99986400537449", Gold = "rbxassetid://73149793371268" },
	Blendle = { Shiny = "rbxassetid://107448477495049", Gold = "rbxassetid://98002343774606" },
	Astrotter = { Shiny = "rbxassetid://92047360967441", Gold = "rbxassetid://98888009442855" },
	Cherrynip = { Shiny = "rbxassetid://93973689202816", Gold = "rbxassetid://123982752656490" },
	Zenithorn = { Shiny = "rbxassetid://100931364633128", Gold = "rbxassetid://106561840423413" },
	Windmillow = { Shiny = "rbxassetid://78265790809522", Gold = "rbxassetid://109600559199065" },
	Sunsethop = { Shiny = "rbxassetid://84382940666607", Gold = "rbxassetid://133814187443235" },
	Skyroot = { Shiny = "rbxassetid://102640830491556", Gold = "rbxassetid://87692698755220" },
	Rosebumble = { Shiny = "rbxassetid://111836483772025", Gold = "rbxassetid://78436535812567" },
	Rootusk = { Shiny = "rbxassetid://95918164731136", Gold = "rbxassetid://135510240241701" },
	Nightblot = { Shiny = "rbxassetid://127753388308949", Gold = "rbxassetid://89972520998749" },
	Macarousel = { Shiny = "rbxassetid://134831082539579", Gold = "rbxassetid://131848262566184" },
	Lilyhop = { Shiny = "rbxassetid://82981519322019", Gold = "rbxassetid://132725194991165" },
	Ladyblot = { Shiny = "rbxassetid://99102512135498", Gold = "rbxassetid://92453399885186" },
	Kitewing = { Shiny = "rbxassetid://109113864552921", Gold = "rbxassetid://130196020407800" },
	Honeybumble = { Shiny = "rbxassetid://107815856401185", Gold = "rbxassetid://111334819476904" },
	Glasswyrm = { Shiny = "rbxassetid://132228726142650", Gold = "rbxassetid://110774399616986" },
	Duskmill = { Shiny = "rbxassetid://139765242058456", Gold = "rbxassetid://104758618694934" },
	Daisycalf = { Shiny = "rbxassetid://95102580032656", Gold = "rbxassetid://115077183511632" },
	Crownbloom = { Shiny = "rbxassetid://136481979227944", Gold = "rbxassetid://134030085962325" },
	Cocoacalf = { Shiny = "rbxassetid://125467993475442", Gold = "rbxassetid://107508244584933" },
	Cloudmane = { Shiny = "rbxassetid://95930576046919", Gold = "rbxassetid://134973648275233" },
	Acornip = { Shiny = "rbxassetid://99062398322539", Gold = "rbxassetid://72608661510179" },
	Cosmolotl = { Shiny = "rbxassetid://109268198275799", Gold = "rbxassetid://89884768278973" },
	DawnPhoenix = { Shiny = "rbxassetid://132780955076472", Gold = "rbxassetid://76683420919142" },
	EclipseDrake = { Shiny = "rbxassetid://89239748248797", Gold = "rbxassetid://99304718593554" },
	Huedra = { Shiny = "rbxassetid://101394203663605", Gold = "rbxassetid://133920354909593" },
	Moonmoth = { Shiny = "rbxassetid://94108586006419", Gold = "rbxassetid://83585813719963" },
	Palettail = { Shiny = "rbxassetid://136463065098972", Gold = "rbxassetid://102040941438945" },
	AuroraRay = { Shiny = "rbxassetid://101411369790864", Gold = "rbxassetid://83064209034278" },
	Bloomnewt = { Shiny = "rbxassetid://113075113761434", Gold = "rbxassetid://72231522598001" },
	Bloomtrunk = { Shiny = "rbxassetid://83603175172894", Gold = "rbxassetid://102456396215647" },
	Boltclub = { Shiny = "rbxassetid://132171583727060", Gold = "rbxassetid://79503130464984" },
	Boltcub = { Shiny = "rbxassetid://103551655366370", Gold = "rbxassetid://126760868353057" },
	Boltking = { Shiny = "rbxassetid://71540956813627", Gold = "rbxassetid://122124697871283" },
	Bonkle = { Shiny = "rbxassetid://76507642287534", Gold = "rbxassetid://117811811738805" },
	Burrowpup = { Shiny = "rbxassetid://90048320477872", Gold = "rbxassetid://108195274343864" },
	BurrowpupT2 = { Shiny = "rbxassetid://132411444429979", Gold = "rbxassetid://71578184566673" },
	BurrowpupT3 = { Shiny = "rbxassetid://120517050313639", Gold = "rbxassetid://113331715872436" },
	Clovertoe = { Shiny = "rbxassetid://123502958688619", Gold = "rbxassetid://72397010873079" },
	Cupcrab = { Shiny = "rbxassetid://95477663017832", Gold = "rbxassetid://133181318836518" },
	Dandywing = { Shiny = "rbxassetid://91137995706497", Gold = "rbxassetid://134826780569134" },
	Duskfin = { Shiny = "rbxassetid://75430039628992", Gold = "rbxassetid://91308910315733" },
	Emberbrush = { Shiny = "rbxassetid://138872213335108", Gold = "rbxassetid://74965093107558" },
	Facetfox = { Shiny = "rbxassetid://132428655396448", Gold = "rbxassetid://132535526245805" },
	Facetkit = { Shiny = "rbxassetid://90259898699418", Gold = "rbxassetid://91720181019016" },
	Floeneck = { Shiny = "rbxassetid://96962369744858", Gold = "rbxassetid://115097218714735" },
	Fortunepaw = { Shiny = "rbxassetid://138213554261742", Gold = "rbxassetid://138457481661197" },
	Frillbud = { Shiny = "rbxassetid://109058051782434", Gold = "rbxassetid://124949946239214" },
	Frostfang = { Shiny = "rbxassetid://138621306870727", Gold = "rbxassetid://106635572435750" },
	Frostflit = { Shiny = "rbxassetid://138098098383998", Gold = "rbxassetid://78703401181188" },
	Frostnip = { Shiny = "rbxassetid://101199364169706", Gold = "rbxassetid://103090346326287" },
	Gemcloak = { Shiny = "rbxassetid://79954336099352", Gold = "rbxassetid://99378134625605" },
	Gemwing = { Shiny = "rbxassetid://127543975539827", Gold = "rbxassetid://106954519372572" },
	Geodeback = { Shiny = "rbxassetid://91874024509125", Gold = "rbxassetid://82949338094073" },
	Glaciblade = { Shiny = "rbxassetid://80281563385121", Gold = "rbxassetid://84130135096058" },
	Glacier = { Shiny = "rbxassetid://100937096233860", Gold = "rbxassetid://140635069693164" },
	Glimmerhorn = { Shiny = "rbxassetid://72178244064598", Gold = "rbxassetid://120037177236445" },
	Glintclaw = { Shiny = "rbxassetid://78342468253144", Gold = "rbxassetid://76906459272271" },
	Glintpip = { Shiny = "rbxassetid://122189213151206", Gold = "rbxassetid://120789728973671" },
	Gumdragon = { Shiny = "rbxassetid://94858598562959", Gold = "rbxassetid://71328016668227" },
	Gumdrop = { Shiny = "rbxassetid://126201861682301", Gold = "rbxassetid://111884253544380" },
	Gumguppy = { Shiny = "rbxassetid://122329811036073", Gold = "rbxassetid://97074463909240" },
	Gummiboo = { Shiny = "rbxassetid://87274312470635", Gold = "rbxassetid://104863705147399" },
	Gummigrizz = { Shiny = "rbxassetid://81466932696626", Gold = "rbxassetid://139101838291893" },
	Gustfin = { Shiny = "rbxassetid://87135985366048", Gold = "rbxassetid://72016073683824" },
	HaloRam = { Shiny = "rbxassetid://99771822958481", Gold = "rbxassetid://84386359393381" },
	Hedgeback = { Shiny = "rbxassetid://81750205423941", Gold = "rbxassetid://75758671335714" },
	Hopsprout = { Shiny = "rbxassetid://97597064730775", Gold = "rbxassetid://123007530693271" },
	Islandback = { Shiny = "rbxassetid://129488174262964", Gold = "rbxassetid://108180756399920" },
	Jamclaw = { Shiny = "rbxassetid://106716976020279", Gold = "rbxassetid://74467469537931" },
	Jellybob = { Shiny = "rbxassetid://117952689612206", Gold = "rbxassetid://115982245496672" },
	Lanternfin = { Shiny = "rbxassetid://79457352807934", Gold = "rbxassetid://87773313166134" },
	Lanterngator = { Shiny = "rbxassetid://111812774630490", Gold = "rbxassetid://86905918351836" },
	Lumicoil = { Shiny = "rbxassetid://136623102590865", Gold = "rbxassetid://74444651459478" },
	Mallowseal = { Shiny = "rbxassetid://122744235097319", Gold = "rbxassetid://70919362197347" },
	Mochipig = { Shiny = "rbxassetid://80435998595713", Gold = "rbxassetid://104955178379712" },
	Mossloth = { Shiny = "rbxassetid://126469818312752", Gold = "rbxassetid://129508162723499" },
	Mudlet = { Shiny = "rbxassetid://108740548246166", Gold = "rbxassetid://108851054962915" },
	Mushbelly = { Shiny = "rbxassetid://77646606684393", Gold = "rbxassetid://100249313681818" },
	Nimbusneck = { Shiny = "rbxassetid://119381701365365", Gold = "rbxassetid://130596401902716" },
	Pebblit = { Shiny = "rbxassetid://90526322587670", Gold = "rbxassetid://107982590812932" },
	Puddlepaw = { Shiny = "rbxassetid://108509475053625", Gold = "rbxassetid://97819237224131" },
	PuffBun = { Shiny = "rbxassetid://130098467393570", Gold = "rbxassetid://130097052474259" },
	Puffling = { Shiny = "rbxassetid://89400822535723", Gold = "rbxassetid://91169694499311" },
	Puffram = { Shiny = "rbxassetid://91670384306200", Gold = "rbxassetid://103832583362513" },
	RibbonKite = { Shiny = "rbxassetid://80683514274180", Gold = "rbxassetid://118762464313617" },
	Rimewolf = { Shiny = "rbxassetid://118354139448053", Gold = "rbxassetid://103702527254578" },
	Rumblecrab = { Shiny = "rbxassetid://103080004440703", Gold = "rbxassetid://126725507515660" },
	Shardhorn = { Shiny = "rbxassetid://75481413822172", Gold = "rbxassetid://70433825019841" },
	Shellcake = { Shiny = "rbxassetid://80483262466227", Gold = "rbxassetid://96731952439501" },
	Sherbet = { Shiny = "rbxassetid://107665830493393", Gold = "rbxassetid://139154612174251" },
	Sparkfrill = { Shiny = "rbxassetid://85144996131834", Gold = "rbxassetid://132216921292918" },
	Spiralshell = { Shiny = "rbxassetid://129361303044153", Gold = "rbxassetid://90872837461745" },
	Sprinkletops = { Shiny = "rbxassetid://132227876163600", Gold = "rbxassetid://82003164313458" },
	Squallwing = { Shiny = "rbxassetid://122905587843231", Gold = "rbxassetid://116695176091422" },
	Stormmane = { Shiny = "rbxassetid://97324757612974", Gold = "rbxassetid://107321013638831" },
	Stormsail = { Shiny = "rbxassetid://78959746104039", Gold = "rbxassetid://136873884400562" },
	Sugarflick = { Shiny = "rbxassetid://126762897441935", Gold = "rbxassetid://128403250164464" },
	Sugarneck = { Shiny = "rbxassetid://117642630498555", Gold = "rbxassetid://133495159254194" },
	Sugarsphinx = { Shiny = "rbxassetid://76889711272721", Gold = "rbxassetid://103120791134198" },
	Swirlpus = { Shiny = "rbxassetid://89488439211943", Gold = "rbxassetid://121004325314362" },
	Taffycat = { Shiny = "rbxassetid://106096941125814", Gold = "rbxassetid://132230180799847" },
	Taffyhorse = { Shiny = "rbxassetid://118223682176130", Gold = "rbxassetid://100148043042037" },
	TempestWhale = { Shiny = "rbxassetid://135621926164427", Gold = "rbxassetid://128737861800694" },
	Tempestacle = { Shiny = "rbxassetid://117913491219663", Gold = "rbxassetid://137817880064229" },
	Thistledome = { Shiny = "rbxassetid://82232392824240", Gold = "rbxassetid://82889253146342" },
	Thunderback = { Shiny = "rbxassetid://73359075094321", Gold = "rbxassetid://129431765451258" },
	Thunderbeak = { Shiny = "rbxassetid://99612704295085", Gold = "rbxassetid://133343412463116" },
	Thunderhammer = { Shiny = "rbxassetid://81091255656351", Gold = "rbxassetid://111864467267220" },
	Thunderjaw = { Shiny = "rbxassetid://78851648019212", Gold = "rbxassetid://131079866150522" },
	Thunderpaw = { Shiny = "rbxassetid://105832707415755", Gold = "rbxassetid://85656970121135" },
	Tundrabell = { Shiny = "rbxassetid://96726718726337", Gold = "rbxassetid://137940725660683" },
	Voltjaw = { Shiny = "rbxassetid://120366976541366", Gold = "rbxassetid://76561410120654" },
	Voltstripe = { Shiny = "rbxassetid://124073907843153", Gold = "rbxassetid://116974726766986" },
	Zapwing = { Shiny = "rbxassetid://132199945731929", Gold = "rbxassetid://127091135302343" },
} :: { [string]: { Shiny: string?, Gold: string? } }

-- Fuse tiers (PASS4_VARIANTS.md "Fuse and evolution tiers"): runtime add-ons on the live model, no new mesh.
VariantSpec.tiers = {
	[1] = { scale = 1, crown = false, shards = false, wings = false, halo = false, aura = false },
	[2] = { scale = 1.15, crown = true, shards = true, wings = false, halo = false, aura = false },
	[3] = { scale = 1.3, crown = true, shards = true, wings = true, halo = true, aura = true },
}

-- The six live pets with their own tier set (colours from the table in PASS4_VARIANTS.md). Everyone else uses the
-- generic recipe with the island's accent.
VariantSpec.tierLooks = {
	PuffBun = { crown = 0xFFD86A, accent = 0xFFFFFF, wings = 0xF4F8FF, aura = "Meadow" },
	Emberbrush = { crown = 0xFF7A2E, accent = 0xFFB23D, wings = 0xFF8A3D, aura = "Meadow" },
	Glintpip = { crown = 0xBFF0FF, accent = 0x8FE3FF, wings = 0xDDF6FF, aura = "Crystal" },
	Sugarflick = { crown = 0xFFF08A, accent = 0xFF8AD1, wings = 0xFFC2E8, aura = "Candy" },
	Thunderpaw = { crown = 0xFFE14A, accent = 0x7FD3FF, wings = 0xE8EEF8, aura = "Storm" },
	Glimmerhorn = { crown = 0xFFB8D8, accent = 0xFFD86A, wings = 0xFFF4DC, aura = "Meadow" },
}

VariantSpec.islandAccent = { Meadow = 0x9BE36B, Candy = 0xFF8AD1, Crystal = 0x8FE3FF, Storm = 0xFFE14A, Hub = 0xFFD86A }
VariantSpec.genericCrown = 0xFFD86A
VariantSpec.haloColour = 0xFFF4C4

function VariantSpec.variantOf(finish: string?): string
	if finish == "WetPaint" then
		return "Shiny"
	elseif finish == "Prism" or finish == "Aurora" or finish == "Stormglass" then
		return "Gold"
	end
	return "None"
end

-- Dressing look for a PetVariant attribute value (PetMath.lookAttributes writes the variant's display name):
-- Shiny, or Gold for Gold and the rarer roll-only variants, which have no look of their own yet.
function VariantSpec.lookOf(variant: any): string
	if variant == "Shiny" then
		return "Shiny"
	elseif variant == "Gold" or variant == "Aurora" or variant == "Stormglass" then
		return "Gold"
	end
	return "None"
end

-- look12: the body a pet wears from its variant look (Shiny / Gold / None) and its luck tier. Gold turns the animal
-- itself gold, Rainbow wears the bright Shiny skin under a moving rainbow, Cosmic its own skin tinted by starlight.
function VariantSpec.bodyLook(look: string, luckTier: any): string
	if luckTier == "Gold" then
		return "Gold"
	elseif luckTier == "Rainbow" then
		return "Shiny"
	elseif luckTier == "Cosmic" then
		return "Cosmic"
	end
	return look
end

-- Luck tier dressing (Pets/TierFx): each step is brighter and busier than the last. fillT stays high enough that the
-- face reads through the glow (at 0.3 a Cosmic was a flat purple shape).
VariantSpec.luck = {
	Gold = { fill = 0xFFC21A, fillT = 0.88, outline = 0xFFF0A0, outlineT = 0, sparks = 7, light = 0.5, range = 7, halo = 0.8, ring = 0xFFD24A },
	Rainbow = { fill = 0xFF5FD2, fillT = 0.6, outline = 0xFFFFFF, outlineT = 0, sparks = 14, light = 0.7, range = 8, halo = 0.75, ring = 0xFF8AE0, cycle = 3 },
	Cosmic = { fill = 0x6E28FF, fillT = 0.66, outline = 0xD7C3FF, outlineT = 0, sparks = 22, light = 0.9, range = 9, halo = 0.6, ring = 0x9A7BFF, pulse = 1.6, skin = 0xBEA5FF },
} :: { [string]: any }

function VariantSpec.fuseTier(star: number?): number
	local s = if type(star) == "number" and star == star then math.floor(star) else 0
	if s >= 4 then
		return 3
	elseif s >= 2 then
		return 2
	end
	return 1
end

-- "Shiny" or "Gold" atlas id for a species, or nil when it has not been uploaded (use the fallback).
function VariantSpec.atlas(creatureId: string, variant: string): string?
	local row = VariantSpec.atlasIds[creatureId]
	if not row then
		return nil
	end
	local id = (row :: any)[variant]
	return if type(id) == "string" and string.match(id, "^rbxassetid://%d+$") then id else nil
end

-- Emitter rate for this device and setting.
function VariantSpec.rate(spec: { rate: number, phoneRate: number, lowEffectsRate: number }, phone: boolean, low: boolean): number
	if low then
		return spec.lowEffectsRate
	end
	return if phone then spec.phoneRate else spec.rate
end

-- Hue shift for Neon add-ons on a Shiny pet: h, s, v in 0..1, returns the rotated hue.
function VariantSpec.shiftHue(h: number, shift: number): number
	return (h + shift) % 1
end

function VariantSpec.hex(n: number): (number, number, number)
	return bit32.extract(n, 16, 8), bit32.extract(n, 8, 8), bit32.extract(n, 0, 8)
end

return VariantSpec
