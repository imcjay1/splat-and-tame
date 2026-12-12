--!strict
-- QA round 2 source guards for runtime-only fixes the pure tests cannot reach.
local t = require("./lib/t")
local fs = require("@lune/fs")

local function read(path: string): string
	return fs.readFile(path)
end

t.test("no client code asks an unparented part for GetJoints (it warns and returns nothing)", function()
	for _, path in { "src/Client/Pets/PetModel.luau", "src/Client/Blaster/CreatureFx.luau" } do
		for line in string.gmatch(read(path), "[^\n]+") do
			if not string.match(line, "^%s*%-%-") then
				t.eq(string.find(line, "GetJoints", 1, true), nil, path)
			end
		end
	end
end)

t.test("bounce pads: the server hands the launch to the owning client instead of writing the velocity", function()
	local server = read("src/Server/World/BouncePads.luau")
	t.ok(string.find(server, 'Net.fire("BounceLaunch"', 1, true) ~= nil)
	t.eq(string.find(server, "AssemblyLinearVelocity =", 1, true), nil)
	local client = read("src/Client/World/BounceClient.luau")
	t.ok(string.find(client, 'Net.onEvent("BounceLaunch"', 1, true) ~= nil)
	t.ok(string.find(client, "RunService.Stepped", 1, true) ~= nil)
	t.ok(string.find(read("src/Client/World/World.client.luau"), "BounceClient", 1, true) ~= nil)
	local remotes = require("../src/Shared/Contracts/Remotes") :: any
	t.eq(remotes.BounceLaunch.dir, "S2C")
	t.eq(remotes.BounceLaunch.args[1].type, "Vector3")
end)

return t.finish()
