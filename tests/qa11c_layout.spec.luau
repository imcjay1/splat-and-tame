--!strict
-- Pass 11 QA3 (Studio p11d): a toast overlapped the coin plate; a stand board was clipped at the screen edge at the
-- spawn view. Pure layout checks at phone, iPad and two PC sizes.
local t = require("./lib/t")
local Layout = require("../src/Client/UI/Layout") :: any
local ToastQueue = require("../src/Client/UI/ToastQueue") :: any
local StandBoard = require("../src/Client/UI/StandBoard") :: any

local SIZES = { { "phone 844x390", 844, 390, true }, { "iPad 1180x820", 1180, 820, true }, { "PC 1280x720", 1280, 720, false }, { "PC 1199x655", 1199, 655, false } }

local function overlaps(a: any, b: any): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

t.test("no toast row (one or two lines) overlaps a top HUD plate at the 4 sizes", function()
	for _, sz in SIZES do
		local info = Layout.compute(sz[2], sz[3], sz[4], nil)
		for _, opts in { { quest = false, utility = 4, players = false }, { quest = true, utility = 5, players = true } } do
			local rects = Layout.hud(info, 6, opts)
			-- the lane UI.client.seatToasts applies
			local lane = if rects.compact then rects.toasts else ToastQueue.underPlate(rects.toasts, rects.coins, info.viewW, info.margin.left)
			for _, rows in { 1, 2 } do
				local row = { x = lane.x, y = lane.y, w = lane.w, h = lane.h * rows }
				for _, name in { "coins", "pill", "goal", "stage", "gateChip" } do
					local r = rects[name]
					if type(r) == "table" and type(r.w) == "number" and r.w > 0 then
						t.ok(not overlaps(row, r), string.format("%s: a %d-line toast clear of %s", sz[1], rows, name))
					end
				end
			end
		end
	end
end)

t.test("a stand board crossing the screen edge hides instead of showing clipped", function()
	t.ok(not StandBoard.inView({ x = -120, y = 200, w = 300, h = 160 }, 1920, 848), "clipped at the left edge (p11d_01)")
	t.ok(not StandBoard.inView({ x = 1800, y = 600, w = 300, h = 160 }, 1920, 848), "clipped bottom-right")
	t.ok(StandBoard.inView({ x = 400, y = 200, w = 300, h = 160 }, 1920, 848), "a whole board shows")
end)

return t.finish()
