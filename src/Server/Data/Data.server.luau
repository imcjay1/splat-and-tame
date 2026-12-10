--!strict
-- The single entry script for Economy and data (ServerScriptService.Server.Data.Data).
local DataService = require(script.Parent.DataService)
local Handlers = require(script.Parent.Handlers)
local Travel = require(script.Parent.Travel)
local DevCommands = require(script.Parent.DevCommands)

DataService.start()
Handlers.start()
Travel.start()
DevCommands.start()
