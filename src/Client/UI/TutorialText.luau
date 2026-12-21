--!strict
-- Pass 11 QA1: what text may show while the wordless tutorial runs. Icons and numbers only: "640", "3/5", "1.2K",
-- "x2.5", "3:12". Pure (Lune-tested, tests/qa11_tutorial_text.spec.luau); the HUD goal card, the gate chip and the
-- nest sign pass their copy through `forTutorial` (or hide it) until FeatureGate.tutorialDone.

local TutorialText = {}

-- The numbers in a line, joined: "Next gate: 640" -> "640"; "Tame 3 creatures (1/3)" -> "3  1/3".
function TutorialText.numbersOnly(text: string): string
	local plain = string.gsub(text, "<[^>]*>", "")
	local out = {}
	for tok in string.gmatch(plain, "[%d][%d,%./:%%]*[KMBT]?") do
		tok = string.gsub(tok, "[,%./:]+$", "") -- "in 3:12." -> "3:12" (pass 11 QA3: no sentence full stop)
		table.insert(out, tok)
	end
	return table.concat(out, "  ")
end

-- True when a string has no words: digits, separators, a K/M/B/T suffix on a number, or an "x" multiplier.
function TutorialText.wordless(text: string): boolean
	local plain = string.gsub(text, "<[^>]*>", "")
	plain = string.gsub(plain, "%d[%d,%.]*[KMBT]", "0")
	plain = string.gsub(plain, "x(%d)", "%1")
	return string.find(plain, "%a") == nil
end

-- The text to show: unchanged after the tutorial, numbers only during it.
function TutorialText.forTutorial(tutorialActive: boolean, text: string): string
	if tutorialActive then
		return TutorialText.numbersOnly(text)
	end
	return text
end

return TutorialText
