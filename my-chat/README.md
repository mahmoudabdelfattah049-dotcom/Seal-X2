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
- Local SQLite cache and pending text-message queue for offline history and reconnect retry.
- Current chat implementation includes text send, live message insert refresh, edit, soft-delete, reply threading, emoji reaction toggle, per-user pins, read receipts, in-chat search, accent-color preferences, and media/document upload (25 MB per file cap).

## Not implemented / not verified yet
- Audio/video calling and push notifications (require external provider credentials and deployment configuration).
- Audited end-to-end encryption and encrypted media-at-rest from the client.
- Full theme customization (wallpaper, font and bubble controls) and complete media preview/download handling.
- Full media preview/download cache and offline media retry.
- Device-loss recovery for anonymous sessions.
- Final Android build, device tests, and release APK.

## Setup notes
- Enable **Anonymous Sign-Ins** in Supabase Auth settings before running the first-time registration flow.
- The Android app uses only the project's publishable key. Never add a Supabase secret/service-role key to the app or repository.
- The Kotlin SDK persists the Auth session on the installed app; uninstalling the app or clearing its data can remove that local session.
- Do not distribute a debug APK as a finished release. A final APK must be built and tested after the remaining features are complete.
