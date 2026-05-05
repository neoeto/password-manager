## ADDED Requirements

### Requirement: App builds and runs on Windows as a native desktop application
The system SHALL compile and execute as a native Win32 desktop application on Windows 10 and later. The app SHALL use the standard Flutter Windows runner with CMake build system.

#### Scenario: Build succeeds on Windows
- **WHEN** a developer runs `flutter build windows`
- **THEN** the build completes without errors and produces `build/windows/x64/runner/Release/password_manager.exe`

#### Scenario: App launches and renders UI
- **WHEN** the user launches the compiled Windows executable
- **THEN** the app window opens and renders the vault creation or unlock screen using Material Design

### Requirement: Encrypted database uses SQLCipher via FFI on Windows
The system SHALL use `sqflite_common_ffi` with a SQLCipher DLL to provide the same encrypted SQLite database as mobile platforms. The database encryption key SHALL be managed identically to other platforms — generated on first launch and stored in secure storage.

#### Scenario: Database is created with encryption on first launch
- **WHEN** the user creates a vault on Windows
- **THEN** the system generates a random database encryption key (256-bit hex)
- **THEN** the system stores the key in DPAPI-backed secure storage
- **THEN** the system opens the database with the `password` parameter via SQLCipher
- **THEN** the encrypted vault tables (`vault_metadata`, `encrypted_entries`, `app_settings`) are created

#### Scenario: Existing encrypted database is opened
- **WHEN** the user unlocks the vault on a subsequent launch
- **THEN** the system retrieves the database key from secure storage
- **THEN** the system opens the existing SQLCipher database with the stored key
- **THEN** vault metadata and encrypted entries are readable

### Requirement: Secure storage uses DPAPI on Windows
The system SHALL use `flutter_secure_storage_windows` (backed by Windows DPAPI) to store the database encryption key and biometric-protected DEK. The storage SHALL be isolated to the current Windows user account.

#### Scenario: Database key is stored and retrieved
- **WHEN** the system writes the database encryption key to secure storage
- **THEN** the key is encrypted by DPAPI and persisted to the app's roaming data directory
- **THEN** the key can be retrieved on subsequent app launches by the same Windows user

#### Scenario: Secure storage is isolated between users
- **WHEN** a different Windows user launches the app
- **THEN** the vault database encryption key from another user is not accessible
- **THEN** the app presents the vault creation flow for the new user

### Requirement: Biometric unlock uses Windows Hello
The system SHALL use `local_auth_windows` to authenticate via Windows Hello biometrics (fingerprint, face, iris) or device PIN. On Windows, the system SHALL NOT require biometric-only authentication — PIN fallback is accepted because the Windows Hello API does not distinguish between PIN and biometric authentication.

#### Scenario: Successful Windows Hello unlock
- **WHEN** the user has enabled biometric unlock and successfully completes Windows Hello authentication
- **THEN** the system unlocks the vault without requiring the master password

#### Scenario: Windows Hello authentication is cancelled
- **WHEN** the user cancels Windows Hello authentication from the unlock screen
- **THEN** the system keeps the vault locked
- **THEN** the system shows the master password entry field

### Requirement: All existing features work on Windows
The system SHALL support all existing features on Windows: vault creation, master password unlock, entry CRUD, password generation, auto-lock, backup export, backup import (overwrite and merge), WebDAV backup sync, language switching (Chinese/English), and vault reset.

#### Scenario: Full feature set is operational
- **WHEN** a user creates a vault, adds password entries, enables auto-lock, configures WebDAV, exports a backup, and switches the app language on Windows
- **THEN** all operations complete successfully with identical behavior to mobile/macOS platforms
