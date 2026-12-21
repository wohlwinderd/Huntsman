# Huntsman

All-in-one Hunter helper for **WoW: Forever** (interface 16001, client 1.60.1). Free, standalone, no other addons needed.

Made by Raxxiety  twitch.tv/raxxiety

**v0.5.0 adds the pet hub:** one round frame with an XP ring for your pet, a happiness face in the middle that feeds your pet when clicked (never in combat), and round buttons around it that open flyouts of your aspects, tracking, pet spells and the stable. It replaces the pet bar and Feed button by default; tick "Classic pet bar and Feed button" in the options (or `/huntsman hub classic on`) to keep them.

**v0.4.0 completed the module list:** aspect and tracking reminders, trap and Feign Death cooldowns, Hunter's Mark and sting timers, and a Tranquilizing Shot alert. These four are **off by default**: tick them under Modules in the options or the main window, or type `/huntsman module aspects on` (ids `aspects`, `traps`, `stings`, `tranq`). They join v0.3.0's Auto Shot bar, range pill, hawk timers and ammo counter, and v0.2.0's Feed button, pet bar and stable roster.

## Install

1. Delete the old `Huntsman` folder, then unzip `Huntsman-v0.5.5.zip` into `World of Warcraft\_forever_\Interface\AddOns` so you have a folder named exactly `Huntsman` (not `Huntsman\Huntsman` and not `Huntsman-v0.5.5`).
2. **Fully restart the game.** v0.5.5 adds TameData.lua and Modules\TameInfo.lua; `/reload` does not find new files.
3. On the character-select AddOns screen, make sure Huntsman is ticked. If it says "out of date", tick "Load out of date AddOns" and tell Raxxiety the number from `/dump select(4, GetBuildInfo())`.

Huntsman only runs on Hunters. On other classes it shows nothing, prints nothing and saves nothing.

## What it does now

