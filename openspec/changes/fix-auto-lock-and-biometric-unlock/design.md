## Context

`VaultController` currently starts a single auto-lock timer when the vault is unlocked and never refreshes it on subsequent user activity. That means the elapsed timeout includes active usage and can lock the vault while the user is still interacting with the app. The locked screen also auto-prompts biometrics on first render whenever biometrics are enabled, so a manual or inactivity-driven lock can immediately bounce back to unlocked state.

This change crosses the authenticated shell, auth presentation, and controller state management. It also touches security-sensitive behavior because it decides when protected content must be hidden and when biometric unlock may be attempted automatically.

## Goals / Non-Goals

**Goals:**
- Base auto-lock on continuous inactivity instead of elapsed session time
- Keep a fresh manual or inactivity-triggered lock in the locked state until the user intentionally unlocks
- Preserve biometric unlock as a supported path from the locked screen
- Add regression coverage for both inactivity tracking and biometric lock transitions

**Non-Goals:**
- Changing available auto-lock durations or settings UX
- Reworking biometric key storage or master-password derivation
- Redesigning the lock screen beyond the minimum state-flow changes needed for correct behavior

## Decisions

### 1. Reset the auto-lock deadline from authenticated user activity
The authenticated shell will report meaningful user interaction back to `VaultController`, and the controller will reschedule auto-lock from that moment. Pointer/tap/keyboard activity in the unlocked area is the best source of truth because the current app is interaction-driven and already funnels authenticated usage through a small set of screens.

**Why this approach**
- Fixes the root cause instead of adding longer timers or screen-specific exceptions
- Keeps the timeout policy centralized in `VaultController`
- Avoids duplicating timers across entry, generator, and settings screens

**Alternatives considered**
- Reset the timer only in individual button/text callbacks: too easy to miss flows and regress later
- Compare `DateTime.now()` only when returning from background: does not address active in-app usage

### 2. Separate “locked” from “eligible for automatic biometric prompt”
The controller/presentation flow will explicitly track whether the next locked-screen appearance may auto-start biometrics. Fresh manual locks and inactivity locks will disable that one-shot auto-prompt so the app remains visibly locked. Biometric unlock stays available through explicit user action from the locked screen, and automatic prompting can still be preserved for startup or other intended entry points.

**Why this approach**
- Solves the immediate unlock loop without removing biometric convenience entirely
- Makes lock intent explicit instead of relying on timing races between rebuilds and platform prompts

**Alternatives considered**
- Add an arbitrary delay before auto-prompt: fragile and still susceptible to immediate re-unlock
- Disable automatic biometric prompts everywhere: safer but regresses the existing unlock experience more than necessary

### 3. Cover the behavior with controller and widget tests
Tests should prove that user activity extends the lock deadline and that entering the locked screen after a fresh lock does not automatically call biometric unlock. This guards against future refactors in both controller timing and `UnlockScreen` initialization.

## Risks / Trade-offs

- **Global interaction monitoring may treat incidental touches as activity** → acceptable because any real touch against authenticated content indicates presence and should refresh inactivity
- **Programmatic state changes without user input will not refresh the timer** → aligns with the requirement that only user activity postpones auto-lock
- **Suppressing auto-prompt after a fresh lock adds one extra tap for biometric users** → intentional trade-off to ensure manual and inactivity locks actually protect the vault
