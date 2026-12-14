--!strict
-- Writes the model's own reach minutes on the live Config (Pacing.averageReach, typical player) as JSON, so
-- tools/sim/apply_tune9.py --reach can record what the tuned gates really give: rewards are shares of the NEXT gate,
-- so the tuner's in-flight numbers drift a little from the final config's.
--   lune run tests/lib/pacing_reach9.luau /tmp/reach9.json
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Pacing = require("./pacing")
local Stages = require("../../src/Shared/Config/Stages") :: { any }

local reach = Pacing.averageReach(Stages, Pacing.TYPICAL)
local out: { [string]: number } = {}
for order, m in reach do
	out[Stages[order].id] = math.floor(m * 10 + 0.5) / 10
end
fs.writeFile(process.args[1], serde.encode("json", { reach = out }))
print("wrote " .. process.args[1])
