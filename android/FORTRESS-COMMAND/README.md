# FORTRESS COMMAND

A 2D, landscape-first Android real-time strategy game prototype built with Godot 4.3+ and GDScript. The target is offline local multiplayer over a Wi-Fi hotspot, without an internet account or paid game service.

## Local Wi-Fi match modes in development
- **Skirmish vs Computer:** one or more human teammates on Team 1 fight a computer-controlled Team 2.
- **Duel:** exactly 1 vs 1.
- **Team Battle:** 2–4 human players choose between two teams, supporting uneven teams (for example 2v1) and 2v2.
- The host selects the starting gold budget for each team. The budget is divided evenly among the players assigned to that team before the match starts.
- One phone hosts an ENet room and shares its local hotspot/Wi-Fi IP; other phones join on the same local network. No internet game account is used.

## Current implemented prototype slice
- 2D tactical grid with touch placement.
- The current solo prototype starts with one free gold mine; mines are not purchasable or buildable.
- Construction timers with a maximum of two simultaneous non-wall construction jobs per player; wall placement is instant.
- Building health and construction progress are shown on the tactical map.
- Solo and LAN mine economy: each worker generates **0.8 gold per second**, with a limit of **12 workers per player**. In LAN matches every human player has a separate mine, worker count and wallet.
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
- Local Wi-Fi lobby and ENet host/join transport are implemented in `scripts/network_manager.gd` and `scripts/multiplayer_lobby.gd` (port 24567). The host is authoritative for match commands and sends periodic state snapshots to clients.
- LAN skirmish simulation includes individual player wallets and free personal mines, up to 12 workers per mine, two-team base health, shared team wall upgrades, unit deployment, basic unit-vs-unit combat, structure damage, towers/cannons, wall-mounted arrows/launchers, and a basic computer opponent.

## Economy tuning (initial balance)
- Solo Survival starting wallet: 900 gold. LAN starting gold is chosen by the host as a budget per team and split evenly among that team's players.
- Free personal mine for every player at LAN match start.
- Worker: 100 gold, 0.8 gold/second.
- Twelve workers maximum per player, including teammates; each player’s mine and wallet are independent.
- Twelve workers generate 9.6 gold/second, or 576 gold/minute per player.
- Income is continuous and mines do not deplete.
- Combat and wave-clear rewards provide alternative income so players are not restricted to waiting for mining.

These are starting balance values and should be tuned through repeated playtests.

## Important status and limitations
This repository is still an evolving prototype, **not yet a release-certified multiplayer game**. The LAN lobby, host-authoritative command flow, per-player team budget split, separate player wallets/mines, and a basic two-side battle simulation have been added, but they still require successful Godot import/headless validation and real two-phone hotspot testing. The current LAN map uses two opposing sides; free-for-all, four-way maps, fort capture points, multi-route/central meeting-point maps, advanced target-team orders, automatic reconnection/rejoin, anti-cheat hardening, and deeper AI tactics are not implemented. Co-op Survival wave synchronization is also separate future work. Vehicle roles and combat balance need further playtesting. Do not treat a successful APK export alone as proof that multiplayer works on every Android hotspot/device.

## Run in Godot
1. Install Godot 4.3 or newer.
2. Import this folder's project.godot.
3. Run Main.tscn.

## Android export
The project includes an Android export preset and a GitHub Actions workflow. A successful workflow artifact is required before claiming that an installable APK is ready.