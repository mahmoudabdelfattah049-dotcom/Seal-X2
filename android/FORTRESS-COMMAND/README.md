# FORTRESS COMMAND

A 2D, landscape-first Android real-time strategy game prototype built with Godot 4.3+ and GDScript. The target is offline local multiplayer over a Wi-Fi hotspot, without an internet account or paid game service.

## Modes planned
- **Co-op Survival:** 2–4 players defend a shared fortress against escalating AI waves. A boss appears every ten stages; stage 100 is intended as an extreme challenge.
- **Conquest:** local player-versus-player matches, including free-for-all and teams such as 2v1 or 2v2. Each player has a separate wallet, including teammates.

## Current implemented prototype slice
- 2D tactical grid with touch placement.
- The current solo prototype starts with one free gold mine; mines are not purchasable or buildable.
- Construction timers with a maximum of two simultaneous non-wall construction jobs per player; wall placement is instant.
- Building health and construction progress are shown on the tactical map.
- Mine economy in the solo prototype: each worker generates **0.8 gold per second**, with a limit of **12 workers** in the starting mine. Separate mines and worker limits for multiple teammates are not implemented yet.
- Each worker costs 100 gold. If a player's mine is destroyed, that player's mining income stops.
- Additional gold comes from defeating attackers and clearing waves. Bosses pay a larger reward.
- Unit roster with distinct costs, health, damage, range, attack interval, movement speed and armor:
  - Recruit, Swordsman, Shield Guard
  - Archer, Crossbow
  - Scout Car, Battle Tank, Armored Carrier
  - Elite Veteran
  - Boss Warden and Siege Colossus (expensive late-game units)
- Select a unit and tap the map to deploy it. Global orders switch deployed units between **Defend** and **Attack**.
- Enemy waves scale by stage, with a boss encounter every tenth stage.
- Enemies can now attack nearby friendly units and completed structures; friendly units lose health and can be defeated.
- Starting fortress health is 2,000 HP.
- Wall fortification has 25 upgrade levels in the solo prototype. Upgrades are purchased instantly, increase the HP of existing and newly built wall segments, and improve base damage reduction. Level 25 is a major defensive investment, not an automatic guarantee against the stage-100 boss.
- Stage 100 introduces a unique final boss, **The Siege Titan**, with a dedicated high-health, high-damage profile. Defeating it completes the campaign; a restart control begins a fresh run.
- Local ENet host/join connection primitives are present in scripts/network_manager.gd.

## Economy tuning (initial balance)
- Starting wallet: 900 gold.
- Free personal mine at match start.
- Worker: 100 gold, 0.8 gold/second.
- Twelve workers maximum in the current solo prototype. Per-player limits in a team match are planned, not implemented.
- Twelve workers generate 9.6 gold/second, or 576 gold/minute per player.
- Income is continuous and mines do not deplete.
- Combat and wave-clear rewards provide alternative income so players are not restricted to waiting for mining.

These are starting balance values and should be tuned through repeated playtests.

## Important status and limitations
This repository contains an evolving prototype, **not a finished multiplayer game**. The current prototype focuses on offline single-player survival mechanics, economy, construction, unit purchasing/deployment, and an initial enemy combat loop. The campaign now has an explicit stage-100 victory state and a full-run restart control. The Conquest button is a mode placeholder; full PvP rules, team lobby, per-player synchronized wallets, fort capture, team-specific single-lane routes and central meeting point, target-team orders, fully implemented team wall upgrade/weapon systems, robust pathfinding, complete vehicle behavior, balance, and host-authoritative multiplayer synchronization still need implementation and testing. The current combat loop is an early prototype and requires playtesting. The ENet file currently provides connection primitives, not a complete synchronized match.

## Run in Godot
1. Install Godot 4.3 or newer.
2. Import this folder's project.godot.
3. Run Main.tscn.

## Android export
The project includes an Android export preset and a GitHub Actions workflow. A successful workflow artifact is required before claiming that an installable APK is ready.