- **Quiet by default.** No login message and no chat lines unless you type a command.
- **Main window** (`/huntsman`): the module list and buttons for Unlock and Options. Hidden at login. Escape does not close it; use its X, the minimap button or `/huntsman`.
- **Minimap button.** Left-click opens the window. Right-click opens a menu with Lock frames, Sounds, Quiet mode and Hide combat widgets in cities; the menu stays open while you flip them and closes when you click outside it. Drag the button around the rim.
- **Options** in Esc > Options > AddOns > Huntsman: lock frames, frame scale, sounds, quiet mode, hide combat widgets in cities, minimap button, the module list, a "Hide in cities" choice per frame, a short What's new list, and Changelog (scrolls), Commands and About pages.
- **Movable frames.** `/huntsman unlock` shows every Huntsman frame with a sample and a green box, even ones that have nothing to show right now. Drag it to move, use the mouse wheel over it to resize that frame, then `/huntsman lock`. Positions and sizes are saved per character. `/huntsman reset` puts them back.
- **Hide combat widgets in cities** (on by default): the Auto Shot bar, range pill and hawk bars (and the new aspect, trap, sting and Tranq frames) hide in cities and inns. The pet hub (with its ammo text), pet bar and Feed button stay. Change it per frame in the options or with `/huntsman hide <module> on|off`. Nothing hides in dungeons, raids or battlegrounds.
- **Pet hub** (on by default). A ring around the frame fills clockwise with your pet's XP (empty with no pet, full at max level), and a second ring just outside it fills with your running speed (empty when standing still; the scale is larger for Tauren because of Plainsrunning, up to +60%). Hover the rings for XP, level, training points, yards/sec and percent. Turn the speed ring off with `/huntsman module speed off`. The face in the middle shows happiness with Huntsman's own round faces (green smile, yellow neutral, red frown; a grey paw with no pet); hover it for happiness, damage, loyalty and the food a click uses. **Click the face to feed** with the same choice as the Feed button below; it never feeds in combat. Right-click the face to dismiss your pet, Shift-click to set Growl autocast for group / solo (no feeding; the face glows orange while it is wrong), Ctrl-right-click to release the pet (always asks first). With no pet out, the face shows Call Pet (or Revive Pet when your pet is dead) and a click casts it, also in combat. The number of that food in your bags shows in a gold-rimmed badge at 6 o'clock, just below the rings, clear of the buttons. Round buttons outside the ring open flyouts: Aspects, Tracking, Pet (Call, Dismiss, Revive, Mend, Feed, Tame Beast, Beast Lore, Eyes of the Beast), and the Stable. Only spells you know, at your highest rank, with cooldown swipes; groups with nothing known are hidden. A **Stable** button opens round portraits of your pets (hover for all their details; hidden until a pet is remembered). Flyouts open sideways (left-side buttons to the left, right-side to the right) as a row of round buttons with no box, and open and close in combat. `/huntsman hub flyout auto|left|right`, `/huntsman hub scale <0.5-2>`.
- **Feed button** (classic layout; the hub face does the same). One click feeds your pet the best food in your bags that it eats. Cheap vendor food goes first. Better-than-common, quest and valuable (over 25 silver) items are never used. Cooking meat is a last resort: only when the bags have nothing else and the bank has nothing to suggest. Hover it to see what it will feed; `/huntsman feed` explains the choice. It **never feeds in combat**: it greys out until the fight ends.
- **Bank memory.** Each time you open your bank, Huntsman remembers its food (per character). With no pet food in your bags, a quiet on-screen notice says which food to grab from the bank, or to buy some from a vendor if the bank has none. At most once per summon or every 10 minutes, never in chat. Vendor food is learned from merchants you visit.
- **Pet bar** (classic layout). Happiness, loyalty, an XP bar ("max level" when capped) and unspent training points. Hover for the numbers and diet. A quiet notice when your pet gets unhappy.
- **Auto Shot bar.** Reload, then Forever's 0.5 s stand-still wind-up. Moving, the dead zone or too much distance during the wind-up shows **HELD** with how late the shot is. Aimed Shot does not reset it. Under the bar: how much your last clipped shot cost and the total this fight.
- **Range pill.** For a hostile target: MELEE, DEAD ZONE (within 8 yd), IN RANGE or TOO FAR, from the game's spell range checks (bands, not yards). A "?" means it had to guess.
- **Summon Hawk timers.** A bar per hawk (18 s, up to 2). Optional sound a few seconds before one ends, off by default.
- **Ammo and quiver.** Your ammo type curves along the top of the band inside the pet hub's ring (e.g. "BULLETS") and the count along the bottom (e.g. "1379"), in bold outlined letters that follow the curve, sized to fit (12 pt down to 9) and spaced so they never overlap (`/huntsman hub ammorotate off` keeps the letters upright): white, red below the low level (default 250). Counted from your bags (never double counted); hover the ring for the ammo item, quiver slots and the last ammo vendor you visited for your faction. One on-screen warning when you drop below the low level, one more below the critical level (default 100) and at 0; each only once per crossing, re-armed when you buy back above the low level. No chat; sound off by default. The module checkbox turns the ring text on or off. (There is no separate Ammo frame since v0.5.1.)
- **Aspect and tracking reminders** (off by default). NO ASPECT when you are in combat or target a hostile mob without one of your aspects up; NO TRACKING out of combat, outside cities, when tracking is off. One quiet on-screen notice. `/huntsman aspects ooc on` also reminds you out of combat. If the game hides your buffs it shows nothing rather than guess.
- **Traps and Feign Death** (off by default). Bars for the shared 30 s trap cooldown and the Feign Death cooldown while they cool down (the global cooldown is ignored), and how long you can keep feigning. If the game hides cooldown values, Huntsman times your own casts.
- **Mark and sting timers** (off by default). Your Hunter's Mark (2 min) and your sting (Serpent 15 s, Scorpid 20 s, Viper 8 s) on the current target, from your debuffs when readable, else from your own casts on that target.
- **Tranquilizing Shot alert** (off by default). If you know Tranquilizing Shot, TRANQ shows when your target has a Frenzy or Enrage effect. On Forever the shot removes Frenzy effects only, so magic buffs are not flagged. Skipped when the game hides the target's buffs (often in combat).
- **Tame info in tooltips** (on by default). Hover a beast you could tame: its tooltip shows the pet ability ranks it teaches when tamed (e.g. "Teaches: Bite (Rank 4), Furious Howl (Rank 2)") and its family, or the family's abilities for a beast not in the table. Which beast teaches what is **Classic data** (Petopia Classic; the Forever client has no such table), so it may differ on Forever; ranks Forever removed are filtered out. Since v0.5.6 the beast list and families come from **Zockify's WoW Forever Hunter Pet Finder** (<https://www.zockify.com/forever/hunter/pets/>, thanks Zockify): 513 Forever beasts including the Zephras Isle foxes. Zockify has no per-beast ranks, so rank lines say "ranks are Classic data"; a Forever beast without known ranks shows its family's abilities, and beasts only in Classic sources keep the "Classic data" label. See THIRD_PARTY.md.
- **Stable** (the Stable button on the pet hub, lower left, or `/huntsman stable`). One round portrait per pet (the active one ringed); hover a portrait for everything Huntsman knows. Every pet you have, per character, anywhere: name, family, level, XP, loyalty, happiness, diet, abilities (each once, at its highest rank), training points, stable slot and when it was last updated. The active pet updates live; stabled pets update each time you visit a stable master.

## Commands

`/huntsman` or `/hsm`. `/huntsman help` prints the full list.

| Command | What it does |
| --- | --- |
| `/huntsman` | Open or close the window |
| `/huntsman config` | Options |
| `/huntsman stable` | Open or close the pet hub's Stable flyout (in combat, click the Stable button) |
| `/huntsman lock` / `unlock` | Lock or unlock Huntsman frames |
| `/huntsman reset` | Reset frame positions and scale |
| `/huntsman scale <0.5-2>` | Scale of all Huntsman frames |
| `/huntsman sound on\|off` | All Huntsman sounds |
| `/huntsman quiet on\|off` | Quiet mode (on by default) |
| `/huntsman clutter on\|off` | Hide combat widgets in cities (on by default) |
| `/huntsman hide <module> on\|off` | Whether that module's frame hides in cities |
| `/huntsman minimap on\|off` | Minimap button |
| `/huntsman feed` | What the Feed button uses, and why other items are skipped |
| `/huntsman hub classic on\|off` | Also show the classic pet bar and Feed button (off by default) |
| `/huntsman hub flyout auto\|left\|right` | Which way the hub's flyouts open (auto = left-side buttons open left, right-side open right) |
| `/huntsman hub ammorotate on\|off` | Ammo letters follow the ring (on) or stay upright |
| `/huntsman hub scale <0.5-2>` | Size of the pet hub |
| `/huntsman feed why` | Every bag item with its ID and why the Feed button uses or skips it (paste this in a bug report) |
| `/huntsman feed keep <item ID>` | Never feed that item (`unkeep` undoes it) |
| `/huntsman feed sound on\|off` | Sound with the "no food" notice (off by default) |
| `/huntsman bank` | Pet food in your saved bank snapshot |
| `/huntsman autoshot clip on\|off` | Clip-cost line under the Auto Shot bar |
| `/huntsman hawks sound on\|off` | Sound before a hawk ends (off by default) |
| `/huntsman hawks warn <seconds>` | When that sound plays (default 3 s left) |
| `/huntsman ammo` | Ammo count, quiver and remembered vendor |
| `/huntsman ammo low <count>` | Low level: red count and one warning (default 250) |
| `/huntsman ammo critical <count>` | Critical warning (default 100) |
| `/huntsman growl [solo on\|off]` | Auto Growl state; solo: turn Growl back on (default) or leave it |
| `/huntsman modules` | List modules |
| `/huntsman module <id> on\|off` | Turn one module on or off |
| `/huntsman changelog` / `commands` / `version` | Info |
| `/huntsman debug` | Which game APIs your client has and live values (paste it in a bug report) |
| `/huntsman debug on\|off` | Debug messages on or off |

## Built for Forever

Forever runs a modern client with addon restrictions. Huntsman never reads the combat log, never saves or compares hidden ("secret") combat values, only changes protected frames out of combat, and checks every game function before using it, so a missing one is skipped instead of causing a Lua error. Settings are versioned and kept across updates.

## License

GPL-3.0 (see `LICENSE`). No third-party code or data is bundled (see `THIRD_PARTY.md`).

## Threat window (v0.5.28, on by default)

Bars for your threat on your current target, your pet's, and your party or raid members', all sorted together by threat, highest first. The top bar is red (normally whoever is tanking). Every other bar uses that person's class colour; your pet is a darker hunter green. Against bosses Forever hides the percent, so the window shows OK / High / Aggro instead (header says "levels only") and sorts by that level. It only reads threat, never touches protected actions, and never uses the combat log. Toggle it from the minimap right-click menu, Options > Modules or `/huntsman threat on|off`. Extras, off by default: `/huntsman threat alert on` (one on-screen warning when your own percent crosses the warn level, default 80%) and `/huntsman threat hints on` (shows which of Feign Death / Disengage is ready while you are near aggro in a group). Also `warn <50-99>`, `rows <1-8>`, `pet`, `group`, `debug`.

## Using less CPU (v0.5.26)

`/huntsman cpu` prints the game's own per-frame timer for Huntsman (milliseconds per frame: session average, last 60 frames, peak, and how many frames went over 1, 5 and 10 ms). `/huntsman cpu on` also times each part of Huntsman (events per module, threat window, pet hub drawing, speed ring, ammo scan); play a pull, then `/huntsman cpu`. `/huntsman cpu off` stops it and `/huntsman cpu reset` clears the counters. Nothing is measured or printed unless you ask.

## Opening Options in combat (v0.5.27)

Clicking Options (minimap menu, the main window, `/huntsman config`, `/huntsman commands` or `/huntsman changelog`) during a fight no longer tries to open the game's settings panel (that call is protected and caused a blocked-action popup). Huntsman prints one line, "Settings will open after combat.", and opens the panel when the fight ends.

## v0.5.30

Stable master visits clean up old pets reliably (C_StableInfo and the old call, retries, works with an empty stable). Pet Training shows only the ranks the pet's spellbook shows, and it has filter tabs (All / To Learn / Ready Now), collapsible ability bars and a visible scroll bar. `/huntsman pets debug` prints what the game returned and what is saved.

## v0.5.29

The minimap button's hover glow is additive, so hovering no longer draws a black square. Pet Training never lists "Unknown" pets, syncs to your real pets when you visit a stable master, and each pet that is not out has a small x to remove it. The Pet Training window is wider and cleaner: highlighted sidebar cards, a two-line header, ability header bars, alternating row shading and a Hide known button.
