--!strict
-- Entry script for the Retention role on the server (pass 4): feature gating, then the retention loop.
local UnlockService = require(script.Parent.UnlockService)
local RetentionService = require(script.Parent.RetentionService)
-- pass 9: playtime gifts, the free daily spin, server events
local SessionService = require(script.Parent.SessionService)

UnlockService.start()
RetentionService.start()
SessionService.start()
