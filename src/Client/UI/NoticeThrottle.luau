--!strict
-- Pure: how often a repeating notice may show. The server notifies "pen full" on every tame once the pen is full, so
-- a run of tames stacked the same toast over and over (QA round 2). A key shows at most once per `interval` seconds,
-- plus once more whenever its signature changes (for the pen: its capacity).

local NoticeThrottle = {}

NoticeThrottle.PEN_FULL_SECONDS = 180 -- QA ui7 round 2, N18: once per 3 minutes at most (it was every 30 s)
-- A plain toast that has just been shown is not shown again with the same words inside this window (N18: "Your
-- daily gift is ready" twice, back to back). Rows still on screen merge instead; collect rows are never dropped.
NoticeThrottle.REPEAT_SECONDS = 20

export type State = { [string]: { at: number, sig: string } }

function NoticeThrottle.new(): State
	return {}
end

-- True when the notice may show now (and records it). `sig` is any string that identifies what the notice says.
function NoticeThrottle.allow(s: State, key: string, sig: string, now: number, interval: number): boolean
	local last = s[key]
	if last ~= nil and last.sig == sig and now - last.at < interval then
		return false
	end
	s[key] = { at = now, sig = sig }
	return true
end

-- Toasts that must still show with a panel open, because the player needs them there (an action just failed).
-- Everything else waits for the panel to close.
function NoticeThrottle.isCritical(tone: string): boolean
	return tone == "bad"
end

return NoticeThrottle
