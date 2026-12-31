Team Engagement 0.1.5 | Offline Sandbox
Close Defilade. Replace only mods/TeamEngagement with this folder.
Use DefiladeSE. Leave TeamTools removed. No vehicle mod is required.
Roll back with the retained TeamEngagement-0.1.4-Sandbox.zip.

Select a launcher team and hover an eligible vehicle. Shift + right-click
pins the displayed distance. Repeat over the vehicle or click Cancel Pin.
The pin does not issue an attack order or cancel a native one. Gold on
the heading means pinned. A gold line means attack_hull matched the pin.
It does not confirm missile lock. A pin can still clear on deselection,
loss of target recognition or moving the target off screen.

Revision from 0.1.4
main.gd replaces the upper strip with a two-row right-side panel styled
against PeekReturn 0.6.4. It accounts for visible known panels, reserves
map and order space and hides if no clear slot fits. Unknown overlays
can still overlap. The input trace is TeamEngagement-input-015.txt.
mod.json changes the version and description. Prior instructions are
in REVISION-014.txt. Weapon ranges and input bindings are unchanged.

Godot 4.8 headless checks passed for the entry script, mock initialisation,
standby takeover, pin and release, simulated Cancel Pin click, network
and pause guards, and layout cases listed in HANDOVER.md at bundle root.
In Sandbox verify the panel with the unit card and TAB toggle visible,
pin a moving aircraft, check the readout remains legible, then cancel.
Check ATGM and RPG separately. RPG maximum is an unreliable reference.
No live game or multiplayer verification for this revision.
