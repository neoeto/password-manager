## MODIFIED Requirements

### Requirement: User can manage biometric unlock, auto-lock, and language preferences
The system MUST provide settings that allow the user to enable or disable biometric unlock, configure auto-lock behavior, and select a display language for the local vault session. The configured auto-lock timeout MUST be measured from the most recent user interaction in an unlocked session, and only uninterrupted inactivity MUST count toward the timeout.

#### Scenario: User enables biometric unlock
- **WHEN** the user enables biometric unlock from settings on a supported device
- **THEN** the system stores the biometric preference only after the biometric protection path is successfully established
- **THEN** the master-password unlock path remains available

#### Scenario: App locks after configured inactivity
- **WHEN** the configured auto-lock threshold is reached during an unlocked session with no user interaction for the full threshold
- **THEN** the system returns the app to the locked state
- **THEN** the user must unlock the vault again before viewing protected content

#### Scenario: User activity extends the auto-lock deadline
- **WHEN** the user interacts with the app during an unlocked session before the configured auto-lock threshold expires
- **THEN** the system resets the inactivity timer from that interaction
- **THEN** the app does not lock until a full threshold of subsequent inactivity has elapsed

#### Scenario: User changes the display language
- **WHEN** the user selects a language option (Follow System, 中文, or English) from Settings
- **THEN** the app immediately re-renders all UI text in the selected language
- **THEN** the preference is persisted for future app launches
