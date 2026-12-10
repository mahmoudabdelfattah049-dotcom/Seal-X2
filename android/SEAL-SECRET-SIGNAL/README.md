# SEAL: SECRET SIGNAL

An isolated Godot 4.3 Android game project for local Wi-Fi multiplayer (no internet service).

## Current prototype scope
- Independent project under `android/SEAL-SECRET-SIGNAL/`.
- Procedurally assembled 3D four-sector facility with a central hub.
- ENet host/client connection on local Wi-Fi, UDP port 24861.
- Host-side foundation for player-count-based impostor assignment:
  - 3–6 players: 1 impostor.
  - 7–10 players: 2 impostors.
- Round duration options: 90, 120, 300, 600 seconds.
- Design constants: 45-second meeting, 10-second emergency reopening delay, 5-second kill unlock, 30-second kill cooldown, safe-zone rotation every 25–35 seconds.

## Important
This is the initial foundation, not a finished playable multiplayer release. Player movement replication, private role delivery, safe-sector replication, elimination, report-body interaction, emergency hub interaction, and Android export/testing are subsequent implementation milestones. The game uses local network sockets and does not require an internet server.
