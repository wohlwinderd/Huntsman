-- Huntsman: Changelog.lua
-- Single source for the in-game changelog, the credit line and CHANGELOG.md
-- (tools/gen_changelog.lua writes CHANGELOG.md from this). Newest first.
local _, ns = ...
local Log = {}
ns.Changelog = Log

Log.version = ns.VERSION
Log.author = "Raxxiety"
Log.twitch = "twitch.tv/raxxiety"
Log.website = "https://www.twitch.tv/raxxiety"
Log.license = "GPL-3.0"

function Log.CreditPlain()
	return "by " .. Log.author .. "  " .. Log.twitch
end

function Log.ApplyCredit(fs)
	if not fs then return end
	if fs.SetText then fs:SetText(Log.CreditPlain()) end
	local r, g, b = ns.Compat.ClassColor("HUNTER")
	if fs.SetTextColor then fs:SetTextColor(r, g, b, 1) end
end

-- Each release: notes (full list, Changelog page and CHANGELOG.md) and
-- highlights (3-5 short lines for the main options page).
Log.releases = {
	{
		version = "0.5.30",
		date = "December 11, 2026",
		highlights = {
			"Stable master visits now remove old pets, even if the stable is empty.",
			"Pet Training: exact ranks, filter tabs, collapsible abilities.",
			"New: /huntsman pets debug (prints only when you run it).",
		},
		notes = {
			"Stable master: v0.5.29 only cleaned up after a stable read that returned a full set of pets, so it could skip the clean-up. Huntsman now reads the stable through C_StableInfo (and the old GetStablePetInfo as a fallback) and treats the read as complete when you are really at the stable master, every pet name has loaded, and either the pet count matches what the game reports or two reads in a row agree. It re-reads for a few seconds after the window opens because pet data can arrive late. A complete read removes every saved pet that is not the one at your side or in the stable, including when your stable holds no other pets. A pet whose name still says Unknown, or an update when you are not at a stable master, never removes anything.",
			"Pet Training ranks: a spellbook line such as \"Claw  Rank 6\" now decides the rank on its own; spell ids can no longer add ranks above it, and each new scan removes ranks the pet's spellbook does not show (Claw 7 and 8 on a level 46 Bear). A rank the pet is too low a level to have is dropped when nothing shows it. Ranks saved by older versions are cleared once and rebuilt from the active pet's spellbook and the stable.",
			"Pet Training window: filter tabs (All, To Learn, Ready Now, each with a count) and a Collapse all / Expand all button. Each ability is a bar you click to open or close, showing at a glance Rank 6 / 8, Next: R7 at lv 48 or Maxed, and its training points; maxed abilities start closed. Rows are taller with clear Known (soft green), Next (cyan), Ready (gold) and Lv 48 (grey) status, and a shorter Learn from text (the tooltip still lists every teacher). Pet cards are taller with brighter names, an OUT pill on the pet at your side and a clear red x on the others. The scroll bar now sits on its own visible track inside the window.",
			"New: /huntsman pets debug prints the pet at your side, which stable API answered and each stable slot, the raw pet spellbook lines and the pets and rank counts Huntsman has saved. It prints only when you run it.",
			"No new files, so /reload is enough.",
		},
	},
	{
		version = "0.5.29",
		date = "December 11, 2026",
		highlights = {
			"Minimap button: no more black square when you hover it.",
			"Pet Training: old and \"Unknown\" pets no longer stay in the list.",
			"Pet Training window cleaned up and easier to read.",
		},
		notes = {
			"Minimap button: the hover glow was drawn normally, so its black background showed as a black square over the icon. It is now drawn additively, the way Blizzard's own minimap buttons do it, so only the soft glow shows.",
			"Pet Training list: a pet whose name has not loaded (\"Unknown\") is never saved, and old \"Unknown\" entries are removed on login. When you visit a stable master, the list is synced to the pet at your side plus the pets in the stable, so released or abandoned pets drop off. Each pet you do not have out gets a small x to remove it from the list; the pet at your side has no x.",
			"Pet Training window: wider, so the Learn from column shows full teacher names. Sidebar pet cards have complete borders and padding, the selected pet is highlighted, and the pet that is out has a small \"out\" tag. The header is two clean lines (name, family, level, free training points; then ranks known and the next rank) above a divider. Each ability has a tinted header bar, rows have subtle alternating shading, and a Hide known button shows only ranks you still need. The list clips cleanly above the footer, and the footer note is short enough not to be cut off.",
			"No new files, so /reload is enough.",
		},
	},
	{
		version = "0.5.28",
		date = "December 6, 2026",
		highlights = {
			"Threat window: highest threat is now on top, in red.",
			"Every other bar uses its class colour (your pet is a darker hunter green).",
			"The orange 80% warning on your bar is gone; the optional alert still uses that percent.",
		},
		notes = {
			"The threat window now sorts you, your pet and your group together by threat, highest first (it used to pin you and your pet at the top). The top bar is red. If several people are tied for the top, the one with aggro (the game's status 3) is red; otherwise the first after a stable name sort. Every other bar uses that person's class colour, including yours as a Hunter. Your pet keeps a darker hunter green so it stays easy to tell from your own bar.",
			"The old orange-at-80% colour on your bar is gone (red now means highest threat, not \"you are close to pulling\"). The optional /huntsman threat alert (off by default) still fires from that percent, and /huntsman threat warn <50-99> still changes the alert threshold. Against bosses, bars sort by the 0-3 level (3 > 2 > 1 > 0) and then by name; the top is still red.",
			"The unlocked preview shows the new look (a red tank on top, then You, a mage and a pet in class colours). No new files, so /reload is enough.",
		},
	},
	{
		version = "0.5.27",
		date = "December 6, 2026",
		highlights = {
			"Opening Options in combat no longer causes a blocked-action popup.",
			"Settings open by themselves when the fight ends.",
			"No new files: /reload is enough.",
		},
		notes = {
			"Fix: clicking Options on the minimap menu, the main window, or /huntsman config (and /huntsman commands or changelog) while in combat tried to open the game's settings panel. Settings.OpenToCategory is protected (it calls OpenSettingsPanel), and wrapping it in pcall does not stop the ADDON_ACTION_BLOCKED popup. Huntsman now checks InCombatLockdown first, prints one line (\"Settings will open after combat.\"), queues the request, and opens the panel when combat ends. A second click in the same fight does not repeat the line; the last page you asked for is the one that opens.",
			"The same check covers closing the settings panel from the Options page (Open window, Open Pet Training). The guided tour already waited until combat ended before closing settings; that close is now skipped in combat as well.",
			"No new files, so /reload is enough.",
		},
	},
	{
		version = "0.5.26",
		date = "December 6, 2026",
		highlights = {
			"Much lighter on the CPU in dungeons: far less work per game event and per frame.",
			"The threat window now refreshes about 4 times a second instead of on every event.",
			"New: /huntsman cpu shows what Huntsman is using (quiet unless you ask).",
		},
		notes = {
			"CPU fix. A dungeon pull sends thousands of unit events a second (threat, auras, health, power, casts for every party member and nameplate). Huntsman used to register them for every unit, so the game woke its Lua for all of them, and each one built small tables and strings. Unit events now use RegisterUnitEvent for just the units Huntsman watches (player, pet, target), and the event hub builds no strings per event. In the headless pull benchmark the events that reached Huntsman dropped from 16145 to 3218 and Lua memory churn from about 182 MB to 4.4 MB.",
			"Threat window: no per-frame driver any more. Threat events only set a flag; one timer redraws about 4 times a second (and only while there is something to show). The group roster and class colours are remembered instead of rebuilt, the bars are only touched when a value, colour or text actually changed, and the threat queries reuse their tables.",
			"Pet hub: the speed ring's frame script runs only while the ring is on (10 updates a second while you move, 4 while standing, 20 for the full-ring glow) and skips drawing when nothing changed. The ammo arc text, food badge, icons and cooldown swipes are only redrawn when they change. Pet focus, XP, happiness, bar, aura and cooldown events are merged into one redraw per tenth of a second. Hub buttons no longer carry a per-frame script unless you are dragging one.",
			"Bags: the ammo count is remembered until a bag or equipment event, and scans ask for item ids instead of building an info table per slot. The per-bag BAG_UPDATE listeners are gone (BAG_UPDATE_DELAYED covers them, reagent bag included), and the Feed button looks at most once a second while Auto Shot is spending ammo.",
			"Auto Shot bar 20 updates a second (was 33) and writes text and colour only when they change; it shares the range pill's reading instead of asking the game twice. Range pill 7 checks a second (was 10), spell names are looked up once. Hawk, trap, sting and Tranquilizing Shot bars only write what changed, and their aura and cooldown events are merged.",
			"New: /huntsman cpu prints the game's own per-frame timer for Huntsman (C_AddOnProfiler: session average, last 60 frames, peak, frames over 1, 5 and 10 ms). /huntsman cpu on adds Huntsman's own timer for each part (events by module, bars, speed ring, hub drawing, ammo scan); /huntsman cpu off, /huntsman cpu reset. Nothing is measured, and nothing prints, unless you ask.",
			"Behaviour is unchanged: same bars, colours, warnings and settings. No new files, so /reload is enough.",
		},
	},
	{
		version = "0.5.25",
		date = "December 6, 2026",
		highlights = {
			"New: a Threat window for you, your pet and your group, with an orange-to-red warning.",
			"On: minimap right-click menu, Options > Modules, or /huntsman threat.",
			"New file: fully restart the game (not just /reload).",
		},
		notes = {
			"Threat window (module \"threat\", on by default): shows how much threat you, your pet and your party or raid members have on your current target, as bars sorted by threat. Move it with /huntsman unlock; it keeps to its frame and Escape does not close it.",
			"Percent when the game allows, levels when it does not. On Forever the threat numbers are secret against bosses. Against ordinary mobs Huntsman shows the percent (100% = the mob switches to that player). When the percent is hidden it falls back to the game's 0-3 threat level and shows OK / High / Aggro, with \"levels only\" in the header. If even that is hidden, the bar shows \"?\".",
			"Your own bar turns orange from 80% (change it with /huntsman threat warn <50-99>) and red when you have aggro. Your pet's bar uses a darker hunter green. Group bars use each class's colour.",
			"Optional, both off by default: /huntsman threat alert on gives one on-screen line when you cross into danger in a group; /huntsman threat hints on adds a line saying which of Feign Death, Disengage (and Misdirection, if a patch ever adds it) is ready. Hints only show for spells you know and can read the cooldown of.",
			"Read-only: it uses UnitDetailedThreatSituation and UnitThreatSituation plus the threat events, never the combat log, and never calls a protected function or touches a secure frame, so it cannot cause a blocked-action popup. /huntsman threat debug shows what the game returns right now.",
			"Settings: /huntsman threat on|off, pet, group, alert, hints, warn <n>, rows <1-8>. The module can also be turned off from the minimap menu and the Modules list. New files: fully restart the game.",
		},
	},
	{
		version = "0.5.24",
		date = "December 5, 2026",
		highlights = {
			"Logging in no longer flips Growl autocast (that Blizzard-only action popup).",
			"When Growl is wrong for an instance or tank, Shift-click the pet face to fix it.",
			"The Feed button and pet hub wait if you log in during combat.",
		},
		notes = {
			"Auto Growl never calls TogglePetAutocast, C_Spell.SetSpellAutoCastEnabled or Enable/DisableSpellAutocast. Forever reserves those for the default UI (a hardware click on the pet bar, or the secure /petautocaston and /petautocastoff macros). A login, zone change or roster update that used to flip autocast itself could show ADDON_ACTION_FORBIDDEN. When Growl disagrees with the rule (off in a party/raid instance or when the group has an assigned tank; on in the open world with no tank, and when solo), a quiet on-screen notice asks you to Shift-click the pet face. That click still runs the secure macro; Huntsman does not flip it for you.",
			"Building the secure Feed button (including RegisterStateDriver) is deferred until combat ends, the same way the pet hub already waited. Bag and pet events in combat still do not set secure attributes or call protected bag APIs.",
		},
	},
	{
		version = "0.5.23",
		date = "December 2, 2026",
		highlights = {
			"The food count, Feed button and no-food warning now include the reagent bag.",
			"Bag clean-up can move uncooked meat there; Huntsman no longer says you have no food.",
			"Ammo counts include the reagent bag too, still with no double counting.",
		},
		notes = {
			"Every bag scan (the food-count badge, the no-food notice, the one-click Feed button, and the ammo count) now includes the reagent bag (bag 5, Enum.BagIndex.ReagentBag on Forever). A bag update for that bag is listened to as well. Stacks are still counted once.",
			"A secure /use bag slot works for an item in the reagent bag the same as in any other bag. Feeding in combat stays blocked.",
		},
	},
	{
		version = "0.5.22",
		date = "December 1, 2026",
		highlights = {
			"New: Pet Training. Every rank each pet knows, the next one, and who teaches it.",
			"Open it with /huntsman pets, the minimap menu or Options > Pet Training.",
			"New files: fully restart the game (not just /reload).",
		},
		notes = {
			"Pet Training (module on by default): a window with one page per pet. Each ability your pet's family can learn is listed rank by rank: Known, Next (the lowest rank your pet is level for), Missing, Pet too low, or \"Summon this pet once to scan\". Each row has the pet level, the training point cost and a Learn from column with a beast that teaches it (family, level range, zone); hover a row for every teacher.",
			"Your active pet is scanned out of combat only: when you summon it, when its bar or level changes, and after combat. Stabled pets are read from the stable roster. Ranks are never forgotten, even if a later scan sees less.",
			"Data: Lorekeeper's Forever pet ability ranks (34 abilities, 164 ranks, 143 confirmed against Wowhead Forever and other Forever sources), including Fox and Bird of Prey and the new family abilities. Nothing comes from Classic. Rows marked * are from player reports; a beast nobody has confirmed shows \"Teacher unknown\". Disputed training point costs (Dismember, Sonic Blast, Trickster's Dance) say \"disputed\".",
			"Training points: a higher rank refunds the lower one, so each ability shows the cost of its highest known rank (never a total). Costs and pet levels you see in the Beast Training window are remembered. Faster / Slower Attack are innate traits and only shown, not tracked.",
			"Quiet as always: \"Announce new ranks\" (in the window, off by default) prints a line when your pet learns a rank.",
			"Built on RaxxRanks-1.0, a small shared library (Libs/RaxxRanks-1.0) other addons can embed too. New files: fully restart the game.",
		},
	},
	{
		version = "0.5.21",
		date = "November 30, 2026",
		highlights = {
			"New: a guided tour of everything Huntsman does. Skip it any time.",
			"Replay it from Options, the minimap menu or /huntsman tutorial.",
			"New files: fully restart the game (not just /reload).",
		},
		notes = {
			"A first-run tutorial: on the first login on a Hunter after a fresh install, a short tour walks through the pet hub, the face clicks, food, the rings, ammo, every hub button and flyout, moving buttons, Auto Growl, the timers, tame tooltips, the minimap menu, Options and the slash commands. Each page points at the real part of the UI with a pulsing gold highlight and arrow; a part that is not on screen (no stabled pets yet, a timer that only shows in combat) gets a centred page with a note.",
			"Back, Next and Skip tutorial, with a page counter. Skip asks nothing and the tour does not come back by itself. It never shows in combat: it hides when a fight starts and resumes after. Escape does nothing, like every Huntsman window. The panel can be dragged.",
			"An install that already existed is not shown the tour automatically. Replay it from Options (Replay tutorial), the minimap right-click menu, or /huntsman tutorial. /huntsman tutorial reset shows it again on your next login.",
			"The tour runs on RaxxTour-1.0, a small shared library (Libs/RaxxTour-1.0) that other addons can embed too; the newest copy wins. Hunter text comes from shared, Forever-checked class content, with Huntsman's own pages for its UI.",
			"New files (the library, the tour pages and its arrow art): fully restart the game. /reload does not load new files.",
		},
	},
	{
		version = "0.5.20",
		date = "November 29, 2026",
		highlights = {
			"ARROWS and the ammo count draw as letters again (v0.5.19 showed only dots).",
			"The food count sits in the badge's centre; its outline no longer pushes it left.",
			"No new files: /reload is enough.",
		},
		notes = {
			"v0.5.19 gave every curved ammo glyph a fixed box the size of its advance and cap height. The rendered string is wider (the outline adds padding) and taller (line height), so the client truncated each letter to an ellipsis and ARROWS / 2592 showed as rows of dots. Glyphs now size themselves to their text. The soft gold Friz Quadrata with a normal outline is kept.",
			"Fonts are set safely: if FontString:SetFont returns false (or leaves no font), the hub tries the client's standard font, then Arial Narrow, then its own font object, so a glyph is never left without a font. /huntsman debug shows the font file that took.",
			"The food count is no longer boxed. It is anchored centre to centre on the badge, which sits on the ring's centre line (the rim art is symmetric). The digit sat about 3-4 px left because a FontString's width includes the outline padding while the glyph is drawn from the left; the hub measures that padding and shifts the digit right by half of it. The count now uses a normal outline and a 1 px shadow instead of a thick outline and a 2 px shadow.",
			"No new files: /reload is enough.",
		},
	},
	{
		version = "0.5.19",
		date = "November 28, 2026",
		highlights = {
			"Food-count digits sit in the badge's centre, and the badge sits under the ring.",
			"ARROWS and the ammo count use a gold Friz outline, with a smaller label.",
			"No new files: /reload is enough.",
		},
		notes = {
			"The food-count digits now sit in the visual centre of the gold badge, for 1, 2 and 3 digit counts. The FontString is anchored to the badge's centre with centred justification, no wrapping, and a box the size of the badge (UI.Text defaults to left-aligned wrapping, which sat the glyphs high and off-centre). A 1 px downward nudge accounts for Arial Narrow's thick-outline baseline. The badge itself is anchored to the ring's centre (the same origin as the XP and speed rings), so it sits straight under 6 o'clock. The rim, gloss and shadow were already centred on that point; the art's padding was not the cause.",
			"ARROWS (the ammo type) and the count around the face no longer use white Arial Narrow with a thick outline. They are Friz Quadrata (Fonts\\FRIZQT__.TTF) in a soft gold, with a normal outline and a light shadow, evenly spaced along the arc. The type label is 1 pt smaller than the count. Both still sit in the band between the face and the XP ring, and turn red when ammo is low.",
			"No new files: /reload is enough.",
		},
	},
	{
		version = "0.5.18",
		date = "November 28, 2026",
		highlights = {
			"The happiness face sits inside the disc (about 70% across), not edge to edge.",
			"ARROWS and the ammo count stay clear of the face.",
			"No new files: /reload is enough.",
		},
		notes = {
			"The centre happiness face is smaller. In v0.5.15–0.5.17 it filled the inner disc (88 px, edge to edge) and crowded ARROWS / the ammo count. It is now 70 px, about 70% of the inner disc diameter, with a clear margin around it. The game's happiness atlas is still overscaled into a circular mask, so the face fills this smaller well. Call Pet, Revive Pet and the paw use the same size.",
			"Ammo text sits in the band between the face and the XP ring (no longer drawn over the face). Layout again rejects a glyph that would touch the face.",
			"No new files: /reload is enough.",
		},
	},
	{
		version = "0.5.17",
		date = "November 28, 2026",
		highlights = {
			"Food count is a gold-rimmed badge at 6 o'clock, clear of the rings and buttons.",
			"Stings & Mark is gone; rings now freeze at the true fraction as it changes.",
			"No new files: /reload is enough.",
		},
		notes = {
			"The food-count badge is no longer a small dark disc hanging off the face (it sat over the rings and next to the bottom buttons). It is now a gold-rimmed badge on the hub itself, at 6 o'clock, outside the speed ring and inside the hub frame, and it follows the hub as it moves and scales.",
			"The Stings & Mark button and its flyout are removed from the hub (the Mark and sting timers module is unchanged). The remaining buttons — Aspects, Tracking, Pet, and Stable once a pet is remembered — space evenly around the ring, with a gap at the bottom for the food badge. /huntsman hub reset restores that even layout. An old saved stings (or traps) angle in hubAngles is ignored and dropped; other saved angles are kept.",
			"The speed and XP rings no longer use a free-running cooldown swipe. A Cooldown is a timer, so after SetCooldown the arc kept moving — it could grow, run backwards, or stay nearly full after a speed buff ended even though the sheet said 100% (fraction 0). Rings now Pause the cooldown (the same pattern as Forever's CooldownFrame_SetDisplayAsPercentage) so the fill always matches the fraction, rising or falling. An empty ring is paused and hidden; it is not Clear()'d, because that could restart a nearly-full swipe on this client.",
			"No new files: /reload is enough.",
		},
	},
	{
		version = "0.5.16",
		date = "November 28, 2026",
		highlights = {
			"At 100% the speed ring stays a dim track: no flash, glow, spark or pulse.",
			"The cap pulse plays only on a truly full ring. Same for the XP ring at 0 XP.",
			"No new files: /reload is enough.",
		},
		notes = {
			"Standing still at a normal 100% run no longer makes the gold speed ring flash. The fill math was already empty (fraction 0), but the hub refreshed the cooldown swipe every 0.1s with SetCooldown(now - period, period) — an already-finished cooldown. On the client that retrigger makes the orange/yellow swipe blink. An empty ring now clears and hides the cooldown, and shows only the dim track: no glow, no spark, no pulse.",
			"The same swipe is used for the XP ring, so a pet at 0 XP had the same risk. It now stays a dim track too (no faint glow, no retriggered swipe).",
			"The cap pulse still plays only on a truly full ring (fraction at least 0.999). At the cap the static fill is shown and the cooldown is not restarted, so the pulse does not flicker the swipe.",
			"No new files: /reload is enough.",
		},
	},
	{
		version = "0.5.15",
		date = "November 28, 2026",
		highlights = {
			"The pet face fills the disc; quieter gold buttons. Shift-drag to move them.",
			"Speed/XP rings now show the true fraction (0.1 is a 36° arc, not 90%).",
			"New Media: fully restart the game. Classic pet bar has its own Options row.",
		},
		notes = {
			"The centre pet face now fills the inner disc. The game's happiness atlas (UI-PetHappiness / UI-PetNeutral / UI-PetMad) is overscaled into a circular mask the size of the well (Interface\\CharacterFrame\\TempPortraitAlphaMask), with a soft dark vignette so ARROWS / the ammo count stay readable over it. Call Pet, Revive Pet and the paw use the same well. Ammo glyphs sit on a higher frame level than the face. A pet at 0 XP still correctly shows an empty XP ring.",
			"The speed ring's fill math was already right (empty at 100%, full at the race cap, fraction = (percent-100)/(cap-100)). At a Tauren Plainsrunning reading of 106% / fraction 0.100 the orange ring still looked about 90% full because of how the cooldown swipe was driven: WoW paints the remaining portion of SetCooldown, and v0.5.14 used start = now - frac*period, so remaining was 1-frac. The underlying full fill texture was also shown whenever frac > 0.01. Both rings now hide that fill and use start = now - (1-frac)*period, so 0.1 is a 36° arc. The same path is used for the XP ring.",
			"Hub buttons are quieter: a smaller, lower-alpha glass highlight, a softer gold rim bevel, a gentler hover glow, and a larger icon well so the spell art reads clearly. The gold rim is kept.",
			"Shift-drag a hub button around the ring to move it (out of combat; frames do not need to be unlocked). A shift-click no longer toggles the flyout. Positions still snap every 5 degrees and are saved per character; reset them from Options, the minimap menu, or /huntsman hub reset.",
			"In Options (Game > AddOns > Huntsman), Classic pet bar and Feed button has its own row in the general checks, so it no longer overlaps Pet happiness and loyalty.",
			"/huntsman speed still prints percent, cap and fraction, and now also Plainsrunning stacks when they can be read from the aura, or inferred as (percent-100)/2.",
			"New or changed Media (btn-rim, btn-gloss, btn-shadow, face-vignette): fully restart the game. /reload is not enough.",
		},
	},
	{
		version = "0.5.14",
		date = "November 28, 2026",
		highlights = {
			"Glossy gold-rimmed icons, a smooth XP ring, and gold-bordered panels.",
			"Empty speed ring at 100%; game face; drag buttons when unlocked.",
			"New Media files: fully restart the game.",
		},
		notes = {
			"Visual upgrade across the hub and every Huntsman window, inspired by (not copied from) the look of Hamingway's HunterTools. Official reference shots live in dev/ref/ (not shipped). No code, textures or other assets from that addon were used; every new texture is Huntsman's own, generated by dev/make_media.py.",
			"The hub layout stays ours: the pet face in the centre, an XP ring, a speed ring, and flyout buttons around the rim. Buttons are glossy circular icons with a glass highlight, a beveled gold rim, an inner shadow, a gold hover glow, and a cooldown swipe that follows the round shape. The centre disc has a richer beveled metal frame and a glass highlight over the face. ARROWS / ammo and the food count use Arial Narrow (Fonts/ARIALN.TTF) with a thick outline and a heavier shadow.",
			"The pet XP ring is now a smooth continuous arc (no dashes or ticks), green-to-gold with a glowing tip — the same quality as the speed ring, in a clearly different colour. The speed ring still uses the character sheet's runSpeed while you stand still, and it pulses at a full Plainsrunning cap. Its fill is now the bonus above a normal run: empty at 100% (7 yd/s, no buffs) and full at your race cap (Tauren 160%, other races 136%, Night Elf 138%). Fraction = (percent - 100) / (cap - 100), clamped 0..1. Cheetah at 130% on a Tauren is half full; Plainsrunning at 142% is 70% full. The tooltip still shows the real sheet percent (Speed 7.0 yd/s (100%) when you have no buff).",
			"The centre face uses the game's own pet happiness icons, the same way Forever's PetFrameHappiness does (Blizzard_FrameXML/PetHappiness.lua): SetAtlas UI-PetHappiness when happy (3), UI-PetNeutral when content (2), UI-PetMad when unhappy (1). The classic 3-face sheet Interface\\PetPaperDollFrame\\UI-PetHappiness and its texcoords (0..0.1875 / 0.1875..0.375 / 0.375..0.5625, vertical 0..0.359375) are not used by this client's FrameXML, so Huntsman does not use them either. With no pet the face still shows Call or Revive Pet, or the paw; a dead pet still shows Revive.",
			"Unlock frames to drag each hub button around the ring (out of combat only — secure buttons cannot move in combat). Positions snap every 5 degrees and are saved per character. Reset them from Options, the minimap menu, or /huntsman hub reset. Each flyout opens outward from that button's place (right, left, up or down; a diagonal picks the dominant axis, with a horizontal tie-break) and flips if it would run off the screen. /huntsman hub flyout also accepts up and down.",
			"Settings windows, notices, and the trap / sting / hawk / Auto Shot / Tranq / Aspects / Range / Feed / pet-bar frames use dark rounded backdrops with thin gold borders and hunter-green headers. Timer bars are pill-shaped metal tracks with class-coloured fills. Warning states (unhappy or dead pet, no aspect up) show a red rim on the icon.",
			"New Media files (btn-rim, btn-gloss, btn-shadow, face-gloss, xp-fill, xp-track, xp-glow, xp-spark, panel-corner, panel-edge-h, panel-edge-v, bar-cap, bar-mid, bar-fill, and a richer disc): fully restart the game. /reload is not enough.",
		},
	},
	{
		version = "0.5.13",
		date = "November 28, 2026",
		highlights = {
			"Speed ring stays up while you stand still, matching the character sheet.",
			"The ring is now a smooth gold arc (no dashes), with a glow and a spark at the tip.",
			"At full Plainsrunning it pulses. New Media files: restart the game.",
		},
		notes = {
			"The movement-speed ring no longer empties when you stand still. It shows the same number as the character sheet's Movement Speed stat: GetUnitSpeed's runSpeed (the 2nd return), or swim/flight speed when those apply. Forever's PaperDollFrame does the same (percent = yards / 7 * 100) and ignores currentSpeed. Fill is against the race cap (Tauren 160% / 11.2 yd/s). At 142% the arc is about 7/8 full; at 160% it is complete.",
			"The ring is a smooth continuous gold-to-amber arc (no ticks, hashes or dashes), with a dim track, a soft outer glow, and a bright spark at the leading edge. At a full Plainsrunning cap the glow and spark pulse gently. The art is Huntsman's own (Media/speed-fill, speed-track, speed-glow, speed-spark). The smooth circular progress and gold glow take a cue from the look of Hamingway's HunterTools' circular focus ring (official screenshots); the hub layout — face in the centre, XP ring, buttons around it — stays Huntsman's. No code or textures were copied.",
			"/huntsman speed also prints the displayed yards/sec, the mode (run/swim/fly) and the percent of base.",
			"New Media files: fully restart the game.",
		},
	},
	{
		version = "0.5.12",
		date = "November 28, 2026",
		highlights = {
			"Speed ring is gold and thinner, empty when standing, partial at a trot.",
			"Auto Growl off only in a party/raid instance, or when a tank is assigned.",
			"Hub buttons use the game's icons; the Traps button is gone. /reload is enough.",
		},
		notes = {
			"The movement-speed ring (the thin one outside the pet XP ring) is gold/amber, with thinner ticks. Unlit ticks are hidden, and the track is a dim dark band, not a full class-coloured donut. In v0.5.11 both a full Plainsrunning fill and a standing/base-run fill could look like a complete thin dashed circle (and were easy to confuse with the XP ring). The fill still uses only the first GetUnitSpeed return (currentSpeed), never runSpeed / flightSpeed / swimSpeed; the cap is the race scale (Tauren 11.2 yd/s). Standing, or IsPlayerMoving false, is an empty ring even if those other returns are 7+. At a Tauren trot (7 yd/s) it fills to 62.5%.",
			"/huntsman speed prints currentSpeed, runSpeed, flightSpeed, swimSpeed, the race cap, the fill fraction, whether you are moving, and whether Plainsrunning was detected (by the spell or by the Tauren race token).",
			"Auto Growl: Growl autocast turns off only in a party or raid instance, or when another group member is assigned the tank role (UnitGroupRolesAssigned TANK, or the legacy MAINTANK assignment). It stays on in open-world groups with no tank, and when you are solo (unless you set /huntsman growl solo off). A battleground or arena is not a party/raid instance, so Growl stays on there unless a tank is assigned.",
			"Shift-click the pet face writes /petautocastoff Growl or /petautocaston Growl for the current situation (no [group] / [nogroup] conditions — those cannot see tank roles). The macro is rewritten out of combat when the roster, tank roles, instance or zone changes (GROUP_ROSTER_UPDATE, PLAYER_ROLES_ASSIGNED, ZONE_CHANGED_NEW_AREA, PLAYER_ENTERING_WORLD). The face glow, the on-screen nudge and the debug line use the same reason (instance, tank, solo, or open world, no tank).",
			"Pet Utilities, Tracking and Aspects buttons on the hub use the game's spell textures at runtime (C_Spell.GetSpellTexture / GetSpellTexture). Tracking shows the active tracking's icon when one is on, otherwise Track Beasts. The Traps button is removed from the hub (the trap timers module is unchanged). The remaining buttons are spaced evenly, with a gap at the bottom for the food-count badge. The Stable button shows the game's stable icon (Call Stabled Pet or the Stable Master texture), not the current pet's portrait; flyout portraits are still each pet's icon.",
			"No new files: /reload is enough.",
		},
	},
	{
		version = "0.5.11",
		date = "November 28, 2026",
		highlights = {
			"New: a movement-speed ring outside the pet XP ring (on by default).",
			"Tauren scale is larger (Plainsrunning, up to +60%); other races use Cheetah.",
			"Visual polish on the hub: softer ring tracks, rims and glows. Restart the game.",
		},
		notes = {
			"New: a second ring just outside the pet XP ring fills with your current running speed (GetUnitSpeed). Hover the ring for yards/sec and percent. It is empty when you stand still, and keeps its last reading if the speed is hidden in combat.",
			"The scale depends on your race. Every race shares the usual 7 yd/s base (no Forever source changes that). Tauren fill to 160% (11.2 yd/s) because of Plainsrunning: +2% every 5 sec spent moving, up to +60%, reduced by damage or standing still (official name; sometimes called Plainstriding). Other hunters fill to 136% (Aspect of the Cheetah/Pack 30% plus Pathfinding 6%). Night Elves get a further +2% for Quickness (138%). Plainsrunning does not add with Cheetah: the higher bonus wins (player reports, not a Blizzard note).",
			"Turn the ring off with /huntsman module speed off.",
			"Visual upgrade (inspired by the rounded, bordered look of Hamingway's HunterTools; no code or art was copied): the hub disc has a defined rim, both rings sit on a soft class-coloured track with a glow, ticks are rounded, faces have a clearer edge, and the buttons sit a little farther out so the new ring fits. New Media files: fully restart the game.",
		},
	},
	{
		version = "0.5.10",
		date = "November 21, 2026",
		highlights = {
			"Shift-click the pet hub face: fixes Growl autocast only (no feeding).",
			"A glow and one on-screen line when Growl autocast is wrong for group / solo.",
			"Ctrl-right-click the face: release your pet (asks first). /reload is enough.",
		},
		notes = {
			"Shift-left-click on the face sets Growl autocast for where you are (/petautocastoff [group] Growl, /petautocaston [nogroup] Growl; solo off: only the first). It never feeds and works in combat. The plain left click is back to only feed / Call Pet / Revive Pet.",
			"When Growl autocast is wrong for your group / solo state and Huntsman cannot switch it itself (this client blocks addons from doing it), the face gets a soft orange glow and one on-screen line says \"Growl autocast is on - Shift-click the pet face to turn it off\" (once per change, no chat). The tooltip says \"Shift-click: Growl autocast off\".",
			"Once the game has blocked the direct autocast call on a client build, Huntsman never tries it again on that build, so no more \"Interface action failed\" from it.",
			"Ctrl-right-click on the face releases (abandons) your pet, always after a confirm (the game's own when the client has it, else a Yes / No popup). Out of combat and with a pet out only. Plain right-click still dismisses; Ctrl-right-click never does.",
		},
	},
	{
		version = "0.5.9",
		date = "November 21, 2026",
		highlights = {
			"The ammo count on the hub ring turns red below 250 (/huntsman ammo low).",
			"One low-ammo warning per drop below 250, one more below 100 and at 0.",
			"Quieter Auto Growl debug lines. No new files: /reload is enough.",
		},
		notes = {
			"Ammo ring: the count is red below the low level (default 250, was yellow at 200), white otherwise. Set it with /huntsman ammo low <count>; an old saved default of 200 moves to 250, a level you chose stays.",
			"Low-ammo warning (replaces the old throttled notice, so no duplicates): one on-screen line when you fall below the low level, one below the critical level (default 100, /huntsman ammo critical <count>) and one at 0. Each once per crossing; buying back above the low level re-arms it. A /reload does not repeat it. No chat; sound only if the ammo sound setting is on.",
			"Auto Growl debug: nothing while the pet bar is still loading, no repeated lines, and readable words instead of nil (e.g. \"Growl autocast on: already right (solo)\").",
		},
	},
	{
		version = "0.5.8",
		date = "November 21, 2026",
		highlights = {
			"Right-click the pet hub face: Dismiss Pet.",
			"New Auto Growl: Growl autocast off in a party or raid, back on solo.",
			"No new files: /reload is enough.",
		},
		notes = {
			"New: right-click the face in the middle of the pet hub to cast Dismiss Pet (only with a pet out; also in combat). The face tooltip says \"Right-click: Dismiss Pet\".",
			"New module Auto Growl (on): in a party or raid your pet's Growl autocast is turned off, solo it is turned back on (/huntsman growl solo off leaves it alone when solo). Only when the state is wrong, never in combat (it waits), no chat.",
			"If the game does not let addons switch autocast, Huntsman stops trying (remembered for this game build) and the face's feed click switches it instead (/petautocastoff [group] Growl). The face tooltip then says \"click to turn it off\".",
			"/huntsman growl shows the state; /huntsman debug has an \"auto growl\" line (state, method used, what this client has) and the face's right-click macro.",
		},
	},
	{
		version = "0.5.7",
		date = "November 21, 2026",
		highlights = {
			"Fix: no pet out, the face calls your pet instead of offering Revive Pet.",
			"/huntsman debug now names any action the game blocked for Huntsman.",
			"No new files: /reload is enough.",
		},
		notes = {
			"Fix: with your pet alive but not out, the face said \"Your pet is dead / Click: Revive Pet\". On Forever, Revive Pet is usable whenever no pet is out, and Huntsman took that as \"dead\". That guess is gone from the icon, tooltip and macro: the face only offers Revive Pet after a death it saw (your pet died in view, or Call Pet failed with \"Your pet is dead\", so the next click revives).",
			"The remembered death clears on a Call Pet or Revive Pet cast and whenever a live pet is out. The old saved flag from v0.5.5/0.5.6 is dropped once on login.",
			"/huntsman debug: new line \"blocked actions\" with the last protected call the game blocked for Huntsman (function, in combat, which handler was running). Tame tooltips debug now says why a unit got no lines (e.g. not a beast).",
			"Combat safety: the face's own alpha is no longer changed in combat (the icon dims instead), and the tame tooltip no longer re-shows GameTooltip from the modern tooltip hook.",
		},
	},
	{
		version = "0.5.6",
		date = "November 21, 2026",
		highlights = {
			"Beast tooltips use Zockify's Forever beast list (513 beasts, foxes too).",
			"Ranks per beast are still Classic data; the tooltip says so.",
			"No new files: /reload is enough.",
		},
		notes = {
			"Tame tooltips: the beast list (NPC id and family) now comes from Zockify's WoW Forever Hunter pet finder (zockify.com/forever/hunter/pets, client 1.60.1). 513 beasts are on it, including the Forever fox family (Vuldren) and Ta'shkal.",
			"Zockify does not list which beast teaches which rank, so those ranks still come from Petopia Classic: \"Teaches: ...\" lines now say \"ranks are Classic data\". A Forever beast with no known ranks shows \"<Family> can learn: ...\" (Forever data, no Classic label). Beasts not on the Forever list keep the full Classic label.",
			"/huntsman debug: the tame tooltips line counts Forever and Classic-only beasts.",
		},
	},
	{
		version = "0.5.5",
		date = "November 21, 2026",
		highlights = {
			"No pet? Click the face on the pet hub to Call Pet, or Revive Pet if it is dead.",
			"Hover a beast: its tooltip shows the pet ability ranks it teaches when tamed.",
			"New files: fully restart the game after updating (/reload is not enough).",
		},
		notes = {
			"New: with no pet out, the face in the middle of the pet hub shows Call Pet (or Revive Pet when your pet is dead) and casts it on click, also in combat. With your pet out it feeds as before, and feeding still never happens in combat.",
			"How it knows your pet is dead: a dead pet you can still see is handled by the macro itself ([@pet,dead]). A dead pet that has vanished is remembered: Huntsman sees it die (or the game says \"Your pet is dead\"), and Revive Pet being usable also counts. The switch works in combat without addon code (a secure pet-state driver). Only spells you know are used.",
			"New module Tame info in tooltips (on): hover a beast you could tame and its tooltip shows \"Teaches: Bite (Rank 4), Furious Howl (Rank 2)\" and its family. Which beast teaches what is Classic data (Petopia Classic), so the line says it may differ on Forever; ranks Forever removed are filtered out. Beasts not in the table show their family's abilities.",
			"/huntsman debug: new lines \"face click\" (the face's macro, pet dead, Revive Pet usable) and \"tame tooltips\" (hook used, table size).",
			"New files (TameData.lua, Modules\\TameInfo.lua): fully restart the game.",
		},
	},
	{
		version = "0.5.4",
		date = "November 21, 2026",
		highlights = {
			"Fixed: the ammo type (BULLETS / ARROWS) was missing from the top of the ring.",
			"Fixed: the ammo count was huge, spread out and ran into the ring.",
			"Bold letters now follow the curve, sized to fit. /reload is enough.",
		},
		notes = {
			"Fixed: on Forever the bold letters measured far wider than expected (a single B is 16.7 px at 13 pt), so the type did not fit and was hidden, and the count fell back to big upright digits that ran into the ring.",
			"Letters are now spaced by their real advance (the width of BB minus B), not the width of a one-letter string, which includes the outline's padding. That was what spread them out.",
			"The font size is picked to fit: 12, 11 or 10 pt bold (thick outline) first, then a plain outline, then 9 pt. Letters follow the curve when the client can rotate text (Forever can). Neither word covers more than 140 degrees, and nothing touches the face or the ring.",
			"Fixed: the ammo type is read with GetItemInfoInstant, so it works before the item is cached. If that fails it comes from your ranged weapon (gun = BULLETS, bow or crossbow = ARROWS), and it never shows as nil (AMMO as a last resort).",
			"/huntsman debug: the ammo arc line now shows the font picked, the raw width of B and BB at 13 pt, and the advance used.",
		},
	},
	{
		version = "0.5.3",
		date = "November 21, 2026",
		highlights = {
			"The ammo type and count on the pet hub are now bold.",
			"Bold Friz Quadrata with a thick outline, still spaced so letters never touch.",
			"No new files: /reload is enough from 0.5.1 or 0.5.2.",
		},
		notes = {
			"The ammo type (top of the ring) and count (bottom) use 13 pt Friz Quadrata, the game's own heaviest standard font, with a thick outline instead of a thin one, so they read as bold.",
			"Spacing still comes from each letter's measured width, and the no-overlap and stay-inside-the-band checks were rerun for the bolder, wider letters (BULLETS / ARROWS / NO AMMO with counts up to 5 digits, along the arc and upright).",
		},
	},
	{
		version = "0.5.2",
		date = "November 21, 2026",
		highlights = {
			"Fixed: the ammo text on the pet hub was crowded and unreadable.",
			"Ammo type now curves along the top of the ring, the count along the bottom.",
			"Bigger outlined letters, spaced by their real width; none ever overlap.",
			"Food count moved to a small badge below the ring. /reload is enough from 0.5.1.",
		},
		notes = {
			"Fixed: the ammo text inside the ring was hard to read (\"ELLETS 13/9\"): letters were a fixed angle apart, so wide ones overlapped and the start ran into the face.",
			"The ammo type (BULLETS, ARROWS or NO AMMO) now curves along the top of the band between the face and the XP ring, centred at 12 o'clock. The count curves along the bottom, centred at 6 o'clock, reading left to right (not upside down). Same colours: white, yellow at or under the low-ammo warning, red at 0.",
			"Letters are 12 pt with an outline, spaced by each letter's measured width plus a little padding, and checked so no two touch and none touch the face or the ring. The ring is a little larger to give them room.",
			"If this client cannot rotate text, or you type /huntsman hub ammorotate off, the letters stay upright on a gentle arc instead.",
			"The food count that sat on the face is now a small round badge just below the ring, so it no longer collides with the ammo count.",
			"/huntsman debug adds an \"ammo arc\" line: whether FontString:SetRotation exists, upright or along the arc, the arc lengths and whether it fits.",
		},
	},
	{
		version = "0.5.1",
		date = "November 21, 2026",
		highlights = {
			"Fixed: real happiness faces, no dark squares. Fully restart the game (new art files).",
			"Flyouts open sideways only (left buttons left, right buttons right), with no box.",
			"New Stable button: a portrait per pet, hover for everything. The Stable window is gone.",
			"Ammo type and count curve around the inside of the ring; the Ammo frame is gone.",
		},
		notes = {
			"Fixed: the face in the middle of the pet hub showed a blue swirl. The game's happiness atlas is not the face art on Forever. Huntsman now ships its own round faces (Media/face-happy, face-content, face-unhappy, and a grey paw with no pet).",
			"Fixed: a dark square showed when hovering the face, and behind the ring. The ring's backdrop is now a round disc image, the face has no border or square highlight, and every hub button shows a soft round glow on hover.",
			"Flyouts now open only to the side: buttons on the left of the hub open to the left, buttons on the right open to the right (Traps moved to the lower right). /huntsman hub flyout auto|left|right. The flyout has no box or border: just the round spell buttons in a row.",
			"Unlocked frames: the name tab is now centred above each frame instead of at its top-left corner.",
			"/huntsman debug adds a \"pet hub art\" line: which face texture loaded, and what the game's own happiness texture and atlas resolve to on this client.",
			"New: a Stable button on the pet hub (lower left). Its flyout shows one round portrait per pet you have (the active one ringed in green). Hover a portrait for everything Huntsman knows: name, level, family, slot, XP, loyalty, happiness, training points, diet, abilities (each once, highest rank) and when it was last updated. Clicking does nothing. Hidden until a pet is remembered.",
			"Removed: the Stable window. /huntsman stable now opens the hub's Stable flyout (in combat, click the Stable button instead). The roster is still saved the same way.",
			"New: your ammo type and count curve around the inside of the ring, between the XP ring and the face (for example BULLETS 1354): white, yellow at or under your low-ammo warning, red at 0. Hover the ring for the ammo item, quiver slots and the remembered vendor. The Ammo and quiver module checkbox turns it on or off.",
			"Removed: the separate Ammo frame (its saved position and hide-in-cities choice are cleared). The low-ammo and out-of-ammo notices and the ammo vendor memory work as before.",
			"New art files are in Media/: fully restart the game after updating (/reload does not find new files).",
		},
	},
	{
		version = "0.5.0",
		date = "November 21, 2026",
		highlights = {
			"New: pet hub. An XP ring and a happiness face you click to feed (never in combat).",
			"Round buttons around it open flyouts: aspects, tracking, pet, stings and traps.",
			"Replaces the pet bar and Feed button; tick Classic pet bar to keep them.",
			"New files: fully restart the game after updating (/reload is not enough).",
		},
		notes = {
			"New: Pet hub (module hub, on by default). One round, movable frame. The ring around it fills clockwise with your pet's XP (empty with no pet, full at max level); hover it for XP, level and training points.",
			"The face in the middle shows your pet's happiness (Happy, Content, Unhappy; a grey paw with no pet). Hover it for happiness and damage, loyalty and the food a click will use. Clicking it feeds your pet with exactly the same choice as the Feed button, the same no-food notice, and it never feeds in combat.",
			"Round buttons outside the ring open flyouts: Aspects, Tracking, Pet (Call, Dismiss, Revive, Mend, Feed, Tame Beast, Beast Lore, Eyes of the Beast), Stings & Mark, and Traps. Only spells you know are shown, cast at your highest rank, with cooldown swipes and tooltips. Groups with nothing known are hidden. The aspect and tracking buttons show the one that is active. Flyouts open and close in combat; their contents update after combat when you learn something.",
			"Flyouts open outward by default: /huntsman hub flyout auto|up|down|left|right. Size: /huntsman hub scale 0.5-2, or the mouse wheel over it when unlocked.",
			"The hub replaces the classic pet bar and Feed button. Options > \"Classic pet bar and Feed button\" (or /huntsman hub classic on) keeps them too; they also come back if you turn the Pet hub module off. The hub starts where your pet bar was. The unhappy-pet notice still works either way.",
			"/huntsman debug adds a pet hub line (ring fill, face, atlas, spells per group).",
			"From your debug report (Forever hides buffs, ranged speed and some unit info in combat): the Auto Shot bar keeps the ranged speed read out of combat (also across /reload); aspect reminders keep the state seen before the pull and only show notices out of combat, so no false alarms mid-fight; casting an aspect in combat clears the reminder.",
			"Mark and sting timers in combat come from your casts, even when the target's GUID is hidden, and are never dropped as missed while the target's debuffs are hidden. The pet hub keeps the last happiness and XP if they are hidden in combat.",
			"Fixed: /huntsman debug no longer flips debug messages on and off each time. Only /huntsman debug on or off changes them.",
		},
	},
	{
		version = "0.4.1",
		date = "November 21, 2026",
		highlights = {
			"Fixed: \"No food for your pet\" could show while the Feed button had food.",
			"The notice now waits until your pet's diet and bag items have loaded, then re-checks.",
			"It never shows while the Feed button has food, and goes away when food is found.",
			"New: /huntsman feed why lists each bag item with its ID and why it is used or skipped.",
		},
		notes = {
			"Fixed: the \"No food for your pet in your bags or bank\" notice could show while the Feed button had food and fed the pet fine. Right after a summon, login or zone change the game has not loaded your pet's diet yet and says it eats nothing; Huntsman believed that and showed the notice (and a resummon reset its 10-minute limit). The button picked the food a moment later, but the notice stayed up.",
			"The notice now uses the same choice as the button, waits until the pet's diet and every bag item's info have loaded, and only shows if there is still no food 3 seconds later. It never shows while the button has food, and a showing notice is cleared as soon as food is found. Resummoning no longer resets the 10-minute limit.",
			"New: /huntsman feed why prints your pet's diet, what the button uses, whether Huntsman trusts the no-food check yet, and one line per bag item (bag:slot, item ID, name, count, eats, quality, price, quest, reagent, item class, loaded) with USED, ok, last resort only or the reason it was skipped.",
			"The Feed button also re-checks when item info arrives from the server (GET_ITEM_INFO_RECEIVED).",
		},
	},
	{
		version = "0.4.0",
		date = "November 21, 2026",
		highlights = {
			"New modules, off by default: turn them on under Modules or /huntsman module <id> on.",
			"Aspect and tracking reminders; trap and Feign Death cooldown bars.",
			"Hunter's Mark and sting timers on your target; Tranquilizing Shot alert.",
			"New files: fully restart the game after updating (/reload is not enough).",
		},
		notes = {
			"New: Aspect and tracking reminders (id aspects). Shows NO ASPECT when you are in combat or target a hostile mob without one of your aspects up, and NO TRACKING out of combat (not in cities) when tracking is off. One quiet on-screen notice. When the game hides your buffs, it shows nothing rather than guess. /huntsman aspects ooc on also reminds you out of combat.",
			"New: Traps and Feign Death (id traps). Bars for the shared 30 s trap cooldown and the Feign Death cooldown, only while they are cooling down, plus how long you can keep feigning. The global cooldown is ignored. If the game hides cooldown values, Huntsman times your own casts instead.",
			"New: Mark and sting timers (id stings). Bars for your Hunter's Mark (2 min) and your sting on the current target (Serpent 15 s, Scorpid 20 s, Viper 8 s; one sting per Hunter per target). Uses your debuffs when the game lets addons read them, else your own casts on that target.",
			"New: Tranquilizing Shot alert (id tranq). If you know Tranquilizing Shot, shows TRANQ when your target has a Frenzy or Enrage effect. On Forever the shot removes Frenzy effects only, not magic buffs. When the game hides the target's buffs (often in combat) there is no alert.",
			"All four are off by default, movable with samples when unlocked, and can hide in cities. Only spells you know are used, matched by name so any rank works. No combat log.",
			"/huntsman debug lists the new game functions (spell known, cooldowns, auras, tracking) and what each module can read right now.",
			"Options: the Hide in cities list is now four columns so the page still fits.",
		},
	},
	{
		version = "0.3.3",
		date = "November 21, 2026",
		highlights = {
			"Fixed: Auto Shot, Range and Hawks frames can be dragged when unlocked again.",
			"Unlocked frames show a sample (Auto Shot bar, IN RANGE, two hawks) to place them.",
			"Positions are saved per character and kept by every update; lock hides samples.",
		},
		notes = {
			"Fixed: with frames unlocked, the Auto Shot bar, Range pill and Hawk bars snapped back to their default spot while you dragged them. They refresh many times a second, and each refresh re-applied the saved position. Refreshes now only show or hide a frame; the position is set when you log in, lock or unlock, scale, reset, or finish a drag.",
			"Unlocked, every Huntsman frame shows a sample so it can be found and placed even with no target, no hawks, no pet or in a city: an Auto Shot bar, \"IN RANGE\", two hawk bars, an ammo count, a pet bar and the notice line. Locking hides the samples.",
			"The Feed button still can't be moved in combat (it is a protected button); the other frames can.",
		},
	},
	{
		version = "0.3.2",
		date = "November 21, 2026",
		highlights = {
			"Stable roster: each pet ability is listed once, at its highest rank (Bite (Rank 3)).",
			"Old saved rosters are cleaned up too; visit a stable master to refresh them.",
			"/huntsman debug starts with the Huntsman version, to spot an old install.",
		},
		notes = {
			"Fixed: the Stable window listed every rank of an ability (\"Bite (Rank 1), Bite, Bite, Dash, Dash ...\"). Each ability now shows once with its highest rank, for example \"Bite (Rank 3), Dash (Rank 2), Furious Howl (Rank 1)\". The rank is read for every entry (spellbook rank text, else C_Spell.GetSpellSubtext of its spell id); an ability with no rank shows its name only.",
			"Rosters saved by older versions are cleaned up when you log in, and shown cleaned up everywhere. Opening a stable master refreshes every stabled pet.",
			"/huntsman debug now starts with the Huntsman version and client build, so an old copy still being loaded is easy to spot.",
			"Safeguard: a check in the release script now fails the build if tonumber is ever handed a function call directly (the cause of the old \"bad argument #2 to 'tonumber'\" error).",
		},
	},
	{
		version = "0.3.1",
		date = "November 21, 2026",
		highlights = {
			"Fixed: Lua error when reading your pet (stable:live, Compat.lua tonumber).",
			"Pet and stable data now accept numbers sent as text, and names sent as numbers.",
			"Loyalty refreshes on pet events Forever has; no more UNIT_PET_LOYALTY message.",
		},
		notes = {
			"Fixed: \"error in stable:live ... bad argument #2 to 'tonumber'\". The pet spellbook count (C_SpellBook.HasPetSpells) returns two values on Forever, and the second one was passed to tonumber as its base. Every tonumber call was checked and now takes exactly one value.",
			"Pet bar and Stable roster accept numbers that arrive as text (level, XP, training points, slot) and names that arrive as numbers (loyalty), from C_PetInfo and C_StableInfo.",
			"Removed the UNIT_PET_LOYALTY event (Forever does not have it). Loyalty now refreshes on UNIT_PET, PET_UI_UPDATE, PET_BAR_UPDATE, UNIT_PET_EXPERIENCE and pet UNIT_POWER_UPDATE.",
			"An event this client does not have is now reported at most once per session in debug mode, and never retried.",
		},
	},
	{
		version = "0.3.0",
		date = "November 21, 2026",
		highlights = {
			"Auto Shot bar for Forever: 0.5 s wind-up, HELD when moving or out of range, clip cost.",
			"Range pill: MELEE, DEAD ZONE (8 yd), IN RANGE or TOO FAR for your target.",
			"Summon Hawk bars (18 s, up to 2) with an optional sound, off by default.",
			"Ammo count from your bags (no double count), low-ammo notice, remembered vendor.",
			"Fixed: pet bar and Feed button no longer hide in cities. Feed uses cooking meat last.",
		},
		notes = {
			"New: Auto Shot bar built for Forever. It shows the reload, then the 0.5 s stand-still wind-up. If you move or the target is out of range or in the dead zone during the wind-up, it says HELD and counts how late the shot is. Aimed Shot does not reset it (Forever keeps Auto Shot firing). Shots come from the game's spell events, never the combat log.",
			"Clip cost: under the Auto Shot bar, how much later than ready your last shot fired, and the total for this fight. /huntsman autoshot clip off hides it.",
			"New: range pill for your hostile target: MELEE, DEAD ZONE (within 8 yd), IN RANGE or TOO FAR, from the game's spell range checks. A \"?\" means Huntsman had to guess between dead zone and too far.",
			"New: Summon Hawk timers. One bar per hawk, 18 s each, up to 2. Optional sound a few seconds before one ends: /huntsman hawks sound on, /huntsman hawks warn <seconds> (default 3). Off by default.",
			"New: ammo count from your bags, including quivers, so it never double counts the ammo slot. Quiver slots on hover. A quiet on-screen notice below 200 (/huntsman ammo low <count>) and at 0. Ammo vendors are learned when you open them, and the notice names the latest one for your faction.",
			"Fixed: the pet bar hid in cities whenever frames were locked. Hide clutter now only hides combat widgets (Auto Shot, range, hawks) in cities and inns, and each module has its own \"hide in cities\" choice (options, or /huntsman hide <module> on|off). Nothing hides in dungeons, raids or battlegrounds any more.",
			"Fixed: the drag label of an unlocked frame now sits above the frame instead of covering it, and the pet bar shows loyalty on its own line so it is not cut off.",
			"Fixed: the options page fits its window. It shows a short What's new list and a Full changelog button; the Changelog page scrolls.",
			"Feed: cooking meat is now used as a last resort, only when the bags have no other food and the bank has nothing to suggest. The keep list still applies.",
		},
	},
	{
		version = "0.2.0",
		date = "November 21, 2026",
		notes = {
			"New: Feed button. One click feeds your pet the best food in your bags that it eats (the game's own CanPetEatItem check). Cheap vendor food goes first; better-than-common, quest, cooking and valuable items (over 25 silver) are never used. Hover it to see what it will feed.",
			"The Feed button never feeds in combat: it greys out and does nothing until the fight ends.",
			"Huntsman remembers your bank (per character) each time you open it. When your bags have no food your pet eats, a quiet on-screen notice says which food to grab from the bank, or to buy some from a vendor if the bank has none. It shows once per pet summon or every 10 minutes at most, never in chat.",
			"Vendor food is learned from merchants you visit on Forever; no Classic food list is bundled.",
			"New: pet bar with happiness, loyalty, an XP bar (\"max level\" when capped) and unspent training points. Hover it for the numbers and diet. An unhappy pet gives one on-screen notice.",
			"New: Stable roster. Huntsman remembers every pet you have, per character: the active pet live, and every stable pet each time you visit a stable master. /huntsman stable shows name, family, level, XP, loyalty, happiness, diet, abilities with ranks, training points, slot and when each was last updated, anywhere.",
			"New commands: /huntsman feed (what the Feed button would use and why), /huntsman feed keep <item ID>, /huntsman feed sound on|off, /huntsman bank.",
			"Feed button and pet bar are movable with /huntsman unlock. The pet bar hides in cities when \"Hide in cities and instances\" is on; the Feed button always shows while a pet is out.",
		},
	},
	{
		version = "0.1.0",
		date = "November 21, 2026",
		notes = {
			"First build: the foundation only. No Hunter features yet; they are listed as \"coming soon\" in the options.",
			"Loads only on Hunters. On any other class Huntsman shows nothing and prints nothing.",
			"Quiet by default: no login message and no chat lines unless you type a command.",
			"Main window (/huntsman) with the module list. Escape does not close it; use its X, the minimap button or /huntsman.",
			"Minimap button: left-click opens the window, right-click opens a menu whose toggles keep it open. It closes on a click outside it.",
			"Options in Esc > Options > AddOns > Huntsman: lock frames, frame scale, sounds, quiet mode, hide clutter in cities and instances, minimap button, plus Changelog, Commands and About pages.",
			"Unlock (/huntsman unlock) shows a green box on every Huntsman frame so you can drag it; positions and scale are saved per character. /huntsman reset puts them back.",
			"Stable roster window reserved (/huntsman stable). It fills in when the Stable module arrives.",
		},
	},
}

function Log.Text()
	local hex = ns.ThemeHex()
	local out = {}
	for _, r in ipairs(Log.releases) do
		out[#out + 1] = "|cff" .. hex .. "v" .. r.version .. "|r  " .. r.date
		for _, n in ipairs(r.notes) do out[#out + 1] = "  - " .. n end
		out[#out + 1] = ""
	end
	return table.concat(out, "\n")
end

function Log.Markdown()
	local out = { "# Huntsman changelog", "", "Generated from Changelog.lua. Newest first.", "" }
	for _, r in ipairs(Log.releases) do
		out[#out + 1] = "## v" .. r.version .. " — " .. r.date
		out[#out + 1] = ""
		for _, n in ipairs(r.notes) do out[#out + 1] = "- " .. n end
		out[#out + 1] = ""
	end
	return table.concat(out, "\n")
end

function Log.AboutText()
	return table.concat({
		ns.NAME .. " v" .. ns.VERSION,
		"An all-in-one Hunter addon built only for WoW: Forever (interface 16001).",
		"",
		"Made by " .. Log.author .. "  " .. Log.twitch,
		"License: " .. Log.license .. " (see LICENSE). No third-party code or data is bundled (see THIRD_PARTY.md).",
	}, "\n")
end
