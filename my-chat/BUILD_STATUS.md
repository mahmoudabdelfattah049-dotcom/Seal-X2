# My Chat Android build status

Status: Verified debug APK build and emulator launch.

- Version: `0.1.6` (versionCode 7)
- Source commit: `100e9f457b740ebc8bae5bea28a610e970a28159`
- Workflow: [run #85](https://github.com/mahmoudabdelfattah049-dotcom/Seal-X2/actions/runs/48741846777)
- Artifact: `my-chat-debug-apk` (54,156,021 bytes; expires 2026-12-25)
- Package: `com.seal.mychat`

## Included
- Full-screen chat layout with compact top bar, calmer background, distinct incoming/outgoing bubbles, and a fixed bottom composer.
- Compact attachment, send, call, video-call, refresh, appearance, and account-code controls.
- Tap-to-record voice notes using Android microphone permission and AAC audio in an M4A container.
- Voice-note upload as an audio attachment to the existing private Supabase Storage bucket and metadata in `mc_attachments`.
- In-chat playback of audio attachments and download support.

## Checks passed
1. Gradle `assembleDebug`.
2. APK package and signing verification.
3. Android API 35 emulator boot.
4. APK install and MainActivity launch.
5. App process remained alive after 10 seconds, MainActivity remained resumed, and no AndroidRuntime fatal exception was detected.
6. APK artifact uploaded.

## Not claimed as tested
- A real microphone recording and two-account voice-note send/playback test was not performed.
- The emulator smoke test launches the app but does not sign in to the live two-person chat.
- Image/video upload and playback still need real-device/two-account verification.
- LiveKit calls require service credentials; background push notifications and audited end-to-end encryption are not implemented.

All changes are on `feature/my-chat-android` and use the My Chat / Seal X1 backend. The Seal X2 science-platform project and its data were not changed.
