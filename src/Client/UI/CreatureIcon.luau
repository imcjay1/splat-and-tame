--!strict
-- Which creature icon to draw, and in what tint. Pure: the Config.Icons table is passed in.
-- The icons are 512x512 transparent PNGs with an ink outline. A creature the player has not found uses the same
-- image tinted black (a silhouette), so there is no separate locked asset. Returns nil when Icons has no usable
-- entry, so callers draw nothing rather than a broken image.

local CreatureIcon = {}

CreatureIcon.SILHOUETTE = 0x000000
CreatureIcon.NORMAL = 0xFFFFFF

export type Icon = { image: string, colour: number, found: boolean }

function CreatureIcon.iconFor(icons: { [string]: string }?, id: string?, found: boolean): Icon?
	if type(icons) ~= "table" or type(id) ~= "string" then
		return nil
	end
	local image = icons[id]
	if type(image) ~= "string" or string.sub(image, 1, 13) ~= "rbxassetid://" or #image <= 13 then
		return nil
	end
	return { image = image, colour = if found then CreatureIcon.NORMAL else CreatureIcon.SILHOUETTE, found = found }
end

-- Name shown on an Index tile: the real name once found, the placeholder until then.
function CreatureIcon.tileName(found: boolean, name: string, unknown: string): string
	return if found then name else unknown
end

return CreatureIcon
