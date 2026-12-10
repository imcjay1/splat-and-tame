--!strict
-- The single entry script for Monetisation and analytics (ServerScriptService.Server.Commerce.Commerce; the module is CommerceService).
-- It also starts the Analytics module, which lives in its own folder but belongs to this role.
-- Analytics starts first so its bus subscriptions exist before Commerce emits PurchaseGranted.
local AnalyticsService = require(script.Parent.Parent.Analytics.AnalyticsService)
local Commerce = require(script.Parent.CommerceService)

AnalyticsService.start()
Commerce.start()
