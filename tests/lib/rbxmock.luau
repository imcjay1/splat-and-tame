--!nocheck
-- Pass 11 QA2: a headless Roblox runtime for rendering client UI modules under Lune (no Studio). Instances are
-- permissive fakes (properties stored, events are inert signals, Absolute* read the offset size); datatypes and
-- Enum come from @lune/roblox; `script`, `game` and `require` follow the Rojo tree (default.project.json):
-- ReplicatedStorage.Shared = src/Shared, StarterPlayerScripts.Client = src/Client.
--
--   local M = require("./lib/rbxmock")
--   local env = M.new()
--   local Map = env.require("src/Client/UI/Panels/Map.luau")
--   local root = env.Instance.new("ScrollingFrame")
--   Map.render(root, api, nil)
--   env.find(root, "Node1")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local M = {}

-- property names and types from the Roblox reflection database, so a write Roblox would refuse fails here too
local db = roblox.getReflectionDatabase()
local propCache: { [string]: { [string]: string | false } } = {}
local function propType(className: string, prop: string): string? | false
	local cc = propCache[className]
	if not cc then
		cc = {}
		propCache[className] = cc
	end
	local hit = cc[prop]
	if hit ~= nil then
		return hit
	end
	local cls = db:GetClass(className)
	if not cls then
		cc[prop] = false
		return false -- unknown class (a mock-only one): no check
	end
	local found: string? = nil
	while cls do
		local pr = cls.Properties[prop]
		if pr then
			found = tostring(pr.Datatype)
			break
		end
		cls = if cls.Superclass then db:GetClass(cls.Superclass) else nil
	end
	cc[prop] = found or "?missing"
	return found or "?missing"
end

local NUM = { Float = true, Double = true, Int = true, Int32 = true, Int64 = true }
local function checkWrite(className: string, prop: string, v: any)
	if type(v) == "function" or string.sub(prop, 1, 1) == "_" then
		return -- mock wiring (a service method)
	end
	local t = propType(className, prop)
	if t == false then
		return
	end
	if t == "?missing" then
		error(string.format("rbxmock: %s has no property '%s'", className, prop), 3)
	end
	local ty = t :: string
	local ok = true
	if v == nil then
		ok = true
	elseif NUM[ty] then
		ok = type(v) == "number"
	elseif ty == "Bool" then
		ok = type(v) == "boolean"
	elseif ty == "String" then
		ok = type(v) == "string"
	elseif ty == "Content" then
		ok = type(v) == "string" or typeof(v) == "Content"
	elseif ty == "UDim2" or ty == "UDim" or ty == "Vector2" or ty == "Vector3" or ty == "Color3" or ty == "Font" then
		ok = typeof(v) == ty
	elseif string.sub(ty, 1, 5) == "Enum." then
		ok = typeof(v) == "EnumItem" and string.find(tostring(v), ty .. ".", 1, true) ~= nil
	end
	if not ok then
		error(string.format("rbxmock: %s.%s wants %s, got %s (%s)", className, prop, ty, typeof(v), tostring(v)), 3)
	end
end
M.checkWrite = checkWrite

local SIGNAL_NAMES = {
	Activated = true, Destroying = true, MouseButton1Click = true, MouseButton1Down = true, MouseButton1Up = true,
	MouseEnter = true, MouseLeave = true, Changed = true, InputBegan = true, InputEnded = true, InputChanged = true,
	ChildAdded = true, ChildRemoved = true, DescendantAdded = true, DescendantRemoving = true, AncestryChanged = true,
	Completed = true, Heartbeat = true, RenderStepped = true, Stepped = true, PlayerAdded = true, PlayerRemoving = true,
	CharacterAdded = true, AttributeChanged = true, Triggered = true, PromptShown = true, PromptHidden = true,
	FocusLost = true, Touched = true, TouchEnded = true, Event = true, OnClientEvent = true, OnServerEvent = true,
	TouchTap = true, TouchStarted = true, TouchPinch = true, TouchPan = true, LastInputTypeChanged = true,
	PromptSetFavoriteCompleted = true, ViewportSize = true, MouseWheelForward = true, MouseWheelBackward = true,
	InputObject = true, SelectionGained = true, SelectionLost = true, Died = true, Ended = true, Played = true,
}

