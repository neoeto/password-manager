## ADDED Requirements

### Requirement: User can create a vault with a mandatory master password
The system MUST require the user to create a master password the first time the app is launched before any vault data can be stored or accessed. The system MUST validate the entered password against the app's configured strength rules and MUST require confirmation before creating the vault.

#### Scenario: First launch requires vault creation
- **WHEN** the app is opened on a device with no existing vault metadata
- **THEN** the system presents the master-password setup flow instead of the vault list
- **THEN** the system does not allow the user to skip vault creation

#### Scenario: Weak password is rejected during setup
- **WHEN** the user enters a master password that does not satisfy the required strength rules
- **THEN** the system prevents vault creation
- **THEN** the system explains which requirements are not yet satisfied

### Requirement: User can unlock the vault with the master password
The system MUST allow the user to unlock an existing vault by entering the correct master password. The system MUST derive the unlock key from stored KDF metadata and MUST deny access if the password cannot successfully unwrap the stored vault data encryption key.

#### Scenario: Successful master-password unlock
- **WHEN** the user enters the correct master password for an existing vault
- **THEN** the system unwraps the vault data encryption key
- **THEN** the system unlocks the app and grants access to encrypted vault entries

#### Scenario: Incorrect master password is rejected
- **WHEN** the user enters an incorrect master password
- **THEN** the system keeps the vault locked
- **THEN** the system shows an authentication error without exposing stored data

### Requirement: User can enable and use biometric unlock without replacing the master password
The system MUST allow the user to enable biometric unlock only after a vault has been created and the device supports biometric authentication. Biometric unlock MUST use a device-protected path to recover access to the same vault data encryption key and MUST NOT eliminate the master-password requirement for vault ownership. When biometric unlock has already been enabled, the locked app screen MUST automatically initiate one biometric unlock attempt when it is first shown. If biometric authentication is cancelled or cannot complete, the system MUST keep the vault locked and MUST show user-facing guidance instead of raw plugin exception output.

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

### Requirement: Auth error feedback is localized

All error messages displayed on the SetMasterPasswordScreen and UnlockScreen SHALL be resolved through `AppLocalizations` in the active locale. Error codes from the repository/controller layer SHALL be mapped to localized strings in the presentation layer.

#### Scenario: Incorrect master password in Chinese
- **WHEN** the user enters an incorrect master password and the app locale is Chinese
- **THEN** the error text SHALL display in Chinese (e.g., "主密码不正确。")

#### Scenario: Biometric unlock failure in Chinese
- **WHEN** biometric unlock fails and the app locale is Chinese
- **THEN** the error message SHALL display in Chinese

#### Scenario: Vault not found error
- **WHEN** the vault data is missing and unlock is attempted
- **THEN** the error message SHALL display in the active locale, not as the English string "Vault not found."
