--!strict
-- Species added by the 80-stage world (world spec 4.3) whose model and icon are not in yet. Tests that
-- demand an icon (or a model) for every creature skip these ids. The art lead deletes an id here in
-- the same change that adds its icon to Config/Icons.luau; config.spec checks the list stays honest
-- (every id is a real creature that still has no icon).
return {
	Hopsprout = true, Pebblit = true, Burrowpup = true, Mossloth = true, Bloomtrunk = true,
	Jellybob = true, Mallowseal = true, Swirlpus = true, Sugarsphinx = true,
	Glintpip = true, Spiralshell = true, Lanternfin = true, Geodeback = true,
	Zapwing = true, Rumblecrab = true, Gustfin = true, Thunderback = true,
}
