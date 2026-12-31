Vehicle Fire Control 0.3.4 • Compact range panel
Close Defilade. Move the previous VehicleFireControl folder outside mods.
Extract this ZIP into Defilade/mods so mods/VehicleFireControl/main.gd exists.
Enable Vehicle Fire Control and restart. Keep PeekReturn 0.6.4 installed if used.
Disable BattlefieldLoot when using PeekReturn. This folder works independently.

Air defence • WikiTactics Skirmish references
Gepard / Flakpanzer AA guns 9–230 m, cyan. Kub radar missiles 44–260 m, red.
Select one vehicle to see the reference without an enemy in sight.
If the game gives no recognised weapon profile, AA reference offers two
manual choices. Click the matching vehicle. This selection is specific to the
unit for the current session. Unsupported utility vehicles can also show this
fallback. Collapse the header to minimise it.
Hover an airborne hostile helicopter to compare straight-line 3D distance.
The game must expose the contact to its hover command. Plane and drone
identification is experimental. Ground targets are excluded in AA mode.
These estimates do not check radar, ammunition, terrain or actual firing permission.

Select one friendly vehicle. Hover over a visible enemy vehicle. In PeekReturn
you can also Shift + right-click a visible enemy tank to maintain the line after
moving the cursor away. A hovered contact temporarily takes priority.
Line ON/OFF switches the overlay on or off for the session. It leaves tracking,
the aim marker and movement orders intact. The title collapses details.
No lines to terrain, infantry or hidden contacts. No range rings.

Select a weapon row to inspect its reach. Uncheck it to resume automatic selection
(first matching distance, otherwise first row). Gold is main gun, 100 mm or rockets.
Cyan is cannon or MG. Red is guided missile. Solid is within distance limits.
Dashed means outside. A plus sign gives the extra distance to close.
The overlay compares 3D vehicle positions. It cannot guarantee line of sight,
weapon readiness, target eligibility or a hit. The colour shows the selected
range comparison, not the weapon the game will fire. No weapon orders are changed.
Tank range uses hull_reach and the vehicle-specific ANSWER_REACH calculation.
[ref] denotes fixed Skirmish values from https://defilade.wikitactics.com/vehicles/#ranges
for air defence, BMP 100 mm, Apache and Hind cannons. Other modes may differ.
F diagnostic compares matching boolean fields 350 ms after F, leaving the
key available to the game. Latest result in user://VehicleFireControl.log.
Tested with Godot 4.8 mock classes. Live Defilade and networking unverified.

0.3.4 | AA range pin
Select one friendly Gepard or Kub. If identification fails, choose the
matching manual profile. Auto clears the override. Enable Line ON.
Shift + right-click a visible enemy aircraft to pin its distance. Move the
mouse away. Repeat on the same contact or press Unlock to clear it.
Shift + right-click another visible aircraft to replace the pin.
Other clicks, including Shift + right-click on empty terrain, remain
available to the game. Line OFF hides the line but keeps the distance.
The label Pinned marks your own range reference. It does not indicate
a weapon lock, aim the vehicle, queue movement or request a shot.
The pin clears on selection changes, destruction, landing, leaving the
screen or loss of native hover recognition. Hovering again may still
show a temporary measurement. The manual choices remain available.

The AA marker uses local input and the game's hover target check. It
sends no network messages. Online, automatic last-hover tracking is
disabled. In offline tests, Tracked and Last hover may still appear
after unlocking if the native vehicle card reports a lock. Last hover
can differ from the actual target. Card status needs readable English UI
text. Distance only means the status couldn't be read.
No other mod is required except the existing Defilade script loader.
For a private lobby test, use only VehicleFireControl on one client.
Check as host and guest against an unmodded peer. Verify that pinning
does not issue a queued order, that loss of visibility clears the pin
and that ordinary right-click still works. Check event rules before use.
Live multiplayer compatibility and tournament approval are unverified.
