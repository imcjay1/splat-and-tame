--!strict
-- Entry script for Social on the server: leaderboard and leaderstats, invite reward, (pass 9) achievements, titles,
-- profile cards and the hub leaderboards, and the pass 9 boosts (Friends Together, the Kaizen Games group perk and
-- favourite prompt, codes).
local LeaderboardService = require(script.Parent.LeaderboardService)
local InviteService = require(script.Parent.InviteService)
local AchievementService = require(script.Parent.AchievementService)
local HubBoards = require(script.Parent.HubBoards)
local FriendsService = require(script.Parent.FriendsService)
local GroupPerkService = require(script.Parent.GroupPerkService)
local CodesService = require(script.Parent.CodesService)
local AloneService = require(script.Parent.AloneService)

LeaderboardService.start()
InviteService.start()
AchievementService.start()
HubBoards.start()
FriendsService.start()
GroupPerkService.start()
CodesService.start()
AloneService.start() -- pass 10: busier-server offer, server registry, life signs, alone clock
