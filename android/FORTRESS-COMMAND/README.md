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
- Local hotspot room flow uses ENet over the local Wi-Fi network on UDP port **24567**. The host displays local IPv4 addresses; joining phones enter the host address. Internet access is not required, but all phones must be on the same hotspot/Wi-Fi network.
- The lobby supports up to **4 players**, four selectable teams, a host-selected match type, and host-selected starting gold per team (500–20,000).
- In PvP, at least two players and at least two distinct teams are required. Players can form 1v1, 2v1, 2v2, or free-for-all team layouts. When more than two teams are active, attacking units route through the central meeting point before approaching their selected target team.
- Starting gold is allocated per team and divided evenly between that team's players. Any remainder is assigned one gold at a time, so no gold is lost and teammates' starting shares differ by at most one.
- Multiplayer state is host-authoritative: the host validates worker purchases, building placement, unit deployment, wall upgrades, and target orders, then distributes match snapshots to connected clients.
- Every human player receives an individual wallet and a free mine. Each personal mine supports up to **12 workers**; a two-player team can therefore operate 24 workers in total. Mine income and player wallets are tracked separately.
- Wall levels are shared by teammates. Team bases have shared health; players can target a specific opposing team. Units can engage enemy units, damage enemy structures and bases, and team towers can defend against approaching units.
- Disconnect handling removes a departed player's personal mine, buildings, and units; if no teammate remains, that team is eliminated.
- The **Vs Computer** lobby option adds a scripted CPU commander with its own wallet, free mine, worker economy, wall construction/upgrades, defensive towers, and attacking unit deployments. It targets the human team and participates in the same host-authoritative combat simulation. Its strategy is a first playable baseline and still needs difficulty tuning and broader playtesting; it is not an adaptive high-level AI.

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
This repository contains an evolving prototype, **not a finished or verified multiplayer release**. The hotspot lobby, host-authoritative economy/actions, team funding split, four-team map layout, target-team commands, basic unit/building/base combat, and disconnect cleanup have been implemented on the `feature/local-hotspot-multiplayer` development branch. They still require Godot import/scene validation, automated test results, and real-device hotspot tests across Android phones. In particular, network edge cases, reconnect behavior, performance under poor Wi-Fi, full strategic computer AI, advanced pathfinding/vehicle handling, balance, and long-session stability remain to be verified or improved. Do not treat the current branch as a finished APK until the Android workflow passes and the match has been play-tested on devices.

## Run in Godot
1. Install Godot 4.3 or newer.
2. Import this folder's project.godot.
3. Run Main.tscn.

## Android export
The project includes an Android export preset and a GitHub Actions workflow. A successful workflow artifact is required before claiming that an installable APK is ready.