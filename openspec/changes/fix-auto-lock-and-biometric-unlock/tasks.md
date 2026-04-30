## 1. Activity-aware auto-lock

- [x] 1.1 Add centralized unlocked-session activity reporting so user interaction refreshes the auto-lock deadline instead of using a one-shot session timer.
- [x] 1.2 Update `VaultController` lock scheduling to cancel, refresh, and preserve settings-driven durations correctly across unlock, manual lock, import, and reset flows.

## 2. Stable biometric lock transitions

- [x] 2.1 Introduce explicit lock-screen auto-prompt eligibility so fresh manual or inactivity locks stay locked even when biometrics are enabled.
- [x] 2.2 Keep explicit biometric unlock from the locked screen working without reintroducing automatic immediate unlock behavior.

## 3. Regression coverage

- [x] 3.1 Add tests that prove interaction extends the inactivity timeout and that the vault only auto-locks after uninterrupted inactivity.
- [x] 3.2 Add tests for biometric-enabled locked-screen behavior covering fresh-lock suppression and the intended auto-prompt path.
