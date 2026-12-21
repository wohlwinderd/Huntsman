-- Huntsman: Modules/PetBar.lua
-- One small movable pet bar, fed by three modules that can be turned on
-- separately:
--   pet       happiness and loyalty (C_PetInfo.GetPetHappiness / GetPetLoyalty)
--   petxp     XP bar (GetPetExperience; nextXP 0 = capped)
--   petpoints unspent training points (C_PetInfo.GetPetTrainingPoints)
-- Values come through Compat, so a secret value shows as "?" and is never
-- compared. An unhappy pet gives one throttled on-screen notice.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local PetBar = {}
ns.PetBar = PetBar

local HAPPY = { [1] = { "Unhappy", 1, 0.25, 0.25 }, [2] = { "Content", 1, 0.85, 0.2 }, [3] = { "Happy", 0.4, 1, 0.4 } }
local frame
local lastHappiness

local function on(id) local m = ns.modules[id]; return m and m.enabled end

-- Pure read of everything the bar shows (tests use this).
function PetBar.Read()
	if not C.HasPet() then return nil end
	local s = {}
	s.name = C.Call(C.Fn("UnitName"), "pet")
	s.level = C.Call(C.Fn("UnitLevel"), "pet")
	s.family = C.Call(C.Fn("UnitCreatureFamily"), "pet")
	s.happiness, s.damagePct, s.loyaltyRate = C.PetHappiness()
	s.loyalty = C.PetLoyalty()
	s.xp, s.xpMax = C.PetXP()
	s.tpTotal, s.tpUsed = C.PetTrainingPoints()
	if type(s.tpTotal) == "number" then s.tpFree = math.max(s.tpTotal - (s.tpUsed or 0), 0) end
	s.capped = type(s.xpMax) == "number" and s.xpMax == 0
	if type(s.xp) == "number" and type(s.xpMax) == "number" and s.xpMax > 0 then
		s.xpPct = math.floor(s.xp / s.xpMax * 1000 + 0.5) / 10
	end
	return s
end

