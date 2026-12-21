-- Huntsman: Modules/AutoShot.lua
-- Auto Shot bar built for WoW: Forever's timing.
-- * Shots are seen through UNIT_SPELLCAST_SUCCEEDED on "player" with spell 75
--   (Auto Shot) and START_AUTOREPEAT_SPELL / STOP_AUTOREPEAT_SPELL. No combat log.
-- * Speed: UnitRangedDamage("player") through Compat (can be secret when unit
--   stats are restricted). A secret or missing value keeps the last good one,
--   else the last measured gap between two shots.
-- * Forever needs you to stand still for 0.5 s before a shot. The bar shows
--   the reload (you may move), then the 0.5 s wind-up (stand still). If you
--   move or lose range during the wind-up, the bar says HELD and counts how
--   late the shot is getting.
-- * Aimed Shot / Sniper Shot do not stop Auto Shot on Forever, so casts do not
--   reset or pause the bar.
-- * Clip cost: how much later than ready each shot fired (moving, range),
--   shown under the bar with the total for the current fight.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local AS = {}
ns.AutoShot = AS

local OWNER = "module:autoshot"
AS.SPELL = 75
AS.WINDUP = 0.5
AS.CLIP_MIN = 0.05   -- smaller delays are frame jitter, not clips
AS.LINGER = 1.5      -- seconds the bar stays after Auto Shot stops

local mdb
local frame
local st

function AS.Reset()
	st = { shooting = false, lastShot = nil, speed = st and st.speed or nil, measured = nil, startedAt = nil,
		moving = false, stillSince = -1000, clipLast = nil, clipFight = 0, clips = 0, stoppedAt = nil }
	return st
end
AS.Reset()
function AS.State() return st end

local function now() return C.Now() end

-- Ranged speed: read when the game allows it (out of combat; secret in
-- combat on Forever) and kept, so the bar uses the last clean value in
-- combat. Also saved per character for a /reload in combat.
function AS.Speed(force)
	-- v0.5.26: the bar asks for the speed several times a frame; look at the game
	-- at most 4 times a second unless an event says it changed (force).
	local t = now()
	if not force and st.speedAt and t >= st.speedAt and t - st.speedAt < 0.25 and (st.speed or st.measured) then
		return st.speed or st.measured or 2.0, (st.speed or st.measured) ~= nil
	end
	st.speedAt = t
	local s = C.RangedSpeed()
	if s then
		st.speed = s
		if ns.chardb then ns.chardb.rangedSpeed = s end
	elseif not st.speed and ns.chardb and type(ns.chardb.rangedSpeed) == "number" then
		st.speed = ns.chardb.rangedSpeed
	end
	return st.speed or st.measured or 2.0, (st.speed or st.measured) ~= nil
end

-- When the next shot can fire (ignoring movement / range), or nil.
function AS.ReadyAt()
	if st.lastShot then return st.lastShot + AS.Speed() end
	if st.startedAt then return st.startedAt + AS.WINDUP end -- first shot: one wind-up from the start
	return nil
end

local bandAt, band = -1, nil
local function heldReason()
	if st.moving then return "moving" end
	local t = now()
	if t - bandAt >= 0.1 or t < bandAt then
		bandAt = t
		local R = ns.Range
		if R and R.bandAt and t - R.bandAt < 0.12 then
			band = R.Last() -- the range pill just looked: no second set of range checks
		else
			band = R and R.Band and R.Band("target")
		end
	end
	if band == "deadzone" then return "dead zone" end
	if band == "melee" then return "melee" end
	if band == "far" then return "out of range" end
	return nil
end
AS.HeldReason = heldReason

