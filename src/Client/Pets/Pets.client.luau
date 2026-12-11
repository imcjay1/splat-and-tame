--!strict
-- Entry script for the Pets role on the client (one entry script per role): follow rendering.
-- The Pets tab itself belongs to Interface; it talks to PetApi.
local PetController = require(script.Parent.PetController)
PetController.start()
