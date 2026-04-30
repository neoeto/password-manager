## Why

Auto-lock currently measures elapsed wall-clock time instead of continuous user inactivity, so the vault can lock even while the user is actively interacting with the app. In addition, enabling biometric unlock prevents the app from staying locked because the lock transition immediately triggers an automatic biometric unlock attempt and reopens the vault.

## What Changes

- Correct the auto-lock behavior so the configured timeout is based on uninterrupted inactivity and is reset by meaningful user interaction.
- Refine the lock transition so a newly locked vault stays locked until the user explicitly completes an unlock action from the locked experience.
- Prevent automatic biometric prompts from undoing a manual or inactivity-driven lock in the same transition while preserving the existing biometric unlock path from the locked screen.
- Add coverage for inactivity timing and biometric-enabled lock/unlock flows to prevent regressions.

## Capabilities

### New Capabilities

### Modified Capabilities

- `vault-settings-and-recovery`: tighten the auto-lock requirement so only uninterrupted inactivity counts toward the configured timeout.
- `vault-bootstrap-and-unlock`: adjust biometric locked-screen behavior so auto-prompted biometrics do not immediately cancel a fresh locked state.

## Impact

- Affected code in `lib/features/bootstrap/`, `lib/features/settings/`, and biometric/locking helpers under `lib/core/security/`
- Existing auth and settings flows plus their widget/unit tests under `test/`