-- Pass 11 summary11: a signal keeps its handlers so a test can press a button (`sig:_fire(...)`, or
-- `env.fire(inst, "Activated")`); nothing fires on its own.
local function signal()
	local s = {}
	local fns = {}
	function s.Connect(_self, fn)
		local conn = { Connected = true }
		fns[conn] = fn
		function conn.Disconnect(self)
			self.Connected = false
			fns[self] = nil
		end
		return conn
	end
	s.Once = s.Connect
	function s._fire(_self, ...)
		local list = {}
		for c, fn in fns do
			table.insert(list, { c, fn })
		end
		for _, e in list do
			if e[1].Connected then
				e[2](...)
			end
		end
	end
	function s.Wait(_self)
		return nil
	end
	return s
end

function M.new(root: string?)
	local ROOT = root or "."
	local env = {}
	local created = {}
	env.created = created
	env.warnings = {}

	local newInst
	local instMeta = {}
	local function data(i)
		return rawget(i, "__d")
	end

	local function isA(className: string, want: string): boolean
		if className == want or want == "Instance" then
			return true
		end
		local gui = { Frame = true, TextLabel = true, TextButton = true, ImageLabel = true, ImageButton = true, ScrollingFrame = true, TextBox = true, ViewportFrame = true, CanvasGroup = true }
		if want == "GuiObject" or want == "GuiBase2d" then
			return gui[className] == true
		end
		if want == "GuiButton" then
			return className == "TextButton" or className == "ImageButton"
		end
		if want == "BasePart" then
			return className == "Part" or className == "MeshPart" or className == "WedgePart"
		end
		if want == "LuaSourceContainer" then
			return className == "ModuleScript" or className == "LocalScript" or className == "Script"
		end
		return false
	end

	local methods = {}
	function methods.IsA(self, c)
		return isA(data(self).ClassName, c)
	end
	function methods.GetChildren(self)
		local d = data(self)
		if d.__lazy then
			d.__lazy(self)
		end
		local out = {}
		for _, c in d.__children do
			table.insert(out, c)
		end
		return out
	end
	function methods.GetDescendants(self)
		local out = {}
		local function walk(n)
			for _, c in methods.GetChildren(n) do
				table.insert(out, c)
				walk(c)
			end
		end
		walk(self)
		return out
	end
	function methods.FindFirstChild(self, name, recursive)
		for _, c in methods.GetChildren(self) do
			if data(c).Name == name then
				return c
			end
		end
		if recursive then
			for _, c in methods.GetChildren(self) do
				local f = methods.FindFirstChild(c, name, true)
				if f then
					return f
				end
			end
		end
		return nil
	end
	function methods.FindFirstChildOfClass(self, cn)
		for _, c in methods.GetChildren(self) do
			if data(c).ClassName == cn then
				return c
			end
		end
		return nil
	end
	methods.FindFirstChildWhichIsA = function(self, cn)
		for _, c in methods.GetChildren(self) do
			if isA(data(c).ClassName, cn) then
				return c
			end
		end
		return nil
	end
	function methods.WaitForChild(self, name)
		local c = methods.FindFirstChild(self, name)
		if not c then
			-- would wait in Roblox (a runtime-made folder or remote): hand back an empty one
			c = newInst(if data(self).Name == "Remotes" then "RemoteEvent" else "Folder")
			c.Name = name
			c.Parent = self
		end
		return c
	end
	function methods.FindFirstAncestor(self, name)
		local p = data(self).Parent
		while p do
			if data(p).Name == name then
				return p
			end
			p = data(p).Parent
		end
		return nil
	end
	function methods.FindFirstAncestorWhichIsA(self, cn)
		local p = data(self).Parent
		while p do
			if isA(data(p).ClassName, cn) then
				return p
			end
			p = data(p).Parent
		end
		return nil
	end
	function methods.IsDescendantOf(self, other)
		local p = data(self).Parent
		while p do
			if p == other then
				return true
			end
			p = data(p).Parent
		end
		return false
	end
	function methods.Destroy(self)
		self.Parent = nil
		data(self).__destroyed = true
	end
	function methods.ClearAllChildren(self)
		for _, c in methods.GetChildren(self) do
			methods.Destroy(c)
		end
	end
	function methods.GetAttribute(self, k)
		return data(self).__attrs[k]
	end
	function methods.SetAttribute(self, k, v)
		data(self).__attrs[k] = v
	end
	function methods.GetAttributes(self)
		return table.clone(data(self).__attrs)
	end
	function methods.GetPropertyChangedSignal(_self, _k)
		return signal()
	end
	function methods.GetAttributeChangedSignal(_self, _k)
		return signal()
	end
	function methods.Clone(self)
		local c = newInst(data(self).ClassName)
		for k, v in data(self) do
			if string.sub(k, 1, 2) ~= "__" and k ~= "Parent" then
				data(c)[k] = v
			end
		end
		return c
	end
	function methods.GetFullName(self)
		local parts = {}
		local n = self
		while n do
			table.insert(parts, 1, data(n).Name)
			n = data(n).Parent
		end
		return table.concat(parts, ".")
	end
	function methods.GetPivot(_self)
		return roblox.CFrame.new()
	end
	function methods.Fire() end
	function methods.FireServer() end
	function methods.InvokeServer() end
	function methods.Play() end
	function methods.Stop() end
	function methods.GetTextSize() -- TextService
		return roblox.Vector2.new(50, 14)
	end

	local function absSize(self)
		local d = data(self)
		if d.ClassName == "ScreenGui" or d.ClassName == "PlayerGui" then
			return env.viewport or roblox.Vector2.new(1280, 720)
		end
		local s = d.Size
		local vp = env.viewport or roblox.Vector2.new(1280, 720)
		local parentW, parentH = vp.X, vp.Y
		local p = d.Parent
		if p and data(p).Size then
			local ps = absSize(p)
			parentW, parentH = ps.X, ps.Y
		end
		if typeof(s) == "UDim2" then
			return roblox.Vector2.new(s.X.Offset + s.X.Scale * parentW, s.Y.Offset + s.Y.Scale * parentH)
		end
		return roblox.Vector2.new(parentW, parentH)
	end

	instMeta.__index = function(self, k)
		local d = data(self)
		if k == "Parent" then
			return d.Parent
		end
		local v = d[k]
		if v ~= nil then
			return v
		end
		if methods[k] then
			return methods[k]
		end
		if SIGNAL_NAMES[k] then
			local s = signal()
			d[k] = s
			return s
		end
		if k == "AbsoluteSize" then
			return absSize(self)
		end
		if k == "AbsolutePosition" or k == "AbsoluteContentSize" or k == "AbsoluteCanvasSize" or k == "CanvasPosition" or k == "TextBounds" then
			return roblox.Vector2.new(0, 0)
		end
		-- a child by name (Roblox lets `inst.Child` index children)
		local c = methods.FindFirstChild(self, k)
		if c then
			return c
		end
		return nil
	end
	instMeta.__newindex = function(self, k, v)
		local d = data(self)
		if k == "Parent" then
			local old = d.Parent
			if old then
				local ch = data(old).__children
				for i, c in ch do
					if c == self then
						table.remove(ch, i)
						break
					end
				end
			end
			d.Parent = v
			if v then
				table.insert(data(v).__children, self)
			end
			return
		end
		if d.__strict then
			checkWrite(d.ClassName, k, v)
		end
		d[k] = v
	end
	instMeta.__tostring = function(self)
		return data(self).Name
	end

	newInst = function(className: string, parent: any?)
		local d = { ClassName = className, Name = className, __children = {}, __attrs = {}, Visible = true }
		-- UI instances made by game code are checked against the reflection database
		d.__strict = env.strict ~= false and db:GetClass(className) ~= nil and string.sub(className, 1, 2) ~= "" and (string.find(className, "^UI") ~= nil or string.find(className, "Frame$") ~= nil or string.find(className, "Label$") ~= nil or string.find(className, "Button$") ~= nil or className == "CanvasGroup" or className == "BillboardGui" or className == "ScreenGui")
		local i = setmetatable({ __d = d }, instMeta)
		table.insert(created, i)
		if parent then
			i.Parent = parent
		end
		return i
	end
	env.Instance = { new = newInst }
	env.data = data

	---------------------------------------------------------------- the file tree as instances
	local modules = {}
	local function fileTree(name: string, dir: string, className: string?)
		local inst = newInst(className or "Folder")
		inst.Name = name
		do
			local self = inst
			for _, e in fs.readDir(dir) do
				local p = dir .. "/" .. e
				if fs.isDir(p) then
					if fs.isFile(p .. "/init.luau") then
						local m = fileTree(e, p, "ModuleScript")
						data(m).__path = p .. "/init.luau"
						m.Parent = self
					else
						fileTree(e, p).Parent = self
					end
				elseif e ~= "init.luau" then
					local base, kind = string.match(e, "^(.-)%.(%a+)%.luau$")
					if base and (kind == "client" or kind == "server") then
						local s = newInst(if kind == "client" then "LocalScript" else "Script")
						s.Name = base
						data(s).__path = p
						s.Parent = self
					else
						local b = string.match(e, "^(.-)%.luau$")
						if b then
							local m = newInst("ModuleScript")
							m.Name = b
							data(m).__path = p
							m.Parent = self
						end
					end
				end
			end
		end
		return inst
	end

	---------------------------------------------------------------- services
	local game = newInst("DataModel")
	game.Name = "game"
	env.game = game
	local services = {}
	local RS = newInst("ReplicatedStorage", game)
	RS.Name = "ReplicatedStorage"
	fileTree("Shared", ROOT .. "/src/Shared").Parent = RS
	services.ReplicatedStorage = RS
	local SPS = newInst("StarterPlayerScripts", game)
	local client = fileTree("Client", ROOT .. "/src/Client")
	client.Parent = SPS
	env.client = client

	local localPlayer = newInst("Player")
	localPlayer.Name = "Tester"
	localPlayer.UserId = 1
	localPlayer.PlayerGui = newInst("PlayerGui", localPlayer)
	local Players = newInst("Players", game)
	Players.LocalPlayer = localPlayer
	function Players.GetPlayers()
		return { localPlayer }
	end
	services.Players = Players
	local Workspace = newInst("Workspace", game)
	local cam = newInst("Camera", Workspace)
	cam.ViewportSize = roblox.Vector2.new(1280, 720)
	cam.CFrame = roblox.CFrame.new()
	Workspace.CurrentCamera = cam
	services.Workspace = Workspace
	game.Workspace = Workspace
	function game.GetService(_self, n)
		local s = services[n]
		if not s then
			s = newInst(n, game)
			s.Name = n
			services[n] = s
			if n == "TweenService" then
				function s.Create(_s, inst, _info, props)
					local tw = newInst("Tween")
					function tw.Play()
						for k, v in props do
							inst[k] = v
						end
					end
					function tw.Cancel() end
					function tw.Pause() end
					return tw
				end
			elseif n == "RunService" then
				function s.IsStudio()
					return true
				end
				function s.IsClient()
					return true
				end
				function s.IsServer()
					return false
				end
				function s.BindToRenderStep() end
				function s.UnbindFromRenderStep() end
			elseif n == "UserInputService" then
				s.TouchEnabled = false
				s.KeyboardEnabled = true
				s.MouseEnabled = true
				s.GamepadEnabled = false
				function s.GetLastInputType()
					return roblox.Enum.UserInputType.MouseButton1
				end
				function s.GetConnectedGamepads()
					return {}
				end
				function s.GetMouseLocation()
					return roblox.Vector2.new(0, 0)
				end
			elseif n == "CollectionService" then
				function s.GetTagged()
					return {}
				end
				function s.GetInstanceAddedSignal()
					return signal()
				end
				function s.GetInstanceRemovedSignal()
					return signal()
				end
				function s.HasTag()
					return false
				end
			elseif n == "ContextActionService" then
				-- bound actions are kept so a test can press them: env.actions[name](name, Begin, input)
				env.actions = env.actions or {}
				function s.BindActionAtPriority(_s, name, fn)
					env.actions[name] = fn
				end
				function s.BindAction(_s, name, fn)
					env.actions[name] = fn
				end
				function s.UnbindAction(_s, name)
					env.actions[name] = nil
				end
			elseif n == "GuiService" then
				function s.GetGuiInset()
					return roblox.Vector2.new(0, 58), roblox.Vector2.new(0, 0)
				end
			elseif n == "ContentProvider" then
				function s.PreloadAsync() end
			elseif n == "SoundService" then
				function s.PlayLocalSound() end
			end
		end
		return s
	end
	game.PlaceId = 0
	game.JobId = ""

	---------------------------------------------------------------- require
	local function loadModule(inst)
		local cached = modules[inst]
		if cached ~= nil then
			return cached.value
		end
		local path = data(inst).__path
		if not path then
			error("rbxmock: require of a non-module " .. methods.GetFullName(inst))
		end
		local src = fs.readFile(path)
		local fenv
		local function req(x)
			if type(x) == "table" and rawget(x, "__d") then
				return loadModule(x)
			end
			return require(x)
		end
		fenv = setmetatable({
			script = inst, game = game, workspace = Workspace, require = req, Instance = env.Instance,
			typeof = function(v)
				if type(v) == "table" and rawget(v, "__d") then
					return "Instance"
				end
				return typeof(v)
			end,
			warn = function(...)
				local parts = {}
				for _, a in { ... } do
					table.insert(parts, tostring(a))
				end
				table.insert(env.warnings, table.concat(parts, " "))
			end,
			tick = os.clock, time = os.clock, elapsedTime = os.clock,
			task = {
				spawn = function(f, ...)
					if type(f) == "function" then
						local co = coroutine.create(f)
						local ok, e = coroutine.resume(co, ...)
						if not ok then
							table.insert(env.warnings, "task.spawn error: " .. tostring(e))
						end
					end
				end,
				defer = function() end,
				-- inert unless a test sets env.runDelays (then the function runs at once, synchronously)
				delay = function(_t, f, ...)
					if env.runDelays and type(f) == "function" then
						f(...)
					end
				end,
				wait = function()
					if coroutine.isyieldable() then
						coroutine.yield()
					end
					return 0
				end,
				cancel = function() end,
			},
			UDim2 = roblox.UDim2, UDim = roblox.UDim, Vector2 = roblox.Vector2, Vector3 = roblox.Vector3, Color3 = roblox.Color3,
			ColorSequence = roblox.ColorSequence, ColorSequenceKeypoint = roblox.ColorSequenceKeypoint, NumberSequence = roblox.NumberSequence,
			NumberSequenceKeypoint = roblox.NumberSequenceKeypoint, NumberRange = roblox.NumberRange, Enum = roblox.Enum, Font = roblox.Font,
			CFrame = roblox.CFrame, Rect = roblox.Rect, BrickColor = roblox.BrickColor, Ray = roblox.Ray, PhysicalProperties = roblox.PhysicalProperties,
			TweenInfo = { new = function(...)
				return { ... }
			end },
			Random = { new = function()
				return {
					NextNumber = function(_r, a, b)
						a, b = a or 0, b or 1
						return a + math.random() * (b - a)
					end,
					NextInteger = function(_r, a, b)
						return math.random(a, b)
					end,
				}
			end },
			RaycastParams = { new = function()
				return {}
			end },
			OverlapParams = { new = function()
				return {}
			end },
			DateTime = { now = function()
				return { UnixTimestamp = os.time(), UnixTimestampMillis = os.time() * 1000 }
			end },
		}, { __index = _G })
		local fn = luau.load(src, { debugName = path, environment = fenv })
		modules[inst] = { value = nil }
		local v = fn()
		modules[inst] = { value = v }
		return v
	end
	env.loadModule = loadModule

	-- require by repo path (src/Client/... or src/Shared/...)
	function env.require(path: string)
		local rel = string.gsub(path, "%.luau$", "")
		local node
		local rest
		if string.sub(rel, 1, 11) == "src/Client/" then
			node, rest = client, string.sub(rel, 12)
		elseif string.sub(rel, 1, 11) == "src/Shared/" then
			node, rest = methods.FindFirstChild(RS, "Shared"), string.sub(rel, 12)
		else
			error("rbxmock: path outside src/Client or src/Shared: " .. path)
		end
		for part in string.gmatch(rest, "[^/]+") do
			if part ~= "init" then
				node = methods.WaitForChild(node, part)
			end
		end
		return loadModule(node)
	end

	-- every descendant named `name`
	function env.findAll(rootInst, name: string)
		local out = {}
		for _, d in methods.GetDescendants(rootInst) do
			if data(d).Name == name then
				table.insert(out, d)
			end
		end
		return out
	end
	-- fires an instance's signal (Activated, InputBegan...) with the given arguments
	function env.fire(inst, sigName: string, ...)
		local sig = inst[sigName]
		sig:_fire(...)
	end
	function env.find(rootInst, name: string)
		return env.findAll(rootInst, name)[1]
	end
	return env
end

return M
