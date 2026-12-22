--!strict
-- Entry script for the World systems role (one entry script per role).
local WorldService = require(script.Parent.WorldService)
WorldService.start()
require(script.Parent.StagePersist).start()
