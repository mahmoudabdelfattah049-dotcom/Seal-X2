# Build status

<badge>Verified debug build</badge>

- Workflow: [run #79](https://github.com/mahmoudabdelfattah049-dotcom/Seal-X2/actions/runs/48735528575)
- Source branch: `feature/my-chat-android`
- Commit: `c0134d3a419086921ed9c9970eb1be4cd3d6dd21`
- APK: `com.seal.mychat`, version `0.1.4` (versionCode 5)
- Artifact: `my-chat-debug-apk` (available until 2026-12-25)

## Checks that passed
1. Gradle debug APK build.
2. APK package and signing verification.
3. Android 35 emulator cold boot.
4. APK install and explicit MainActivity launch.
5. App process remained alive after launch; activity was resumed.
6. No AndroidRuntime fatal exception was detected.

## Not yet verified
- Full two-account Supabase registration and messaging flow.
- Real image/file upload, remote display, and download between two accounts.
- Physical-device compatibility.
- LiveKit calls (server secrets are not configured).
- Push notifications and audited end-to-end encryption.

The emulator test is a launch smoke test, not an end-to-end media test. The Seal X1 My Chat tables currently have no profiles, messages, or attachments; both invite slots remain unused. Enable Anonymous Sign-Ins in Supabase Auth before first-time registration. The build uses the Seal X1 publishable key; no service-role key is embedded.
