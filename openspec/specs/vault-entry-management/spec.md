## ADDED Requirements

### Requirement: Vault entries are stored locally with encrypted sensitive content
The system MUST store vault entries locally on the device using SQLite. The system MUST encrypt sensitive entry content, including username, password, website, and notes, before it is written to persistent storage.

#### Scenario: Entry is persisted securely
- **WHEN** the user saves a new or edited vault entry
- **THEN** the system writes the entry to local SQLite storage
- **THEN** the system stores sensitive content only in encrypted form

### Requirement: User can browse and search stored entries
The system MUST provide a vault list that shows saved entries and MUST allow the user to filter the list using local search over supported entry metadata.

#### Scenario: List displays saved entries
- **WHEN** the user opens the vault after at least one entry has been stored
- **THEN** the system displays the saved entries in the list view
- **THEN** each list item includes enough metadata for recognition in the UI

#### Scenario: Search filters by supported metadata
- **WHEN** the user enters a search query in the list screen
- **THEN** the system filters the visible entries using the supported search metadata
- **THEN** the system does not require decrypting every sensitive field to return results

### Requirement: User can view, copy, create, edit, and delete entries
The system MUST provide entry detail and entry form flows that allow the user to inspect saved credentials, copy supported fields, create new entries, edit existing entries, and delete entries.

#### Scenario: User copies a credential field
- **WHEN** the user selects a supported copy action for a stored username or password
- **THEN** the system copies the selected field value from the decrypted entry data
- **THEN** the system keeps the rest of the vault state unchanged

#### Scenario: User deletes an entry
- **WHEN** the user confirms deletion of an existing vault entry
- **THEN** the system removes the entry from local storage
- **THEN** the entry no longer appears in the vault list

### Requirement: View entry details

The app SHALL display entry details including site name, username, password (masked by default), website, notes, and password strength. The password strength label on the entry detail screen SHALL be resolved through `AppLocalizations` in the active locale rather than displaying the raw English label from the strength evaluator.

#### Scenario: Strength label localized on detail screen
- **WHEN** the user views an entry's detail screen and the app locale is Chinese
- **THEN** the strength subtitle SHALL display in Chinese (e.g., "强") instead of English (e.g., "Strong")

#### Scenario: Strength label localized in English
- **WHEN** the user views an entry's detail screen and the app locale is English
- **THEN** the strength subtitle SHALL display in English (e.g., "Strong")
