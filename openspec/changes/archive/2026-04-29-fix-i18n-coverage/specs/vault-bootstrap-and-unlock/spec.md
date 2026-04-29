## ADDED Requirements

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
