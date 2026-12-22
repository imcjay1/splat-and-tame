--!strict
-- Player-facing words for the egg hatch and the pod drop table (pass 9). Plain English, no emojis.

local HatchCopy = {
	newStamp = "NEW!",
	exclusive = "Exclusive", -- the chip on a store animal's card (Hatch.playExclusive)
	power = "Power {power}",
	addedToPen = "Added to your pen",
	penFull = "Copy +1",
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
	-- Pods in plain words (pass 10): one idea, said once. A pod hatches into a creature; creatures live in your pen and
	-- make coins for you. Reading age about 8.
	pod = {
		idea = "Pods hatch into creatures. Creatures live in your pen and make coins for you.",
		shopExplain = "Buy a pod, open it, and a creature hatches that makes coins for you.",
		howTitle = "How pods work",
		howOdds = "What can hatch",
		howDone = "Got it",
		thisPod = "This pod: {value}",
		stepBuy = { title = "Buy", body = "Pay coins for a pod." },
		stepOpen = { title = "Open or nest", body = "Open it now, or nest it for better luck." },
		stepCollect = { title = "Collect", body = "Your creature joins your pen and earns coins." },
		shopMarker = "Pod Shop",
		findShop = "Pod Shop: follow the arrow",
		-- the first-time walk (one coach line per step)
		guideShop = "Walk to the Pod Shop. Follow the arrow.",
		guideBuy = "Tap the green button to buy a pod.",
		guideNest = "Your pod is hatching in the Paint Nest. Walk over to it.",
		guideCollect = "Your pod is ready! Tap the nest to collect it.",
		guideSkip = "Skip",
		guideDone = "Nice! Pods make coins for you.",
	},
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
		ready = "Ready! Tap to collect",
		readyIn = "Hatching... {time} left",
		readyBubble = "Ready! Tap to collect",
		holds = "Holds a {pod}",
		holdsWhat = "A creature will hatch out",
		emptyBubble = "Paint Nest: put a pod here to hatch it",
		open = "Open",
		empty = "Empty",
		emptyHint = "Empty. Buy a pod, then put it here.",
		podShop = "Pod shop",
		locked = "Opens at {stage}",
		readyToast = "Your Paint Nest is ready",
		prompt = "Collect creature",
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
