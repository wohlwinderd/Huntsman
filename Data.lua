-- Huntsman: Data.lua
-- SavedVariables. HuntsmanDB is account-wide settings; HuntsmanCharDB is per
-- character (frame positions, minimap angle, window state, stable roster).
-- Rules: defaults fill only keys that are nil; migrations are numbered, run
-- once each, and only add or rename - nothing is ever wiped; secret values
-- are never written (Data.Set and Data.Store refuse them).
local _, ns = ...
local C = ns.Compat
local Data = {}
ns.Data = Data

Data.DB_VERSION = 7

Data.DEFAULTS = {
	locked = true,          -- HUD frames locked (unlock to drag)
	scale = 1,              -- global scale for Huntsman frames
	sound = true,           -- one switch for every Huntsman sound
	quiet = true,           -- no unsolicited chat lines
	hideClutter = true,     -- let modules with "hide in cities" on hide while resting (combat widgets by default)
	minimapButton = true,
	classicPet = false,     -- v0.5.0: also show the classic pet bar and Feed button next to the pet hub
	debug = false,
	modules = {},
	vendorFood = {},        -- [itemID] = { name } learned from Forever merchants you visit
	ammoVendors = {},
	ranks = {},             -- v0.5.22: RaxxRanks pet rank tracker, [realm-char].subjects[name|family] (numbers only)
	trainingSeen = {},      -- v0.5.22: [abilityId][rank] = { cost, level } seen in your Beast Training window       -- [vendor|zone] = { name, zone, faction, at, items = { [itemID] = name } }
}

Data.CHAR_DEFAULTS = {
	frames = {},            -- [frameId] = { point, relPoint, x, y, scale }
	minimapAngle = 215,
	hubAngles = {},         -- v0.5.14: custom pet-hub button angles (degrees)
	shown = false,          -- main window open on this character
	stable = { pets = {}, active = nil, updated = nil },
	bank = { items = {}, scanned = nil },   -- Feed module: last bank snapshot [itemID] = count
}

function Data.Copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, val in pairs(v) do out[k] = Data.Copy(val) end
	return out
end

-- Fill missing keys from defaults, recursing into tables. Existing values win.
local function fill(t, defaults)
	for k, v in pairs(defaults) do
		if t[k] == nil then
			t[k] = Data.Copy(v)
		elseif type(v) == "table" and type(t[k]) == "table" then
			fill(t[k], v)
		end
	end
end
Data.Fill = fill

