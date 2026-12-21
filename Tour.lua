-- Huntsman: Tour.lua
-- The first-run tutorial, on the shared RaxxTour-1.0 library
-- (Libs/RaxxTour-1.0; the engine lives in /workspace/addons/shared and is
-- copied in by dev/sync_raxxtour.sh). This file only supplies Huntsman's
-- steps (Tutorial/HunterSteps.lua, merged with Lorekeeper's content when
-- present), the anchor keys and the theme.
-- * Shows once, by itself, on the first login on a Hunter after a fresh
--   install (account-wide HuntsmanDB.tutorialVersion). An install that
--   already existed before v0.5.21 is marked as seen (replay any time).
-- * Never on other classes (Core never gets here), never in combat (the
--   library hides it and resumes afterwards). Escape does nothing, like
--   every Huntsman window. Skip asks nothing and marks it done.
-- * Replay: Options "Replay tutorial", the minimap menu, /huntsman tutorial.
local _, ns = ...
local UI = ns.UI
local T = {}
ns.Tour = T

T.VERSION = 1      -- bump to show a new tour to everyone once
T.KEY = "tutorialVersion"

-- Anchor key -> frame. nil (or a hidden frame) = a centered step.
local function group(id)
	if not ns.PetHub then return nil end
	for _, g in ipairs(ns.PetHub.GROUPS or {}) do if g.id == id then return g.button end end
end
local function hub() return ns.PetHub and ns.PetHub.Frame and ns.PetHub.Frame() end
local function modFrame(mod) return function() local m = ns[mod]; return m and m.Frame and m.Frame() end end
T.ANCHORS = {
	hub = hub,
	face = function() local h = hub(); return h and h.face end,
	xpRing = function() local h = hub(); return h and (h.xpHold or h.ringHit) end,
	speedRing = function() local h = hub(); return h and (h.speedHold or h.ringHit) end,
	ammoArc = function() local h = hub(); return h and h.ammoText and h.face or nil end,
	foodBadge = function() local h = hub(); return h and h.foodBadge end,
	aspectsButton = function() return group("aspects") end,
	trackingButton = function() return group("tracking") end,
	petButton = function() return group("pet") end,
	stableButton = function() return group("stable") end,
	minimapButton = function() return ns.MinimapButton and ns.MinimapButton.Button() end,
	settings = function() return ns.Options and ns.Options.Panel and ns.Options.Panel() end,
	autoShot = modFrame("AutoShot"),
	range = modFrame("Range"),
	hawks = modFrame("Hawks"),
	traps = modFrame("Traps"),
	stings = modFrame("Stings"),
	training = function() return ns.Training and ns.Training.Frame() end,
}
function T.Resolve(key)
	local f = T.ANCHORS[key]
	if type(f) ~= "function" then return nil end
	local ok, frame = pcall(f)
	return ok and frame or nil
end

-- Steps. With no (valid) shared content, Tutorial/HunterSteps.lua in its
-- own order. With Lorekeeper's content (schema 1, class HUNTER), its pages
-- in its order and text, plus our UI pages woven in by covers / after /
-- before (see HunterSteps.lua). Unverified pages keep their hedged text and
-- get a short "player reports" tip. Content from another class or schema
-- is ignored.
T.UNVERIFIED_TIP = "Parts of this page come from player reports and may change."
local function race() local _, token = ns.Compat.Call(ns.Compat.Fn("UnitRace"), "player"); return token end
-- Huntsman additions to shared pages, by content id.
-- fix = { { "exact text", "replacement" } } corrects Huntsman UI wording in
-- a shared page (game facts are left to the content file).
T.CONTENT_EXTRAS = {
	["welcome-hub"] = { fix = { { "Buttons around it cover ammo, food, Aspects, tracking, pet utilities and the stable.",
		"Around it: the ammo count, the food badge, and buttons for Aspects, tracking, pet utilities and the stable." } } },
	["feeding"] = { fix = { { "Huntsman's face and food badge feed only out of combat.",
		"Click Huntsman's face to feed; never in combat." } } },
	["plainsrunning"] = { pre = function() return race() == "Tauren" end },
	["ammo"] = { pad = 10 },   -- the arc hugs the face; widen the highlight to the band
	-- no traps button: the traps page stays centred, as information
}
local function applyFix(body, fix)
	for _, f in ipairs(fix or {}) do
		local a, b = body:find(f[1], 1, true)
		if a then body = body:sub(1, a - 1) .. f[2] .. body:sub(b + 1) end
	end
	return body
