--!strict
-- Preloads a short list of key UI images and sounds and reports real progress (Roblox runtime).
-- ContentProvider:PreloadAsync reports false failures in Studio, so a failed asset still counts as "done" and nothing
-- here ever blocks: the whole run is on its own thread and the caller only reads `fraction()`.

local ContentProvider = game:GetService("ContentProvider")

local UI = script.Parent.Parent:WaitForChild("UI")
local Assets = require(UI:WaitForChild("Assets"))
local Sounds = require(UI:WaitForChild("Sounds"))
local KaizenModel = require(script.Parent.KaizenModel)

local IntroLoader = {}

local KEY_IMAGES = { "coin", "glow_soft", "glow_ring", "rays_12", "shadow_soft_9s", "vignette", "banner_ribbon_9s", "sparkle_4pt", "stripes_tile", "cell_bg_radial" }
local KEY_SOUNDS = { "uiClick", "uiOpen", "uiClose", "toast", "coinTick", "coinBurst", "splatPop", "orbitWhoosh", "goalDone" }

-- Unique content ids that really exist (empty ids are art that has not been uploaded yet).
function IntroLoader.list(): { string }
	local seen: { [string]: boolean } = {}
	local out: { string } = {}
	local function add(id: string?)
		if id and Assets.isReal(id) and not seen[id] then
			seen[id] = true
			table.insert(out, id)
		end
	end
	-- the Kaizen Games intro's own pieces first, so the studio intro plays from a warm cache
	for _, id in KaizenModel.assetIds() do
		add(id)
	end
	add(Assets.ATLAS_ID)
	add(Assets.confetti.id)
	add(Assets.splat.id)
	for _, key in KEY_IMAGES do
		local e = Assets.get(key)
		add(if e then e.id else nil)
	end
	for _, key in KEY_SOUNDS do
		local id = (Sounds.ids :: any)[key]
		if type(id) == "string" and id ~= "" and not seen[id] then
			seen[id] = true
			-- a bare id string preloads as an image ("Asset type does not match"): hand over a Sound instance
			local snd = Instance.new("Sound")
			snd.SoundId = id
			table.insert(out, snd :: any)
		end
	end
	return out
end

export type Loader = { fraction: () -> number, isDone: () -> boolean, total: number }

function IntroLoader.start(): Loader
	local ids = IntroLoader.list()
	local total = #ids
	local done = 0
	local finished = total == 0
	if total > 0 then
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(ids, function(_id: string, _status: Enum.AssetFetchStatus)
					done += 1 -- success or not: a failure must never stall the bar
				end)
			end)
			done = total
			finished = true
		end)
	end
	return {
		total = total,
		fraction = function(): number
			return if total == 0 or finished then 1 else math.clamp(done / total, 0, 1)
		end,
		isDone = function(): boolean
			return finished
		end,
	}
end

return IntroLoader
