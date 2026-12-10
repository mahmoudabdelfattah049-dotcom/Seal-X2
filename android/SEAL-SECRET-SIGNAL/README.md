# SEAL: SECRET SIGNAL

Independent Godot 4.3 Android game project. The intended play mode is local Wi-Fi / phone hotspot multiplayer; no internet game server is used.

## Implemented prototype systems
- Procedural 3D Research Facility 01 with four distinct themed wings (lab, power, administration, storage), sector props, colored lighting, central hub and connecting routes.
- ENet host/client foundation on UDP port 24861, with a maximum of 10 players.
- Server-side role assignment: 3–6 players get 1 impostor; 7–10 players get 2.
- Private role delivery and partner disclosure only to impostors.
- Private safe-sector indicators for crew; impostors do not receive safe-sector data.
- Two safe sectors rotate every 25–35 seconds; crew members remaining in a hazardous sector are eliminated after a 10-second grace period.
- Host-selected round durations: 90, 120, 300 or 600 seconds.
- Player movement snapshots, abstract player avatars, server-side wall blocking with corner sliding, body creation/report synchronization and emergency meetings.
- Meeting timer (45 seconds), emergency-button cooldown (10 seconds), kill unlock (5 seconds), and impostor action cooldown (30 seconds).
- Anonymous anti-camping signal pulses: after prolonged activity in one sector, the sector is announced without identifying the player.
- Provisional round-end checks (crew wins when no impostors remain; impostors win when their alive count reaches the crew count). These thresholds are prototype placeholders pending player approval.
- On-screen movement buttons intended for touch devices, automatic display of the host device local IPv4 addresses to simplify hotspot joining, and synchronized round/meeting timers across clients.

## Current limitations / validation
This is an actively developed prototype, not yet a release-ready game. Voting and the exact meeting resolution procedure have intentionally not been invented because those rules still need a design decision. Device-to-device hotspot testing, touch-layout refinement, gameplay balancing, and a successful signed Android export are still required before distributing an APK.

The GitHub Actions workflow is the current Android build check. A successful headless launch is useful validation, but does not prove real multiplayer behavior on physical phones.
