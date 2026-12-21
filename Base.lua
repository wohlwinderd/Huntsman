-- Huntsman: Base.lua
-- The framework every other file builds on: the addon's name (one constant),
-- chat output, the event bus, the module registry, the out-of-combat queue,
-- the Hunter class gate and the "hide in cities" check.
-- The addon is named Huntsman. ns.NAME, the .toc file name, its Title and
-- SavedVariables lines, and ns.SLASH below must agree.
local ADDON, ns = ...
local C = ns.Compat

ns.NAME = "Huntsman"
ns.VERSION = "0.5.30"
ns.DB_NAME = ns.NAME .. "DB"           -- must match ## SavedVariables
ns.CHARDB_NAME = ns.NAME .. "CharDB"   -- must match ## SavedVariablesPerCharacter
ns.SLASH = { "/huntsman", "/hsm" }
ns.ADDON = ADDON

-- Events Huntsman must never use. Forever does not give addons the combat log,
-- and listening to it is exactly the kind of noise players complained about.
local FORBIDDEN = { COMBAT_LOG_EVENT_UNFILTERED = true, COMBAT_LOG_EVENT = true }

------------------------------------------------------------------------
-- Chat. Huntsman is quiet by default: ns.Print is only for replies to a
-- command the player typed. ns.Notify is for anything unsolicited and stays
-- silent in quiet mode. ns.Debug prints only with /huntsman debug on.
------------------------------------------------------------------------
function ns.ThemeHex()
	local r, g, b = C.ClassColor("HUNTER")
	return string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

function ns.Print(msg, plain)
	if not ns.isHunter then return end
	C.Print(plain and tostring(msg) or ("|cff" .. ns.ThemeHex() .. ns.NAME .. ":|r " .. tostring(msg)))
end

function ns.Notify(msg)
	if not ns.isHunter or not ns.db or ns.db.quiet ~= false then return end
	ns.Print(msg)
end

