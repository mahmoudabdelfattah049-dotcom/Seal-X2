# FORTRESS COMMAND

A portrait-free, landscape-first 2D real-time strategy game for Android, built with Godot 4.3+ and GDScript. The game is designed for offline local multiplayer over a Wi-Fi hotspot; no internet service or account is required.

## Game modes

### Co-op Survival
- 2–4 players cooperate against escalating AI waves.
- Each player owns a separate wallet, even when sharing a team.
- Players build defenses, train units, and coordinate protection of the allied base.
- A boss encounter appears every 10 stages. Stage 100 is designed as an extreme skill-and-coordination challenge, not a guaranteed clear.

### Conquest
- Free-for-all and team matches, including 1v1, 2v1, and 2v2.
- Players choose teams in the host lobby.
- Each player has an independent economy.
- Capture neutral forts and enemy outposts to expand territory and income.
- Mines produce resources through individually purchased workers.
- Build forts and defensive structures, then dispatch AI-controlled units to capture or defend locations.

## Technical direction
- Engine: Godot 4.3+ / GDScript.
- Rendering: 2D, landscape, mobile-friendly.
- Multiplayer: ENet over local Wi-Fi. The host is authoritative for match state. The first connection flow uses the host's local IP; internet is not needed.
- Simulation: deterministic game rules where practical, with per-player economy ownership.
- No paid assets or required online services.

## Prototype status
This is the first project foundation and playable-slice scaffold. The current milestone establishes the project, map interaction, economy, construction, wave progression, and local ENet connection primitives. It is not yet a finished game or a verified Android APK. Multiplayer gameplay synchronization, unit pathfinding, polished art/audio, balancing, and on-device testing are subsequent milestones.

## Run in Godot
1. Install Godot 4.3 or newer.
2. Import `project.godot` from this folder.
3. Run `Main.tscn`.

## Android
The project is configured for landscape mobile play. Android export templates and an Android export workflow will be added after the first gameplay slice is validated.
