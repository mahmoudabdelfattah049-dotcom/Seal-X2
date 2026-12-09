# SEAL AIR HOCKEY — Luxury Edition

A portrait-first Android air-hockey game built with Godot 4.3. The game lives in this folder and does not replace or modify the SEAL X2 education-management website.

## Included game systems

- Matte black and warm-gold interface with red/blue player sides.
- Classic Match, Arena Mode, Two Players, Team Battle, Gold Cup tournament, and Practice Arena.
- Clean Play and Challenge Play with arena barriers, a second puck, and timed speed-surge events.
- Touch and multi-touch striker control.
- Computer opponent with Beginner, Advanced, Professional, and Legend levels.
- Same-device 1v1 and local Team Battle: 2v2 or 2v1.
- Local Wi-Fi rooms using ENet. The host creates a room; other phones join by the host's local IP on port 24567. The host is authoritative for puck physics and match state.
- Blue-side network players see a 180-degree rotated table view so their own goal is at the bottom of their display.
- Adjustable match target, synthesized collision, goal, and crowd-cheer sounds, optional haptic feedback, pause/menu controls, and selectable Royal Gold, Platinum, or Copper table finishes; Classic, Double Ring, or Royal striker skins; Pearl, Amber, or Onyx puck skins; and low/standard/high control sensitivity.
- Local player statistics, win streak, Gold Cup count, achievements, and last-match replay snapshots and saved low/standard/high striker sensitivity.
- No paid assets or external game service required.

## Open and run

1. Install Godot 4.3 or newer.
2. Import project.godot from this folder.
3. Run Main.tscn.

## Android export

The Android export preset is named Android. The repository workflow in .github/workflows/seal-air-hockey-android.yml installs Godot, Java, and the Android SDK, validates and launches the project, runs gameplay smoke tests, verifies the APK archive/signature/package ID, and exports a debug APK, uploads a workflow artifact, and updates the prerelease asset when the workflow succeeds.

The debug APK is for testing and sideloading. It is not a Google Play production-signed release. A Play Store release requires a private release keystore and an AAB export.

## Current verification status

Source files and CI workflows are committed on the main branch. The project has not yet passed a complete Godot import/export run or physical Android-device testing in this workspace. Local Wi-Fi behavior, touch handling across different screen sizes, and replay playback still require end-to-end device testing before calling the game production-ready.