-- Pure-ish phase for the bar at time t.
-- Returns { phase = "idle"|"reload"|"windup"|"held", progress 0..1, left (s), late (s), reason }
function AS.Phase(t)
	t = t or now()
	if not st.shooting then
		if st.stoppedAt and t - st.stoppedAt < AS.LINGER and st.lastShot then return { phase = "stopped", progress = 1, left = 0 } end
		return { phase = "idle" }
	end
	local ready = AS.ReadyAt() or t
	local speed = AS.Speed()
	local windStart = ready - AS.WINDUP
	if st.lastShot and t < windStart then
		local span = math.max(speed - AS.WINDUP, 0.01)
		return { phase = "reload", progress = math.min(math.max((t - st.lastShot) / span, 0), 1), left = ready - t }
	end
	local reason = heldReason()
	if reason then
		return { phase = "held", progress = 1, left = 0, late = math.max(t - ready, 0), reason = reason }
	end
	-- Standing still: the shot fires 0.5 s after you stopped, or when ready.
	local fire = math.max(ready, st.stillSince + AS.WINDUP)
	local p = 1 - math.max(fire - t, 0) / AS.WINDUP
	return { phase = "windup", progress = math.min(math.max(p, 0), 1), left = math.max(fire - t, 0), late = math.max(t - ready, 0) }
end

-- Event handlers (tests call these through the events).
function AS.OnShot(t)
	t = t or now()
	local ready = AS.ReadyAt()
	if st.lastShot then
		local gap = t - st.lastShot
		local delay = ready and (t - ready) or 0
		if delay < AS.CLIP_MIN then st.measured = gap end
		if st.shooting and delay >= AS.CLIP_MIN and gap < AS.Speed() * 3 then
			st.clipLast = delay
			st.clipFight = st.clipFight + delay
			st.clips = st.clips + 1
		else
			st.clipLast = nil
		end
	end
	st.lastShot = t
	st.shooting = true
end

function AS.OnStart(t)
	t = t or now()
	st.shooting = true
	st.stoppedAt = nil
	if not st.lastShot or (t - st.lastShot) > AS.Speed() then st.startedAt = t end
	st.moving = C.IsMoving()
	if not st.moving and st.stillSince < 0 then st.stillSince = t - 10 end
end

function AS.OnStop(t)
	st.shooting = false
	st.startedAt = nil
	st.stoppedAt = t or now()
end

function AS.OnMove(moving, t)
	t = t or now()
	if moving then st.moving = true else
		if st.moving then st.stillSince = t end
		st.moving = false
	end
end

------------------------------------------------------------------------
-- Frame
------------------------------------------------------------------------
local COLORS = { reload = nil, windup = { 1, 0.85, 0.3 }, held = { 1, 0.3, 0.3 }, stopped = { 0.5, 0.5, 0.5 } }

local function build()
	if frame then return frame end
	frame = CreateFrame("Frame", ns.NAME .. "AutoShot", UIParent)
	frame:SetSize(200, 30)
	local bar = UI.Bar(frame, 200, 14)
	bar:SetPoint("TOPLEFT", 0, 0); bar:SetPoint("TOPRIGHT", 0, 0)
	frame.bar = bar
	local clip = UI.Text(frame, "small")
	clip:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -2); clip:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -2)
	clip:SetJustifyH("RIGHT"); clip:SetWordWrap(false)
	frame.clip = clip
	UI.RegisterMovable(frame, "autoshot", { label = "Auto Shot", point = "CENTER", x = 0, y = -150, hideWith = "autoshot",
		preview = function(f, on)
			local b = f.bar
			if on then
				b:SetValue(0.6); b:SetStatusBarColor(UI.Accent())
				b.left:SetText("Auto Shot"); b.right:SetText("1.2")
				f.clip:SetText("clip +0.20s  |  this fight 0.2s (1)")
				b.hv, b.hc, b.left.hs, b.right.hs, f.clip.hs = nil, nil, nil, nil, nil
			end -- off: AS.Draw repaints everything
		end })
	return frame
end

-- v0.5.26: write to a bar or label only when the value changed (the bar is
-- redrawn 20 times a second while shooting; most of those frames change nothing).
local function put(fs, text)
	if fs.hs ~= text then fs.hs = text; fs:SetText(text) end
end

