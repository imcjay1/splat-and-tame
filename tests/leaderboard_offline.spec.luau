--!strict
-- Leaderboard in Studio without DataStore access (12 Dec): one probe, then quiet.
local t = require("./lib/t")
local fs = require("@lune/fs")
local Logic = require("../src/Server/Social/LeaderboardLogic")

t.test("only Studio probes, and only once", function()
	t.eq(Logic.shouldProbe(true, false), true)
	t.eq(Logic.shouldProbe(true, true), false)
	t.eq(Logic.shouldProbe(false, false), false)
	t.eq(Logic.shouldProbe(false, true), false)
end)

t.test("offline boards idle for an hour and say why", function()
	t.ok(Logic.OFFLINE_RETRY >= 600)
	t.ok(string.find(Logic.OFFLINE_NOTE, "Studio") ~= nil)
	t.ok(not string.find(string.lower(Logic.OFFLINE_NOTE), "bot"))
end)

t.test("service: offline stops store calls, and nameOf is declared before buildBoard", function()
	local src = fs.readFile("src/Server/Social/LeaderboardService.luau")
	t.ok(string.find(src, "if offline then\n\t\treturn nil", 1, true) ~= nil, "getStore returns nil when offline")
	local decl = string.find(src, "local nameOf: (number) -> string", 1, true)
	local build = string.find(src, "local function buildBoard", 1, true)
	t.ok(decl ~= nil and build ~= nil and (decl :: number) < (build :: number))
	t.ok(string.find(src, "Logic.OFFLINE_RETRY", 1, true) ~= nil)
end)

return t.finish()