end
function T.ContentOK(c)
	return type(c) == "table" and c.schemaVersion == 1 and type(c.pages) == "table"
		and tostring(c.class or ""):upper() == "HUNTER"
end
local function copy(t) local o = {}; for k, v in pairs(t) do o[k] = v end; return o end
local function indexOf(list, id) for i, s in ipairs(list) do if s.id == id then return i end end end
function T.BuildSteps(base, content)
	local out = {}
	if not T.ContentOK(content) then
		for _, s in ipairs(base or {}) do out[#out + 1] = copy(s) end
		return out
	end
	local have = {}
	for _, page in ipairs(content.pages) do
		if type(page) == "table" and type(page.id) == "string" and type(page.body or page.text) == "string" then
			local c = copy(page)
			if c.anchor == "none" then c.anchor = nil end
			local extra = T.CONTENT_EXTRAS[c.id] or {}
			for k, v in pairs(extra) do if k ~= "fix" then c[k] = v end end
			if extra.fix then c.body = applyFix(c.body or c.text or "", extra.fix); c.text = nil end
			if c.verified == false then
				local tips = {}
				for _, tip in ipairs(type(c.tips) == "table" and c.tips or {}) do tips[#tips + 1] = tip end
				tips[#tips + 1] = T.UNVERIFIED_TIP
				c.tips = tips
			end
			out[#out + 1] = c
			have[c.id] = true
		end
	end
	-- Place pages whose after/before target is already in the list; repeat
	-- (a page may follow one of ours placed later); then append the rest.
	local pending = {}
	for _, s in ipairs(base or {}) do
		if not (s.covers and have[s.covers]) then pending[#pending + 1] = copy(s) end
	end
	local moved = true
	while moved do
		moved = false
		for i = 1, #pending do
			local c = pending[i]
			if c then
				local at = c.after and indexOf(out, c.after)
				local before = c.before and indexOf(out, c.before)
				if at then table.insert(out, at + 1, c); pending[i] = false; moved = true
				elseif before then table.insert(out, before, c); pending[i] = false; moved = true end
			end
		end
	end
	for _, c in ipairs(pending) do if c then out[#out + 1] = c end end
	return out
end

local tour
function T.Get() return tour end

local function theme()
	local r, g, b = UI.Accent()
	local gr, gg, gb = UI.Gold()
	return {
		accent = { r, g, b }, gold = { gr, gg, gb }, highlight = { 1, 0.84, 0.35 },
		rim = UI.MEDIA .. "btn-rim", glow = UI.MEDIA .. "glow", arrow = UI.MEDIA .. "tour-arrow",
	}
end

function T.Init()
	if tour or not ns.isHunter then return tour end
	local lib = LibStub and LibStub("RaxxTour-1.0", true)
	if not lib then ns.Debug("RaxxTour-1.0 missing"); return nil end
	tour = lib:New(ns.NAME, {
		db = function() return ns.db end,
		key = T.KEY, version = T.VERSION,
		resolve = T.Resolve,
		theme = theme(),
		combat = "defer",
		escape = "none",
		point = { "TOP", "TOP", 0, -120 },
		skipText = "Skip tutorial",
		missingNote = "That part isn't on screen right now.",
		onStart = function() if ns.MinimapButton and ns.MinimapButton.HideMenu then ns.MinimapButton.HideMenu() end end,
	})
	tour:SetSteps(T.BuildSteps(ns.TutorialSteps, ns.TutorialContent))
	-- A pre-v0.5.21 install already knows the addon: mark the tour seen.
	if ns.db and ns.db[T.KEY] == nil and not (ns.Data and ns.Data.fresh) then ns.db[T.KEY] = T.VERSION end
	return tour
end

-- First login after a fresh install: show once (deferred if in combat).
function T.AutoStart()
	local t = T.Init()
	if not t then return false end
	return t:Start(false)
end

-- Options button, minimap menu, /huntsman tutorial.
function T.Replay()
	local t = T.Init()
	if not t then return false end
	return t:Start(true)
end

function T.Reset()
	local t = T.Init()
	if t then t:Reset() end
end
