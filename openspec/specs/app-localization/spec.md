## Requirements

### Requirement: App displays UI text in the device's system language by default
The system MUST detect the device's system locale at startup and render all UI text in Chinese Simplified (zh) or English (en), whichever matches. If the system locale does not match either supported language, the system MUST fall back to English.

#### Scenario: Device locale is Chinese Simplified
- **WHEN** the app is launched on a device whose system locale is zh or zh-Hans
- **THEN** all UI text is displayed in Chinese Simplified

#### Scenario: Device locale is English
- **WHEN** the app is launched on a device whose system locale is en
- **THEN** all UI text is displayed in English

#### Scenario: Device locale is unsupported
- **WHEN** the app is launched on a device whose system locale is neither zh nor en
- **THEN** all UI text falls back to English

### Requirement: User can override the display language in Settings
The system MUST provide a language preference setting that allows the user to select one of: Follow System, Chinese (中文), or English. The selected preference MUST override the system locale for all UI text until the user changes it again.

#### Scenario: User selects Chinese
- **WHEN** the user selects 中文 from the language preference setting
- **THEN** all UI text immediately switches to Chinese Simplified
- **THEN** subsequent app launches also display Chinese Simplified until changed

#### Scenario: User selects English
- **WHEN** the user selects English from the language preference setting
- **THEN** all UI text immediately switches to English
- **THEN** subsequent app launches also display English until changed

#### Scenario: User resets to Follow System
- **WHEN** the user selects Follow System from the language preference setting
- **THEN** the system locale determines the display language from that point forward

### Requirement: Language preference persists across app restarts
The system MUST persist the user's language preference so that the chosen language is applied immediately on the next app launch without requiring re-selection.

#### Scenario: Language preference survives restart
- **WHEN** the user selects a language override and then restarts the app
- **THEN** the previously selected language is applied before the first frame is rendered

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
