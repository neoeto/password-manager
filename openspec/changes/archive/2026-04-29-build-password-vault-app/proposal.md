## Why

The repository currently has product requirements and stitched UI designs for a mobile password manager, but it does not yet have a Flutter application or an implementation-ready specification. We need a formal change proposal so the app can be built with a clear contract for security, local storage, and the end-to-end user experience.

## What Changes

- Create a Flutter-based password manager app for Android and iOS using the provided stitched designs as the primary UI reference.
- Add first-run vault setup with mandatory master password creation, password strength guidance, and local vault initialization.
- Add vault unlock flows that support master-password unlock and optional biometric unlock, while keeping the master password as part of the encryption chain.
- Add local encrypted password entry management, including search, list, detail view, copy actions, create, edit, and delete flows.
- Add an in-app password generator that can be used standalone and from the add/edit entry flow.
- Add settings for biometric unlock, auto-lock behavior, import/export, and master-password change.
- Define a local encryption architecture that uses SQLite for storage and separates data encryption from unlock methods through wrapped key management.

## Capabilities

### New Capabilities
- `vault-bootstrap-and-unlock`: First-run vault creation, mandatory master password setup, subsequent unlock, and biometric-assisted access rules.
- `vault-entry-management`: Local encrypted storage and management of password entries, including search, list, details, copy, create, edit, and delete.
- `password-generation`: Configurable password generation with strength feedback and integration into credential editing flows.
- `vault-settings-and-recovery`: Security and data settings, including biometric preference, auto-lock, import/export, and master-password rotation/reset behavior.

### Modified Capabilities
- None.

## Impact

- Introduces a new Flutter mobile application architecture and navigation shell.
- Adds local SQLite persistence, encryption/key-wrapping services, and biometric integration.
- Requires app-level domain models, repository/services, state management, and screen implementations aligned to `requirements.md` and `stitch_design/`.
- Establishes new OpenSpec capability specs, design documentation, and implementation tasks for the full app build.
