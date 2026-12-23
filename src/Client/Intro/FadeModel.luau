--!strict
-- When the join cover lifts (owner, 15 Dec: "Remove the old loading screen"). Pure: no requires, no Roblox globals.
-- There is no title screen and no "Click to play": the client covers the screen in the sky colour while the world and
-- the player's data arrive, then fades straight into the game at the player's plot. Intro.client is the wiring.

local FadeModel = {}

FadeModel.MAX_WAIT = 8 -- never hold anyone longer than this, whatever has not arrived (Cameron, 22 Dec: "no longer than 8 seconds")
FadeModel.FADE = 0.4 -- the cover fades out over this
FadeModel.REDUCED_FADE = 0.15 -- reduced motion: a quick cut

FadeModel.AWAY_MAX = 240 -- an advert that never says it has ended (Roblox itself gives up after a few minutes)

-- present: the player can see the game (false while a pre-roll advert is in front of it). elapsed: seconds since the join;
-- away: how many of those an advert took.
export type Signals = { dataReady: boolean, character: boolean, plot: boolean, art: boolean?, elapsed: number, present: boolean?, away: number? }

-- Never behind an advert, however ready the game is. After it, lift the cover once the data, the character, the plot and the art round them are all there, or at MAX_WAIT.
function FadeModel.ready(s: Signals): boolean
	if s.present == false then
		return s.elapsed >= FadeModel.AWAY_MAX -- the world may be ready, but nobody is looking at it yet
	end
	return s.elapsed - (s.away or 0) >= FadeModel.MAX_WAIT or (s.dataReady and s.character and s.plot and s.art ~= false)
end

-- How full the loading bar is: a quarter for the data, the character and the plot, the rest for the art. Never behind
-- the clock, so it always moves and is full when the cover lifts.
function FadeModel.progress(s: Signals, artShare: number): number
	local n = (if s.dataReady then 1 else 0) + (if s.character then 1 else 0) + (if s.plot then 1 else 0)
	return math.clamp(math.max(n / 3 * 0.25 + math.clamp(artShare, 0, 1) * 0.75, (s.elapsed - (s.away or 0)) / FadeModel.MAX_WAIT), 0, 1)
end

function FadeModel.fadeSeconds(reduced: boolean): number
	return if reduced then FadeModel.REDUCED_FADE else FadeModel.FADE
end

return FadeModel
