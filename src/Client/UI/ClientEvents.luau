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

-- robux12 store: StoreItemSeen (value = place on the shelf) and StoreItemOpened (value = minutes played)
function ClientEvents.storeItem(value: number, itemId: string, source: string): string
	return string.format("%d|%s|%s", math.max(0, math.floor(value)), clean(itemId), clean(source))
end

-- answer: buy | no | left
function ClientEvents.offerAnswered(minutes: number, offerId: string, reason: string, answer: string): string
	return string.format("%d|%s|%s|%s", math.max(0, math.floor(minutes)), clean(offerId), clean(reason), clean(answer))
end

-- pass 9: the Settings UI size option ("90|small", "100|normal", "115|large")
function ClientEvents.uiSizeChanged(size: string): string
	local factor = if size == "small" then 90 elseif size == "large" then 115 else 100
	return string.format("%d|%s", factor, clean(size))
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

-- Pass 9 egg hatch
function ClientEvents.hatchShown(seconds: number, rarity: string, mode: string, count: number): string
	return string.format("%.1f|%s|%s|%d", seconds, clean(rarity), clean(mode), math.floor(count))
end

function ClientEvents.hatchSkipped(seconds: number, rarity: string, mode: string): string
	return string.format("%.1f|%s|%s", seconds, clean(rarity), clean(mode))
end

function ClientEvents.autoOpenStopped(hatches: number, reason: string): string
	return string.format("%d|%s", math.floor(hatches), clean(reason))
end

-- 16 Dec egg altar: one press of Open 1 / 3 / Max, or Auto switched on (count 0)
function ClientEvents.altarOpened(count: number, eggId: string, button: string): string
	return string.format("%d|%s|%s", math.floor(count), clean(eggId), clean(button))
end

function ClientEvents.podOddsOpened(bestRank: number, eggId: string): string
	return string.format("%d|%s", math.floor(bestRank), clean(eggId))
end

function ClientEvents.podHowOpened(eggId: string): string
	return string.format("1|%s", clean(eggId))
end

-- The first-time pod walk: step 1 shop, 2 buy, 3 nest, 4 collect; outcome "shown", "step", "done" or "skipped".
function ClientEvents.podGuide(step: number, outcome: string): string
	return string.format("%d|%s", math.floor(step), clean(outcome))
end

-- Pass 10: a Pets multi-select action (Enter, Release, Fuse, Upgrade, Equip, Unequip, Lock, Unlock) on `count` pets.
function ClientEvents.petMultiSelect(count: number, action: string): string
	return string.format("%d|%s", math.max(0, math.floor(count)), clean(action))
end

function ClientEvents.equipBestUsed(changed: boolean, source: string): string
	return string.format("%d|%s", if changed then 1 else 0, clean(source))
end

-- Pass 9: the gate approach card. value = coin progress in percent; state = ready | coins | blocked.
function ClientEvents.gateCard(percent: number, stageId: string, state: string): string
	return string.format("%d|%s|%s", math.clamp(math.floor(percent), 0, 100), clean(stageId), clean(state))
end

-- Pass 9 Paint Nest
function ClientEvents.nestStarted(minutes: number, tier: string, eggId: string): string
	return string.format("%d|%s|%s", math.floor(minutes), clean(tier), clean(eggId))
end

function ClientEvents.nestCollected(rank: number, tier: string, rarity: string): string
	return string.format("%d|%s|%s", math.floor(rank), clean(tier), clean(rarity))
end

-- pass 9 blasters: the Blasters tab opened (value = tiers owned; source = shop | reveal) and the new-tier moment
-- (value = the tier's order; form = card | toast)
function ClientEvents.blastersOpened(owned: number, source: string): string
	return string.format("%d|%s", math.floor(owned), clean(source))
end

function ClientEvents.blasterReveal(order: number, tierId: string, form: string): string
	return string.format("%d|%s|%s", math.floor(order), clean(tierId), clean(form))
end

return ClientEvents
