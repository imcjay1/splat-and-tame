--!strict
-- Every string the intro shows. Plain English, UK spelling, ASCII only, never the word "bot".
-- The first tip is always shown first (see IntroModel.newTips), so keep it the friendliest one.

local IntroCopy = {}

IntroCopy.titleTop = "Splat"
IntroCopy.titleBottom = "and Tame"
IntroCopy.studio = "Kaizen Games"
IntroCopy.loading = "Loading"
IntroCopy.promptTouch = "Tap to play"
IntroCopy.promptMouse = "Click to play"

IntroCopy.tips = {
	"Tag creatures with paint to tame them",
	"Golden Flocks pay out big",
	"Upgrade your blaster to reach rarer creatures",
	"Your pen keeps earning coins while you are away",
	"Keep painting: the meter shows how close a tame is",
	"Open the Index to see every creature you have found",
	"Finish an Index set for a lasting income boost",
	"Claim your daily gift before it resets",
	"Rebirth for a bigger income multiplier",
	"Release a creature you do not need for a few coins",
} :: { string }

return IntroCopy
