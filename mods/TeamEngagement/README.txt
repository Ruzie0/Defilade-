Team Engagement 0.1.8 | Offline Sandbox diagnostic
Source TeamEngagement-0.1.7-Sandbox.zip. Close Defilade and replace only
mods/TeamEngagement with this archive's TeamEngagement folder. DefiladeSE
required. Restore the same folder from 0.1.7 to roll back.

main.gd changes the RPG visual estimate and its diagnostic records.
mod.json updates version and description. Previous README.txt retained
as REVISION-017.txt. No native firing or targeting changes. ATGM and
MANPADS remain in this build with their existing calculations.

Ground RPG estimates from player testing are 58 m against moving vehicles
and 90 m against stopped vehicles. RPG minimum lookup unchanged with
unverified 11 m fallback. Replays 01-14-44 and 01-21-01 show rooftop
fire at 160.0 and 179.3 m. Roof factor above 1 selects 180 m directly
for both states pending moving-target evidence. Roof ? means the lookup
failed and ground estimates are shown. No exact native cutoff established.

Motion uses horizontal vehicle displacement in world coordinates.
0.10 m triggers Moving. Below that for 400 ms gives Stopped. A new
target or a sample gap over 250 ms restarts detection. These are display
heuristics. Slow movement, jitter, game speed or frame stalls can affect
classification. The ground line is dashed during initial detection.
A solid line indicates an estimated distance check with no known empty
state. It does not guarantee sight, acquisition or a shot.

Stock Godot 4.8 headless script check and mocks passed. Tested lateral
movement, 57/70 m moving, 70/90.1 m stopped, simulated roof factor 2
at 179.3/181 m, empty ammo, unknown roof and a mock ATGM reach value.
Selection, cancellation and helicopter retry regression mocks passed.
No live Defilade or multiplayer tests performed.

Sandbox checks
Shift+right-click a ground vehicle with an RPG team selected. Test at
70 m moving across the team, stopped, then moving again. Expect dashed,
solid, then dashed. Check near 58 and 90 m. Repeat on a rooftop near
180 m with moving and stationary vehicles and compare actual launches.
Save the replay and user://TeamEngagement.txt and TeamEngagement-input-018.txt
before restarting. Initial ground Checking samples are omitted.
