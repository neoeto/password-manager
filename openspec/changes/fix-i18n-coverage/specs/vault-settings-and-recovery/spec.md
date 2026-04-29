## ADDED Requirements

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
