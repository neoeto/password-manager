## MODIFIED Requirements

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
