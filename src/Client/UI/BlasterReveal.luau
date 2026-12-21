--!strict
-- The new-blaster moment (pass 9, blasters9): when the player's highest stage opens a blaster tier, a centre card
-- through Present (Notify.popup) shows the new blaster turning fast, its name and how much faster it paints, with
-- "See blasters" (opens the shop on the Blasters tab) and "Later" (the off-ramp). Its id starts "unlock_", so the
-- first-session budget (FirstSession) plays its toast form instead in a new player's quiet first ten minutes.
-- Several tiers opening at once (an older save, a dev unlock) is one moment for the newest; all of them are marked
-- seen (BlasterAction "seen"), so nothing repeats on the next join. Roblox runtime.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlasterTiers = require(Shared:WaitForChild("Logic"):WaitForChild("BlasterTiers")) :: any

local BlasterShopModel = require(script.Parent.BlasterShopModel)
local BlasterView = require(script.Parent.BlasterView)
local ClientEvents = require(script.Parent.ClientEvents)
local ClientState = require(script.Parent.ClientState)
local Copy = require(script.Parent.Copy)
local Deps = require(script.Parent.Deps)
local Notify = require(script.Parent.Notify)
local Toasts = require(script.Parent.Toasts)
local ShopModel = require(script.Parent.ShopModel)

local BlasterReveal = {}

local C = Copy.blasters :: any
local Config = Deps.Config
local Net = Deps.Net
local announced: { [string]: boolean } = {}
local started = false

local function fill(text: string, params: { [string]: any }): string
	return (string.gsub(text, "{(%w+)}", function(k: string): string
		local v = params[k]
		return if v == nil then "" else tostring(v)
	end))
end

local function log(tier: any, form: string)
	pcall(function()
		Net.send("ClientEvent", "BlasterRevealShown", ClientEvents.blasterReveal(tier.order, tier.id, form))
	end)
end

local function markSeen(ids: { string })
	task.spawn(function()
		for _, id in ids do
			pcall(Net.invoke, "BlasterAction", "seen", id)
		end
	end)
end

local function shopTab(): number
	return table.find(ShopModel.TABS, "Blasters") or 1
end

local function reveal(tier: any)
	local name = tier.name
	local mult = BlasterShopModel.multText(BlasterTiers.paintSpeed(tier))
	Notify.popup({
		id = "unlock_blaster:" .. tier.id,
		priority = Notify.priority.normal,
		title = C.revealTitle,
		body = fill(C.revealBody, { name = name, mult = mult }),
		accent = "blue",
		art = function(frame: Frame)
			local vf = BlasterView.new(frame, tier.kitId, tier.paintColour, { Size = UDim2.fromScale(1, 1), ZIndex = 6, spin = 1.2 })
			BlasterView.spinUp(vf, 4, 0.6) -- it whirls in, then settles into a slow turn
		end,
		artH = 150,
		confetti = 30,
		-- pass 11 summary11: a tile on the unlock summary (tap it for the shop's Blasters tab)
		summary = { {
			key = "blaster:" .. tier.id, kind = "blaster", icon = "upgrade", label = mult, value = BlasterTiers.paintSpeed(tier),
			tap = function()
				local ok, Panels = pcall(function(): any
					return require(script.Parent.Panels :: any)
				end)
				if ok and Panels then
					Panels.open("shop", { tab = shopTab(), source = "summary" })
				end
			end,
		} },
		sound = "reward",
		button = { text = C.revealButton, onClick = function()
			local ok, Panels = pcall(function(): any
				return require(script.Parent.Panels :: any)
			end)
			if ok and Panels then
				Panels.open("shop", { tab = shopTab(), source = "reveal" })
			end
		end },
		secondary = { text = C.revealLater, variant = "paper" },
		onShow = function()
			log(tier, "card")
		end,
		downgrade = function()
			Toasts.showText("blasterReveal", fill(C.revealToast, { name = name, mult = mult }), "good", 4)
			log(tier, "toast")
		end,
	})
end

local function check()
	local s = ClientState.get()
	if not s or type(s.blasters) ~= "table" then
		return
	end
	local fresh = {}
	for _, id in BlasterTiers.newlyOpen(Config.Blasters, s.highestStage, s.blasters.seen) do
		if not announced[id] then
			announced[id] = true
			table.insert(fresh, id)
		end
	end
	if #fresh == 0 then
		return
	end
	markSeen(fresh)
	local newest = BlasterTiers.tier(Config.Blasters, fresh[#fresh])
	-- a tier already bought (a restored save) needs no moment
	if newest and not (s.blasters.owned and s.blasters.owned[newest.id]) then
		reveal(newest)
	end
end

function BlasterReveal.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		ClientState.waitForReady()
		task.wait(2) -- after the join moments (welcome back, the stage banner) have queued
		check()
		ClientState.onChanged("highestStage", function()
			task.defer(check)
		end)
	end)
end

return BlasterReveal
