# FORTRESS COMMAND

A 2D, landscape-first Android real-time strategy game prototype built with Godot 4.3+ and GDScript. The target is offline local multiplayer over a Wi-Fi hotspot, without an internet account or paid game service.

## Modes planned
- **Co-op Survival:** 2–4 players defend a shared fortress against escalating AI waves. A boss appears every ten stages; stage 100 is intended as an extreme challenge.
- **Conquest:** local player-versus-player matches, including free-for-all and teams such as 2v1 or 2v2. Each player has a separate wallet, including teammates.

## Current implemented prototype slice
- 2D tactical grid with touch placement.
- Buildable gold mines, arrow towers, walls and barracks.
- Mine economy: each worker generates **0.8 gold per second**. Each mine supports up to four workers; the match-wide cap is three mines and twelve workers per player.
- Mine construction costs 220 gold; each worker costs 100 gold.
- Additional gold comes from defeating attackers and clearing waves. Bosses pay a larger reward.
- Unit roster with distinct costs, health, damage, range, attack interval, movement speed and armor:
  - Recruit, Swordsman, Shield Guard
  - Archer, Crossbow
  - Scout Car, Battle Tank, Armored Carrier
  - Elite Veteran
  - Boss Warden and Siege Colossus (expensive late-game units)
- Select a unit and tap the map to deploy it. Global orders switch deployed units between **Defend** and **Attack**.
- Enemy waves scale by stage, with a boss encounter every tenth stage.
- Local ENet host/join connection primitives are present in scripts/network_manager.gd.

## Economy tuning (initial balance)
- Starting wallet: 650 gold.
- Mine: 220 gold.
- Worker: 100 gold, 0.8 gold/second.
- Three mines maximum, four workers per mine, twelve workers maximum.
- Twelve workers generate 9.6 gold/second, or 576 gold/minute.
- Income is continuous and mines do not deplete.
- Combat and wave-clear rewards provide alternative income so players are not restricted to waiting for mining.

These are starting balance values and should be tuned through repeated playtests.

## Important status and limitations
This repository contains an evolving prototype, **not a finished multiplayer game**. The current playable slice focuses on local single-player survival mechanics, economy, unit purchasing/deployment, and map rendering. The Conquest button is a mode placeholder; full PvP rules, team lobby, per-player synchronized wallets, fort capture, pathfinding, complete vehicle behavior, unit damage/death, and host-authoritative multiplayer synchronization still need implementation and testing. The ENet file currently provides connection primitives, not a complete synchronized match.

## Run in Godot
1. Install Godot 4.3 or newer.
2. Import this folder's project.godot.
3. Run Main.tscn.

## Android export
The project includes an Android export preset and a GitHub Actions workflow. A successful workflow artifact is required before claiming that an installable APK is ready.