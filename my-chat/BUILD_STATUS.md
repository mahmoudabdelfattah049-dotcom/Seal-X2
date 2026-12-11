# Build status

Status: Verified debug build

- Workflow: [run #82](https://github.com/mahmoudabdelfattah049-dotcom/Seal-X2/actions/runs/48738599020)
- Android source commit tested: `21ec0cf64cff11e4556722175840ba37d161e68b`
- Current branch: `feature/my-chat-android`
- APK package: `com.seal.mychat`
- Version: `0.1.5` (versionCode 6)
- Artifact: `my-chat-debug-apk` (available until 2026-12-25)

## Checks passed
1. Gradle debug APK build.
2. APK package and signing verification.
3. Android 35 emulator boot.
4. APK installation and explicit MainActivity launch.
5. App process remained alive and MainActivity was resumed after 10 seconds.
6. No AndroidRuntime fatal exception was detected.
7. APK artifact uploaded successfully.

## Changes in 0.1.5
- Removed the first-run privacy notice, checkbox, and consent-only screen.
- The app now opens the chat directly when a valid profile session is present.
- Added encrypted local storage for the 12-digit account code and a screen to display/recover it.
- Added server-side account recovery: entering the same code on a new device transfers the profile and associated message/attachment ownership to the new Auth session.
- Applied My Chat database migrations to Seal X1 only; no Seal X2 project changes.

## Not yet verified end-to-end
- A real new-device recovery using a valid invite code has not been performed, to avoid transferring the live account during testing.
- Two-account messaging, real image/file upload and download, and multi-device simultaneous sessions have not been tested.
- LiveKit calls still require server credentials.
- Push notifications while the app is backgrounded and audited end-to-end encryption are not implemented.

Account recovery is a transfer to the new device session; the previous device session will no longer own the profile. Keep the 12-digit code private. Anonymous sign-ins are enabled in the Seal X1 project.
