## ADDED Requirements

### Requirement: User can generate passwords with configurable rules
The system MUST provide a password generator that allows the user to configure password length and supported character classes, including uppercase letters, lowercase letters, numbers, and symbols.

#### Scenario: Generator produces a password from selected options
- **WHEN** the user chooses generation options and requests a password
- **THEN** the system generates a password that satisfies the selected options
- **THEN** the generated password is displayed in the generator view

### Requirement: Real-time strength feedback

The app SHALL evaluate entered passwords in real time and display a strength label (Weak / Fair / Strong / Excellent) and visual indicator. The strength label SHALL be displayed in the active app locale on all screens — including the entry detail screen, entry form, and generator screen.

#### Scenario: Strength label on entry detail screen in Chinese
- **WHEN** the user views a vault entry detail and the app locale is Chinese
- **THEN** the strength label SHALL display in Chinese (e.g., "弱", "一般", "强", "极强"), not the English label

#### Scenario: Strength label on entry form in Chinese
- **WHEN** the user is editing an entry and the app locale is Chinese
- **THEN** the strength indicator label SHALL display in Chinese

### Requirement: Generated passwords can be copied and inserted into entry forms
The system MUST allow the user to copy a generated password and MUST support using a generated password from the entry editing flow without retyping it manually.

#### Scenario: Generated password is used in an entry form
- **WHEN** the user requests password generation while creating or editing an entry
- **THEN** the system makes the generated password available to the current entry form
- **THEN** the user can save the entry using that generated password

### Requirement: Password strength hints are localized

Password strength improvement hints (e.g., "Use at least 12 characters", "Use uppercase, lowercase, numbers, and symbols") SHALL be displayed in the active app locale.

#### Scenario: Strength hints in Chinese
- **WHEN** the user is creating a master password and the app locale is Chinese
- **THEN** the password strength hints below the strength bar SHALL display in Chinese

#### Scenario: Strength hints in English
- **WHEN** the user is creating a master password and the app locale is English
- **THEN** the password strength hints below the strength bar SHALL display in English
