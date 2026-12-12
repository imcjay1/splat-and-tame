--!strict
-- Entry script for Social on the server: leaderboard and leaderstats, invite reward.
local LeaderboardService = require(script.Parent.LeaderboardService)
local InviteService = require(script.Parent.InviteService)

LeaderboardService.start()
InviteService.start()
