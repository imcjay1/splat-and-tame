--!strict
-- What the client draws for each onboarding step. Pure: step config and a small context in, plain data out
-- (tests/onboard_model.spec.luau). The Director turns it into a card, a coach line, a guide path or a HUD pointer.

local Model = {}

export type Guide = { kind: "None" | "World" | "Hud", key: string? }
export type Card = { title: string, body: string, button: string, openPanel: string? }
export type View = {
	id: string,
	card: Card?, -- shown once when the step starts
	hint: string?, -- the coach line (after the card closes, if there is one)
	guide: Guide,
	glance: boolean, -- PenIntro: the camera glances at the pen and coins fly home
	waiting: boolean, -- a feature step held back by its lock: the hint says how to open it
}
export type Ctx = {
	input: "Touch" | "Mouse" | "Pad",
	tames: number,
	stageName: (stageId: string) -> string,
	fusionStage: string, -- Stages[8].displayName
	creatureName: string?,
	waitingLock: { kind: string, value: any }?, -- set when the step waits for a locked feature (LockModel requirement)
}

-- Same map as Server/Onboarding/OnboardingMachine.waitFeature (a test pins them equal).
Model.waitFeature = {
	QuestsIntro = "Quests",
	SkillsIntro = "StatTree",
	PetsIntro = "Pets",
	PetUpgradeIntro = "PetUpgrade",
} :: { [string]: string }

-- Card buttons that open the screen the step is about (Panels names).
Model.cardPanel = { QuestsIntro = "quests", SkillsIntro = "skills", PetsIntro = "pets", PetUpgradeIntro = "pets" } :: { [string]: string }

-- "Hud:Quests" -> the HUD button id.
Model.hudIds = { Quests = "quests", Skills = "skills", Pets = "pets" } :: { [string]: string }

-- Seconds a card may sit before it closes by itself, so no card ever holds the player up for long.
Model.cardAutoClose = 9
-- The Welcome card goes faster: intro plus card plus walk plus 2 hits must fit the 20 s first-tame budget (QA pass 4
-- measured about 20 s with 6 s here).
Model.welcomeAutoClose = 4
-- Seconds a card waits before it queues, so a reveal that is about to start goes first.
Model.cardDelay = 0.8

function Model.fill(text: string, params: { [string]: any }?): string
	local p = params or {}
	return (string.gsub(text, "{(%w+)}", function(k: string): string?
		local v = p[k]
		return if v ~= nil then tostring(v) else nil
	end))
end

function Model.tameFiveHave(tames: number): number
	return math.clamp(math.floor(tames) - 1, 0, 5)
end

function Model.parseGuide(guide: string): Guide
	if guide == "None" or guide == "" then
		return { kind = "None", key = nil }
	end
	local hud = string.match(guide, "^Hud:(%w+)$")
	if hud then
		return { kind = "Hud", key = Model.hudIds[hud] or string.lower(hud) }
	end
	return { kind = "World", key = guide }
end

-- Pass 11 (docs/ftue11.md): the whole flow is wordless. A 7-year-old with the sound off and no reading follows the
-- arrow, the glowing target, the ghost hand and the icon in the coach bubble; the bubble carries numbers only (a
-- counter such as "2/5", a level "3"), never a sentence. Feature intros are FeatureGate reveal cards (icon, demo, at
-- most four words) after the tutorial, never onboarding cards.
Model.wordless = true

local function hintFor(copy: any, step: any, ctx: Ctx): string?
	local id = step.id
	if Model.wordless then
		if id == "TameFive" then
			return string.format("%d/5", Model.tameFiveHave(ctx.tames))
		end
		if not step.hint and id ~= "FirstShot" and id ~= "Welcome" then
			return nil
		end
		return ""
	end
	-- R1: the Welcome step is the same "how to fire" chip (no card before the first tame)
	if id == "FirstShot" or id == "Welcome" then
		return if ctx.input == "Touch" then copy.hints.FirstShotTouch elseif ctx.input == "Pad" then copy.hints.FirstShotPad else copy.hints.FirstShotMouse
	end
	if id == "TameFive" then
		return Model.fill(copy.hints.TameFive, { have = Model.tameFiveHave(ctx.tames) })
	end
	local gate = string.match(step.guide, "^Gate:([%w_]+)$")
	if gate then
		return Model.fill(copy.hints.OpenGate, { stage = ctx.stageName(gate) })
	end
	if not step.hint then
		return nil
	end
	return copy.hints[id]
end

-- R1: how long a chip that replaced a card (and ends on PopupClosed) stays up before its step closes.
Model.chipReadSeconds = 6

function Model.view(copy: any, step: any, ctx: Ctx): View
	local id: string = step.id
	if ctx.waitingLock then
		local lock = ctx.waitingLock :: { kind: string, value: any }
		local hint = if Model.wordless then (if lock.kind == "Level" then tostring(lock.value) else "")
			elseif lock.kind == "Level" then Model.fill(copy.hints.WaitLevel, { level = lock.value }) else copy.hints.WaitStage
		return { id = id, card = nil, hint = hint, guide = { kind = "World", key = "Creatures" }, glance = false, waiting = true }
	end
	local card: Card? = nil
	if step.popup and not Model.wordless then
		local c = copy.cards[id]
		if c then
			card = {
				title = c.title,
				body = Model.fill(c.body, { name = ctx.creatureName or copy.firstCreatureName, fusionStage = ctx.fusionStage }),
				button = c.button,
				openPanel = Model.cardPanel[id],
			}
		end
	end
	return {
		id = id,
		card = card,
		hint = hintFor(copy, step, ctx),
		guide = Model.parseGuide(step.guide),
		glance = id == "PenIntro",
		waiting = false,
	}
end

-- A Notify.popup spec body for a later unlock (UnlockCards.show). nil for features with no card.
function Model.unlockCard(copy: any, featureId: string): { title: string, body: string, button: string }?
	local c = copy.unlockCards[featureId]
	if not c then
		return nil
	end
	return { title = c.title, body = c.body, button = copy.unlockButton }
end

-- Title and one line for a feature's unlock beat in a gate moment: its unlock card copy, else its feature line.
function Model.beatCopy(copy: any, featureId: string): { title: string, body: string }?
	local c = copy.unlockCards[featureId] or copy.featureLines[featureId]
	if not c then
		return nil
	end
	return { title = c.title, body = c.body }
end

-- How long after a step starts (or since the last progress) before the coach line nudges again.
function Model.shouldNudge(idleSeconds: number, hintIdle: number): boolean
	return idleSeconds >= hintIdle
end

return Model
