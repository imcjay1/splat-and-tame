--!strict
-- Pass 11 QA3 (Studio p11d: "Caught one before? You keep a copy...", "Stamp earned: Burrow Green", "Claim your
-- milestone"): the one registry for what words may show in the first-session phase (FeatureGate.earlyPhase: the
-- tutorial through stage 3). The rule: icons and numbers, at most MAX_WORDS short words, no sentence punctuation.
-- Every toast passes `toast` (Toasts.showText); the goal card, gate chip, stage strip and gate cards use
-- TutorialText.numbersOnly; summary tiles use UnlockSummaryModel.label (<= 2 words). Pure (tests/qa11c_wordless).

local EarlyCopy = {}

EarlyCopy.MAX_WORDS = 2

-- Plain text: rich-text tags out, numbers with a K/M/B/T suffix and "x2" multipliers count as numbers.
local function plain(text: string): string
	local s = string.gsub(text, "<[^>]*>", "")
	return s
end

-- The words in a line (letters only; "1.2K", "x2.5", "Lv" before a number does not count as a word).
function EarlyCopy.words(text: string): { string }
	local s = plain(text)
	s = string.gsub(s, "%d[%d,%.]*[KMBT]%f[%A]", "0")
	s = string.gsub(s, "%f[%a]x(%d)", "%1")
	s = string.gsub(s, "%f[%a]Lv%s*(%d)", "%1")
	local out = {}
	for w in string.gmatch(s, "%a[%a']*") do
		table.insert(out, w)
	end
	return out
end

-- Sentence punctuation: . ! ? ; , or a colon that is not between digits ("3:12" and "1.2K" are numbers).
function EarlyCopy.hasSentencePunctuation(text: string): boolean
	local s = plain(text)
	s = string.gsub(s, "(%d)[%.:,](%d)", "%1%2")
	s = string.gsub(s, "%.%.%.$", "") -- a trailing ellipsis is a cut, caught by the fit checks instead
	return string.find(s, "[%.!%?;,:]") ~= nil
end

-- True when a line may show in the first-session phase.
function EarlyCopy.ok(text: string?): boolean
	if text == nil or text == "" then
		return true
	end
	if EarlyCopy.hasSentencePunctuation(text) then
		return false
	end
	return #EarlyCopy.words(text) <= EarlyCopy.MAX_WORDS
end

-- Toasts the server or the client raise, as they read in the first-session phase: an Icons7 key and a number line
-- (template params as in Copy.render: {count}, {total}, {coins}, {points}), or false = not shown until it ends.
-- A key not listed here keeps its text when it passes `ok`, else only its numbers ("+120"), else it waits.
export type Entry = { icon: string, text: string }
EarlyCopy.toasts = {
	-- "Caught one before? You keep a copy." The +1 above the animal says it (PetPopup "caught").
	onboardTip = false,
	StageStamp = { icon = "medal", text = "+1" },
	StageStampBackfill = { icon = "medal", text = "+{count}" },
	StageStampBackfillPoints = { icon = "skillpoint", text = "+{points}" },
	UpgradeBought = false, -- onb1: "+1  2" read as noise; the card itself counts up
	PenFull = { icon = "pen_full", text = "{capacity}" },
} :: { [string]: Entry | false }

-- The tone icon a toast row draws when the registry gives none.
EarlyCopy.TONE_ICON = { good = "check", bad = "close", info = "info", warn = "warning" } :: { [string]: string }

local function render(template: string, params: { [string]: any }?): string
	return (string.gsub(template, "{(%w+)}", function(k: string): string
		local v = if params then params[k] else nil
		if v == nil then
			return ""
		end
		return tostring(v)
	end))
end

-- The numbers in a line, joined: "Stamp earned: 4" -> "4" (same as TutorialText.numbersOnly).
function EarlyCopy.numbers(text: string): string
	local out = {}
	for tok in string.gmatch(plain(text), "[%+]?[%d][%d,%./:%%]*[KMBT]?") do
		tok = string.gsub(tok, "[,%./:]+$", "")
		table.insert(out, tok)
	end
	return table.concat(out, "  ")
end

-- What a toast becomes in the first-session phase: (text, icon?) to show, or nil to hold it back. `key` may carry a
-- "|text" suffix (Toasts.show keys parametrised toasts that way).
function EarlyCopy.toast(key: string, text: string, params: { [string]: any }?): (string?, string?)
	local base = string.match(key, "^([^|]+)") or key
	local entry = EarlyCopy.toasts[base]
	if entry == false then
		return nil, nil
	end
	if entry then
		local e = entry :: Entry
		local line = render(e.text, params)
		if line == "" or line == "+" then
			line = EarlyCopy.numbers(text)
		end
		return line, e.icon
	end
	if EarlyCopy.ok(text) then
		return text, nil
	end
	local nums = EarlyCopy.numbers(text)
	-- onb1: a bare "5" or "12" beside a tick means nothing to anyone; only a gain ("+120") or a multiplier reads alone
	if string.find(nums, "+", 1, true) then
		return nums, nil
	end
	return nil, nil
end

return EarlyCopy
