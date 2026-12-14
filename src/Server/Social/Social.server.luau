--!strict
-- Entry script for Social on the server: leaderboard and leaderstats, invite reward, and the pass 9 boosts (Friends
-- Together, the Kaizen Games group perk and favourite prompt, codes).
local LeaderboardService = require(script.Parent.LeaderboardService)
local InviteService = require(script.Parent.InviteService)
local FriendsService = require(script.Parent.FriendsService)
local GroupPerkService = require(script.Parent.GroupPerkService)
local CodesService = require(script.Parent.CodesService)

LeaderboardService.start()
InviteService.start()
FriendsService.start()
GroupPerkService.start()
CodesService.start()
