--!strict
-- When the join cover lifts (owner, 15 Dec: "Remove the old loading screen"). Pure: no requires, no Roblox globals.
-- There is no title screen and no "Click to play": the client covers the screen in the sky colour while the world and
-- the player's data arrive, then fades straight into the game at the player's plot. Intro.client is the wiring.

local FadeModel = {}

FadeModel.MAX_WAIT = 10 -- never hold anyone longer than this, whatever has not arrived
FadeModel.FADE = 0.4 -- the cover fades out over this
FadeModel.REDUCED_FADE = 0.15 -- reduced motion: a quick cut

export type Signals = { dataReady: boolean, character: boolean, plot: boolean, elapsed: number }

-- Lift the cover once the data, the character and the plot are all there, or at MAX_WAIT.
function FadeModel.ready(s: Signals): boolean
	return s.elapsed >= FadeModel.MAX_WAIT or (s.dataReady and s.character and s.plot)
end

function FadeModel.fadeSeconds(reduced: boolean): number
	return if reduced then FadeModel.REDUCED_FADE else FadeModel.FADE
end

return FadeModel
