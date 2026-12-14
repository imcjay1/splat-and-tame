--!strict
-- Builds ClientEvent value strings: "<number>|<field1>|<field2>|<field3>" in Analytics.Custom field order.
-- Fields must match ^[%w%._%-]*$ and be at most 32 chars; tests run them through Analytics.parseClientValue.

local ClientEvents = {}

local function clean(s: string): string
	return (string.gsub(s, "[^%w%._%-]", ""))
end

function ClientEvents.cinematic(seconds: number, rarity: string): string
	return string.format("%.1f|%s", seconds, clean(rarity))
end

function ClientEvents.offerShown(minutes: number, offerId: string, reason: string): string
	return string.format("%d|%s|%s", math.floor(minutes), clean(offerId), clean(reason))
end

function ClientEvents.offerClicked(minutes: number, offerId: string): string
	return string.format("%d|%s", math.floor(minutes), clean(offerId))
end

function ClientEvents.shopOpened(minutes: number, source: string): string
	return string.format("%d|%s", math.floor(minutes), clean(source))
end

function ClientEvents.indexOpened(entries: number): string
	return string.format("%d", math.floor(entries))
end

-- pass 9: the stamp book opened (value = stamps owned; source = header | card)
function ClientEvents.stampBookOpened(stamps: number, source: string): string
	return string.format("%d|%s", math.floor(stamps), clean(source))
end

-- pass 9: the Legendary meter first showed this session (value = tames left; island = where it counts)
function ClientEvents.pityMeterSeen(left: number, island: string): string
	return string.format("%d|%s", math.floor(left), clean(island))
end

return ClientEvents
