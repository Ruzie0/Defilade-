PEEKRETURN 0.6.4    |    ENGLISH STANDALONE TEST BUILD
Target: Defilade Steam v0.1.283 on Windows with a working script mod loader.
Separate VFC handles the range line. It includes vehicle logic
adapted from the provided Tactical Takeover 1.1.1 scripts. No BattlefieldLoot
installation is required. No loader, DLL or game assets are included.

Install
1. Exit the game and manager. Move any older PeekReturn folder outside mods.
2. Disable BattlefieldLoot in the manager. Keep the underlying mod loader
   enabled. Do not delete backups, shared loaders or original game files.
3. Extract the ZIP into your Defilade/mods folder. Verify these paths
   mods/PeekReturn/main.gd and mods/PeekReturn/mod.json
4. Enable PeekReturn in the manager and launch. Use only one vehicle controller.
   To roll back, close the game, move PeekReturn outside mods and restore
   your previous setup.

Hull facing • local tanks and IFVs
Hull ON is the default per vehicle. Click it to switch to Hull OFF.
When stopped, a visible tracked vehicle takes priority over the current firing
target. A point lock supplies a fixed direction if there is no vehicle target.
The game handles rotation and may fire before the hull finishes turning.
Movement and reverse orders retain steering. The mod does not rotate the model
directly or adjust armour values. Cancel Aim releases a manual lock. Use Hull
OFF to stop the mod from also following automatic targets. No new network
messages are used and the remote guest panel has no hull switch.

Tank quick test
Start Sandbox combat (Into the Fight) before selecting a single friendly
tank. Leave first-person/direct control. The orders panel docks at the lower right above
Vehicle Fire Control and Vehicle Path when installed. It follows their visible
sizes and moves down when they close. On short screens it can move beside
the stack or hide if space runs out. Close Build mode to restore the panel. Select a target priority or leave
Game Default. Threat Vehicles First ranks combat vehicles, infantry, then
support vehicles. All Vehicles First includes transports. Infantry First
favours infantry. Priorities govern automatic search.

1. Optional: Shift + right-click directly on visible enemy armour to track.
   Shift + right-drag towards a point watches it. Ctrl + right-drag fixes
   a bearing. Cancel Aim releases the aim order.
2. Click Smart Peek. Wait Until Clear is mutually exclusive with Peek.
3. Right-click clear ground at least 5 m in front of the hull. Try 10 m
   the first time. Alternatively left-drag from near the selected tank
   with Peek on, or use Ctrl + left-drag. Cyan marks the route, gold the aim.
   Shift + right-click on ground appends a waypoint.
4. The tank attempts to advance, fire, reverse and repeat when reloaded.
   Terrain, crew, ammunition, line of sight and hold fire still matter.
   Stop Movement ends the current route. Toggle Smart Peek off to resume
   normal movement. Cancelling while exposed may require a manual retreat.
IFVs, APCs and eligible MRAPs get ground controls. Smart Peek is tank-only.

Gunship
Select one missile or rocket gunship. Position it at the desired return
point, enable Range Peek and right-click a visible enemy. Shift + right-click
adds targets. Another entry for the same target schedules a follow-up.
Return Now cancels remaining targets and orders withdrawal.

Multiplayer
For official two-team co-op, place all humans on one team against AI.
Use this build on the actual host and each client wanting the panel.
An unmodded host cannot provide remote Peek. No competitive PvP support.
Solo and supported co-op hosting may use the game's single-process mode.
Large battles can increase CPU load.

Troubleshooting
Press Alt+I for status. Check %APPDATA%\Godot\app_userdata\Defilade\PeekReturn.log
after launch. If absent, check the manager, loader and folder nesting.
If no panel appears, check the match has started, only one unit is selected,
and no menu or manual aim mode is open. Restart after changing mods.

Verification
Six scripts loaded under Godot 4.8 with simulated Defilade classes. Mock checks
cover panel visibility, priorities, tank route and return logic, 
gunship controls and session filters. The actual game, live networking and
manager integration have not been tested here.

Credits
Unofficial modified edition for free non-commercial use. Adapted from
Tactical Takeover V1.1.1 by Helldiver-Panda (Bilibili).
Original community tools by VannilaCat. See credits for supplied notices.
Changes include optional hull facing and a compact warm HUD in 0.6.4, English controls,
vehicle-only command handling and mouse shortcuts. The wider mod's inventory,
elite, infantry, local battle and construction systems are omitted.
No endorsement by the original creators or game developer is implied.
