--!strict
-- Sizes for the level-up celebration card (polish pass 8, A11 staging and A7 reward tiles). Pure: Theme7 is passed in
-- as `T`, so Lune tests it. All design px; y values are from the top of the moment (the badge's top edge).
--
--   [ badge ]            the level badge breaks out of the card's top by a quarter of its height
--  +--slab---+           the violet slab holds the rest of the badge
--  | LEVEL UP |          hero
--  | [tile][tile] |      reward tiles, captions under them
--  |  [ Nice! ]  |       one primary button, medium width
--  +----------+

local LevelUpModel = {}

export type Layout = {
	w: number, h: number, -- the whole moment, badge breakout included
	out: number, -- how far the badge stands above the card
	pad: number, badge: number, numberSize: number, slab: number, rays: number,
	heroY: number, heroH: number,
	tile: number, tileIcon: number, tileW: number, tileGap: number, tilesX: number, tilesY: number, captionH: number,
	btnW: number, btnH: number, btnY: number,
}

local function pick(v: any, form: string): number
	return v[if form == "tablet" then 2 elseif form == "desktop" then 3 else 1]
end

LevelUpModel.badge = { 96, 128, 128 } -- phone keeps the moment inside 390 px of height
LevelUpModel.rewardTile = { 64, 72, 80 } -- A7
LevelUpModel.rewardIcon = { 44, 52, 60 }
LevelUpModel.button = { w = { 180, 200, 220 }, h = { 48, 52, 56 } } -- A4 medium: never full width

function LevelUpModel.layout(T: any, viewW: number, viewH: number, form: string, rewards: number): Layout
	local cov = T.popupCoverage[form] or T.popupCoverage.phone
	local pad = pick({ 12, 16, 20 }, form)
	local badge = pick(LevelUpModel.badge, form)
	local tile = pick(LevelUpModel.rewardTile, form)
	local n = math.max(0, rewards)
	local tileGap = pick({ 8, 12, 12 }, form)
	local tileW = tile + pick({ 28, 36, 40 }, form) -- a cell is wider than its tile so a short caption fits under it
	local w = math.floor(math.clamp(viewW * cov.w, 300, 460))
	-- wide enough for every reward tile in one row
	w = math.max(w, n * tileW + math.max(0, n - 1) * tileGap + 2 * pad)
	w = math.min(w, math.floor(viewW - 16))
	local out = math.floor(badge / 4)
	local slab = badge - out + pick({ 8, 12, 12 }, form)
	local heroH = T.type("hero", form) + 4
	local heroY = out + slab + 4 + pick({ 4, 8, 8 }, form)
	local captionH = if n > 0 then pick({ 20, 36, 38 }, form) else 0
	local tilesY = heroY + heroH + pick({ 4, 8, 10 }, form)
	local tilesH = if n > 0 then tile + captionH else 0
	local btnH = pick(LevelUpModel.button.h, form)
	local btnY = tilesY + tilesH + pick({ 6, 12, 12 }, form)
	local h = btnY + btnH + pad + T.component.panel.edge
	local rowW = n * tileW + math.max(0, n - 1) * tileGap
	return {
		w = w, h = h, out = out, pad = pad, badge = badge, numberSize = T.type("mega", form), slab = slab,
		rays = math.floor(math.max(w, h) * 1.9),
		heroY = heroY, heroH = heroH,
		tile = tile, tileIcon = pick(LevelUpModel.rewardIcon, form), tileW = tileW, tileGap = tileGap,
		tilesX = math.floor((w - rowW) / 2), tilesY = tilesY, captionH = captionH,
		btnW = math.min(pick(LevelUpModel.button.w, form), w - 2 * pad), btnH = btnH, btnY = btnY,
	}
end

return LevelUpModel
