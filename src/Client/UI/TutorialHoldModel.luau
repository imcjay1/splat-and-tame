--!strict
-- Pass 11 QA1: the pure queue behind TutorialHold. While the wordless tutorial runs, every centre or top-centre
-- moment that does not go through Present or Toasts (level-up banners, Banners, goal reward floats, callouts)
-- is pushed here instead of shown. One entry per id (a later push replaces the earlier one, so ten level-ups
-- become one "LEVEL 3"), kept in first-push order, released one at a time `gap` seconds apart after the tutorial.

local TutorialHoldModel = {}

TutorialHoldModel.GAP = 1.6
TutorialHoldModel.MAX = 8

export type Entry = { id: string, fn: () -> () }
export type State = { list: { Entry } }

function TutorialHoldModel.new(): State
	return { list = {} }
end

-- Decide for one producer: "now" when the tutorial is over, else the entry is queued and "held" returned.
function TutorialHoldModel.push(st: State, tutorialActive: boolean, id: string, fn: () -> ()): string
	if not tutorialActive then
		return "now"
	end
	for _, e in st.list do
		if e.id == id then
			e.fn = fn
			return "held"
		end
	end
	if #st.list >= TutorialHoldModel.MAX then
		table.remove(st.list, 1) -- the oldest optional moment goes; the newest says more
	end
	table.insert(st.list, { id = id, fn = fn })
	return "held"
end

-- Takes the next entry to release, or nil when empty.
function TutorialHoldModel.pop(st: State): Entry?
	return table.remove(st.list, 1)
end

function TutorialHoldModel.count(st: State): number
	return #st.list
end

return TutorialHoldModel