-- Numbered migrations: [n] = function(db, chardb). Each runs once, in order,
-- when dbVersion < n. They may add, rename or convert keys; never delete
-- user data outright (keep an "old" copy if a shape must change).
Data.MIGRATIONS = {
	[1] = function(db, chardb)
		-- 0 -> 1: first release; record when this install started.
		db.firstVersion = db.firstVersion or ns.VERSION
		if type(chardb) == "table" and type(chardb.stable) == "table" and type(chardb.stable.pets) ~= "table" then
			chardb.stable.pets = {}
		end
	end,
	[2] = function(db, chardb)
		-- 1 -> 2 (v0.2.0): Feed and Stable data. Only adds tables.
		if type(db.vendorFood) ~= "table" then db.vendorFood = {} end
		if type(chardb) == "table" then
			if type(chardb.bank) ~= "table" then chardb.bank = {} end
			if type(chardb.bank.items) ~= "table" then chardb.bank.items = {} end
		end
	end,
	[3] = function(db)
		-- 2 -> 3 (v0.3.0): ammo vendors learned from merchants. Only adds a table.
		-- "Hide clutter" now hides only modules whose "hide in cities" is on
		-- (combat widgets by default); no saved value changes.
		if type(db.ammoVendors) ~= "table" then db.ammoVendors = {} end
	end,
	[4] = function(db, chardb)
		-- 3 -> 4 (v0.3.2): saved pet abilities listed every rank (Bite, Bite,
		-- Bite ...). Keep each ability once with its highest rank. Runs for
		-- this character; other characters are cleaned on display and on
		-- their next capture.
		local pets = type(chardb) == "table" and type(chardb.stable) == "table" and chardb.stable.pets
		if type(pets) ~= "table" then return end
		for _, p in pairs(pets) do
			if type(p) == "table" and type(p.abilities) == "table" then
				local out = {}
				for _, a in ipairs(C.DedupeAbilities(p.abilities)) do
					out[#out + 1] = { name = a.name, rank = a.rankNum and ("Rank " .. a.rankNum) or nil, spellID = a.spellID }
				end
				p.abilities = out
			end
		end
	end,
	[5] = function(db, chardb)
		-- 4 -> 5 (v0.5.0): the pet hub replaces the pet bar and Feed button by
		-- default (classicPet = false; tick "Classic pet bar and Feed button" to
		-- keep them). The hub starts where your pet bar was.
		if db.classicPet == nil then db.classicPet = false end
		local frames = type(chardb) == "table" and chardb.frames
		if type(frames) == "table" and type(frames["hud:petbar"]) == "table" and frames["hud:hub"] == nil then
			local o = frames["hud:petbar"]
			if type(o.x) == "number" and type(o.y) == "number" then
				frames["hud:hub"] = { point = o.point, relPoint = o.relPoint, x = o.x, y = o.y }
			end
		end
	end,
	[6] = function(db, chardb)
		-- 5 -> 6 (v0.5.1): the Ammo frame is gone (the count is on the pet
		-- hub's ring). Drop its saved position and its hide-in-cities choice;
		-- the module's on/off, low threshold and vendors are kept.
		if type(chardb) == "table" and type(chardb.frames) == "table" then chardb.frames["hud:ammo"] = nil end
		if type(db.modules) == "table" and type(db.modules.ammo) == "table" then db.modules.ammo.hideInCities = nil end
		if type(db.modules) == "table" and type(db.modules.hub) == "table" then db.modules.hub.ammoRing = nil end
	end,
	[7] = function(db)
		-- 6 -> 7 (v0.5.9): low-ammo default 200 -> 250 (plus a critical level,
		-- 100). Only the old default moves; a threshold you set stays. The
		-- notice throttle is gone (warnings are once per crossing).
		local a = type(db.modules) == "table" and db.modules.ammo
		if type(a) ~= "table" then return end
		if a.low == 200 then a.low = 250 end
		a.throttle = nil
	end,
}

-- Returns the saved table, never a fresh one in place of real data. A value of
-- the wrong type is kept under _recovered instead of being thrown away.
local function adopt(name)
	local v = _G[name]
	if type(v) == "table" then return v end
	local t = {}
	if v ~= nil then t._recovered = v end
	_G[name] = t
	return t
end

function Data.Init()
	local db = adopt(ns.DB_NAME)
	local chardb = adopt(ns.CHARDB_NAME)
	local from = tonumber(db.dbVersion) or 0
	-- v0.5.21: a brand-new install (no saved version yet): the first-run tour shows.
	Data.fresh = db.dbVersion == nil
	for n = from + 1, Data.DB_VERSION do
		local m = Data.MIGRATIONS[n]
		if m then
			local ok, err = pcall(m, db, chardb)
			if not ok then
				db.migrationErrors = db.migrationErrors or {}
				db.migrationErrors[#db.migrationErrors + 1] = "v" .. n .. ": " .. tostring(err)
			end
		end
	end
	if from < Data.DB_VERSION then db.dbVersion = Data.DB_VERSION end
	-- A newer save from a later Huntsman is left as is (never downgraded).
	chardb.dbVersion = math.max(tonumber(chardb.dbVersion) or 0, Data.DB_VERSION)
	fill(db, Data.DEFAULTS)
	fill(chardb, Data.CHAR_DEFAULTS)
	db.lastVersion = ns.VERSION
	chardb.owner = chardb.owner or C.PlayerKey()
	ns.db, ns.chardb = db, chardb
	return db, chardb
end

local function storable(v)
	if C.IsSecret(v) then return false end
	local t = type(v)
	return v == nil or t == "string" or t == "number" or t == "boolean" or t == "table"
end

function Data.Get(key) return ns.db and ns.db[key] end

function Data.Set(key, value)
	if not ns.db or not storable(value) then return false end
	if type(value) == "table" then value = C.CleanCopy(value) end
	ns.db[key] = value
	ns.Fire(ns.NAME:upper() .. "_SETTING_CHANGED", key, value)
	return true
end

function Data.CharGet(key) return ns.chardb and ns.chardb[key] end

function Data.CharSet(key, value)
	if not ns.chardb or not storable(value) then return false end
	if type(value) == "table" then value = C.CleanCopy(value) end
	ns.chardb[key] = value
	return true
end

-- Writes a cleaned copy of value at chardb[path1][path2]... (secret parts dropped).
function Data.Store(value, ...)
	if not ns.chardb then return false end
	local n = select("#", ...)
	if n == 0 then return false end
	local t = ns.chardb
	for i = 1, n - 1 do
		local k = select(i, ...)
		if type(t[k]) ~= "table" then t[k] = {} end
		t = t[k]
	end
	local clean = C.CleanCopy(value)
	if value ~= nil and clean == nil then return false end
	t[select(n, ...)] = clean
	return true
end

-- Saved frame state for a frame id on this character.
function Data.FrameState(id)
	if not ns.chardb then return {} end
	local f = ns.chardb.frames
	if type(f) ~= "table" then f = {}; ns.chardb.frames = f end
	if type(f[id]) ~= "table" then f[id] = {} end
	return f[id]
end

-- Read-only view: does not create an entry.
function Data.PeekFrameState(id)
	local f = ns.chardb and ns.chardb.frames
	return (type(f) == "table" and type(f[id]) == "table") and f[id] or {}
end
