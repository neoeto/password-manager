## MODIFIED Requirements

### Requirement: View entry details

The app SHALL display entry details including site name, username, password (masked by default), website, notes, and password strength. The password strength label on the entry detail screen SHALL be resolved through `AppLocalizations` in the active locale rather than displaying the raw English label from the strength evaluator.

#### Scenario: Strength label localized on detail screen
- **WHEN** the user views an entry's detail screen and the app locale is Chinese
- **THEN** the strength subtitle SHALL display in Chinese (e.g., "强") instead of English (e.g., "Strong")

#### Scenario: Strength label localized in English
- **WHEN** the user views an entry's detail screen and the app locale is English
- **THEN** the strength subtitle SHALL display in English (e.g., "Strong")
