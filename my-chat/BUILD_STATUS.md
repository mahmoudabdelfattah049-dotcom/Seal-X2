# Build status

Source scaffold only. No APK has been built or tested yet.

Before a distributable build:
1. Configure the Supabase publishable key as a CI secret / Gradle property (never a secret or service-role key).
2. Enable Supabase anonymous sign-ins for the first-run invite claim.
3. Complete and test the Android auth/session, profile, offline Room cache, messaging, media, and call modules.
4. Run Android build and device/emulator tests, then publish the verified APK as a GitHub Release.
