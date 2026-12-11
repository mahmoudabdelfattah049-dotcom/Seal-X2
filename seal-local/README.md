# Seal Local

A standalone LocalSend-derived application workspace inside SEAL X2.

> Status: integration scaffold only. The upstream LocalSend source has not yet been copied into this directory. No APK or feature implementation is claimed at this stage.

## Upstream

- Project: https://github.com/localsend/localsend
- Upstream revision inspected: `4884a4b97f606e2d9e72cd12bc6851e2318e9f05`
- Upstream architecture: Flutter application, Dart isolate/bridge packages, Rust transfer core.
- Keep the upstream license and copyright notices. Review the upstream contribution guidance before publishing or submitting changes upstream.

## Product identity

- App name: Seal Local
- Application scope: independent file-transfer app; do not couple runtime data or authentication to the SEAL X2 science/accounting web app.
- Preserve upstream transfer protocol and security behavior unless a change is reviewed and tested.

## Requested feature scope

1. Folder transfer.
2. Resume interrupted transfers.
3. Multi-device / group sending.
4. Detailed transfer history.
5. QR-based device pairing.
6. Complete Arabic localization and RTL layout.
7. Android share-sheet integration.
8. Transfer statistics dashboard.

## Integration plan

1. Import the complete upstream source into this directory, preserving all source files, platform folders, licenses, and build metadata.
2. Establish a reproducible baseline build before making changes.
3. Rebrand package metadata, app labels, icons, and visible UI as Seal Local without changing protocol identifiers.
4. Implement the requested features in small, isolated commits.
5. Add automated analysis/build checks and test on at least two Android devices.
6. Document any feature that is platform-limited or cannot be reliably tested.

## Important

This folder is intentionally isolated from the existing SEAL X2 web application. Do not overwrite the root `index.html`, `app.js`, `style.css`, Supabase configuration, or existing database schema for this app.
