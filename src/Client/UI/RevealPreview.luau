--!strict
-- Dev only: play any animal's unlock moment at any rank without taming anything. Nothing is saved, granted or sent.
--
--   RevealPreview.play(creatureId, rarity, isNew, opts?)
--     creatureId  "PuffBun", "Moonmoth" ...     rarity  "Common" .. "Secret"; nil = the pet's own
--     isNew       true (default): the full first-catch moment; false: the short "+1" a repeat gets
--     opts        { finish = "WetPaint", jackpot = true, guaranteed = true, penFull = true, tier = "Gold" }
--   RevealPreview.all(isNew?)      one animal of every rank, Common to Secret, one after another
--
-- In Studio, in Play, from the CLIENT command bar or an MCP script (that code has its own copies of our modules, so it
-- passes the request to the running game through an attribute on the player):
--   require(game.Players.LocalPlayer.PlayerScripts.Client.UI.RevealPreview).play("Moonmoth", "Mythic", true)
-- or with no require at all:
--   game.Players.LocalPlayer:SetAttribute("RevealPreview", "Moonmoth|Mythic|new|1")
-- (creature|rarity|new or repeat|any number, changed each time so the same one can be asked for twice)
-- Does nothing outside Studio.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local RevealPreview = {}

RevealPreview.ATTRIBUTE = "RevealPreview"
RevealPreview.SAMPLES = { "PuffBun", "Mudlet", "Emberbrush", "Glimmerhorn", "Palettail", "Moonmoth", "DawnPhoenix" }

local live = false -- true in the game's own copy of this module (start has run)
local n = 0

local function show(creatureId: string, rarity: string?, isNew: boolean, o: any)
	local Deps = require(script.Parent.Deps)
	local def = Deps.Config.CreatureById[creatureId]
	if not def then
		warn("RevealPreview: no creature called " .. creatureId)
		return
	end
	local rarityId = rarity or def.rarity
	local row = Deps.Config.RarityById[rarityId]
	if not row then
		warn("RevealPreview: no rarity called " .. tostring(rarityId))
		return
	end
	n += 1
	local result = {
		preview = true, uid = "preview:" .. n .. ":" .. tostring(os.clock()), creatureId = creatureId, rarity = rarityId, finish = o.finish or "None",
		oddsOneIn = ({ 2, 4, 10, 25, 125, 5000, 250000 })[row.rank], luckMultiplier = 1, isNewToIndex = isNew, isNewFinish = o.finish ~= nil,
		penFull = o.penFull == true, incomePerSecond = def.incomePerSecond, source = o.source or "Tag", guaranteed = o.guaranteed == true,
		jackpot = o.jackpot == true, tier = o.tier or "Normal", tierForced = o.jackpot == true,
		firstKind = if isNew then "species" else nil, revealScale = "full",
	}
	if isNew or o.jackpot then
		(require(script.Parent.Cinematics) :: any).play(result, true)
	end
	local PetPopup = require(script.Parent.PetPopup) :: any
	if result.tier ~= "Normal" then
		local spec = (require(script.Parent.LuckSpin) :: any).specFor(result)
		if spec then
			PetPopup.show(spec)
		end
	elseif not isNew and not o.jackpot then
		PetPopup.show({ kind = "caught", uid = result.uid, creatureId = creatureId, colour = row.colour, rank = row.rank })
	end
end

function RevealPreview.play(creatureId: string, rarity: string?, isNew: boolean?, opts: any?)
	if not RunService:IsStudio() then
		return
	end
	local new = isNew ~= false
	if live then
		show(creatureId, rarity, new, opts or {})
		return
	end
	n += 1
	local me = Players.LocalPlayer
	if not me then
		warn("RevealPreview: run this on the client, in Play")
		return
	end
	me:SetAttribute(RevealPreview.ATTRIBUTE, table.concat({
		creatureId, rarity or "", if new then "new" else "repeat", tostring(os.clock()) .. ":" .. n, HttpService:JSONEncode(opts or {}),
	}, "|"))
end

function RevealPreview.all(isNew: boolean?)
	for _, id in RevealPreview.SAMPLES do
		RevealPreview.play(id, nil, isNew)
		task.wait(if isNew == false then 2.5 else 0.2) -- new ones queue behind each other by themselves
	end
end

-- Run once by the game (Fx/RareSet.client): listens for requests from other script contexts.
function RevealPreview.start()
	if live or not RunService:IsStudio() then
		return
	end
	live = true
	local me = Players.LocalPlayer
	me:GetAttributeChangedSignal(RevealPreview.ATTRIBUTE):Connect(function()
		local v = me:GetAttribute(RevealPreview.ATTRIBUTE)
		if type(v) ~= "string" or v == "" then
			return
		end
		local f = string.split(v, "|")
		local opts = {}
		if f[5] then
			local ok, o = pcall(HttpService.JSONDecode, HttpService, f[5])
			opts = if ok and type(o) == "table" then o else {}
		end
		show(f[1], if f[2] and f[2] ~= "" then f[2] else nil, f[3] ~= "repeat", opts)
	end)
	-- Studio only: open any panel from another script context to look at it: "pets", "shop|3" (tab), "" closes
	me:GetAttributeChangedSignal("PanelPreview"):Connect(function()
		local v = me:GetAttribute("PanelPreview")
		if type(v) ~= "string" then
			return
		end
		local Panels = require(script.Parent.Panels) :: any
		local f = string.split(v, "|")
		Panels.close(true)
		if f[1] ~= "" then
			local HudSlots = require(script.Parent.HudSlots) :: any
			if HudSlots.get(f[1]) then
				HudSlots.activate(f[1])
			else
				Panels.open(f[1])
			end
			if tonumber(f[2]) then
				Panels.setTab(tonumber(f[2]))
			end
		end
	end)
end

return RevealPreview
