--!strict
-- The single entry script for Economy and data (ServerScriptService.Server.Data.Data).
local DataService = require(script.Parent.DataService)
local Handlers = require(script.Parent.Handlers)
local Travel = require(script.Parent.Travel)
local DevCommands = require(script.Parent.DevCommands)
local LuckService = require(script.Parent.LuckService) -- pass 11 luck tiers

DataService.start()
Handlers.start()
Travel.start()
DevCommands.start()
LuckService.start()