function AS.Draw(t)
	if not frame then return end
	local ph = AS.Phase(t)
	if ph.phase == "idle" then UI.SetWanted(frame, false); return end
	UI.SetWanted(frame, true)
	local bar = frame.bar
	local v = ph.progress or 0
	if bar.hv ~= v then bar.hv = v; bar:SetValue(v) end
	if bar.hc ~= ph.phase then
		bar.hc = ph.phase
		local col = COLORS[ph.phase]
		if col then bar:SetStatusBarColor(col[1], col[2], col[3], 1) else bar:SetStatusBarColor(UI.Accent()) end
	end
	local _, known = AS.Speed()
	local left, right
	if ph.phase == "reload" then
		left, right = "Auto Shot", string.format("%.1f", ph.left)
	elseif ph.phase == "windup" then
		left = "Hold still"
		right = ph.late and ph.late >= AS.CLIP_MIN and string.format("+%.1f", ph.late) or string.format("%.1f", ph.left)
	elseif ph.phase == "held" then
		left, right = "HELD: " .. ph.reason, string.format("+%.1f", ph.late or 0)
	else
		left, right = "Auto Shot off", ""
	end
	if not known then left = left .. " (speed?)" end
	put(bar.left, left)
	put(bar.right, right)
	if mdb and mdb.showClip ~= false and st.clipFight > 0 then
		put(frame.clip, string.format("clip %s  |  this fight %.1fs (%d)", st.clipLast and string.format("+%.2fs", st.clipLast) or "-", st.clipFight, st.clips))
	else
		put(frame.clip, "")
	end
end

ns.RegisterModule({
	id = "autoshot", name = "Auto Shot timer", default = true, cityHide = true,
	cityLabel = "Auto Shot bar",
	desc = "Auto Shot bar for Forever: reload, then the 0.5 s stand-still wind-up; HELD when you move or are out of range; keeps running through Aimed Shot. Shows how much time clipped shots cost this fight.",
	defaults = { showClip = true },
	OnEnable = function()
		mdb = ns.ModuleDB("autoshot")
		build()
		local acc = 0
		frame:SetScript("OnUpdate", ns.ProfWrap("tick:autoshot", function(_, dt)
			acc = acc + (dt or 0)
			if acc < 0.05 then return end -- 20 Hz is plenty for the bar
			acc = 0
			-- Backup for missed movement events.
			local m = C.IsMoving()
			if m ~= st.moving then AS.OnMove(m) end
			AS.Draw()
		end))
		ns.On("START_AUTOREPEAT_SPELL", OWNER, function() AS.OnStart(); AS.Draw() end)
		ns.On("STOP_AUTOREPEAT_SPELL", OWNER, function() AS.OnStop(); AS.Draw() end)
		ns.On("UNIT_SPELLCAST_SUCCEEDED", OWNER, function(_, unit, _, spellID)
			if unit ~= "player" or C.IsSecret(spellID) then return end
			if spellID == AS.SPELL then AS.OnShot(); AS.Draw() end
		end)
		ns.On("PLAYER_STARTED_MOVING", OWNER, function() AS.OnMove(true) end)
		ns.On("PLAYER_STOPPED_MOVING", OWNER, function() AS.OnMove(false) end)
		ns.On("UNIT_RANGEDDAMAGE", OWNER, function(_, unit) if unit == "player" then AS.Speed(true) end end)
		ns.On("UNIT_ATTACK_SPEED", OWNER, function(_, unit) if unit == "player" then AS.Speed(true) end end)
		ns.On("PLAYER_EQUIPMENT_CHANGED", OWNER, function() AS.Speed(true) end)
		ns.On("UNIT_AURA", OWNER, function(_, unit) if unit == "player" and not C.InCombat() then AS.Speed(true) end end)
		ns.On("PLAYER_REGEN_DISABLED", OWNER, function() AS.Speed(true); st.clipFight, st.clips, st.clipLast = 0, 0, nil end)
		ns.On("PLAYER_REGEN_ENABLED", OWNER, function() AS.Speed(true) end)
		AS.Speed(true)
		AS.Draw()
	end,
	OnDisable = function()
		if frame then frame:SetScript("OnUpdate", nil); UI.SetWanted(frame, false) end
	end,
})

function AS.Frame() return frame end
