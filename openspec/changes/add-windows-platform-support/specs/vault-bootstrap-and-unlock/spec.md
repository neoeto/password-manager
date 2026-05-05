## MODIFIED Requirements

### Requirement: User can enable and use biometric unlock without replacing the master password
The system MUST allow the user to enable biometric unlock only after a vault has been created and the device supports biometric authentication. Biometric unlock MUST use a device-protected path to recover access to the same vault data encryption key and MUST NOT eliminate the master-password requirement for vault ownership. When biometric unlock has already been enabled, the locked app screen MUST automatically initiate one biometric unlock attempt when it is first shown. If biometric authentication is cancelled or cannot complete, the system MUST keep the vault locked and MUST show user-facing guidance instead of raw plugin exception output. On Windows, the system SHALL accept any valid Windows Hello credential (PIN, fingerprint, face, or iris) as sufficient authentication, because the Windows Hello API does not support restricting authentication to biometrics only.

#### Scenario: Biometric unlock succeeds after being enabled
- **WHEN** the vault exists, biometric unlock is enabled, and the user successfully completes biometric authentication
- **THEN** the system unlocks the app without requiring the user to type the master password on that launch
- **THEN** the system continues to preserve the master-password unlock path

#### Scenario: Locked screen auto-prompts biometric unlock
- **WHEN** the app opens to the locked screen and biometric unlock is enabled
- **THEN** the system automatically initiates one biometric unlock attempt without requiring an extra tap
- **THEN** the user can still retry biometric unlock manually or fall back to the master-password path

#### Scenario: Biometric unlock is unavailable
- **WHEN** biometric unlock has not been enabled or the device cannot complete biometric authentication
- **THEN** the system keeps the vault locked
- **THEN** the system offers the master-password unlock path

#### Scenario: Biometric unlock is cancelled
- **WHEN** the user cancels biometric unlock from the locked screen
- **THEN** the system keeps the vault locked
- **THEN** the system shows a user-facing message that the biometric unlock was cancelled and the user can retry or enter the master password

#### Scenario: Windows Hello accepts PIN as valid biometric authentication
- **WHEN** the app is running on Windows and biometric unlock is enabled
- **THEN** the system SHALL authenticate via `local_auth.authenticate()` with `biometricOnly` set to `false`
- **THEN** any valid Windows Hello credential (PIN, fingerprint, face, or iris) SHALL be accepted as sufficient authentication
- **THEN** the system SHALL unlock the vault upon successful authentication
