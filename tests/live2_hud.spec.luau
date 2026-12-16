--!strict
-- live2 (Cameron, live build): the stage-entry banner must never hide the HUD, and the toast, combo card and bottom
-- feed pill must stay clear of the other HUD blocks at 844x390, 1366x1024 and 1920x1080.
local t = require("./lib/t")
local L = require("../src/Client/UI/Layout")
local FeedPlace = require("../src/Client/UI/FeedPlace")
local JuiceMath = require("../src/Client/Blaster/JuiceMath")
local fs = require("@lune/fs")

local SIZES = { { "844x390", 844, 390, true }, { "1366x1024", 1366, 1024, false }, { "1920x1080", 1920, 1080, false } }

local function hit(a: any, b: any): boolean
	return a.x < b.x + b.w and a.x + a.w > b.x and a.y < b.y + b.h and a.y + a.h > b.y
end

t.test("a stage-entry event never hides the HUD blocks", function()
	local src = fs.readFile("src/Client/UI/StageBanner.luau")
	local a = string.find(src, "local function smallBanner", 1, true) :: number
	local b = string.find(src, "\nend\n", a, true) :: number
	local body = string.sub(src, a, b)
	t.ok(not string.find(body, "Present.enqueue", 1, true), "the entry banner is not a Present item (Present hides every HUD block)")
	t.ok(string.find(body, "Present.isBusy()", 1, true) ~= nil, "skipped while a centre moment owns the screen")
	t.ok(string.find(body, "coinTarget", 1, true) ~= nil, "placed from the real coin plate position")
end)

for _, s in SIZES do
	t.test("live2 HUD overlap " .. s[1], function()
		local info = L.compute(s[2], s[3], s[4], nil)
		local hud = L.hud(info, 5, { quest = true, utility = 5, players = true })
		local W, H = info.viewW, info.viewH
		-- the toast row sits under the coin plate and clear of it
		t.ok(hud.toasts.y >= hud.coins.y + hud.coins.h, s[1] .. ": toast under the coin plate")
		t.ok(hud.toasts.h <= 52, s[1] .. ": toast row is small")
		-- the bottom feed pill: inside the view, above the XP bar, clear of the utility buttons and the rail
		local f = FeedPlace.rect(W, H, info.margin)
		t.ok(f.x >= 0 and f.y >= 0 and f.x + f.w <= W and f.y + f.h <= H, s[1] .. ": feed pill inside the view")
		t.ok(f.y + f.h <= hud.xp.y, s[1] .. ": feed pill above the XP bar")
		t.ok(not hit(f, hud.utility), s[1] .. ": feed pill clear of the bottom-right buttons")
		t.ok(not hit(f, hud.rail), s[1] .. ": feed pill clear of the rail")
		-- the combo card lands off the crosshair box
		local cx, cy = W / 2, H / 2
		local box = { x = cx - 150, y = cy - 110, w = 300, h = 220 }
		local r = JuiceMath.meterPlaceFit(cx, cy, JuiceMath.meterSizes(if s[4] then "phone" else "desktop"), W, H, box, { hud.rail, hud.utility, hud.coins, hud.xp }, 8)
		t.ok(not hit(r, { x = cx - 20, y = cy - 20, w = 40, h = 40 }), s[1] .. ": combo card off the crosshair")
	end)
end

-- pre-publish 1: the creature target/boss bar sat underneath the coin plate (HudRects only lists buttons)
local BB = require("../src/Client/Blaster/BossBarModel")
for _, s in SIZES do
	t.test("boss bar sits below the coin plate and stage banner with an 8 px gap " .. s[1], function()
		local info = L.compute(s[2], s[3], s[4], nil)
		local hud = L.hud(info, 5, { quest = true, utility = 5, players = true })
		local W, H = info.viewW, info.viewH
		local barW = BB.width(W)
		local top = BB.top(BB.plateBlocks(hud), W, barW, H)
		local bar = { x = (W - barW) / 2, y = top, w = barW, h = 46 }
		t.ok(top >= hud.coins.y + hud.coins.h + 8, s[1] .. ": bar top " .. top .. " under the coin plate")
		if hit({ x = bar.x, y = 0, w = bar.w, h = H }, hud.stage) then
			t.ok(top >= hud.stage.y + hud.stage.h + 8, s[1] .. ": bar top " .. top .. " under the stage banner")
		end
		t.ok(not hit(bar, hud.coins) and not hit(bar, hud.stage), s[1] .. ": bar overlaps neither")
		t.ok(bar.y + bar.h <= H, s[1] .. ": bar on screen")
	end)
end

return t.finish()
