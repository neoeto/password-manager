## ADDED Requirements

### Requirement: User can manage biometric unlock, auto-lock, and language preferences
The system MUST provide settings that allow the user to enable or disable biometric unlock, configure auto-lock behavior, and select a display language for the local vault session.

#### Scenario: User enables biometric unlock
- **WHEN** the user enables biometric unlock from settings on a supported device
- **THEN** the system stores the biometric preference only after the biometric protection path is successfully established
- **THEN** the master-password unlock path remains available

#### Scenario: App locks after configured inactivity
- **WHEN** the configured auto-lock threshold is reached during an inactive unlocked session
- **THEN** the system returns the app to the locked state
- **THEN** the user must unlock the vault again before viewing protected content

#### Scenario: User changes the display language
- **WHEN** the user selects a language option (Follow System, 中文, or English) from Settings
- **THEN** the app immediately re-renders all UI text in the selected language
- **THEN** the preference is persisted for future app launches

### Requirement: User can change the master password without re-encrypting all entries
The system MUST allow the user to change the master password by verifying the current master password and rewrapping the stored vault data encryption key with credentials derived from the new master password. The system MUST NOT require full re-encryption of all vault entries for a master-password change.

#### Scenario: Master-password change succeeds
- **WHEN** the user provides the correct current master password and a valid new master password
- **THEN** the system rewraps the vault data encryption key using the new password-derived wrapping key
- **THEN** the stored vault entries remain accessible after the change

#### Scenario: Current master password is incorrect during password change
- **WHEN** the user attempts to change the master password using an incorrect current password
- **THEN** the system rejects the password change
- **THEN** the existing master password and stored vault remain unchanged

### Requirement: User can export and import vault data through explicit local actions
The system MUST provide explicit local import and export actions for vault data management. Exported data MUST preserve vault confidentiality while outside the app.

#### Scenario: User exports vault data
- **WHEN** the user completes an export action from settings
- **THEN** the system produces a locally shareable encrypted vault backup
- **THEN** the exported backup does not expose plaintext vault secrets

#### Scenario: User imports vault data
- **WHEN** the user selects a supported vault backup file for import
- **THEN** the system validates the file before restoring data
- **THEN** the system restores the vault only if the import is valid for the app

### Requirement: User can erase the local vault only after biometric authentication
The system MUST require a fresh successful biometric authentication immediately before executing any local vault reset action. The system MUST deny the reset if biometric authentication is unavailable, not enrolled, cancelled, or fails.

#### Scenario: Settings reset requires biometric authentication
- **WHEN** the user confirms a local vault reset from settings
- **THEN** the system prompts for biometric authentication before deleting local vault data
- **THEN** the system performs the reset only after biometric authentication succeeds

#### Scenario: Biometric authentication blocks reset when it fails
- **WHEN** the user attempts a local vault reset and biometric authentication is unavailable, cancelled, or fails
- **THEN** the system does not delete any vault data
- **THEN** the system shows that biometric verification is required to reset the vault

### Requirement: Forgotten master password results in reset, not recovery
The system MUST NOT claim that a forgotten master password can be recovered through the app alone. If the user cannot unlock through an existing local path, the system MUST limit recovery to explicit local vault reset behavior. The system MUST require biometric authentication before executing that reset behavior.

#### Scenario: User cannot remember the master password
- **WHEN** the user indicates that the master password has been forgotten and no successful unlock path is available
- **THEN** the system does not offer plaintext password recovery
- **THEN** the system offers a local reset path that erases existing vault data only after biometric authentication succeeds

### Requirement: Settings error messages are localized

All error messages displayed on the settings screen — including biometric toggle errors, import format errors, vault reset errors, and master password change errors — SHALL be resolved through `AppLocalizations` in the active locale.

#### Scenario: Import format error in Chinese
- **WHEN** the user imports invalid backup JSON and the app locale is Chinese
- **THEN** the error message SHALL display in Chinese (e.g., "不支持的备份格式。")

#### Scenario: Biometric unavailable error in Chinese
- **WHEN** the user attempts to enable biometrics on a device without biometric hardware and the app locale is Chinese
- **THEN** the error message SHALL display in Chinese

#### Scenario: Vault reset biometric verification failed in Chinese
- **WHEN** the user cancels biometric verification during vault reset and the app locale is Chinese
- **THEN** the error message SHALL display in Chinese

### Requirement: Export share text is localized

The share text attached to vault backup exports SHALL be resolved through `AppLocalizations` in the active locale.

#### Scenario: Export share text in Chinese
- **WHEN** the user exports a vault backup and the app locale is Chinese
- **THEN** the share text SHALL display in Chinese (e.g., "安全密码库加密备份")

#### Scenario: Export share text in English
- **WHEN** the user exports a vault backup and the app locale is English
- **THEN** the share text SHALL display "Secure Vault encrypted backup"
