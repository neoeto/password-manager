## 1. Flutter app foundation

- [x] 1.1 Create the Flutter application scaffold and add the core dependencies for routing, SQLite access, cryptography, biometric authentication, and state management.
- [x] 1.2 Establish the feature-oriented module structure for bootstrap/unlock, entries, generator, settings, and shared core services.
- [x] 1.3 Implement the app shell, theme, and navigation structure aligned to the stitched mobile designs.

## 2. Local vault security and persistence

- [x] 2.1 Design and implement the SQLite schema for vault metadata, encrypted entries, app settings, and generator preferences.
- [x] 2.2 Implement the encryption layer for DEK generation, master-password-based KEK derivation, entry payload encryption, and wrapped-key persistence.
- [x] 2.3 Implement repository and service abstractions for vault initialization, vault locking state, encrypted entry CRUD, and site-name search.
- [x] 2.4 Add support for master-password verification and DEK rewrapping so master-password changes do not require full entry re-encryption.

## 3. Vault setup and unlock flows

- [x] 3.1 Implement the first-run set-master-password flow with validation, confirmation, strength feedback, and vault creation.
- [x] 3.2 Implement the locked-state unlock flow with master-password authentication and error handling.
- [x] 3.3 Implement biometric enablement and biometric unlock as an optional device-protected path to the existing DEK.
- [x] 3.4 Implement auto-lock state transitions so protected screens require re-unlock after configured inactivity.

## 4. Entry management and password generation

- [x] 4.1 Implement the password list screen with local search, item rendering, favorites/category metadata, and empty/loading states.
- [x] 4.2 Implement entry detail, copy actions, visibility toggles, external-link handling, and delete confirmation behavior.
- [x] 4.3 Implement the add/edit entry flow with encrypted save/update behavior and generator entry points.
- [x] 4.4 Implement the password generator screen and shared generator logic for configurable rules, regeneration, copy, and strength feedback.

## 5. Settings, backup, and finish-up

- [x] 5.1 Implement settings screens for biometric preference, auto-lock configuration, and master-password change.
- [x] 5.2 Implement encrypted local export and validated import flows for vault backup management.
- [x] 5.3 Implement forgotten-master-password reset messaging and local vault reset behavior consistent with the spec.
- [x] 5.4 Add tests for vault setup, unlock, encrypted entry persistence, generator behavior, and master-password rotation flows.
