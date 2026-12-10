--!strict
-- Turns a server Announcement into banner text. Pure: lookups and the copy table are passed in.

local AnnounceModel = {}

export type Ctx = {
	selfUserId: number,
	copy: any, -- Copy
	format: any, -- Format
	creatureName: (string) -> string?,
	rarityName: (string) -> string?,
	rarityColour: (string) -> number?,
	finishName: (string) -> string?,
	nameFor: (number) -> string?, -- SkyTakeover carries only a userId
}

export type Banner = {
	text: string,
	colour: number,
	seconds: number,
	priority: number, -- higher replaces lower
	sky: { palette: { number }, duration: number }?,
	creatureId: string?, -- the banner draws this creature's icon on the left
	style: string, -- "rarity" | "secret" | "info" | "flock": which treatment Banners uses
	rarity: string?, -- RarityId for the rarity and secret styles
}

function AnnounceModel.build(kind: string, data: any, ctx: Ctx): Banner?
	if type(data) ~= "table" then
		return nil
	end
	local copy, format = ctx.copy, ctx.format
	if kind == "RareTame" then
		if data.userId == ctx.selfUserId then
			return nil -- the tamer already saw their own cinematic
		end
		local finish = if data.finish and data.finish ~= "None" then ctx.finishName(data.finish) else nil
		local text = copy.render(copy.announce.RareTame, {
			name = data.displayName or "Someone",
			creature = ctx.creatureName(data.creatureId) or "creature",
			rarity = ctx.rarityName(data.rarity) or "rare",
			finishPrefix = if finish and finish ~= "" then finish .. " " else "",
			odds = format.odds(data.oddsOneIn or 1),
		})
		return { text = text, colour = ctx.rarityColour(data.rarity) or 0xFFB31A, seconds = 5, priority = 2, creatureId = data.creatureId, style = if data.rarity == "Secret" then "secret" else "rarity", rarity = data.rarity }
	elseif kind == "SkyTakeover" then
		local name = data.displayName or ctx.nameFor(data.userId) or "Someone"
		if data.userId == ctx.selfUserId then
			name = "You"
		end
		local text = copy.render(copy.announce.SkyTakeover, {
			name = name,
			creature = ctx.creatureName(data.creatureId) or "a Secret creature",
		})
		local palette = if type(data.palette) == "table" then data.palette else {}
		local duration = if type(data.duration) == "number" then data.duration else 10
		return {
			text = text,
			colour = palette[1] or 0x1B1B2F,
			seconds = math.clamp(duration, 4, 12),
			priority = 3,
			sky = { palette = palette, duration = duration },
			creatureId = data.creatureId,
			style = "secret",
			rarity = "Secret",
		}
	elseif kind == "PaintStorm" then
		local now = data.now or 0
		local left = if data.endsAt then math.max(0, data.endsAt - now) else 0
		local text = copy.render(copy.announce.PaintStorm, {
			luck = data.luckMultiplier or 2,
			time = format.clock(left),
		})
		return { text = text, colour = 0x3FE0D0, seconds = 5, priority = 1, style = "info" }
	end
	return nil -- FlockWarning and FlockStarted are covered by FlockState and the HUD chip
end

return AnnounceModel
