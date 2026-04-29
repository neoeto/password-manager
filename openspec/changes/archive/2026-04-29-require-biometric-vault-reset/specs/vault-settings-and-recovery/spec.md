## ADDED Requirements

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

## MODIFIED Requirements

### Requirement: Forgotten master password results in reset, not recovery
The system MUST NOT claim that a forgotten master password can be recovered through the app alone. If the user cannot unlock through an existing local path, the system MUST limit recovery to explicit local vault reset behavior. The system MUST require biometric authentication before executing that reset behavior.

#### Scenario: User cannot remember the master password
- **WHEN** the user indicates that the master password has been forgotten and no successful unlock path is available
- **THEN** the system does not offer plaintext password recovery
- **THEN** the system offers a local reset path that erases existing vault data only after biometric authentication succeeds
