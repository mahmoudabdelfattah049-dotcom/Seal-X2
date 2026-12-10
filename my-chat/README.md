# My Chat ❤️

Private two-person Android messenger. This directory is isolated from the existing SEAL X2 web app.

## Current foundation
- Android / Kotlin / Jetpack Compose.
- Supabase project: Seal X1, using dedicated `mc_*` tables and a private `mychat-private` Storage bucket.
- Two single-use invitation codes are stored only as SHA-256 hashes in Supabase; never commit the raw codes.
- First-run flow: anonymous Supabase identity, invite claim, username and avatar. Keep the session on-device; don't sign out on ordinary app close.
- Local message cache and offline history are planned via Room.
- Realtime delivery, media, receipts, reactions, edit/delete, and calls are being added in stages.

## Important
The app must not pretend that a generated APK exists until an Android build succeeds and the artifact is tested. Do not commit Supabase secret/service-role keys. Configure only the publishable key through local Gradle properties or CI secrets.

Message retention is disclosed once in the app's privacy/settings information, not as repeated in-chat popups. Archived originals and prior edited/deleted versions are retained in the dedicated archive tables.
