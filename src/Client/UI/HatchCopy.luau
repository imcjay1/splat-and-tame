--!strict
-- Player-facing words for the egg hatch and the pod drop table (pass 9). Plain English, no emojis.

local HatchCopy = {
	newStamp = "NEW!",
	power = "Power {power}",
	addedToPen = "Added to your pen",
	penFull = "Pen full: it went to your copies",
	tapToSkip = "Tap to skip",
	tapToContinue = "Tap to continue",
	stop = "Stop",
	faster = "Faster",
	fasterOn = "Fast",
	alsoGot = "Also: {list}",
	countItem = "{n} {rarity}",
	opened = "Opened {n} pods",
	-- the drop table
	oddsTitle = "{pod}: what can hatch",
	oddsButton = "Odds",
	best = "Best you can get",
	unknownName = "???",
	more = "+{n}",
	openOne = "Open 1",
	openThree = "Open 3",
	openAll = "Open all",
	openAllCount = "Open all ({n})",
	eachPrice = "{price} coins each, {stock} left",
	eachPriceShort = "{price} each. Open all shows Epic and up.",
	allHint = "Open all shows only Epic and better one by one.",
	autoOpen = "Auto open",
	-- Auto open
	autoStopped = {
		Rare = "Auto open stopped: something special hatched!",
		NewSpecies = "Auto open stopped: a new species!",
		Coins = "Auto open stopped: not enough coins",
		Stock = "Auto open stopped: sold out until restock",
		PenFull = "Auto open stopped: your pen is full",
		Player = "Auto open stopped",
		Error = "Auto open stopped",
	} :: { [string]: string },
	autoIntro = "Auto open keeps opening this pod while you can pay. It stops on Legendary or a new species.",
	introTip = "Tap Odds on a pod to see what can hatch. Open 3 or all at once from there.",
	-- Paint Nest (R9)
	nest = {
		title = "Paint Nest",
		nestIt = "Nest it",
		chooserTitle = "Nest your {pod}",
		intro = "Open it later with better luck: the longer it waits, the luckier it hatches.",
		introSeen = "The longer it waits, the luckier it hatches.",
		tierName = { Quick = "Quick", Nap = "Nap", Overnight = "Overnight" } :: { [string]: string },
		floor = "Never below {rarity}",
		noFloor = "Any rarity",
		nestButton = "Nest",
		nested = "Nested: ready in {time}",
		full = "Your nest is full. Open a pod there first.",
		notReady = "Not ready yet",
		ready = "Ready!",
		readyIn = "Ready in {time}",
		open = "Open",
		empty = "Empty",
		emptyHint = "Nest a pod from the pod shop",
		podShop = "Pod shop",
		locked = "Opens at {stage}",
		readyToast = "Your Paint Nest is ready",
		prompt = "Open nest",
		slotName = "{tier} nest",
	},
	-- Pets page
	newTag = "NEW",
	equipBest = "Equip best",
	equipBestDone = "Best pets equipped",
	equipBestSame = "Your best pets are already out",
}

function HatchCopy.render(template: string, params: { [string]: any }?): string
	if not params then
		return template
	end
	return (string.gsub(template, "{(%w+)}", function(k: string): string
		local v = params[k]
		return if v ~= nil then tostring(v) else "{" .. k .. "}"
	end))
end

return HatchCopy
