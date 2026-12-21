local fs = require("@lune/process")
local r = require("./" .. fs.args[1]) :: any
print(r.passed, r.failed) for _, f in r.failures do print(f) end
