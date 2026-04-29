## Context

The app currently exposes local vault reset from two places: the locked "forgot password" dialog and the in-app settings screen. Both flows end in destructive local deletion through `resetVault()`, but today the only gate is a confirmation dialog. The product decision for this change is to require biometric authentication before any vault reset can execute, even when the user has forgotten the master password.

The same biometric surface also needs a UX pass on the lock screen: if biometric unlock was previously enabled, the app should attempt biometric unlock as soon as the lock screen appears, and any cancellation or availability problem should result in a user-facing explanation rather than a raw `LocalAuthException` string. This makes the change cross-cutting across initialization, lock-screen UX, reset UX, repository/controller auth handling, and localized copy.

## Goals / Non-Goals

**Goals:**
- Require successful biometric authentication before every local vault reset action.
- Apply the requirement consistently across the locked recovery flow and the settings reset flow.
- Fail closed: if biometric auth is unavailable, unenrolled, cancelled, or fails, the reset does not proceed.
- Update UI copy so users understand why reset is blocked and what prerequisite is missing.
- Auto-prompt biometric unlock when the lock screen is shown and the vault has biometric unlock enabled.
- Convert biometric plugin failures into user-facing unlock/reset guidance instead of leaking plugin exception formatting to the UI.

**Non-Goals:**
- Adding a cloud recovery path or master-password recovery feature.
- Changing normal vault unlock behavior.
- Redesigning how biometric unlock stores or unwraps the DEK for regular vault access.
- Introducing alternate destructive-reset fallbacks when biometrics are unavailable.

## Decisions

### Require an explicit biometric gate immediately before reset

Reset will invoke `local_auth.authenticate()` as part of the reset path itself rather than relying on the app's current unlocked state or a previous biometric event. This ensures the destructive action is tied to fresh user presence verification.

**Alternatives considered:**
- Reuse unlocked session state: rejected because a previously unlocked session does not prove current user presence.
- Require master password instead: rejected because the forgotten-password flow must still function for users who no longer remember it.

### Centralize reset authorization in application/repository logic

The biometric precondition should live in the reset orchestration path, not only in individual button handlers. UI entry points can present confirmations, but the authoritative rule must be enforced by shared reset logic so all current and future reset surfaces inherit the same protection.

**Alternatives considered:**
- Guard only the two existing buttons in UI: rejected because future entry points could bypass the rule.

### Block reset when biometrics are unavailable

If the device cannot perform biometric authentication, has no enrolled biometrics, or the authentication attempt fails, reset will be denied and the UI will show explicit guidance. This matches the requested policy that vault reset must always require biometrics.

**Alternatives considered:**
- Fall back to confirmation-only reset: rejected because it violates the product requirement.
- Fall back to device credential/PIN: rejected because the requested change specifically requires biometrics.

### Keep confirmation messaging in addition to biometrics

Biometric verification protects against unauthorized use, but the confirmation dialog still helps prevent accidental destructive actions. The flow should therefore remain confirm -> biometric prompt -> delete on success.

**Alternatives considered:**
- Remove confirmation and rely on biometrics alone: rejected because it weakens accidental-deletion protection.

### Preload biometric preference and auto-prompt only once per lock-screen session

The controller should load `biometric_enabled` during initialization so the lock screen knows whether biometric unlock is eligible before it renders. The lock screen should auto-trigger biometric unlock once when it first appears, while still leaving the manual biometric button available for retries after cancellation or failure.

**Alternatives considered:**
- Trigger biometric unlock on every rebuild: rejected because it can trap the user in repeated prompts after cancellation.
- Wait for a manual tap every time: rejected because it adds friction after the user explicitly enabled biometric unlock.

### Map local-auth exceptions to user-facing messages in the repository layer

`LocalAuthException` codes should be translated into product copy close to the integration boundary so the UI receives friendly strings regardless of which screen initiated biometric auth. Cancellation should point the user back to master-password unlock or retry, while unavailable/lockout states should explain that biometrics cannot complete.

**Alternatives considered:**
- Let raw plugin exceptions bubble to the UI: rejected because the resulting messages are implementation-shaped and not user-friendly.
- Duplicate error mapping in each screen: rejected because unlock and reset flows would drift over time.

## Risks / Trade-offs

- **[Users on unsupported or unenrolled devices cannot reset the vault]** -> Mitigation: make the limitation explicit in recovery and settings copy before they reach the final action.
- **[Platform biometric APIs can return cancellation or transient failures]** -> Mitigation: treat every non-success result as a hard stop and surface a clear retryable error.
- **[Multiple reset entry points drift over time]** -> Mitigation: enforce the biometric rule in shared reset logic rather than per-screen branching.
- **[Destructive action becomes slightly less convenient]** -> Mitigation: keep the flow short and only invoke biometric auth at the final step.
- **[Auto-prompted biometric unlock could feel repetitive after a failed attempt]** -> Mitigation: trigger it only once per lock-screen appearance and keep the manual fallback path visible.

## Migration Plan

No data migration is required. The change is behavioral only.

Deployment consists of updating the reset flow, lock-screen biometric startup behavior, exception-to-message mapping, and related localized strings. Rollback is straightforward because it only removes behavioral guards and messaging changes.

## Open Questions

- None. The product requirement is explicit: every vault reset must require biometric authentication.
