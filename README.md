# Defilade mods

The [vehicle HUD update](START.txt) places PeekReturn and Vehicle Fire Control below the unit icons and Reverse to Cursor in the bottom-right corner. Tested in a Godot mock scene. Live v0.1.287 and multiplayer checks are pending. [HANDOVER.md](HANDOVER.md) covers the earlier R2 baseline.

Each folder is a separate script mod. Choose the ones appropriate for your game mode. The original release files and notices are preserved.

| Folder | Version | Purpose | Test scope |
|---|---|---|---|
| [PeekReturn](mods/PeekReturn/README.txt) | 0.6.9 | Tank and helicopter Smart Peek | Local simulation and eligible co-op. Full Peek unavailable on Versus replicas |
| [VehicleFireControl](mods/VehicleFireControl/README.txt) | 0.3.6 | Range lines, filtered AA chooser and Shift + right-click AA range pin | Client-side overlay. Live PvP unverified |
| [VehiclePath](mods/VehiclePath/README.txt) | 0.1.7 | Ctrl + left drag routes and optional R reverse to cursor | Reverse on locally simulated vehicles. Versus replicas use native routes and diagnostics |
| [EnhancedOrders](mods/EnhancedOrders/README.txt) | 0.1.3 | TAB command wheel and fire-mode display for New Orders | Offline Sandbox |
| [TeamEngagement](mods/TeamEngagement/README.txt) | 0.1.8 | Launcher ranges, RPG estimates and visual pin only | Offline Sandbox |
| [OrdersCheck](diagnostics/OrdersCheck/README.txt) | 0.3.1 | Optional launcher interface report | Offline Sandbox diagnostics |

## Installation

Close Defilade and move previous versions of your chosen mods outside the game's mods folder. With a working script loader, copy each chosen folder directly into Defilade/mods. For example, the range overlay should have a file at Defilade/mods/VehicleFireControl/main.gd. Enable it in the mod manager and restart.

Disable BattlefieldLoot when using PeekReturn or VehiclePath. Install OrdersCheck only for diagnostics. The game, mod loader, replays and personal logs are excluded.

Leave TeamTools removed. Do not install the diagnostics folder as a gameplay mod. The AA pin measures distance and issues no attack order. Check the rules of the event before using any mod in competition.

## Credits

PeekReturn and VehiclePath adapt Helldiver-Panda's Tactical Takeover. See the bundled credits, permissions and third-party notices in each mod. Retain them with copies.
