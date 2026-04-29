## 1. Reset authorization

- [x] 1.1 Add a shared biometric-gated reset path in the vault controller/repository flow so all reset actions require fresh biometric authentication before deletion.
- [x] 1.2 Ensure reset fails closed when biometric authentication is unavailable, unenrolled, cancelled, or rejected, and preserve existing vault data in all failure paths.

## 2. Reset entry points and messaging

- [x] 2.1 Update the locked "forgot password" reset flow to invoke the shared biometric-gated reset path and show recovery messaging that explains the biometric requirement.
- [x] 2.2 Update the settings reset flow to invoke the same shared biometric-gated reset path and surface clear errors when biometric verification does not complete.
- [x] 2.3 Revise localized strings related to forgotten-password recovery and local reset so they describe the new biometric prerequisite consistently.
- [x] 2.4 Load the biometric-enabled preference before presenting the lock screen, auto-start biometric unlock once when that screen appears, and keep the biometric button visible for manual retry.
- [x] 2.5 Replace raw local-auth exception output with user-facing biometric unlock and reset guidance.

## 3. Validation

- [x] 3.1 Add or update tests covering successful biometric-authenticated reset and blocked reset when biometrics fail or are unavailable.
- [x] 3.2 Run the relevant project test suite for vault reset, biometric, and recovery behavior.
