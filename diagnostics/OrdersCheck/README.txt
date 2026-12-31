Orders Check 0.2.0 | Offline Sandbox only | DefiladeSE required
Close Defilade and move any old OrdersCheck outside mods. Extract the OrdersCheck
folder to Defilade/mods. Enable the new version, then start offline Sandbox combat.

1. With Classic Orders, select a squad and wait one second. Hold TAB for one
second. Try a weapon team and a medic. Repeat with New Orders.
2. Select a loaded ammo truck alone and wait one second. Repeat with a utility
vehicle, MRAP or M1130. Check the vehicle before and after parking near a squad
that needs ammunition. To capture a change, deselect for a second and reselect.
3. Look for an explicit vehicle order to leave a crate on empty ground.
A crate counter, DISMOUNT or ISSUING alone does not demonstrate manual drop.
4. Search %APPDATA% for OrdersCheck-0.2.txt. Reports append across launches.
Note which layout you used first. Remove the diagnostic before playing online.

Each session records up to 40 samples. The script checks selected-unit metadata,
matching input bindings, recognised visible English button labels, disabled
state, callback names and UI scripts. The game may draw a custom menu without
buttons or consume TAB first. The script does not bind or consume TAB.
Selection sampling works independently. Method names are leads, not proof of
player access. A blank result cannot rule out a command.

Enhanced Orders design goal: one deliberate input may invoke an existing player
order, including the AI behaviour the game normally performs. Keep targeting,
availability checks and native network handling. This separate diagnostic never
invokes gameplay commands. It skips online sessions as reported by DefiladeSE.
Mock tested in Godot 4.8. Live game and tournament compatibility unverified.
