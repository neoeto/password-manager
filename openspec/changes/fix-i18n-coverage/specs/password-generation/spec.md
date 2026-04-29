## ADDED Requirements

### Requirement: Password strength hints are localized

Password strength improvement hints (e.g., "Use at least 12 characters", "Use uppercase, lowercase, numbers, and symbols") SHALL be displayed in the active app locale.

#### Scenario: Strength hints in Chinese
- **WHEN** the user is creating a master password and the app locale is Chinese
- **THEN** the password strength hints below the strength bar SHALL display in Chinese

#### Scenario: Strength hints in English
- **WHEN** the user is creating a master password and the app locale is English
- **THEN** the password strength hints below the strength bar SHALL display in English

## MODIFIED Requirements

### Requirement: Real-time strength feedback

The app SHALL evaluate entered passwords in real time and display a strength label (Weak / Fair / Strong / Excellent) and visual indicator. The strength label SHALL be displayed in the active app locale on all screens — including the entry detail screen, entry form, and generator screen.

#### Scenario: Strength label on entry detail screen in Chinese
- **WHEN** the user views a vault entry detail and the app locale is Chinese
- **THEN** the strength label SHALL display in Chinese (e.g., "弱", "一般", "强", "极强"), not the English label

#### Scenario: Strength label on entry form in Chinese
- **WHEN** the user is editing an entry and the app locale is Chinese
- **THEN** the strength indicator label SHALL display in Chinese
