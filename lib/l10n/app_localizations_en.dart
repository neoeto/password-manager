// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'NeoPass';

  @override
  String get secureYourVault => 'Secure your vault';

  @override
  String get createMasterPasswordSubtitle =>
      'Create a master password. It protects your encryption key.';

  @override
  String get masterPassword => 'Master password';

  @override
  String get confirmPassword => 'Confirm password';

  @override
  String get passwordsDoNotMatch => 'Passwords do not match.';

  @override
  String get createVault => 'Create vault';

  @override
  String get unlockVault => 'Unlock vault';

  @override
  String get unlockVaultSubtitle =>
      'Enter your master password or use biometrics if enabled.';

  @override
  String get unlock => 'Unlock';

  @override
  String get useBiometricUnlock => 'Use biometric unlock';

  @override
  String get biometricUnlockReason => 'Unlock NeoPass';

  @override
  String get forgotMasterPassword => 'Forgot master password?';

  @override
  String get forgotPasswordBody =>
      'NeoPass cannot recover a forgotten master password. You can reset this local vault, but it permanently erases saved entries and now requires biometric verification.';

  @override
  String get cancel => 'Cancel';

  @override
  String get resetVault => 'Reset vault';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String strengthLabel(String label) {
    return 'Strength: $label';
  }

  @override
  String get strengthWeak => 'Weak';

  @override
  String get strengthFair => 'Fair';

  @override
  String get strengthStrong => 'Strong';

  @override
  String get strengthExcellent => 'Excellent';

  @override
  String get vault => 'Vault';

  @override
  String get searchBySiteName => 'Search by site name';

  @override
  String get noPasswordsSaved => 'No passwords saved yet.';

  @override
  String get password => 'Password';

  @override
  String get username => 'Username';

  @override
  String get website => 'Website';

  @override
  String get notSet => 'Not set';

  @override
  String get notes => 'Notes';

  @override
  String get strength => 'Strength';

  @override
  String get deleteEntry => 'Delete entry';

  @override
  String get deletePasswordTitle => 'Delete password?';

  @override
  String get deleteEntryConfirm =>
      'This entry will be removed from local storage.';

  @override
  String get delete => 'Delete';

  @override
  String get addPassword => 'Add password';

  @override
  String get editPassword => 'Edit password';

  @override
  String get siteName => 'Site name';

  @override
  String get category => 'Category';

  @override
  String get favorite => 'Favorite';

  @override
  String get saveEncryptedEntry => 'Save encrypted entry';

  @override
  String get settings => 'Settings';

  @override
  String get enableBiometricUnlock => 'Enable biometric unlock';

  @override
  String get biometricEnableReason => 'Enable biometric unlock';

  @override
  String get biometricSubtitle =>
      'Stores a device-protected wrapped vault key.';

  @override
  String get autoLock => 'Auto-lock';

  @override
  String get autoLockSubtitle => 'Require unlock after inactivity.';

  @override
  String get oneMin => '1 min';

  @override
  String get fiveMin => '5 min';

  @override
  String get fifteenMin => '15 min';

  @override
  String get never => 'Never';

  @override
  String get changeMasterPassword => 'Change master password';

  @override
  String get exportBackup => 'Export encrypted backup';

  @override
  String get importBackup => 'Import encrypted backup';

  @override
  String get resetLocalVault => 'Reset local vault';

  @override
  String get resetLocalVaultSubtitle =>
      'Erases local vault data after biometric verification. This is not recovery.';

  @override
  String get importBackupHint =>
      'Paste the encrypted NeoPass backup JSON here.';

  @override
  String get importPasswordLabel => 'Export master password';

  @override
  String get importPasswordHint =>
      'Enter the master password used when exporting';

  @override
  String get paste => 'Paste';

  @override
  String get import => 'Import';

  @override
  String get resetLocalVaultQuestion => 'Reset local vault?';

  @override
  String get biometricResetReason => 'Confirm vault reset';

  @override
  String get resetLocalVaultConfirm =>
      'All local vault data will be erased permanently after biometric verification.';

  @override
  String get reset => 'Reset';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get change => 'Change';

  @override
  String get language => 'Language';

  @override
  String get followSystem => 'Follow System';

  @override
  String get english => 'English';

  @override
  String get chinese => '中文';

  @override
  String get generator => 'Generator';

  @override
  String generatorLength(int length) {
    return 'Length: $length';
  }

  @override
  String get uppercase => 'Uppercase';

  @override
  String get lowercase => 'Lowercase';

  @override
  String get numbers => 'Numbers';

  @override
  String get symbols => 'Symbols';

  @override
  String get regenerate => 'Regenerate';

  @override
  String get copyPassword => 'Copy password';

  @override
  String get add => 'Add';

  @override
  String get errorVaultNotFound =>
      'Vault not found. Please create a new vault.';

  @override
  String get errorIncorrectPassword => 'Incorrect master password.';

  @override
  String get errorBiometricUnavailable =>
      'Biometric authentication is unavailable.';

  @override
  String get errorBiometricCanceled =>
      'Biometric authentication was cancelled.';

  @override
  String get errorBiometricFailed => 'Biometric authentication failed.';

  @override
  String get errorBiometricSetupIncomplete =>
      'Biometric setup was not completed.';

  @override
  String get errorBiometricRequired =>
      'Biometric authentication is required to complete this action.';

  @override
  String get errorBiometricNotAvailable =>
      'Biometric authentication is not available on this device.';

  @override
  String get errorVaultLocked => 'Vault is locked. Please unlock first.';

  @override
  String get errorUnsupportedBackupFormat => 'Unsupported vault backup format.';

  @override
  String get errorPasswordTooWeak =>
      'Password is too weak. Please choose a stronger password.';

  @override
  String get errorUnexpected => 'Something went wrong. Please try again.';

  @override
  String get errorBiometricUnavailableUnlock =>
      'Biometric unlock is unavailable. Use your master password to continue.';

  @override
  String get errorBiometricCanceledUnlock =>
      'Biometric unlock was cancelled. Use your master password or try again.';

  @override
  String get errorBiometricFailedUnlock =>
      'Biometric unlock could not be completed. Use your master password or try again.';

  @override
  String get errorBiometricUnavailableReset =>
      'Biometric authentication is unavailable. Reset the vault on a device with enrolled biometrics.';

  @override
  String get errorBiometricCanceledReset =>
      'Vault reset was cancelled because biometric verification did not complete.';

  @override
  String get errorBiometricFailedReset =>
      'Biometric verification could not be completed. Try again to reset the vault.';

  @override
  String get hintMinLength => 'Use at least 12 characters.';

  @override
  String get hintCharacterVariety =>
      'Use uppercase, lowercase, numbers, and symbols.';

  @override
  String get exportShareText => 'Secure Vault encrypted backup';

  @override
  String get webdavSettings => 'WebDAV settings';

  @override
  String get webdavServerUrl => 'Server URL';

  @override
  String get webdavServerUrlHint => 'https://dav.example.com/dav/';

  @override
  String get webdavUsername => 'Username';

  @override
  String get webdavPassword => 'Password';

  @override
  String get webdavRemotePath => 'Remote path';

  @override
  String get webdavTestConnection => 'Test connection';

  @override
  String get webdavConnectionSuccess => 'Connection successful';

  @override
  String webdavConnectionFailed(String error) {
    return 'Connection failed: $error';
  }

  @override
  String get webdavNotConfigured => 'Please configure WebDAV settings first';

  @override
  String get webdavExportBackup => 'Export to WebDAV';

  @override
  String get webdavImportBackup => 'Import from WebDAV';

  @override
  String webdavExportSuccess(String fileName) {
    return 'Backup uploaded: $fileName';
  }

  @override
  String webdavExportFailed(String error) {
    return 'Upload failed: $error';
  }

  @override
  String get webdavSelectBackup => 'Select backup file';

  @override
  String get webdavNoBackups => 'No backup files found';

  @override
  String get webdavLoadingBackups => 'Loading backup files...';

  @override
  String webdavImportFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String get save => 'Save';

  @override
  String get webdavClearConfig => 'Clear configuration';

  @override
  String get webdavConfigCleared => 'WebDAV configuration cleared';

  @override
  String get passwordCopied => 'Password copied';

  @override
  String get importModeTitle => 'Import Mode';

  @override
  String get importModeOverwrite => 'Overwrite';

  @override
  String get importModeOverwriteDesc =>
      'Replace all current data with backup data. Existing entries will be deleted.';

  @override
  String get importModeMerge => 'Merge';

  @override
  String get importModeMergeDesc =>
      'Keep existing entries and add new ones from backup. Duplicate entries (same site + username) will be skipped.';

  @override
  String importMergeResult(int added, int skipped) {
    return 'Merged: $added added, $skipped skipped (duplicates)';
  }

  @override
  String get lanSync => 'LAN sync';

  @override
  String get lanSyncSubtitle =>
      'Sync passwords directly with devices on the same Wi-Fi';

  @override
  String get lanSyncDeviceCardTitle => 'This device';

  @override
  String get lanSyncDeviceName => 'Device name';

  @override
  String get lanSyncRenameDevice => 'Rename device';

  @override
  String get lanSyncListening => 'Discoverable on LAN';

  @override
  String get lanSyncAddressLabel => 'LAN address';

  @override
  String get lanSyncAddressCopied => 'Address copied';

  @override
  String get lanSyncNotListening => 'Discovery and listener paused';

  @override
  String get lanSyncNearbyDevices => 'Nearby devices';

  @override
  String get lanSyncScanning => 'Scanning local network...';

  @override
  String get lanSyncNoDevices =>
      'No nearby NeoPass devices found. Open LAN Sync on another device on the same network.';

  @override
  String get lanSyncConnectByIp => 'Connect by IP';

  @override
  String get lanSyncHostLabel => 'IP address or host';

  @override
  String get lanSyncHostHint => '192.168.1.100';

  @override
  String get lanSyncPortLabel => 'Port';

  @override
  String get lanSyncConnect => 'Connect';

  @override
  String get lanSyncTrustedBadge => 'Trusted';

  @override
  String get lanSyncTrustedDevices => 'Trusted devices';

  @override
  String get lanSyncNoTrustedDevices => 'No trusted devices yet';

  @override
  String lanSyncLastSynced(String time) {
    return 'Last synced: $time';
  }

  @override
  String get lanSyncNeverSynced => 'Never synced';

  @override
  String get lanSyncRevokeTrust => 'Remove trust';

  @override
  String lanSyncRevokeTrustConfirm(String deviceName) {
    return 'Remove $deviceName from trusted devices? Next sync will require verifying the 6-digit code again.';
  }

  @override
  String get lanSyncIncomingTitle => 'Incoming sync request';

  @override
  String lanSyncIncomingTrustedBody(String deviceName, String host) {
    return '$deviceName ($host) wants to sync passwords with this device.';
  }

  @override
  String lanSyncIncomingUntrustedBody(String deviceName, String host) {
    return '$deviceName ($host) wants to pair and sync passwords. Verify that both devices show the exact same code:';
  }

  @override
  String get lanSyncKeyChangedWarning =>
      'Warning: This device\'s identity key has changed since the last sync! Only allow if you reinstalled or reset the app on that device.';

  @override
  String get lanSyncVerifyCodeLabel => 'Verification code';

  @override
  String get lanSyncAllow => 'Allow';

  @override
  String get lanSyncVerifyAndAllow => 'Codes match, allow';

  @override
  String get lanSyncOutgoingVerifyTitle => 'Verify device';

  @override
  String lanSyncOutgoingVerifyBody(String deviceName) {
    return 'Confirm that $deviceName displays the same 6-digit verification code:';
  }

  @override
  String get lanSyncCodesMatch => 'Codes match';

  @override
  String get lanSyncPreviewTitle => 'Sync preview';

  @override
  String lanSyncClockSkewWarning(int minutes) {
    return 'Large clock difference detected between devices ($minutes min). Check conflict choices carefully.';
  }

  @override
  String lanSyncThisDeviceChanges(int added, int updated, int deleted) {
    return 'This device: +$added added, ~$updated updated, -$deleted deleted';
  }

  @override
  String lanSyncPeerDeviceChanges(int added, int updated, int deleted) {
    return 'Peer device: +$added added, ~$updated updated, -$deleted deleted';
  }

  @override
  String get lanSyncAlreadyUpToDate => 'Both devices are already up to date.';

  @override
  String lanSyncConflictsHeader(int count) {
    return 'Conflicts ($count)';
  }

  @override
  String get lanSyncConflictConcurrent => 'Modified on both devices';

  @override
  String get lanSyncConflictDuplicate =>
      'Same site & username with different content';

  @override
  String lanSyncConflictLocalUpdated(String time) {
    return 'Local: $time';
  }

  @override
  String lanSyncConflictRemoteUpdated(String time) {
    return 'Peer: $time';
  }

  @override
  String get lanSyncKeepLocal => 'Keep local';

  @override
  String get lanSyncKeepRemote => 'Use peer';

  @override
  String get lanSyncKeepBoth => 'Keep both';

  @override
  String get lanSyncApplySync => 'Apply sync';

  @override
  String get lanSyncDone => 'OK';

  @override
  String lanSyncResultSummary(
    String deviceName,
    int added,
    int updated,
    int deleted,
    int pushed,
  ) {
    return 'Synced with $deviceName: +$added added, ~$updated updated, -$deleted deleted, $pushed sent';
  }

  @override
  String get lanSyncStageConnecting => 'Connecting...';

  @override
  String get lanSyncStageVerifying => 'Waiting for verification...';

  @override
  String get lanSyncStageWaitingApproval => 'Waiting for peer approval...';

  @override
  String get lanSyncStageExchanging => 'Comparing encrypted vault...';

  @override
  String get lanSyncStagePreviewing => 'Reviewing changes...';

  @override
  String get lanSyncStageApplying => 'Applying changes...';

  @override
  String get lanSyncErrConnection =>
      'Could not connect to device. Check IP, port, and Wi-Fi network.';

  @override
  String get lanSyncErrBusy =>
      'Peer or local device is busy with another sync.';

  @override
  String get lanSyncErrAuth => 'Device authentication failed.';

  @override
  String get lanSyncErrRejected =>
      'The other device declined the sync request.';

  @override
  String get lanSyncErrCancelled => 'Sync cancelled.';

  @override
  String get lanSyncErrTimeout => 'Sync timed out.';

  @override
  String get lanSyncErrProtocol => 'Sync protocol error.';

  @override
  String get lanSyncErrLocked => 'Vault is locked.';

  @override
  String get allPasswords => 'All passwords';

  @override
  String get favorites => 'Favorites';

  @override
  String get weakPasswords => 'Weak passwords';

  @override
  String get categories => 'Categories';

  @override
  String get vaultViews => 'Vault views';

  @override
  String get toolsAndSettings => 'Tools & settings';

  @override
  String get newEntry => 'New password';

  @override
  String get lockNow => 'Lock now';

  @override
  String get localEncryptedVault => 'SQLCipher local encryption';

  @override
  String totalEntriesCount(int count) {
    return '$count items';
  }

  @override
  String get noMatchingEntries => 'No matching password entries.';

  @override
  String get viewAllPasswords => 'View all passwords';

  @override
  String get selectEntryHint => 'Select an entry to view details';

  @override
  String get selectEntrySubhint =>
      'Or click New Password to add an encrypted credential.';

  @override
  String get weakPasswordHint => 'Weak password · Consider updating';

  @override
  String get copy => 'Copy';

  @override
  String get usernameCopied => 'Username copied';

  @override
  String get websiteCopied => 'Website copied';

  @override
  String get edit => 'Edit';

  @override
  String createdAtLabel(String time) {
    return 'Created: $time';
  }

  @override
  String updatedAtLabel(String time) {
    return 'Updated: $time';
  }

  @override
  String get quickGenerate => 'Generate';

  @override
  String get lengthPresets => 'Quick presets';

  @override
  String get characterOptions => 'Character options';

  @override
  String get securityAndUnlock => 'Security & unlock';

  @override
  String get backupAndSync => 'Backup & sync';

  @override
  String get generalAndShortcuts => 'General & shortcuts';

  @override
  String get dangerZone => 'Danger zone';

  @override
  String get shortcutSearch => 'Focus search';

  @override
  String get shortcutNewEntry => 'New entry';

  @override
  String get shortcutLock => 'Lock vault';

  @override
  String get shortcutCancelEdit => 'Cancel edit';

  @override
  String get desktopBrandTagline => 'Local encrypted password vault';

  @override
  String get desktopBrandDesc =>
      'All passwords and settings stay in a local encrypted database, with direct LAN sync and WebDAV backup—zero cloud lock-in.';

  @override
  String get desktopFeatureSqlcipher => 'SQLCipher full-database encryption';

  @override
  String get desktopFeatureBiometrics =>
      'Touch ID / Windows Hello hardware protection';

  @override
  String get desktopFeatureSync => 'End-to-end LAN sync & WebDAV backup';

  @override
  String get atLeastOneCharClass =>
      'At least one character type must remain enabled.';

  @override
  String get desktopInlineEditHint =>
      'Edit and encrypt directly in the workspace without switching screens.';

  @override
  String get openInBrowser => 'Open in browser';

  @override
  String get quickCopyPassword => 'Copy password';

  @override
  String get themeMode => 'Theme mode';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get aboutAndUpdates => 'About & updates';

  @override
  String get currentVersionLabel => 'Current version';

  @override
  String get autoCheckUpdates => 'Auto-check updates';

  @override
  String get autoCheckUpdatesSubtitle =>
      'Check GitHub Releases automatically after unlocking';

  @override
  String get includePrereleases => 'Include pre-releases';

  @override
  String get includePrereleasesSubtitle =>
      'Receive beta and release candidate versions';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get checkingForUpdates => 'Checking for updates...';

  @override
  String get upToDateStatus => 'You\'re up to date';

  @override
  String updateAvailableBadge(String version) {
    return 'New: $version';
  }

  @override
  String get updateDialogTitle => 'Update available';

  @override
  String get updatePrereleaseBadge => 'Pre-release';

  @override
  String updateVersionTransition(String current, String latest) {
    return '$current -> $latest';
  }

  @override
  String updatePublishedAt(String date) {
    return 'Released $date';
  }

  @override
  String updatePackageSize(String size) {
    return 'Size: $size';
  }

  @override
  String get updateReleaseNotes => 'Release notes';

  @override
  String get updateNoReleaseNotes => 'No release notes provided.';

  @override
  String get updateDownloading => 'Downloading update...';

  @override
  String get updateVerifyingChecksum => 'Verifying SHA-256 checksum...';

  @override
  String get updateInstalling => 'Preparing installer...';

  @override
  String get updateSkipVersion => 'Skip this version';

  @override
  String get updateLater => 'Later';

  @override
  String get updateNow => 'Update now';

  @override
  String get updateInstallNow => 'Install now';

  @override
  String get updateRetry => 'Retry';

  @override
  String get updateViewOnGitHub => 'View on GitHub';

  @override
  String get updateDownloadIpa => 'Download IPA';

  @override
  String get updateShowInFinder => 'Show in Finder';

  @override
  String get updateCopyCommand => 'Copy command';

  @override
  String get updateCommandCopied => 'Command copied to clipboard';

  @override
  String get updateMacosGuidanceTitle => 'DMG verified and opened';

  @override
  String get updateMacosGuidanceBody =>
      'Drag password_manager.app into Applications. If macOS reports it is damaged or unverified, run this command in Terminal:';

  @override
  String get updateAndroidPermissionTitle => 'Install permission required';

  @override
  String get updateAndroidPermissionBody =>
      'Allow NeoPass to install unknown apps in system settings, then return and tap Install now.';

  @override
  String get updateAndroidLaunched =>
      'System installer opened. Follow the prompts to finish updating.';

  @override
  String get updateWindowsReadOnlyBody =>
      'The current app directory is not writable. Explorer opened the verified ZIP archive; please extract and overwrite the app folder manually.';

  @override
  String get updateIosSideloadHint =>
      'Unsigned iOS IPAs require sideloading with AltStore, Sideloadly, or TrollStore.';

  @override
  String get updateErrorNetwork =>
      'Unable to reach GitHub. Check your network connection and try again.';

  @override
  String get updateErrorRateLimited =>
      'GitHub API rate limit reached. Please try again later or open GitHub directly.';

  @override
  String get updateErrorChecksumMismatch =>
      'Security verification failed: SHA-256 checksum mismatch. The downloaded file was deleted.';

  @override
  String get updateErrorChecksumMissing =>
      'Release SHA-256 checksum is missing. Unverified installation was blocked.';

  @override
  String get updateErrorUntrustedHost =>
      'Blocked download from an untrusted host.';

  @override
  String updateErrorInstallFailed(String detail) {
    return 'Installation failed: $detail';
  }

  @override
  String get updateErrorGeneric =>
      'Update check failed. Please retry or view the release on GitHub.';

  @override
  String get authenticator => 'Authenticator';

  @override
  String get authenticatorSubtitle =>
      'Built-in two-factor verification codes encrypted in your vault';

  @override
  String get totpSectionTitle => 'Two-factor authentication (TOTP)';

  @override
  String get totpBadgeLabel => '2FA';

  @override
  String get totpCodeLabel => 'Verification code';

  @override
  String get totpCopied => 'Verification code copied';

  @override
  String totpNextCodeHint(String code) {
    return 'Next: $code';
  }

  @override
  String totpRemainingSeconds(int seconds) {
    return '${seconds}s';
  }

  @override
  String get totpSecretOrUriLabel => 'Secret key or otpauth:// link';

  @override
  String get totpSecretOrUriHint =>
      'Enter Base32 key or paste otpauth://totp/...';

  @override
  String get totpScanQr => 'Scan QR';

  @override
  String get totpPaste => 'Paste';

  @override
  String get totpPasteUriOrMigration => 'Paste link';

  @override
  String get totpAddManually => 'Add manually';

  @override
  String get totpAdvancedSettings => 'Advanced parameters';

  @override
  String get totpAlgorithmLabel => 'Algorithm';

  @override
  String get totpDigitsLabel => 'Digits';

  @override
  String totpDigitsOption(int digits) {
    return '$digits digits';
  }

  @override
  String get totpPeriodLabel => 'Period';

  @override
  String totpPeriodOption(int seconds) {
    return '${seconds}s';
  }

  @override
  String get totpLivePreview => 'Live preview';

  @override
  String get totpRemove => 'Remove 2FA';

  @override
  String get totpRemoveConfirmTitle => 'Remove two-factor authentication?';

  @override
  String get totpRemoveConfirmBody =>
      'Once removed and saved, this entry will no longer generate TOTP codes. Make sure 2FA is disabled or migrated on the website first to avoid locking yourself out.';

  @override
  String get totpShowQrExport => 'QR & Secret';

  @override
  String get totpExportTitle => 'Export 2FA configuration';

  @override
  String get totpExportWarning =>
      'Anyone who scans this QR code or copies this secret can generate your verification codes. Keep it private.';

  @override
  String get totpSecretKeyLabel => 'Base32 secret key';

  @override
  String get totpCopySecret => 'Copy secret';

  @override
  String get totpSecretCopied => 'Secret key copied';

  @override
  String get totpCopyOtpAuthUri => 'Copy otpauth:// link';

  @override
  String get totpUriCopied => 'otpauth:// link copied';

  @override
  String get totpSearchHint => 'Search sites, issuers, or usernames';

  @override
  String get totpEmptyTitle => 'No two-factor codes yet';

  @override
  String get totpEmptySubtitle =>
      'Scan a 2FA QR code, paste an otpauth:// link, or import from Google Authenticator.';

  @override
  String get totpNoMatching => 'No matching authenticator accounts';

  @override
  String get totpOpenEntryDetails => 'Open vault entry';

  @override
  String get totpScannerTitle => 'Scan 2FA QR Code';

  @override
  String get totpScannerHint =>
      'Align the 2FA or Google Authenticator migration QR code inside the frame';

  @override
  String get totpScannerPermissionDenied =>
      'Camera permission was denied. Enable camera access in system settings or paste the setup key manually.';

  @override
  String get totpScannerUnavailable =>
      'Camera scanner is unavailable on this device. Paste the setup key or otpauth:// link instead.';

  @override
  String get totpMigrationTitle => 'Import Google Authenticator codes';

  @override
  String get totpSingleImportTitle => 'Import 2FA account';

  @override
  String totpMigrationBatchLabel(int current, int total) {
    return 'Batch $current of $total';
  }

  @override
  String totpMigrationSkippedNotice(int hotp, int unsupported) {
    return 'Skipped $hotp HOTP and $unsupported unsupported accounts (only 6/8-digit TOTP with SHA-1/256/512 is supported).';
  }

  @override
  String totpMigrationSelectedCount(int count, int total) {
    return '$count of $total selected';
  }

  @override
  String get totpMigrationSelectAll => 'Select all';

  @override
  String get totpMigrationStatusNew => 'Create new entry';

  @override
  String totpMigrationStatusLink(String siteName) {
    return 'Link to $siteName';
  }

  @override
  String get totpMigrationStatusExists => 'Already configured';

  @override
  String totpImportAction(int count) {
    return 'Import ($count)';
  }

  @override
  String totpImportSuccess(int added, int updated) {
    return 'Imported $added new and updated $updated entries';
  }

  @override
  String get totpQuickAddDialogTitle => 'Paste 2FA link or migration code';

  @override
  String get totpQuickAddInputLabel =>
      'otpauth://, otpauth-migration://, or Base32 secret';

  @override
  String get totpParseAction => 'Parse';

  @override
  String get totpClipboardEmpty => 'Clipboard is empty';

  @override
  String get totpErrorInvalidSecret =>
      'Invalid Base32 secret key (only A-Z and 2-7 are allowed)';

  @override
  String get totpErrorInvalidUri => 'Invalid otpauth:// or migration link';

  @override
  String get totpErrorHotpUnsupported =>
      'Counter-based HOTP accounts are not supported yet; only time-based TOTP is supported';

  @override
  String get totpErrorAlgorithmUnsupported =>
      'Unsupported TOTP hash algorithm (use SHA-1, SHA-256, or SHA-512)';

  @override
  String get totpErrorDigitsInvalid =>
      'Only 6-digit or 8-digit verification codes are supported';

  @override
  String get totpErrorPeriodInvalid =>
      'Refresh period must be between 5 and 300 seconds';

  @override
  String get totpErrorMigrationInvalid =>
      'Could not decode Google Authenticator migration payload';

  @override
  String get totpErrorMigrationNoTotp =>
      'No supported TOTP accounts were found in this migration QR code';

  @override
  String get close => 'Close';

  @override
  String get clipboardAutoClear => 'Auto-clear clipboard';

  @override
  String get clipboardAutoClearSubtitle =>
      'Automatically clear clipboard after copying secrets';

  @override
  String get fifteenSec => '15 seconds';

  @override
  String get thirtySec => '30 seconds';

  @override
  String get twoMin => '2 minutes';

  @override
  String get clipboardSensitiveMarker => 'Mark clipboard as sensitive';

  @override
  String get clipboardSensitiveMarkerSubtitle =>
      'Prevent clipboard history, preview popups, and cross-device sync';

  @override
  String get clipboardClearOnLock => 'Clear clipboard on lock';

  @override
  String get clipboardClearOnLockSubtitle =>
      'Clear copied secrets immediately when vault locks';

  @override
  String clipboardCopiedWithAutoClear(String message, int seconds) {
    return '$message · clears in ${seconds}s';
  }
}
