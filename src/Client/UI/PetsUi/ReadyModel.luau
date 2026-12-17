--!strict
-- Which pets are ready to fuse or level up right now (Cameron, 16 Dec: "pets should show when they are ready to fuse or
-- level up"). Pure: no requires, no Roblox globals; FuseModel is passed in. One definition feeds the tile pill, the
-- Ready filter and sort, the Pets HUD badge count and the two "all ready" buttons, so they can never disagree.
-- The server (FusePet / UpgradePet / BatchPets) is still the judge.

local ReadyModel = {}

ReadyModel.READABLE = 11 -- the smallest text size a button label may fall to before the shorter wording is used

export type Opts = {
	fuse: any, -- PetsUi/FuseModel
	coins: number,
	substitute: boolean,
	levelOpen: boolean, -- the PetUpgrade feature is unlocked
	fuseOpen: boolean, -- the Fusion feature is unlocked
	locked: (featureId: string) -> boolean, -- per-action gate (Fusion, MakeShiny, MakeGold)
}

export type Scan = {
	kind: { [string]: string }, -- uid -> "fuse" | "level" (fuse wins when both apply); pets with nothing to do are absent
	n: number, -- pets with a kind: the HUD badge count
	fuseCards: { any }, -- pets that can add a star or fuse now (grid order)
	levelCards: { any }, -- pets that can level up now (includes pets that show FUSE)
	fuseAction: { [string]: any }, -- uid -> the FuseModel action to run for it (the first ready one: Star, Shiny, Gold)
}

-- Pure rule: both ready shows FUSE.
function ReadyModel.kind(canLevel: boolean, canFuse: boolean): string?
	if canFuse then
		return "fuse"
	elseif canLevel then
		return "level"
	end
	return nil
end

-- The ready fuse action for one pet (first of Star, Shiny, Gold that is possible, affordable and unlocked), or nil.
function ReadyModel.fuseAction(card: any, state: any, deps: any, o: Opts): any?
	if not o.fuseOpen then
		return nil
	end
	for _, a in o.fuse.actions(card, state, deps, o.substitute, o.coins) do
		if a.ready and not o.locked(a.featureId) then
			return a
		end
	end
	return nil
end

function ReadyModel.canLevel(card: any, o: Opts): boolean
	return o.levelOpen and not card.atCap and card.xpReady and o.coins >= card.upgradeCost
end

function ReadyModel.scan(cards: { any }, state: any, deps: any, o: Opts): Scan
	local out: Scan = { kind = {}, n = 0, fuseCards = {}, levelCards = {}, fuseAction = {} }
	for _, c in cards do
		local act = ReadyModel.fuseAction(c, state, deps, o)
		local lvl = ReadyModel.canLevel(c, o)
		local k = ReadyModel.kind(lvl, act ~= nil)
		if k then
			out.kind[c.uid] = k
			out.n += 1
		end
		if act then
			table.insert(out.fuseCards, c)
			out.fuseAction[c.uid] = act
		end
		if lvl then
			table.insert(out.levelCards, c)
		end
	end
	return out
end

-- Rows for MultiSelect.fusePlan: each ready pet with the action it would run.
function ReadyModel.fuseRows(scan: Scan): { any }
	local rows = {}
	for _, c in scan.fuseCards do
		local a = scan.fuseAction[c.uid]
		table.insert(rows, { uid = c.uid, creatureId = c.creatureId, action = a.action, need = a.need, have = a.have, coins = a.coins })
	end
	return rows
end

-- Does `text` fit one line in `width` at `size`? The same per-glyph estimate Theme.fitSize uses (heavy face 0.62 em).
function ReadyModel.fits(text: string, width: number, size: number): boolean
	local len = math.max(utf8.len(text) or #text, 1)
	return len * 0.62 * size + 4 <= width
end

-- The Level up button's label: the longest of the candidates that fits `width` at `floor` size or more. `fits` says
-- whether a string fits (the runtime and the tests pass Theme.fitSize-based checks). Always returns the last one.
function ReadyModel.pick(candidates: { string }, fits: (string) -> boolean): string
	for _, s in candidates do
		if fits(s) then
			return s
		end
	end
	return candidates[#candidates]
end

return ReadyModel
