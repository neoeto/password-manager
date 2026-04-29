## ADDED Requirements

### Requirement: All user-visible strings go through AppLocalizations

The app SHALL route every user-visible string — including error messages, validation feedback, password-strength hints, and share/export text — through the `AppLocalizations` system. No hardcoded display strings SHALL exist in business-logic, repository, or utility layers.

#### Scenario: Error message displayed in Chinese locale
- **WHEN** the app locale is set to Chinese and an error occurs (e.g., incorrect master password)
- **THEN** the error message displayed to the user SHALL be in Chinese

#### Scenario: Error message displayed in English locale
- **WHEN** the app locale is set to English and an error occurs
- **THEN** the error message displayed to the user SHALL be in English

### Requirement: Unexpected errors show generic user-friendly message

The app SHALL NOT display raw exception messages, stack traces, or internal error details to the user. When an unexpected (non-domain) exception occurs, the app SHALL display a generic localized message such as "Something went wrong. Please try again."

#### Scenario: Unexpected database error
- **WHEN** an unexpected SQLite exception occurs during a vault operation
- **THEN** the user SHALL see a generic localized error message, not the raw SQLite error string

#### Scenario: Unexpected crypto library error
- **WHEN** an unexpected cryptography library error occurs
- **THEN** the user SHALL see a generic localized error message, not the raw library error string
