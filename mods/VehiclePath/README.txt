VEHICLE PATH 0.1.7   /   Standalone test build
For Defilade with a working script mod loader. Based on the 0.1.283 interfaces.
Close the game. Copy the VehiclePath folder into Defilade/mods, giving mods/VehiclePath/main.gd.
Enable Vehicle Path in the manager. Disable BattlefieldLoot and other R-key
reverse mods, then restart. This folder contains no DLL, loader or PCK.
Remove the VehiclePath folder with the game closed to uninstall.

Start Sandbox combat and select one friendly ground vehicle in tactical view.
Ctrl + left drag from near the hull to draw a cyan route. Release to order.
Esc or right-click cancels the drawing. The initial direction determines gear.
Click Reverse to Cursor in the lower-right Vehicle Path panel. The indicator
changes from OFF to ON. Click again to switch it off. R only issues an order.
Point at open ground 10–20 m behind
the hull and tap R. An amber marker confirms the requested destination.
Move the pointer away to confirm that the endpoint stays put. Try an offset
destination and then a normal move. OFF leaves future R presses to the game.
The toggle starts OFF at launch and is shared across your selections.
Changing the toggle does not cancel an already issued movement order.

Reverse uses the ground point at keypress. It never reads the old travel trail.
The driver can turn to orient the rear, and the map can require a detour.
Native stopping tolerance, terrain, tracks, cover and path rejection apply.
If you see the original reverse action too, switch OFF and check for duplicate
R bindings. Native keyboard polling and physical movement need live testing.

Optional PeekReturn 0.6.9 handles Ctrl-drag for its supported vehicles when
active, preserving Smart Peek. R to cursor replaces its active movement and
turns off Smart Peek and Wait Until Clear for that vehicle. Re-enable as needed.
Vehicle Fire Control 0.3.6 is optional. The strip stays at the far bottom right.
See REVISION.txt for HUD checks and the new client report name.
Full reverse requires a locally simulated vehicle. Network replicas get route input and diagnostics.
Tested with simulated Godot 4.8 vehicle and session objects only.

Unofficial, free non-commercial modification of Tactical Takeover 1.1.1 by
Helldiver-Panda via PeekReturn 0.6.2. Original community tools by VannilaCat.
Changes include warm HUD styling, separate route input, reverse-to-cursor orders, session checks,
English controls and optional mod coordination. Original notices in credits.
No endorsement by the original authors or the game developer is implied.
