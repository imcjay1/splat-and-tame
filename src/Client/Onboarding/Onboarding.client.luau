--!strict
-- Entry script for the Onboarding role on the client (one entry script per role). The flow starts right after the
-- Kaizen intro hands over (IntroSignal); the server decides the step.
local Director = require(script.Parent.Director)
Director.start()
