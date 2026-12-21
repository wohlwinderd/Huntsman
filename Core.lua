-- Huntsman: Core.lua (loads last)
-- Start-up and slash commands. Nothing happens until PLAYER_LOGIN, and then
-- only on a Hunter: on any other class Huntsman unregisters its events,
-- creates no frames, writes no SavedVariables and prints nothing.
local ADDON, ns = ...
local C = ns.Compat

ns.isHunter = false
ns.ready = false

local function start()
	if ns.ready then return end
	if C.PlayerClass() ~= "HUNTER" then
		ns.isHunter = false
		pcall(ns.bus.UnregisterAllEvents, ns.bus)
		return
	end
	ns.isHunter = true
	ns.Data.Init()
	ns.ready = true
	ns.Options.Init()
	ns.MinimapButton.Refresh()
	ns.EnableWantedModules()
	ns.UI.EnsureNotice() -- so the notice spot can be moved while unlocked
	ns.UI.ApplyAll()
	if ns.Data.CharGet("shown") == true then ns.UI.SetMainShown(true) end
	if ns.Tour then ns.Tour.AutoStart() end
	ns.Debug("started v" .. ns.VERSION)
end

ns.On("PLAYER_LOGIN", "core", function() start() end)

local function context()
	if ns.ready then ns.UI.RefreshContext() end
end
ns.On("PLAYER_ENTERING_WORLD", "core", context)
ns.On("ZONE_CHANGED_NEW_AREA", "core", context)
ns.On("PLAYER_UPDATE_RESTING", "core", context)

ns.On(ns.NAME:upper() .. "_SETTING_CHANGED", "core", function(_, key)
	if key == "locked" or key == "scale" or key == "hideClutter" then ns.UI.ApplyAll() end
end)

-- Slash commands: /huntsman and /hsm (names in Base.lua).
local KEY = ns.NAME:upper()
for i, s in ipairs(ns.SLASH) do _G["SLASH_" .. KEY .. i] = s end
SlashCmdList[KEY] = function(msg) ns.Commands.Run(msg) end

-- For tests and /dump: the namespace is not exported as a global otherwise.
ns.Start = start
