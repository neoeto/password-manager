## Context

The project currently contains product requirements and stitched mobile UI designs, but no Flutter application, persistence layer, or security implementation. The app must run fully locally on Android and iOS, use SQLite for storage, require a master password for vault creation, support optional biometric unlock, and keep sensitive password data encrypted at rest.

The design must align with two product constraints:
- The master password is mandatory and MUST participate in the encryption chain.
- Biometrics MAY unlock the app, but MUST NOT replace the master password as the source of cryptographic protection.

## Goals / Non-Goals

**Goals:**
- Build a Flutter app structure that maps directly to the designed screens and flows.
- Store password entries locally in SQLite with application-layer encryption for sensitive fields.
- Use a wrapped-key architecture so the same encrypted vault can be opened by either master password or approved biometric unlock.
- Support efficient list rendering and search without exposing full sensitive entry contents in plaintext.
- Allow master-password rotation by rewrapping the data encryption key instead of re-encrypting all entries.

**Non-Goals:**
- Cloud sync, account-based recovery, or multi-device vault sharing.
- Server-backed authentication or remote storage.
- Browser extensions, autofill integrations, or desktop support in this change.
- Full-text search over encrypted usernames, passwords, or notes in v1.

## Decisions

### 1. Build the app as a Flutter mobile client with feature-oriented modules
- The app will be organized by feature areas: bootstrap/unlock, entries, generator, settings, and shared core services.
- This keeps screen logic, state, and domain behavior close together and fits the screen-based design assets already provided.
- Alternative considered: layering strictly by technical type (screens/services/models only). Rejected because the product is feature-heavy and security-sensitive flows span multiple layers.

### 2. Use SQLite for persistence with application-layer encryption
- SQLite is the source of truth for local persistence, matching the product requirement.
- Sensitive fields will not be stored as plaintext columns. Instead, each entry will store a single encrypted payload blob containing fields such as username, password, website, and notes.
- Limited plaintext index columns such as site name, normalized site name, favorite flag, category, and password strength score will support list rendering and lightweight search.
- Alternative considered: SQLCipher-only field storage. Rejected because master-password rotation and biometric-assisted unlock are clearer and more portable with explicit app-level key wrapping.

### 3. Use a DEK/KEK key hierarchy
- The app will generate a random Data Encryption Key (DEK) for vault content encryption.
- The master password will be processed through a KDF to derive a Key Encryption Key (KEK), which wraps the DEK.
- Vault entries are always encrypted with the DEK, never directly with the master password.
- This allows password changes to rewrap the DEK without rewriting every vault entry.
- Alternative considered: using the master password directly to derive the content-encryption key. Rejected because it couples unlock method and data encryption too tightly and makes biometric unlock support awkward.

### 4. Use AES-GCM for entry payload encryption
- AES-GCM provides authenticated encryption for each entry payload and fits mobile/offline usage well.
- Each encrypted payload will use a unique nonce.
- Alternative considered: encrypting each field separately. Rejected because a single encrypted payload is simpler to evolve and reduces schema churn.

### 5. Use PBKDF2-HMAC-SHA256 for the initial KDF implementation
- PBKDF2-HMAC-SHA256 is widely supported across Flutter/mobile ecosystems and is easier to operationalize in a first version.
- KDF parameters and salt will be stored in vault metadata so stronger values can be introduced later.
- Alternative considered: Argon2id. Preferred from a pure password-hardening perspective, but deferred to avoid extra implementation friction in the initial delivery.

### 6. Support biometric unlock by wrapping the same DEK with a platform-protected key
- When the user enables biometric unlock, the app will create or obtain a platform-protected secret and use it to wrap the same DEK already protected by the master password path.
- Biometrics therefore unlock access to the DEK but do not become part of entry encryption.
- If biometric material becomes unavailable, the master-password path remains the canonical recovery path on the device.
- Alternative considered: treating successful biometric authentication as equivalent to knowing the master password. Rejected because it weakens the distinction between local device access and cryptographic vault ownership.

### 7. Limit v1 search to site-name metadata
- The list screen will support local search over site-name metadata only.
- Usernames, website URLs, notes, and passwords remain inside encrypted payloads in v1.
- Alternative considered: blind indexing for additional fields. Rejected for v1 complexity and because it is not required by current designs.

### 8. Treat forgotten master password as vault reset, not recovery
- The app will not claim that a forgotten master password can be recovered.
- If the user loses the master password and cannot unlock through an existing local biometric path, the only supported outcome is local vault reset.
- This keeps product behavior aligned with a local-only encrypted vault model.

## Risks / Trade-offs

- **[PBKDF2 is weaker than Argon2id against modern hardware]** -> Store KDF metadata explicitly so the app can migrate to stronger parameters or a stronger KDF in a later change.
- **[Plaintext site-name metadata leaks a small amount of vault structure]** -> Limit plaintext fields to what is needed for list UX and search; keep credentials and notes fully encrypted.
- **[Platform biometric APIs differ across iOS and Android]** -> Keep biometric support as an optional wrapper around the same DEK and preserve the master-password path as the fallback.
- **[Single-device local storage means no recovery if the device is lost and no export exists]** -> Provide explicit encrypted export/import behavior and use reset language instead of misleading recovery language.
- **[Feature-rich settings can expand scope quickly]** -> Keep v1 settings limited to biometric preference, auto-lock, import/export, master-password change, and local reset semantics.

## Migration Plan

- This is a new app build, so there is no existing runtime data to migrate.
- The initial schema should include a vault metadata version field so later changes can evolve KDF settings, export formats, and entry payload structure.
- If biometric wrapping fails during enablement or later becomes invalid, the app will disable biometric unlock without invalidating the vault itself.

## Open Questions

- Whether the initial implementation should use Riverpod or another state-management approach for feature state and app-lock coordination.
- Whether encrypted export/import lands in the first implementation slice or after the core vault and entry flows.
