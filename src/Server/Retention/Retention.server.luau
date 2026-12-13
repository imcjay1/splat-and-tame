--!strict
-- Entry script for the Retention role on the server (pass 4): feature gating, then the retention loop.
local UnlockService = require(script.Parent.UnlockService)
local RetentionService = require(script.Parent.RetentionService)

UnlockService.start()
RetentionService.start()