local function build()
	if frame then return frame end
	frame = CreateFrame("Frame", ns.NAME .. "PetBar", UIParent)
	frame:SetSize(230, 58)
	UI.Skin(frame, 0.75)
	frame:EnableMouse(true)
	local title = UI.Text(frame, "small")
	title:SetPoint("TOPLEFT", 5, -4); title:SetPoint("TOPRIGHT", -5, -4)
	title:SetWordWrap(false)
	frame.title = title
	-- Happiness and loyalty on their own lines so a long loyalty name
	-- ("Loyalty Level 2 (Unruly)") fits instead of being cut off.
	local mood = UI.Text(frame, "small")
	mood:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2); mood:SetPoint("RIGHT", frame, "RIGHT", -5, 0)
	mood:SetWordWrap(false)
	frame.mood = mood
	local loyal = UI.Text(frame, "small")
	loyal:SetPoint("TOPLEFT", mood, "BOTTOMLEFT", 0, -2); loyal:SetPoint("RIGHT", frame, "RIGHT", -5, 0)
	loyal:SetWordWrap(false)
	frame.loyal = loyal
	local bar = CreateFrame("StatusBar", nil, frame)
	bar:SetPoint("BOTTOMLEFT", 5, 5); bar:SetPoint("BOTTOMRIGHT", -5, 5)
	bar:SetHeight(9)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	local r, g, b = UI.Accent()
	bar:SetStatusBarColor(r, g, b, 1)
	bar:SetMinMaxValues(0, 1)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.6)
	local xpText = UI.Text(bar, "small")
	xpText:SetPoint("CENTER", 0, 0)
	xpText:SetJustifyH("CENTER")
	bar.text = xpText
	frame.bar = bar
	frame:SetScript("OnEnter", function(self) PetBar.Tooltip(self) end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
	UI.RegisterMovable(frame, "petbar", { label = "Pet bar", point = "CENTER", x = -120, y = -230, hideWith = "pet", disabled = function() return not ns.ClassicPetFrames() end,
		preview = function(f, on)
			if on then
				f.title:SetText("Pet  60   |cffffd100TP 0|r"); f.mood:SetText("Happy"); f.loyal:SetText("Loyalty")
				f.bar:Show(); f.bar:SetValue(0.5); f.bar.text:SetText("50.0%")
			end
		end })
	return frame
end

function PetBar.Tooltip(owner)
	local s = PetBar.Read()
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	if not s then GameTooltip:SetText("No pet out"); GameTooltip:Show(); return end
	GameTooltip:SetText(tostring(s.name or "Pet") .. "  level " .. tostring(s.level or "?"), UI.Accent())
	if s.family then GameTooltip:AddLine(s.family, 0.8, 0.8, 0.8) end
	local h = HAPPY[s.happiness]
	GameTooltip:AddDoubleLine("Happiness", h and h[1] or "?", 1, 1, 1, 1, 1, 1)
	if type(s.damagePct) == "number" then GameTooltip:AddDoubleLine("Damage", s.damagePct .. "%", 1, 1, 1, 1, 1, 1) end
	GameTooltip:AddDoubleLine("Loyalty", s.loyalty or "?", 1, 1, 1, 1, 1, 1)
	if type(s.loyaltyRate) == "number" then
		local t = s.loyaltyRate > 0 and "gaining" or (s.loyaltyRate < 0 and "losing" or "steady")
		GameTooltip:AddDoubleLine("Loyalty trend", t, 1, 1, 1, 1, 1, 1)
	end
	if s.capped then
		GameTooltip:AddDoubleLine("XP", "max level", 1, 1, 1, 1, 1, 1)
	elseif s.xpPct then
		GameTooltip:AddDoubleLine("XP", string.format("%d / %d (%.1f%%)", s.xp, s.xpMax, s.xpPct), 1, 1, 1, 1, 1, 1)
		GameTooltip:AddDoubleLine("To next level", tostring(s.xpMax - s.xp), 1, 1, 1, 1, 1, 1)
	end
	if s.tpFree then
		GameTooltip:AddDoubleLine("Training points", string.format("%d free (%d of %d used)", s.tpFree, s.tpUsed or 0, s.tpTotal), 1, 1, 1, 1, 1, 1)
	end
	local diet = C.PetFoodTypes()
	if #diet > 0 then GameTooltip:AddDoubleLine("Diet", table.concat(diet, ", "), 1, 1, 1, 1, 1, 1) end
	GameTooltip:Show()
end

function PetBar.Refresh()
	if not frame then return end
	local any = on("pet") or on("petxp") or on("petpoints")
	local s = any and PetBar.Read() or nil
	UI.SetWanted(frame, s ~= nil and ns.ClassicPetFrames())
	if not s then return end
	local head = tostring(s.name or "Pet") .. "  " .. tostring(s.level or "?")
	if on("petpoints") and s.tpFree then head = head .. "   |cffffd100TP " .. s.tpFree .. "|r" end
	frame.title:SetText(head)
	if on("pet") then
		local h = HAPPY[s.happiness]
		local txt = (h and ("|cff%02x%02x%02x%s|r"):format(math.floor(h[2] * 255), math.floor(h[3] * 255), math.floor(h[4] * 255), h[1]) or "Happiness ?")
		frame.mood:SetText(txt)
		frame.loyal:SetText(s.loyalty or "")
		if s.happiness == 1 and lastHappiness ~= 1 and ns.ModuleDB("pet").notify ~= false then
			UI.Notice("pet:unhappy", (s.name or "Your pet") .. " is unhappy. Feed it.", { throttle = 300, sound = ns.ModuleDB("pet").sound and "RAID_WARNING" or nil })
		end
		lastHappiness = s.happiness
	else
		frame.mood:SetText("")
		frame.loyal:SetText("")
	end
	local bar = frame.bar
	if on("petxp") then
		bar:Show()
		if s.capped then
			bar:SetValue(1); bar.text:SetText("max level")
		elseif s.xpPct then
			bar:SetValue(s.xp / s.xpMax); bar.text:SetText(string.format("%.1f%%", s.xpPct))
		else
			bar:SetValue(0); bar.text:SetText("XP ?")
		end
	else
		bar:Hide()
	end
	local lines = on("pet") and 3 or 1
	frame:SetHeight(8 + lines * 14 + (on("petxp") and 13 or 0))
end

local function hook(id, extra)
	local owner = "module:" .. id
	ns.On("UNIT_PET", owner, function(_, unit) if unit == "player" then PetBar.Refresh() end end)
	ns.On("PET_UI_UPDATE", owner, PetBar.Refresh)
	ns.On("PLAYER_ENTERING_WORLD", owner, PetBar.Refresh)
	ns.On("UNIT_LEVEL", owner, function(_, unit) if unit == "pet" then PetBar.Refresh() end end)
	for _, e in ipairs(extra) do
		local playerToo = (e == "UNIT_PET_TRAINING_POINTS" or e == "UNIT_PET_EXPERIENCE")
		ns.On(e, owner, function(_, unit)
			if unit == nil or unit == "pet" or (playerToo and unit == "player") then PetBar.Refresh() end
		end)
	end
end

local function enable(id, extra)
	return function()
		build()
		hook(id, extra)
		PetBar.Refresh()
	end
end

ns.RegisterModule({ id = "pet", name = "Pet happiness and loyalty", default = true, cityHide = false,
	cityLabel = "Pet bar",
	desc = "Happiness, loyalty and diet of your active pet, with a quiet on-screen notice when it gets unhappy.",
	defaults = { notify = true, sound = false },
	-- Forever has no UNIT_PET_LOYALTY event: loyalty refreshes with UNIT_PET,
	-- PET_UI_UPDATE, PET_BAR_UPDATE, UNIT_PET_EXPERIENCE and UNIT_POWER_UPDATE.
	OnEnable = enable("pet", { "UNIT_POWER_UPDATE", "UNIT_HAPPINESS", "UNIT_PET_EXPERIENCE", "PET_BAR_UPDATE" }),
	OnDisable = function() PetBar.Refresh() end })

ns.RegisterModule({ id = "petxp", name = "Pet XP bar", default = true,
	desc = "Pet level, XP, percent to next level, or 'max level' when capped. Hover for the numbers.",
	OnEnable = enable("petxp", { "UNIT_PET_EXPERIENCE" }),
	OnDisable = function() PetBar.Refresh() end })

ns.RegisterModule({ id = "petpoints", name = "Pet training points", default = true,
	desc = "Unspent training points on your active pet (TP on the pet bar).",
	OnEnable = enable("petpoints", { "UNIT_PET_TRAINING_POINTS" }),
	OnDisable = function() PetBar.Refresh() end })

function PetBar.Frame() return frame end

------------------------------------------------------------------------
-- v0.5.8: Auto Growl (module id "growl", on by default).
-- Growl autocast should be OFF in a party/raid instance, or when the group
-- has an assigned tank (UnitGroupRolesAssigned TANK, or MAINTANK). It should
-- stay ON in open-world groups with no tank, and when you are solo (setting
-- "solo", on). v0.5.24: Forever reserves TogglePetAutocast,
-- C_Spell.SetSpellAutoCastEnabled and Enable/DisableSpellAutocast for the
-- default UI (the pet bar calls TogglePetAutocast from OnClick; /petautocaston
-- and /petautocastoff are secure slash commands). Calling them from login,
-- zone or roster events shows ADDON_ACTION_FORBIDDEN. Huntsman never calls
-- them. When the pet bar disagrees with the rule, a quiet on-screen nudge
-- asks you to Shift-click the pet hub face, which runs the secure macro
-- /petautocastoff Growl or /petautocaston Growl (a real click). The macro is
-- rewritten out of combat when the instance, roster or tank roles change.
------------------------------------------------------------------------
local Growl = {}
ns.Growl = Growl
Growl.IDS = { [2649] = true, [14916] = true, [14917] = true, [14918] = true, [14919] = true, [14920] = true, [14921] = true }
Growl.SLOTS = 10
Growl.last = {}
local gdb

local function growlOn() local m = ns.modules.growl; return m and m.enabled end

local function build()
	local f = C.Fn("GetBuildInfo")
	if not f then return "?" end
	local ok, _, b = pcall(f)
	return ok and tostring(b) or "?"
end

-- Growl on the pet bar: slot, autocast allowed, autocast on, spell id, name.
function Growl.Find()
	local info = C.Fn("GetPetActionInfo")
	if not info or not C.HasPet() then return nil end
	local want = C.SpellNameRank(2649) or "Growl"
	for i = 1, Growl.SLOTS do
		local ok, name, _, _, _, allowed, enabled, spellID = pcall(info, i)
		if ok and not C.IsSecret(name) and not C.IsSecret(spellID) then
			if (type(spellID) == "number" and Growl.IDS[spellID]) or (type(name) == "string" and (name == want or name == "Growl")) then
				if C.IsSecret(allowed) or C.IsSecret(enabled) then return i, nil, nil, spellID, name end
				return i, allowed and true or false, enabled and true or false, spellID, type(name) == "string" and name or want
			end
		end
	end
	return nil
end

function Growl.InGroup()
	if C.Call(C.Fn("IsInRaid")) == true or C.Call(C.Fn("IsInGroup")) == true then return true end
	local n = C.Num(C.Call(C.Fn("GetNumGroupMembers")))
	return (n or 0) > 0
end

function Growl.InRaid()
	return C.Call(C.Fn("IsInRaid")) == true
end

-- Party or raid instance only (not a battleground, arena, or the open world).
function Growl.InInstance()
	local t = C.InstanceType()
	return t == "party" or t == "raid"
end

-- Another group member is assigned TANK (or the legacy MAINTANK assignment).
function Growl.HasTank()
	if not Growl.InGroup() then return false end
	local roleFn, assignFn = C.Fn("UnitGroupRolesAssigned"), C.Fn("GetPartyAssignment")
	local exists, isUnit = C.Fn("UnitExists"), C.Fn("UnitIsUnit")
	local function consider(unit)
		if not unit or not C.Call(exists, unit) then return false end
		if isUnit and C.Call(isUnit, unit, "player") then return false end
		if roleFn then
			local role = C.Clean(C.Call(roleFn, unit))
			if role == "TANK" then return true end
		end
		if assignFn and C.Call(assignFn, "MAINTANK", unit) then return true end
		return false
	end
	if Growl.InRaid() then
		local n = C.Num((C.Call(C.Fn("GetNumGroupMembers")))) or 0
		for i = 1, math.min(n, 40) do
			if consider("raid" .. i) then return true end
		end
	else
		for i = 1, 4 do
			if consider("party" .. i) then return true end
		end
	end
	return false
end

-- true (on), false (off) or nil (leave it alone). Second return is the reason:
-- "instance", "tank", "solo", "solo off", "open world, no tank".
function Growl.Want()
	if Growl.InInstance() then return false, "instance" end
	if Growl.HasTank() then return false, "tank" end
	if not Growl.InGroup() then
		if gdb and gdb.solo == false then return nil, "solo off" end
		return true, "solo"
	end
	return true, "open world, no tank"
end

-- Kept for /huntsman debug (whether the client exposes the APIs). Never
-- invoked: they are reserved for the default UI / a hardware click.
Growl.METHODS = {
	{ name = "TogglePetAutocast", run = function(slot) local f = C.Fn("TogglePetAutocast"); if not f then return false end; f(slot); return true end },
	{ name = "C_Spell.SetSpellAutoCastEnabled", run = function(_, id, _, want) local f = C.Fn("C_Spell", "SetSpellAutoCastEnabled"); if not f or type(id) ~= "number" then return false end; f(id, want); return true end },
	{ name = "Enable/DisableSpellAutocast", run = function(_, _, name, want) local f = C.Fn(want and "EnableSpellAutocast" or "DisableSpellAutocast"); if not f then return false end; f(name); return true end },
}

-- Direct calls are off for this build once the game blocked one.
function Growl.DirectBlocked()
	local b = ns.db and ns.db.growlBlocked
	return type(b) == "table" and b.build == build() and b.func or nil
end

function Growl.HasSlashCommands()
	return type(_G.SLASH_PET_AUTOCASTOFF1) == "string" and type(_G.SLASH_PET_AUTOCASTON1) == "string"
end

-- v0.5.10: the Growl fix rides on Shift-left-click of the pet hub face
-- (never on the feed click). Secure macro commands, so it works in combat.
function Growl.SpellName()
	local _, _, _, _, name = Growl.Find()
	return name or C.SpellNameRank(2649) or "Growl"
end
function Growl.ShiftMacro()
	if not growlOn() or not Growl.HasSlashCommands() then return nil end
	local name = Growl.SpellName()
	local want = Growl.Want()
	if want == false then return "/petautocastoff " .. name end
	if want == true then return "/petautocaston " .. name end
	return ""
end

-- Is Growl's autocast wrong for group / solo right now? want, enabled.
function Growl.Wrong()
	if not growlOn() then return false end
	local slot, allowed, enabled = Growl.Find()
	if not slot or allowed == false or enabled == nil then return false end
	local want = Growl.Want()
	if want == nil or want == enabled then return false end
	return true, want, enabled
end

-- Face tooltip lines: state, and what Shift-click does.
function Growl.FaceLines()
	if not growlOn() then return nil end
	local slot, allowed, enabled = Growl.Find()
	if not slot or allowed == false or enabled == nil then return nil end
	local want, reason = Growl.Want()
	local out = { "Growl autocast: " .. (enabled and "on" or "off") .. " (" .. (reason or (Growl.InGroup() and "group" or "solo")) .. ")" }
	local macro = Growl.ShiftMacro()
	if macro and macro ~= "" then
		local wrong, w = Growl.Wrong()
		if wrong then
			out[#out + 1] = "Shift-click: Growl autocast " .. (w and "on" or "off")
		else
			out[#out + 1] = "Shift-click: Growl autocast " .. (want and "on" or "off")
		end
	end
	return out
end

-- One on-screen line per wrong state (not chat), only when Huntsman cannot
-- fix it itself. Cleared when the state is right again.
function Growl.Nudge(want, enabled)
	local _, reason = Growl.Want()
	local key = tostring(want) .. ":" .. tostring(enabled) .. ":" .. tostring(reason)
	if Growl.nudged == key then return end
	Growl.nudged = key
	if not Growl.ShiftMacro() then return end
	local msg = "Growl autocast is " .. (enabled and "on" or "off") .. " - Shift-click the pet face to turn it " .. (want and "on" or "off")
	Growl.lastNudge = msg
	UI.Notice("growl:nudge", msg, { force = true })
end

-- v0.5.9: readable, de-duplicated debug lines; nothing while the pet bar
-- is still loading (quiet = true).
local function done(state, method, result, quiet)
	Growl.last.state, Growl.last.method, Growl.last.result = state, method, result
	if method then Growl.last.used = method end
	if quiet then return end
	local line = "Growl autocast " .. tostring(state) .. (method and (", via " .. method) or "") .. (result and (": " .. result) or "")
	if line == Growl.lastLine then return end
	Growl.lastLine = line
	ns.Debug("growl:", line)
end

-- Has the game filled the pet bar yet (any slot with a name)?
function Growl.BarReady()
	local info = C.Fn("GetPetActionInfo")
	if not info or not C.HasPet() then return false end
	for i = 1, Growl.SLOTS do
		local ok, name = pcall(info, i)
		if ok and name ~= nil then return true end
	end
	return false
end

local verify
function Growl.Apply()
	if not growlOn() then return end
	ns.OutOfCombat("growl:apply", function()
		local slot, allowed, enabled, id, name = Growl.Find()
		if not slot then
			if not C.HasPet() then return done("unknown", nil, "no pet out", true) end
			if not Growl.BarReady() then return done("unknown", nil, "pet bar not loaded yet", true) end
			return done("unknown", nil, "no Growl on the pet bar")
		end
		if allowed == false then return done("unknown", nil, "this Growl cannot autocast") end
		if enabled == nil then return done("unknown", nil, "autocast state hidden by the game") end
		local want, reason = Growl.Want()
		-- The Shift-click macro is built from Want(); rewrite it whenever the
		-- instance, roster or tank roles change (out of combat only).
		if ns.PetHub and ns.PetHub.UpdateFaceAction then ns.PetHub.UpdateFaceAction() end
		if ns.PetHub and ns.PetHub.Draw then ns.PetHub.Draw() end -- face marker
		if want == nil then Growl.nudged = nil; return done(enabled and "on" or "off", nil, "solo: left as you set it") end
		if want == enabled then Growl.nudged = nil; return done(enabled and "on" or "off", nil, "already right (" .. (reason or (Growl.InGroup() and "group" or "solo")) .. ")") end
		-- Never call TogglePetAutocast / SetSpellAutoCastEnabled /
		-- EnableSpellAutocast from addon code: those are reserved for a
		-- hardware click or a secure /petautocast macro.
		Growl.last.noDirect = true
		if ns.PetHub then ns.PetHub.UpdateFaceAction() end
		Growl.Nudge(want, enabled)
		return done(enabled and "on" or "off", "macro", "Shift-click the pet face to change it")
	end)
end

-- After a direct call: did the pet bar follow?
verify = function()
	local p = Growl.last.pending
	if not p then return end
	local _, _, now = Growl.Find()
	if now == nil then Growl.last.pending = nil; return end
	Growl.last.pending = nil
	if now == p.want then done(now and "on" or "off", p.method, "changed") else
		Growl.last.noDirect = true
		if ns.PetHub then ns.PetHub.UpdateFaceAction() end
		Growl.Nudge(p.want, now)
		done(now and "on" or "off", p.method, "no effect; Shift-click the face fixes it")
	end
end

function Growl.Debug()
	local slot, allowed, enabled = Growl.Find()
	local st = not growlOn() and "module off" or (not slot and ((not C.HasPet() and "no pet out") or (not Growl.BarReady() and "pet bar not loaded yet") or "no Growl on the pet bar") or ("slot " .. slot .. ", autocast " .. (enabled == nil and "?" or (enabled and "on" or "off")) .. (allowed == false and " (not allowed)" or "")))
	local w, reason = Growl.Want()
	return "auto growl: " .. st .. ", " .. (reason or (Growl.InGroup() and "in group" or "solo")) .. ", want " .. (w == nil and "leave" or (w and "on" or "off")) ..
		", last: " .. tostring(Growl.last.result or "nothing yet") .. ", method used " .. tostring(Growl.last.used or "none yet") ..
		", direct unused (Shift-click the face)" ..
		", APIs Toggle " .. tostring(C.Fn("TogglePetAutocast") ~= nil) .. " SetSpellAutoCastEnabled " .. tostring(C.Fn("C_Spell", "SetSpellAutoCastEnabled") ~= nil) ..
		" Enable/Disable " .. tostring(C.Fn("DisableSpellAutocast") ~= nil) .. ", /petautocastoff " .. tostring(Growl.HasSlashCommands())
end

ns.RegisterModule({ id = "growl", name = "Auto Growl", default = true, cityHide = false,
	desc = "Watches your pet's Growl autocast: it should be off in a party/raid instance or when the group has an assigned tank, and on in the open world (no tank) and when solo (" .. "/huntsman growl solo on|off" .. "). When it is wrong, a quiet notice asks you to Shift-click the pet face to fix it (the game does not let addons flip autocast themselves). Never in combat.",
	defaults = { solo = true },
	OnEnable = function()
		gdb = ns.ModuleDB("growl")
		local apply = function() Growl.Apply() end
		ns.On("GROUP_ROSTER_UPDATE", "growl", apply)
		ns.On("PLAYER_ROLES_ASSIGNED", "growl", apply)
		ns.On("ZONE_CHANGED_NEW_AREA", "growl", apply)
		ns.On("PLAYER_ENTERING_WORLD", "growl", apply)
		ns.On("UNIT_PET", "growl", function(_, unit) if unit == "player" then Growl.Apply() end end)
		-- v0.5.26: PET_BAR_UPDATE comes in bursts (cooldowns, autocast flips): look once per burst.
		ns.On("PET_BAR_UPDATE", "growl", ns.Coalesce(function() verify(); Growl.Apply() end, 0.25))
		-- A block reported after the call returned still counts.
		local late = function(_, addon, func)
			if addon == ns.NAME and type(func) == "string" and func:lower():find("autocast", 1, true) and not Growl.DirectBlocked() then
				ns.db.growlBlocked = { build = build(), func = func }
				Growl.last.pending = nil
				if ns.PetHub then ns.PetHub.UpdateFaceAction() end
				done(Growl.last.state, func, "blocked by the game; Shift-click the face fixes it")
				Growl.Apply()
			end
		end
		ns.On("ADDON_ACTION_BLOCKED", "growl", late)
		ns.On("ADDON_ACTION_FORBIDDEN", "growl", late)
		Growl.Apply()
	end,
	OnDisable = function()
		for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "UNIT_PET", "PET_BAR_UPDATE", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do ns.Off(e, "growl") end
		if ns.PetHub then ns.PetHub.UpdateFaceAction() end
	end,
})
