# My Chat ❤️

A private two-person Android messenger being developed in this folder. It is isolated from the existing SEAL X2 web platform and does not replace the repository's current main branch.

## Supabase isolation
- Uses the existing Supabase project **Seal X1**.
- All application database objects use the `mc_*` prefix.
- Private Storage bucket: `mychat-private`.
- Two single-use invitation slots are provisioned in the database. The raw invitation codes are not stored in GitHub; their digests are protected by a database-private random pepper.
- RLS is enabled on all application tables.
- Message and attachment archive triggers preserve originals and pre-edit/pre-delete versions. Chat deletion is a soft delete; archive records are not exposed for mutation by clients.
- Both accounts must accept the one-time retention policy before message and media access is enabled. There are no repeated archive popups in the conversation UI.

## Android source
- Kotlin + Jetpack Compose.
- Supabase Auth anonymous session, PostgREST, Storage, and Realtime client modules.
- One-time invite onboarding with username and avatar upload.
- Local SQLite cache with message-body encryption using Android Keystore, plus pending text-message retry.
- Current chat implementation includes text send, live message refresh, edit, soft-delete, reply threading, emoji reactions, per-user pins, read receipts, in-chat search, appearance controls, media/document upload (25 MB per file), inline image previews, authenticated private-bucket downloads, an app-private media cache, and a save-to-device flow using Android's document picker.
- Added LiveKit audio/video call client integration and deployed a JWT-protected token Edge Function. Actual calls remain disabled until the three LiveKit server secrets are configured in Supabase.

## Not implemented / not verified yet
- Push notifications (requires a Firebase project, Android configuration, and server credentials).
- Audited end-to-end encryption for chat messages and media. Android Keystore encryption currently protects only the local message-body cache; it is not E2EE.
- Wallpaper images and full profile editing.
- Audited end-to-end encryption and encrypted media-at-rest from the client.
- Full theme customization (wallpaper and additional controls).
- Inline video/audio playback and an integrated document viewer. Non-image attachments can be downloaded to the device and opened with a compatible app.
- Device-loss recovery for anonymous sessions.
- Physical-device testing and full two-account end-to-end validation, including real Supabase image/file upload, remote preview, and download. The debug APK build and Android 35 emulator launch smoke test passed; this does not yet verify the full media flow.

## Setup notes
- To enable calls, configure `LIVEKIT_URL`, `LIVEKIT_API_KEY`, and `LIVEKIT_API_SECRET` as Supabase Edge Function secrets. Never put the API secret in Android or GitHub source. The deployed `my-chat-call-token` function checks that exactly two registered profiles and both consent records exist before minting a short-lived token.
- Push notifications cannot be enabled until a Firebase Android app is registered for package `com.seal.mychat` and its `google-services.json` plus server-side FCM credentials are configured.
- Enable **Anonymous Sign-Ins** in Supabase Auth settings before running the first-time registration flow.
- The Android app uses only the project's publishable key. Never add a Supabase secret/service-role key to the app or repository.
- The Kotlin SDK persists the Auth session on the installed app; uninstalling the app or clearing its data can remove that local session.
- Do not distribute a debug APK as a finished release. A final APK must be built and tested after the remaining features are complete.
