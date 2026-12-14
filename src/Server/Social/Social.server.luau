--!strict
-- Entry script for Social on the server: leaderboard and leaderstats, invite reward, and (pass 9) achievements,
-- titles, profile cards and the hub leaderboards.
local LeaderboardService = require(script.Parent.LeaderboardService)
local InviteService = require(script.Parent.InviteService)
local AchievementService = require(script.Parent.AchievementService)
local HubBoards = require(script.Parent.HubBoards)

LeaderboardService.start()
InviteService.start()
AchievementService.start()
HubBoards.start()
