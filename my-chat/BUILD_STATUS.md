# My Chat Android build status

Status: Verified APK build, emulator launch, and debug chat-screen UI preview.

- Version: `0.1.11` (versionCode 12)
- Source commit: `551fb93d1949b6aa25437b2438014e838b725f89`
- Workflow: [run #108](https://github.com/mahmoudabdelfattah049-dotcom/Seal-X2/actions/runs/48749923145)
- Artifact: `my-chat-debug-apk` (54,255,799 bytes; expires 2026-12-25)
- Package: `com.seal.mychat`

## Included in 0.1.11
- WhatsApp-inspired full-width chat layout with readable incoming/outgoing bubbles, short timestamps, compact header, and bottom-aligned short conversations.
- Keyboard-safe bottom composer with visible attachment and microphone controls; send icon replaces microphone while text is entered.
- Optimistic local rendering of outgoing text messages, with pending-send state and retry persistence.
- White default chat background and saved custom wallpaper selection from the device.
- Encrypted Supabase auth-session persistence using Android Keystore-backed encryption, automatic session load/save/refresh, and migration from the previous encrypted session store.
- Account-code vault migration and encrypted local storage.
- Debug-only sample conversation preview used by emulator UI verification. It is disabled outside debug builds.

## Checks passed
1. Gradle `assembleDebug`.
2. APK package and signing verification.
3. Android API 35 emulator boot.
4. Fresh install and normal MainActivity launch; process remained alive, activity resumed, no AndroidRuntime fatal exception.
5. Debug chat-screen preview launch; process remained alive, screenshot captured, and UI hierarchy contained the sample Arabic message.
6. APK and emulator screenshot/UI hierarchy uploaded as the workflow artifact.

## Not yet verified end-to-end
- A live account sign-in followed by force-stop/relaunch has not been tested with the user's actual account. The encrypted session manager is implemented and compile/launch-tested, but persistence with a real Supabase session still needs device confirmation.
- Real two-account message delivery, media upload/download, and voice-note recording/playback have not been tested end-to-end.
- LiveKit calls require service credentials; background push notifications and audited end-to-end encryption are not implemented.

All changes are on `feature/my-chat-android` and use the My Chat / Seal X1 backend. The Seal X2 science-platform project and its data were not changed.
