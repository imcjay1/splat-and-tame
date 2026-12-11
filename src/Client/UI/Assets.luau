--!strict
-- Every UI image id in one table. Pure data (plain numbers, no Roblox types) so Lune can test it.
-- An id of "" means the art lead's PNG has not been uploaded yet: UiKit then draws a shape fallback, so builders ship
-- before the art lands. The orchestrator fills the ids after upload; nothing else in the UI hard-codes an asset id.
--
-- Entry: { id: string, rect: { x, y }?, size: { w, h }?, slice: { l, t, r, b }?, tile: { w, h }? }
--   atlas glyphs carry rect + size (ImageRectOffset / ImageRectSize); 9-slice images carry slice; tiled images carry tile.

local Assets = {}

export type Entry = {
	id: string,
	rect: { number }?, -- ImageRectOffset x, y
	size: { number }?, -- ImageRectSize w, h
	slice: { number }?, -- SliceCenter left, top, right, bottom (the 9-slice rect is x0, y0, x1, y1 in image px)
	tile: { number }?,
	colour: boolean?, -- full-colour art: never tinted (a tint multiplies it)
	atlas: string?, -- which atlas image this entry is cut from
}

-- 1024 x 1024 icon atlas, 8 x 8 cells of 128 px, row-major from the top-left (spec 7.3 #1).
Assets.ATLAS_ID = "rbxassetid://130906270283384" -- ui_icons_atlas.png
Assets.ATLAS_CELL = 128
Assets.ATLAS_COLS = 8

local GLYPHS: { string } = {
	-- row 1
	"index", "daily", "shop", "settings", "rebirth", "pen", "flock", "paint",
	-- row 2
	"blaster", "lock", "check", "close", "star", "sparkle", "arrow_up", "arrow_right",
	-- row 3
	"arrow_down", "clock", "luck", "pod", "island", "crown", "lightning", "robux",
	-- row 4
	"info", "warning", "minus", "plus", "coin_outline", "trophy", "heart", "note",
}
Assets.glyphNames = GLYPHS

Assets.images = {} :: { [string]: Entry }

for i, name in GLYPHS do
	local col = (i - 1) % Assets.ATLAS_COLS
	local row = (i - 1) // Assets.ATLAS_COLS
	Assets.images[name] = {
		id = "",
		atlas = "ui_icons_atlas",
		rect = { col * Assets.ATLAS_CELL, row * Assets.ATLAS_CELL },
		size = { Assets.ATLAS_CELL, Assets.ATLAS_CELL },
	}
end

local function single(key: string, extra: { [string]: any }?)
	local e: any = { id = "" }
	if extra then
		for k, v in extra do
			e[k] = v
		end
	end
	Assets.images[key] = e :: Entry
end

single("coin", { colour = true })
single("coin_stack", { colour = true })
single("shadow_soft_9s", { slice = { 48, 48, 80, 80 } })
single("glow_soft")
single("glow_ring")
single("rays_12")
single("vignette")
single("rarity_frame_9s", { slice = { 32, 32, 96, 96 } })
single("rarity_frame_mythic", { slice = { 32, 32, 96, 96 } })
single("rarity_frame_secret", { slice = { 32, 32, 96, 96 } })
single("cell_bg_radial")
single("stripes_tile", { tile = { 24, 24 } })
single("lightning_bolt_ui")
single("badge_ribbon")
single("banner_ribbon_9s", { slice = { 120, 0, 392, 128 } })
single("chest_daily", { colour = true })
single("chest_daily_open", { colour = true })
single("sparkle_4pt")
single("panel_header_pattern", { tile = { 128, 32 } })

-- Uploaded image ids (Open Cloud, 11 Dec 2026; full list in assets/ui/uploaded_ids.json).
local UPLOADED: { [string]: number } = {
	coin = 97640140219326,
	coin_stack = 79107454838310,
	shadow_soft_9s = 116000076786111,
	glow_soft = 104232649234650,
	glow_ring = 85032093590008,
	rays_12 = 137687074360038,
	vignette = 129723524635250,
	rarity_frame_9s = 93340205625320,
	rarity_frame_mythic = 99642126317051,
	rarity_frame_secret = 87451931373697,
	cell_bg_radial = 75301887957646,
	stripes_tile = 88173430784146,
	lightning_bolt_ui = 118149815415312,
	badge_ribbon = 93245456193693,
	banner_ribbon_9s = 81822566794381,
	chest_daily = 107405815400476,
	chest_daily_open = 137140127088186,
	sparkle_4pt = 83192469847470,
	panel_header_pattern = 133968638263113,
}
for key, n in UPLOADED do
	Assets.images[key].id = "rbxassetid://" .. n
end

-- Alternative names other builders use for the same art (camelCase and shorter forms). Same entry, one id to fill.
local ALIASES: { [string]: string } = {
	clover = "luck", chest = "chest_daily", chestOpen = "chest_daily_open", arrowRight = "arrow_right", arrowUp = "arrow_up",
	arrowDown = "arrow_down", coinOutline = "coin_outline", coinStack = "coin_stack", glowSoft = "glow_soft", glowRing = "glow_ring",
	rays = "rays_12", sparkle4pt = "sparkle_4pt",
}
for alias, key in ALIASES do
	Assets.images[alias] = Assets.images[key]
end

-- Atlases cut into frames: confetti 4 x 4 of 64 px, splat 2 x 2 of 256 px.
Assets.confetti = { id = "rbxassetid://110384547399416", cell = 64, cols = 4, count = 16 }
Assets.splat = { id = "rbxassetid://75189790140138", cell = 256, cols = 2, count = 4 }

-- Shop product art, keyed by Config.Products id (fallback: the matching atlas icon at 64 px).
Assets.shop = {
	DoubleCoins = { id = "rbxassetid://95600898352628", colour = true },
	AutoTag = { id = "rbxassetid://77481007469328", colour = true },
	BiggerPen = { id = "rbxassetid://100651713505347", colour = true },
	VIP = { id = "rbxassetid://122206438725762", colour = true },
	LuckyLure = { id = "rbxassetid://83633477763062", colour = true },
	LuckBoost30 = { id = "rbxassetid://87158487741733", colour = true },
} :: { [string]: Entry }
for id, e in Assets.shop do
	Assets.images["shop_" .. id] = e -- Ui.icon("shop_VIP", ...) works like any other key
end
Assets.shopFallbackIcon = {
	DoubleCoins = "coin_outline",
	AutoTag = "blaster",
	BiggerPen = "pen",
	VIP = "crown",
	LuckyLure = "luck",
	LuckBoost30 = "clock",
	PetSlots = "heart",
} :: { [string]: string }

-- The Assets key to draw for a shop product: its own art once uploaded, else the matching glyph.
function Assets.shopKey(productId: string): string
	local key = "shop_" .. productId
	if Assets.has(key) then
		return key
	end
	return Assets.shopFallbackIcon[productId] or "star"
end

-- Atlas glyphs have no id of their own: they take the atlas id.
function Assets.get(key: string): Entry?
	local e = Assets.images[key]
	if not e then
		return nil
	end
	if e.atlas and e.id == "" then
		return { id = Assets.ATLAS_ID, rect = e.rect, size = e.size, slice = e.slice, tile = e.tile, atlas = e.atlas, colour = e.colour }
	end
	return e
end

-- True when the image is really uploaded (not "" and not the Roblox null id).
function Assets.isReal(id: string?): boolean
	return id ~= nil and id ~= "" and id ~= "rbxassetid://0"
end

function Assets.has(key: string): boolean
	local e = Assets.get(key)
	return e ~= nil and Assets.isReal(e.id)
end

-- Cell rectangle of frame `index` (1-based) in an atlas table (confetti, splat): { x, y, w, h }.
function Assets.cell(atlas: { cell: number, cols: number }, index: number): { number }
	local i = index - 1
	return { (i % atlas.cols) * atlas.cell, (i // atlas.cols) * atlas.cell, atlas.cell, atlas.cell }
end

-- Fallback colours for a key drawn as a shape (the shape fallback is a filled circle).
Assets.fallbackTint = {
	coin = 0xFFC93C,
	coin_stack = 0xFFC93C,
	coin_outline = 0xFFC93C,
	luck = 0x5BD46B,
	pod = 0x2FC4B2,
	check = 0x5BD46B,
	close = 0xFF5C6C,
	warning = 0xFFB31A,
	crown = 0xFFC93C,
	flock = 0xFFB31A,
	paint = 0x6B5BFF,
} :: { [string]: number }

return Assets
