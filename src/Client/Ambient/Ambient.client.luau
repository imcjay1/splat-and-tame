--!strict
-- Entry script for the island ambience (one entry script per role folder): lighting, sky and cloud sea first,
-- then the particle ambience. Both follow AmbientZone (CurrentStage, Config bounds as fallback).
local IslandLighting = require(script.Parent.IslandLighting)
local AmbientController = require(script.Parent.AmbientController)
IslandLighting.start()
AmbientController.start()
