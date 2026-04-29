## Why

The current local-vault reset flow can be triggered after a confirmation dialog without requiring strong user presence verification. That makes destructive reset actions too easy to trigger accidentally and too easy for someone with temporary device access to abuse for denial-of-access.

## What Changes

- Require successful biometric authentication before any vault reset can proceed.
- Apply the biometric requirement consistently to every vault reset entry point, including the locked "forgot password" flow and the in-settings reset action.
- Block reset when biometric authentication is unavailable, not enrolled, or fails, and present explicit guidance instead of silently continuing.
- Update recovery messaging to explain that vault reset now requires biometric verification in addition to confirmation.
- Auto-prompt biometric unlock when the app opens to the locked screen and biometric unlock has already been enabled, while keeping the biometric button available for manual retry.
- Replace raw local-auth exception output with user-friendly biometric unlock and reset guidance.

## Capabilities

### New Capabilities
- None.

### Modified Capabilities
- `vault-bootstrap-and-unlock`: auto-start biometric unlock on the lock screen when enabled and surface user-facing biometric error guidance instead of raw plugin exceptions.
- `vault-settings-and-recovery`: tighten the forgotten-password and local-reset requirements so vault erasure always requires biometric authentication before destructive deletion.

## Impact

- Affected UI: locked recovery dialog, lock screen biometric prompt behavior, settings reset flow, and related error messaging/localization.
- Affected application logic: vault bootstrap initialization, biometric unlock orchestration, and reset orchestration in the controller/repository path.
- Affected platform integration: `local_auth` becomes a mandatory gate for destructive vault reset actions and a first-run lock-screen trigger for enabled biometric unlock.
