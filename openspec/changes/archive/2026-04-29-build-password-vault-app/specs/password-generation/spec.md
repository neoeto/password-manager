## ADDED Requirements

### Requirement: User can generate passwords with configurable rules
The system MUST provide a password generator that allows the user to configure password length and supported character classes, including uppercase letters, lowercase letters, numbers, and symbols.

#### Scenario: Generator produces a password from selected options
- **WHEN** the user chooses generation options and requests a password
- **THEN** the system generates a password that satisfies the selected options
- **THEN** the generated password is displayed in the generator view

### Requirement: Generator provides immediate strength feedback
The system MUST provide visible strength feedback for generated passwords and for password inputs in flows that use the generator or accept manual passwords.

#### Scenario: Strength feedback updates with generated password
- **WHEN** the system generates or updates a password candidate
- **THEN** the system recalculates the displayed strength state
- **THEN** the user sees updated strength feedback in the current screen

### Requirement: Generated passwords can be copied and inserted into entry forms
The system MUST allow the user to copy a generated password and MUST support using a generated password from the entry editing flow without retyping it manually.

#### Scenario: Generated password is used in an entry form
- **WHEN** the user requests password generation while creating or editing an entry
- **THEN** the system makes the generated password available to the current entry form
- **THEN** the user can save the entry using that generated password
