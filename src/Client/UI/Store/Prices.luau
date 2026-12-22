--!strict
-- Live prices. A Robux price differs by region and for Plus members, so the store never shows the number in
-- Config.Products: it shows what Roblox says this player pays. nil = not known yet (the button says so and cannot be
-- pressed). In Studio with StoreDevOpen on, an item without a Roblox id uses its Config price, to look at the shop.

local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local Deps = require(script.Parent.Parent.Deps)

local Prices = {}

local FRESH_SECONDS = 600 -- asked again after this, when the store is opened
local TRIES = 3

local known: { [string]: number } = {}
local at: { [string]: number } = {}
local asking: { [string]: boolean } = {}
local trouble: { [string]: string } = {} -- "failed" | "off" (not on sale on Roblox): why there is no price
local listeners: { [any]: () -> () } = {}
local queued = false

function Prices.devOpen(): boolean
	return RunService:IsStudio() and workspace:GetAttribute("StoreDevOpen") == true
end

function Prices.get(id: string): number?
	if known[id] ~= nil then
		return known[id]
	end
	local p = Deps.Config.ProductById[id]
	if p ~= nil and p.robloxId <= 0 and Prices.devOpen() then
		return p.priceRobux
	end
	return nil
end

-- Why an item has no price: nil = still asking, "failed" = Roblox did not answer, "off" = not on sale there.
function Prices.trouble(id: string): string?
	return trouble[id]
end

-- Every price known now, for StoreView.paintbox.
function Prices.all(): { [string]: number }
	local out: { [string]: number } = {}
	for _, p in Deps.Config.Products do
		local v = Prices.get(p.id)
		if v ~= nil then
			out[p.id] = v
		end
	end
	return out
end

-- One redraw for a burst of answers.
local function tell()
	if queued then
		return
	end
	queued = true
	task.delay(0.15, function()
		queued = false
		for _, fn in table.clone(listeners) do
			task.spawn(fn)
		end
	end)
end

local function ask(p: any, force: boolean?)
	if asking[p.id] or p.robloxId <= 0 or p.retired == true then
		return
	end
	-- a failure rests too: every redraw of the store asks, and an answer redraws the store
	if trouble[p.id] ~= nil and force ~= true and os.clock() - (at[p.id] or 0) < FRESH_SECONDS then
		return
	end
	if known[p.id] ~= nil and os.clock() - (at[p.id] or 0) < FRESH_SECONDS then
		return
	end
	asking[p.id] = true
	if trouble[p.id] ~= nil then
		trouble[p.id] = nil
		tell() -- asked again: the button says so
	end
	task.spawn(function()
		local why = "failed"
		for attempt = 1, TRIES do
			local infoType = if p.kind == "Pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
			local ok, info = pcall(function()
				return (MarketplaceService :: any):GetProductInfoAsync(p.robloxId, infoType)
			end)
			if not ok then
				ok, info = pcall(function() -- the older name of the same call
					return MarketplaceService:GetProductInfo(p.robloxId, infoType)
				end)
			end
			local price = if ok and type(info) == "table" then (info :: any).PriceInRobux else nil
			if type(price) == "number" and price > 0 then
				why = ""
				local changed = known[p.id] ~= price
				known[p.id], at[p.id] = price, os.clock()
				if changed then
					tell()
				end
				break
			end
			if ok and type(info) == "table" and (info :: any).IsForSale == false then
				why = "off"
				break
			end
			task.wait(attempt * 2)
		end
		asking[p.id] = nil
		if why ~= "" and known[p.id] == nil then
			trouble[p.id], at[p.id] = why, os.clock()
			tell()
		end
	end)
end

-- Asks for the given items (nil = everything). Safe to call on every redraw. force: the player tapped "try again".
function Prices.load(ids: { string }?, force: boolean?)
	if ids ~= nil then
		for _, id in ids do
			local p = Deps.Config.ProductById[id]
			if p ~= nil then
				ask(p, force)
			end
		end
		return
	end
	for _, p in Deps.Config.Products do
		ask(p)
	end
end

-- key: whoever listens (one function each). nil removes it.
function Prices.onChanged(key: any, fn: (() -> ())?)
	listeners[key] = fn :: any
end

return Prices
