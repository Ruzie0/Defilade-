# Defilade Mod Dev — handover, 31 December 2026

Start with this bundle's source and manifests. The target game version in the vehicle documentation is 0.1.283. The installed game and loader versions have not been verified. Inspect actual scripts before changes. Keep independent versions, rollback copies and test notes. No live multiplayer claims.

## Current package audit

Compared the original Defilade-Mods.zip to the tree of Defilade-Mods.bundle at a00024a. Their source files matched. This revision is R2.

| Module | R2 | Audit result |
|---|---|---|
| PeekReturn | 0.6.4 | Matches Defilade-Vehicle-UI-0.6.4.zip. Standalone 0.6.3 has an older panel. |
| VehiclePath | 0.1.2 | Matches the vehicle bundle. Corrected the README reference to Vehicle Fire Control 0.3.4. No script change. |
| VehicleFireControl | 0.3.4 | Matches the standalone 0.3.4 archive. The older vehicle bundle has 0.3.1. |
| EnhancedOrders | 0.1.3 | Matches standalone Sandbox release. |
| TeamEngagement | 0.1.5 | Added to full bundle. UI update based on saved 0.1.4. See module README. |
| OrdersCheck | 0.3.1 | Replaced 0.2.0 with the later launcher-focused report. Optional diagnostics only. |

Keep TeamTools removed. Mortar features are out of scope. OrdersCheck includes existing mortar inspection and is separate from playable mods. Preserve all credits. Restore the original full ZIP or Git parent to undo the bundle update. Restore standalone TeamEngagement 0.1.4 separately for its previous panel.

## Evidence and outstanding work

The user wants one team mod for MANPADS, ATGM and RPG range, persistent priority targeting with cancellation, and native engagement within range without unwanted movement. TeamEngagement currently provides a visual pin only. No attack command is sent. Avoid assuming that attack_hull equality proves weapon lock. The RPG 420 m reference is unreliable. Verify moving and stationary limits, roof effects and ATGM deployment before changing range logic.

The 23-12-14 replay and TeamEngagement-input-013.txt plus TeamEngagement.txt from 0.1.3 showed a 160 m MANPADS readout, a launch near 157.6 m and two controllers in one process. The launch does not prove forced targeting. Version 0.1.4 added controller election and cancellation. Neither 0.1.4 nor 0.1.5 has live verification here. Investigate the native infantry order implementation before assigning targets. Existing OrdersCheck reports identify method names but do not establish side effects. Do not repeat the original single-helicopter test to prove priority.

## UI and checks

PeekReturn 0.6.4 sets a 340 minimum width, 13 font size, 25 minimum button height, 5 padding and 3 row spacing. Isolated Godot 4.8 default-theme measurements of its UI construction gave 340 × 91 for armour and 340 × 56 for helicopters. The older 422 minimum belongs to 0.6.3. Actual game theme and scaling may differ.

TeamEngagement measured 340 × 56 in pinned MANPADS and ATGM examples. Headless mock layouts at 1280 × 720, 1920 × 1080, 2560 × 1440 and 3440 × 1440 avoided simulated map, unit panel and PeekReturn panels. Also tested no available slot. Verify in-game at the user's scale. No full game runtime available.

Stock Godot check-only passed TeamEngagement, EnhancedOrders and PeekReturn main.gd. Nine other scripts could not be fully checked outside Defilade because game symbols such as Vehicle, Helicopter, Game, MatchConfig, SoloSplit and Net were unavailable. No full-bundle gameplay, networking or compatibility test was performed.
