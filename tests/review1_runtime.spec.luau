--!strict
-- Review 1 (pre-Studio runtime review, 12 Dec): the egg stand buy check, its failure toast, and every Notify key the
-- server sends having something the client shows.
local fs = require("@lune/fs")
local t = require("./lib/t")
local Copy = require("../src/Client/UI/Copy")

local function srcFiles(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			srcFiles(p, out)
		elseif string.match(name, "%.luau$") then
			table.insert(out, p)
		end
	end
end

t.test("BuyEgg TooFar shows a toast (it failed silently before)", function()
	local key = Copy.codeToKey.TooFar
	t.ok(key ~= nil, "codeToKey.TooFar")
	t.ok(Copy.toast(key :: string) ~= nil, "toast for TooFar")
end)

t.test("BuyEgg accepts any egg stand, not only the bought slot's pedestal", function()
	-- The Eggs panel any pedestal opens sells every slot, and the hub pedestals stand up to 36 studs apart.
	local s = fs.readFile("src/Server/Data/Handlers.luau")
	local a = string.find(s, "local function nearEggStand", 1, true)
	t.ok(a ~= nil, "nearEggStand present")
	local b = string.find(s, "\nend\n", a :: number, true)
	local body = string.sub(s, a :: number, b :: number)
	t.ok(string.find(body, 'GetAttribute("Slot")', 1, true) == nil, "no per-slot filter")
	t.ok(string.find(body, "World.EggStandBuyRadius", 1, true) ~= nil, "radius still checked")
end)

t.test("every Notify key the server sends has a toast or a client special case", function()
	-- NotifyPrep turns these into a banner or a panel instead of a toast.
	local special = { StageFirstEntry = true, OfflineEarnings = true, IslandUnlockOffer = true }
	local keys: { [string]: string } = {}
	local files = {}
	srcFiles("src/Server", files)
	for _, p in files do
		local s = fs.readFile(p)
		for key in string.gmatch(s, 'Net%.fire%(%s*"Notify"%s*,%s*[%w_.]+%s*,%s*"([%w_]+)"') do
			keys[key] = p
		end
		for key in string.gmatch(s, '%f[%w_]notify%(%s*[%w_]+%s*,%s*"([%w_]+)"') do
			keys[key] = p
		end
	end
	-- Chests forwards these claim codes as Notify keys (TOAST_CODES in World/Chests)
	local chests = fs.readFile("src/Server/World/Chests.luau")
	local codes = string.match(chests, "TOAST_CODES[^=]*=%s*(%b{})")
	t.ok(codes ~= nil, "Chests TOAST_CODES found")
	for key in string.gmatch(codes :: string, "([%w_]+)%s*=%s*true") do
		keys[key] = "src/Server/World/Chests.luau"
	end
	local n = 0
	for key, from in keys do
		n += 1
		t.ok(special[key] or Copy.toast(key) ~= nil, key .. " (sent by " .. from .. ") has no Copy.toasts entry")
	end
	t.ok(n >= 15, "found the server's Notify keys (" .. n .. ")")
end)

return t.finish()