function ns.Debug(...)
	if not ns.db or not ns.db.debug then return end
	local parts = {}
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		parts[#parts + 1] = C.IsSecret(v) and "<secret>" or tostring(v)
	end
	C.Print("|cff888888" .. ns.NAME .. " debug:|r " .. table.concat(parts, " "))
end

function ns.Sound(kit)
	if not ns.isHunter or not ns.db or ns.db.sound == false then return false end
	return C.PlaySound(kit)
end

------------------------------------------------------------------------
-- Event bus. One hidden frame; any number of listeners per event.
-- ns.On("PLAYER_TARGET_CHANGED", owner, fn) / ns.Off(event, owner).
-- Custom messages (no game event) go through ns.Fire(name, ...).
------------------------------------------------------------------------
local unpack = unpack or table.unpack
local bus = CreateFrame("Frame")
ns.bus = bus
local listeners = {}   -- event -> { [owner] = fn }
ns.registered = {}     -- event -> true / false (false: client refused it)

local function isGameEvent(e) return not e:find("^" .. ns.NAME:upper() .. "_") end

-- v0.5.26: unit events are only delivered for the units Huntsman reads. A
-- plain RegisterEvent("UNIT_AURA") wakes the addon for every nameplate,
-- party member and raid member; in a dungeon that is thousands of calls a
-- second. RegisterUnitEvent keeps them out of Lua. (Each module still checks
-- the unit itself, so nothing else changes.) At most two units per event.
ns.UNIT_EVENTS = {
	UNIT_AURA = { "player", "target" },
	UNIT_PET = { "player" },
	UNIT_SPELLCAST_SUCCEEDED = { "player" },
	UNIT_INVENTORY_CHANGED = { "player" },
	UNIT_RANGEDDAMAGE = { "player" },
	UNIT_ATTACK_SPEED = { "player" },
	UNIT_HEALTH = { "pet" },
	UNIT_POWER_UPDATE = { "pet" },
	UNIT_HAPPINESS = { "pet" },
	UNIT_LEVEL = { "pet" },
	UNIT_PET_EXPERIENCE = { "player", "pet" },
	UNIT_PET_TRAINING_POINTS = { "player", "pet" },
	UNIT_THREAT_LIST_UPDATE = { "target" },
	UNIT_THREAT_SITUATION_UPDATE = { "player", "pet" },
}
local unitSets = {}   -- event -> { [unit] = true }, built once, used as a Lua-side filter
for e, list in pairs(ns.UNIT_EVENTS) do
	local set = {}
	for _, u in ipairs(list) do set[u] = true end
	unitSets[e] = set
end
local filtered = {}   -- events registered the plain way that still need the Lua-side filter
ns.unitRegistered = {} -- event -> true when the client took RegisterUnitEvent

-- Registers one game event on the bus. true when the client knows the event.
local function registerGameEvent(event)
	local units = ns.UNIT_EVENTS[event]
	if units and type(bus.RegisterUnitEvent) == "function" then
		if pcall(bus.RegisterUnitEvent, bus, event, unpack(units)) then
			ns.unitRegistered[event] = true
			filtered[event] = nil
			return true
		end
	end
	local ok = pcall(bus.RegisterEvent, bus, event)
	if ok and units then filtered[event] = unitSets[event] end
	ns.unitRegistered[event] = nil
	return ok
end

-- Bag contents can only change after these; Compat caches scans by generation.
ns.bagGen = 0
local BAG_EVENTS = { BAG_UPDATE = true, BAG_UPDATE_DELAYED = true, PLAYER_EQUIPMENT_CHANGED = true, UNIT_INVENTORY_CHANGED = true }

function ns.On(event, owner, fn)
	if type(event) ~= "string" or type(fn) ~= "function" then return false end
	if FORBIDDEN[event] then
		ns.Debug("refused to register", event)
		return false
	end
	owner = owner or "core"
	if not listeners[event] then
		listeners[event] = {}
		-- Each game event is tried once; one this client does not have is
		-- remembered and reported at most once per session.
		if isGameEvent(event) and ns.registered[event] == nil then
			local ok = registerGameEvent(event)
			ns.registered[event] = ok and true or false
			if not ok then ns.Debug("event not on this client:", event) end
		elseif ns.registered[event] then
			registerGameEvent(event)
		end
	end
	listeners[event][owner] = fn
	return ns.registered[event] ~= false
end

function ns.Off(event, owner)
	local l = listeners[event]
	if not l then return end
	l[owner or "core"] = nil
	if next(l) == nil then
		listeners[event] = nil
		if isGameEvent(event) and ns.registered[event] then
			pcall(bus.UnregisterEvent, bus, event)
			ns.registered[event] = nil
			ns.unitRegistered[event] = nil
			filtered[event] = nil
		end -- a refused event stays false: never retried, never reported again
	end
end

function ns.OffAll(owner)
	local events = {}
	for e, l in pairs(listeners) do if l[owner] then events[#events + 1] = e end end
	for _, e in ipairs(events) do ns.Off(e, owner) end
end

-- "EVENT (owner)" of the handler running now, for ns.blocked. Built only when
-- asked for: the dispatcher just stores the two parts (no string per event).
local curEvent, curOwner
function ns.CurrentLabel()
	if curEvent == nil then return nil end
	return curEvent .. " (" .. tostring(curOwner) .. ")"
end

-- Per-module time, only while "/huntsman cpu on" has switched it on.
local prof = { on = false, ms = {}, calls = {}, since = 0 }
ns.prof = prof
local stopwatch
function ns.ProfSet(on)
	prof.on = on and true or false
	stopwatch = prof.on and type(_G.debugprofilestop) == "function" and _G.debugprofilestop or nil
	if not stopwatch then prof.on = false end
	if prof.on then ns.ProfReset() end
	return prof.on
end
function ns.ProfReset()
	for k in pairs(prof.ms) do prof.ms[k] = nil end
	for k in pairs(prof.calls) do prof.calls[k] = nil end
	prof.since = C.Now()
end
function ns.ProfNow() return stopwatch and stopwatch() or 0 end
function ns.ProfAdd(key, t0)
	local f = stopwatch
	if not f then return end
	local dt = f() - t0
	prof.ms[key] = (prof.ms[key] or 0) + dt
	prof.calls[key] = (prof.calls[key] or 0) + 1
end

-- Wrap a per-frame or per-timer function so "/huntsman cpu" can time it.
-- Costs one flag check while profiling is off.
function ns.ProfWrap(key, fn)
	return function(...)
		if not prof.on then return fn(...) end
		local t0 = ns.ProfNow()
		fn(...)
		ns.ProfAdd(key, t0)
	end
end

-- SetText only when the text is different from what this label last showed.
function ns.Put(fs, text)
	if fs.huntsmanText ~= text then fs.huntsmanText = text; fs:SetText(text) end
end

local function dispatch(event, ...)
	local l = listeners[event]
	if not l then return end
	local set = filtered[event]
	if set then
		local u = ...
		if u ~= nil and not set[u] then return end
	end
	if BAG_EVENTS[event] then ns.bagGen = ns.bagGen + 1 end
	local prevE, prevO = curEvent, curOwner
	local track = event ~= "ADDON_ACTION_BLOCKED" and event ~= "ADDON_ACTION_FORBIDDEN"
	local timing = prof.on and stopwatch
	for owner, fn in pairs(l) do
		if track then curEvent, curOwner = event, owner end
		local t0 = timing and timing()
		local ok, err = pcall(fn, event, ...)
		if t0 then
			local k = tostring(owner)
			prof.ms[k] = (prof.ms[k] or 0) + (timing() - t0)
			prof.calls[k] = (prof.calls[k] or 0) + 1
		end
		if not ok then ns.Debug("error in", event, "(" .. tostring(owner) .. "):", err) end
	end
	curEvent, curOwner = prevE, prevO
end
ns.Fire = function(name, ...) dispatch(name, ...) end
bus:SetScript("OnEvent", function(_, event, ...) dispatch(event, ...) end)

-- Run fn at most once per `delay` seconds however many times the returned
-- function is called (a dirty flag and one timer, no table per call). With
-- the headless harness' immediate timer it runs straight away.
function ns.Coalesce(fn, delay)
	local pending = false
	local function run() pending = false; fn() end
	return function()
		if pending then return end
		pending = true
		C.After(delay or 0.2, run)
	end
end

function ns.ListenerCount(event)
	local n = 0
	for _ in pairs(listeners[event] or {}) do n = n + 1 end
	return n
end

------------------------------------------------------------------------
-- Out-of-combat queue. Anything that touches protected or secure frames
-- (Show, Hide, SetPoint, attributes) goes through ns.OutOfCombat(key, fn):
-- it runs now when safe, or once after PLAYER_REGEN_ENABLED. The same key
-- queued twice runs once, with the latest fn.
------------------------------------------------------------------------
local queue, order = {}, {}
function ns.OutOfCombat(key, fn)
	if type(fn) ~= "function" then return end
	if not C.InCombat() then
		local ok, err = pcall(fn)
		if not ok then ns.Debug("error in", key, err) end
		return true
	end
	if not queue[key] then order[#order + 1] = key end
	queue[key] = fn
	return false
end

function ns.QueueSize() return #order end
function ns.QueueKeys() return table.concat(order, ", ") end

-- v0.5.7: "Interface action failed because of an AddOn". The game fires
-- ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN (addon, function) when an
-- addon makes a protected call it may not. Remember the last one blamed on
-- Huntsman for /huntsman debug: function, combat, and the handler running.
ns.blocked = nil
local function onBlocked(event, addon, func)
	if addon ~= ns.NAME then return end
	ns.blocked = {
		event = event, func = tostring(func or "?"), combat = C.InCombat(),
		during = ns.CurrentLabel(), queued = ns.QueueKeys(),
		time = tostring(C.Call(C.Fn("date"), "%H:%M:%S") or "?"),
		count = ((ns.blocked and ns.blocked.count) or 0) + 1,
	}
	ns.Debug(event, tostring(func), "during", tostring(ns.CurrentLabel()))
end
ns.On("ADDON_ACTION_BLOCKED", "blocked", onBlocked)
ns.On("ADDON_ACTION_FORBIDDEN", "blocked", onBlocked)
function ns.BlockedDebug()
	local b = ns.blocked
	if not b then return "blocked actions: none this session" end
	return "blocked actions: " .. b.count .. ", last " .. b.func .. " (" .. b.event .. ") at " .. b.time .. (b.combat and " in combat" or "") ..
		", during " .. tostring(b.during or "no Huntsman handler (a click, hook or OnUpdate)") .. (b.queued ~= "" and (", queued " .. b.queued) or "")
end

ns.On("PLAYER_REGEN_ENABLED", "combatqueue", function()
	local list = order
	order = {}
	for _, key in ipairs(list) do
		local fn = queue[key]
		queue[key] = nil
		if fn then
			local ok, err = pcall(fn)
			if not ok then ns.Debug("error in queued", key, err) end
		end
	end
end)

------------------------------------------------------------------------
-- Hide in cities. The master switch "hideClutter" (on by default) lets a
-- module's frame hide while you are resting (cities and inns). Each module
-- has its own "hide in cities" choice: on by default for the combat widgets
-- (Auto Shot, range, hawks), off for the pet bar, Feed button and ammo.
-- Nothing hides in dungeons, raids or battlegrounds: that is where the
-- combat widgets are needed.
------------------------------------------------------------------------
function ns.Context()
	local itype = C.InstanceType()
	return {
		resting = C.IsResting(),
		dungeon = itype == "party" or itype == "scenario",
		raid = itype == "raid",
		pvp = itype == "pvp" or itype == "arena",
		combat = C.InCombat(),
	}
end

-- Pet layout: the pet hub (default) or the classic pet bar + Feed button.
-- The classic frames show when "classicPet" is on, or whenever the hub
-- module is off, so turning the hub off never leaves you with nothing.
function ns.ClassicPetFrames()
	if not ns.db then return true end
	if ns.db.classicPet == true then return true end
	return not ns.IsModuleWanted("hub")
end

-- v0.5.1: the ammo count lives only around the inside of the hub's ring
-- (the Ammo module checkbox turns that text on or off).
function ns.AmmoOnHub()
	if not ns.db then return false end
	return ns.IsModuleWanted("hub") and ns.IsModuleWanted("ammo")
end

-- Re-apply both layouts after a switch (out-of-combat parts are queued).
function ns.RefreshPetLayout()
	if ns.UI and ns.UI.ApplyAll then ns.UI.ApplyAll() end
	if ns.Feed and ns.Feed.Refresh then ns.Feed.Refresh() end
	if ns.PetBar and ns.PetBar.Refresh then ns.PetBar.Refresh() end
	if ns.Ammo and ns.Ammo.Refresh then ns.Ammo.Refresh() end
end

-- True when the master switch is on and you are in a city or inn.
function ns.ClutterHiddenHere()
	if not ns.db or ns.db.hideClutter == false then return false end
	return C.IsResting()
end

-- Does this module want its frame hidden in cities? (per-module setting,
-- default from the module's cityHide field)
function ns.HidesInCities(id)
	local def = ns.modules[id]
	if not def then return false end
	local mdb = ns.ModuleDB(id)
	if mdb and mdb.hideInCities ~= nil then return mdb.hideInCities and true or false end
	return def.cityHide and true or false
end

function ns.SetHidesInCities(id, on)
	local def = ns.modules[id]
	if not def or def.planned then return false end
	ns.ModuleDB(id).hideInCities = on and true or false
	if ns.UI and ns.UI.ApplyAll then ns.UI.ApplyAll() end
	return true
end

------------------------------------------------------------------------
-- Module registry.
-- ns.RegisterModule{ id, name, desc, default (enabled?), planned, cityHide,
--   defaults = {...} (merged into ns.db.modules[id]), OnEnable(m), OnDisable(m),
--   OnContextChanged(m, hidden) }
-- A planned module is listed in options as "coming soon" and never enables.
------------------------------------------------------------------------
ns.modules = {}
ns.moduleOrder = {}

function ns.RegisterModule(def)
	if type(def) ~= "table" or type(def.id) ~= "string" or ns.modules[def.id] then return nil end
	def.name = def.name or def.id
	def.enabled = false
	ns.modules[def.id] = def
	ns.moduleOrder[#ns.moduleOrder + 1] = def.id
	return def
end

function ns.ModuleDB(id)
	local m = ns.db and ns.db.modules
	if not m then return nil end
	if type(m[id]) ~= "table" then m[id] = {} end
	return m[id]
end

function ns.IsModuleWanted(id)
	local def = ns.modules[id]
	if not def or def.planned then return false end
	local mdb = ns.ModuleDB(id)
	if mdb and mdb.enabled ~= nil then return mdb.enabled and true or false end
	return def.default and true or false
end

local function setModule(def, on)
	if def.planned or def.enabled == on then return end
	def.enabled = on
	local fn = on and def.OnEnable or def.OnDisable
	if fn then
		local ok, err = pcall(fn, def)
		if not ok then ns.Debug("module", def.id, on and "enable" or "disable", "failed:", err) end
	end
	if not on then ns.OffAll("module:" .. def.id) end
end

-- Turn a module on or off and remember the choice.
function ns.SetModuleEnabled(id, on)
	local def = ns.modules[id]
	if not def or def.planned then return false end
	ns.ModuleDB(id).enabled = on and true or false
	if ns.isHunter and ns.ready then setModule(def, on and true or false) end
	ns.Fire(ns.NAME:upper() .. "_MODULES_CHANGED", id)
	return true
end

function ns.EnableWantedModules()
	for _, id in ipairs(ns.moduleOrder) do
		local def = ns.modules[id]
		local mdb = ns.ModuleDB(id)
		if def.defaults and mdb then
			for k, v in pairs(def.defaults) do if mdb[k] == nil then mdb[k] = ns.Data.Copy(v) end end
		end
		setModule(def, ns.IsModuleWanted(id))
	end
end

function ns.DisableAllModules()
	for _, id in ipairs(ns.moduleOrder) do setModule(ns.modules[id], false) end
end
