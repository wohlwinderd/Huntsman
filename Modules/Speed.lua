-- Huntsman: Modules/Speed.lua  (module id "speed", on by default)
-- v0.5.11–v0.5.13: a second ring on the pet hub, just outside the pet XP ring,
-- that fills with your movement speed, matching the character sheet
-- (GetUnitSpeed's runSpeed, the 2nd return; swim/flight when those apply).
--
-- Scale is by race. In standard WoW every race shares a 7 yd/s walk/run
-- base; no Forever source changes that base. Tauren are faster because of
-- Plainsrunning (official name; sometimes called Plainstriding): +2% every
-- 5 sec spent moving, up to +60%, reduced by damage or standing still, no
-- mounted bonus. Official: Kaivax, 26 Oct 2026 (also 2 Nov notes);
-- Zockify client tooltip, build 1.60.1.71139, 26 Nov 2026;
-- https://www.zockify.com/forever/races/ ; Forever Mastery (client 1.60.1.70888).
-- Plainsrunning does not add with Aspect of the Cheetah / Pack: the higher
-- bonus wins (player reports on the official forums, 24 Sep and 11 Nov 2026;
-- not a Blizzard note). So a Tauren's ring fills to 160% of base (11.2 yd/s);
-- other hunters fill to 136% (Cheetah 30% + Pathfinding 6%). Night Elf
-- Quickness is a permanent +2% (Zockify, same build); treated as stacking
-- with Cheetah (unverified), so their scale is 138%.
-- The ring fill is the bonus above a normal 100% run: empty at 100%
-- (7 yd/s, no buffs) and full at the race cap (Tauren 160%, others 136%,
-- Night Elf 138%). Fraction = (percent - 100) / (cap - 100), clamped 0..1.
-- The tooltip still shows the real character-sheet percent.
-- If GetUnitSpeed is secret in combat, the last readable fill is kept and
-- the tooltip says so. No chat.
local _, ns = ...
local C = ns.Compat
local Speed = {}
ns.Speed = Speed

Speed.BASE = 7            -- yd/s, shared run speed (standard WoW; no Forever change found)
Speed.CHEETAH = 30        -- Aspect of the Cheetah / Pack, Forever tooltips
Speed.PATHFINDING = 6     -- Pathfinding talent, max rank (Cheetah becomes +36%)
Speed.PLAINS = 60         -- Plainsrunning cap
Speed.QUICKNESS = 2       -- Night Elf racial
Speed.FULL = 0.999        -- pulse / full fill only at a true cap ring
-- Official name first; Declan's "Plainstriding" accepted as an alias.
Speed.PLAINS_NAMES = { "Plainsrunning", "Plainstriding" }

local last = {} -- last readable snapshot (for combat secrets)
Speed.last = last

local function wanted()
	return ns.IsModuleWanted("speed") and ns.IsModuleWanted("hub")
end

-- true, official-or-alias name when the racial is known or you are a Tauren.
function Speed.HasPlainsrunning()
	for _, n in ipairs(Speed.PLAINS_NAMES) do
		if C.HasSpell(n) == true then return true, "Plainsrunning", "spell " .. n end
	end
	local token = C.PlayerRace()
	if token == "Tauren" then return true, "Plainsrunning", "race Tauren" end
	return false, nil, "not detected"
end

-- The yard/sec the ring treats as "full" for this character.
function Speed.Scale()
	local token, loc = C.PlayerRace()
	token = token or loc or "Unknown"
	local plains = Speed.HasPlainsrunning()
	local racial, racialPct
	if plains then
		racial, racialPct = "Plainsrunning", Speed.PLAINS
	elseif token == "NightElf" or token == "Night Elf" then
		racial, racialPct = "Quickness", Speed.QUICKNESS
	end
	-- Highest single bonus wins against Cheetah/Pack (see header). Night
	-- Elf Quickness is a tiny always-on racial, added on top (unverified).
	local aspect = Speed.CHEETAH + Speed.PATHFINDING
	local bonus
	if plains then
		bonus = math.max(racialPct, aspect)
	else
		bonus = aspect + (racialPct or 0)
	end
	local maxPct = 100 + bonus
	return {
		base = Speed.BASE,
		maxPct = maxPct,
		maxYds = Speed.BASE * maxPct / 100,
		race = token,
		racial = racial,
		racialPct = racialPct or 0,
	}
end

-- The yards/sec the character sheet shows: GetUnitSpeed's 2nd return
-- (runSpeed) on foot, or swim / flight when those apply. Forever's
-- PaperDollFrame_SetMovementSpeed / MovementSpeed_OnUpdate (Mainline and
-- Camelot FrameXML) ignore currentSpeed (the 1st return) and set
-- percent = yards / 7 * 100. The ring stays filled while you stand still.
function Speed.SheetYds(current, run, flight, swim, swimming, flying, falling)
	-- Optional args: when omitted, read from the client.
	if current == nil and run == nil then
		current, run, flight, swim = C.UnitSpeed("player")
		swimming, flying, falling = C.IsSwimming(), C.IsFlying(), C.IsFalling()
	end
	local kind, yds = "run", run
	if swimming == true then
		kind, yds = "swim", swim
	elseif flying == true then
		kind, yds = "fly", flight
	elseif falling == true and last.kind == "swim" then
		kind, yds = "swim", swim -- paper-doll: jumping out of water keeps swim speed
	end
	return yds, kind, current, run, flight, swim
end

-- Fill fraction: 100% of base is empty, the race cap is full.
function Speed.Frac(pct, maxPct)
	local span = (maxPct or 100) - 100
	if not span or span <= 0 then
		return ((pct or 0) >= 100) and 1 or 0
	end
	return math.max(0, math.min(1, ((pct or 0) - 100) / span))
end

-- Snapshot: sheet yards/sec, % of base (speed/7), 0..1 fill for the bonus
-- above 100% up to the race cap. Standing does not empty a buffed ring.
-- Secret or missing values are never compared.
function Speed.Snapshot()
	local scale = Speed.Scale()
	local yds, kind, current, run, flight, swim = Speed.SheetYds()
	local s = { scale = scale, current = current, run = run, flight = flight, swim = swim,
		moving = C.IsMoving(), kind = kind }
	if yds == nil then
		if C.Fn("GetUnitSpeed") and C.InCombat() then
			s.secret = true
			if type(last.cur) == "number" then
				s.cur, s.pct, s.frac, s.stale, s.kind = last.cur, last.pct, last.frac, true, last.kind or kind
				s.max = (s.frac or 0) >= Speed.FULL
			else
				s.frac = 0
			end
			return s
		end
		s.frac = 0
		s.unknown = true
		return s
	end
	s.cur = yds
	s.pct = (yds / scale.base) * 100
	s.frac = Speed.Frac(s.pct, scale.maxPct)
	s.max = s.frac >= Speed.FULL
	last.cur, last.pct, last.frac, last.scale, last.kind = s.cur, s.pct, s.frac, scale, kind
	return s
end

function Speed.Lines()
	if not wanted() then return nil end
	local s = Speed.Snapshot()
	local sc = s.scale
	local scaleTxt = string.format("Scale %.1f yd/s (%d%%, %s", sc.maxYds, sc.maxPct, sc.race)
	if sc.racial then scaleTxt = scaleTxt .. ", " .. sc.racial .. " +" .. sc.racialPct .. "%" end
	scaleTxt = scaleTxt .. ")"
	local lines = {}
	if s.secret and s.stale then
		lines[1] = string.format("Speed hidden in combat  (last %.1f yd/s, %d%%)", s.cur, math.floor(s.pct + 0.5))
	elseif s.secret or s.unknown then
		lines[1] = "Speed hidden in combat"
	elseif (s.cur or 0) <= 0.05 then
		lines[1] = "Speed 0.0 yd/s (0%)"
	else
		-- Same rounding as the paper doll: format("%d%%", speed+0.5).
		lines[1] = string.format("Speed %.1f yd/s (%d%%)", s.cur, math.floor(s.pct + 0.5))
	end
	lines[2] = scaleTxt
	return lines
end

-- Plainsrunning stacks from a readable aura, or inferred as (percent-100)/2
-- (each stack is +2%). Not inferred when Cheetah/Pack is the obvious source.
function Speed.PlainsStacks()
	local plainsAura, stacks, fromAura, cheetah
	local auras, readable = C.Auras("player", "HELPFUL")
	for _, a in ipairs(auras or {}) do
		if a and a.name then
			for _, n in ipairs(Speed.PLAINS_NAMES) do
				if a.name == n then
					plainsAura = true
					if readable ~= false and type(a.stacks) == "number" and a.stacks > 0 then
						stacks, fromAura = a.stacks, true
					end
				end
			end
			if a.name == "Aspect of the Cheetah" or a.name == "Aspect of the Pack" then
				cheetah = true
			end
		end
	end
	if fromAura then return stacks, "aura" end
	local s = Speed.Snapshot()
	local bonus = (s.pct or 100) - 100
	if bonus < 1.5 or bonus > Speed.PLAINS + 0.6 then return nil end
	if plainsAura or (Speed.HasPlainsrunning() and not cheetah) then
		return math.floor(bonus / 2 + 0.5), "inferred"
	end
	return nil
end

function Speed.Debug()
	local s = Speed.Snapshot()
	local sc = s.scale
	local plains, _, how = Speed.HasPlainsrunning()
	local stacks, src = Speed.PlainsStacks()
	local fmt = function(n) return n == nil and "nil" or string.format("%.2f", n) end
	local stackTxt = ""
	if stacks then
		stackTxt = ", plains stacks " .. tostring(stacks) .. " (" .. (src or "inferred") .. ")"
	end
	return "speed ring: " .. (wanted() and "on" or "off") ..
		", currentSpeed " .. fmt(s.current) .. ", runSpeed " .. fmt(s.run) ..
		", flightSpeed " .. fmt(s.flight) .. ", swimSpeed " .. fmt(s.swim) ..
		", cap " .. string.format("%.2f", sc.maxYds) .. " (" .. sc.maxPct .. "%, " .. tostring(sc.race) .. (sc.racial and (" " .. sc.racial) or "") .. ")" ..
		", display " .. fmt(s.cur) .. " (" .. tostring(s.kind or "run") .. ")" ..
		", percent " .. string.format("%.0f", s.pct or 0) ..
		", fraction " .. string.format("%.3f", s.frac or 0) ..
		stackTxt ..
		", moving " .. tostring(s.moving) ..
		", plainsrunning " .. (plains and "yes" or "no") .. " (" .. tostring(how) .. ")" ..
		(s.secret and ", hidden in combat" or "") ..
		", GetUnitSpeed " .. tostring(C.Fn("GetUnitSpeed") ~= nil)
end

function Speed.Wanted() return wanted() end

ns.RegisterModule({
	id = "speed", name = "Movement speed ring", default = true, cityHide = false,
	desc = "A second ring just outside the pet XP ring, filled with your movement speed (the same number as the character sheet, including while you stand still). Empty at a normal 100% run, full at your race cap (Tauren 160%, others 136%). The tooltip shows the real percent.",
	OnEnable = function() if ns.PetHub and ns.PetHub.Draw then ns.PetHub.Draw() end end,
	OnDisable = function() if ns.PetHub and ns.PetHub.Draw then ns.PetHub.Draw() end end,
})
