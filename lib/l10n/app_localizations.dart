import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// Application title
  ///
  /// In en, this message translates to:
  /// **'NeoPass'**
  String get appTitle;

  /// Set master password screen title
  ///
  /// In en, this message translates to:
  /// **'Secure your vault'**
  String get secureYourVault;

  /// Set master password subtitle
  ///
  /// In en, this message translates to:
  /// **'Create a master password. It protects your encryption key.'**
  String get createMasterPasswordSubtitle;

  /// Master password field label
  ///
  /// In en, this message translates to:
  /// **'Master password'**
  String get masterPassword;

  /// Confirm password field label
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPassword;

  /// Validation error when passwords differ
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get passwordsDoNotMatch;

  /// Button to create vault
  ///
  /// In en, this message translates to:
  /// **'Create vault'**
  String get createVault;

  /// Unlock screen title
  ///
  /// In en, this message translates to:
  /// **'Unlock vault'**
  String get unlockVault;

  /// Unlock screen subtitle
  ///
  /// In en, this message translates to:
  /// **'Enter your master password or use biometrics if enabled.'**
  String get unlockVaultSubtitle;

  /// Unlock button label
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// Biometric unlock button label
  ///
  /// In en, this message translates to:
  /// **'Use biometric unlock'**
  String get useBiometricUnlock;

  /// System biometric prompt reason for unlocking the vault
  ///
  /// In en, this message translates to:
  /// **'Unlock NeoPass'**
  String get biometricUnlockReason;

  /// Forgot master password dialog title
  ///
  /// In en, this message translates to:
  /// **'Forgot master password?'**
  String get forgotMasterPassword;

  /// Forgot password explanation text
  ///
  /// In en, this message translates to:
  /// **'NeoPass cannot recover a forgotten master password. You can reset this local vault, but it permanently erases saved entries and now requires biometric verification.'**
  String get forgotPasswordBody;

  /// Cancel button label
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Reset vault button label
  ///
  /// In en, this message translates to:
  /// **'Reset vault'**
  String get resetVault;

  /// Forgot password link label
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// Password strength display
  ///
  /// In en, this message translates to:
  /// **'Strength: {label}'**
  String strengthLabel(String label);

  /// Weak password strength
  ///
  /// In en, this message translates to:
  /// **'Weak'**
  String get strengthWeak;

  /// Fair password strength
  ///
  /// In en, this message translates to:
  /// **'Fair'**
  String get strengthFair;

  /// Strong password strength
  ///
  /// In en, this message translates to:
  /// **'Strong'**
  String get strengthStrong;

  /// Excellent password strength
  ///
  /// In en, this message translates to:
  /// **'Excellent'**
  String get strengthExcellent;

  /// Vault screen title and nav label
  ///
  /// In en, this message translates to:
  /// **'Vault'**
  String get vault;

  /// Search field hint
  ///
  /// In en, this message translates to:
  /// **'Search by site name'**
  String get searchBySiteName;

  /// Empty vault message
  ///
  /// In en, this message translates to:
  /// **'No passwords saved yet.'**
  String get noPasswordsSaved;

  /// Password field label and fallback title
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// Username field label
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// Website field label
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get website;

  /// Placeholder when a field has no value
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get notSet;

  /// Notes field label
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notes;

  /// Password strength label in detail view
  ///
  /// In en, this message translates to:
  /// **'Strength'**
  String get strength;

  /// Delete entry button label
  ///
  /// In en, this message translates to:
  /// **'Delete entry'**
  String get deleteEntry;

  /// Delete password confirmation dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete password?'**
  String get deletePasswordTitle;

  /// Delete confirmation message
  ///
  /// In en, this message translates to:
  /// **'This entry will be removed from local storage.'**
  String get deleteEntryConfirm;

  /// Delete button label
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Add password screen title
  ///
  /// In en, this message translates to:
  /// **'Add password'**
  String get addPassword;

  /// Edit password screen title
  ///
  /// In en, this message translates to:
  /// **'Edit password'**
  String get editPassword;

  /// Site name field label
  ///
  /// In en, this message translates to:
  /// **'Site name'**
  String get siteName;

  /// Category field label
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// Favorite toggle label
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get favorite;

  /// Save button label in entry form
  ///
  /// In en, this message translates to:
  /// **'Save encrypted entry'**
  String get saveEncryptedEntry;

  /// Settings screen title and nav label
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Biometric unlock toggle label
  ///
  /// In en, this message translates to:
  /// **'Enable biometric unlock'**
  String get enableBiometricUnlock;

  /// System biometric prompt reason for enabling biometric unlock
  ///
  /// In en, this message translates to:
  /// **'Enable biometric unlock'**
  String get biometricEnableReason;

  /// Biometric unlock subtitle
  ///
  /// In en, this message translates to:
  /// **'Stores a device-protected wrapped vault key.'**
  String get biometricSubtitle;

  /// Auto-lock setting label
  ///
  /// In en, this message translates to:
  /// **'Auto-lock'**
  String get autoLock;

  /// Auto-lock subtitle
  ///
  /// In en, this message translates to:
  /// **'Require unlock after inactivity.'**
  String get autoLockSubtitle;

  /// 1 minute auto-lock option
  ///
  /// In en, this message translates to:
  /// **'1 min'**
  String get oneMin;

  /// 5 minute auto-lock option
  ///
  /// In en, this message translates to:
  /// **'5 min'**
  String get fiveMin;

  /// 15 minute auto-lock option
  ///
  /// In en, this message translates to:
  /// **'15 min'**
  String get fifteenMin;

  /// Never auto-lock option
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get never;

  /// Change master password setting label
  ///
  /// In en, this message translates to:
  /// **'Change master password'**
  String get changeMasterPassword;

  /// Export backup label
  ///
  /// In en, this message translates to:
  /// **'Export encrypted backup'**
  String get exportBackup;

  /// Import backup label
  ///
  /// In en, this message translates to:
  /// **'Import encrypted backup'**
  String get importBackup;

  /// Reset vault setting label
  ///
  /// In en, this message translates to:
  /// **'Reset local vault'**
  String get resetLocalVault;

  /// Reset vault subtitle
  ///
  /// In en, this message translates to:
  /// **'Erases local vault data after biometric verification. This is not recovery.'**
  String get resetLocalVaultSubtitle;

  /// Import backup text field hint
  ///
  /// In en, this message translates to:
  /// **'Paste the encrypted NeoPass backup JSON here.'**
  String get importBackupHint;

  /// Label for master password field in import dialog
  ///
  /// In en, this message translates to:
  /// **'Export master password'**
  String get importPasswordLabel;

  /// Hint for master password field in import dialog
  ///
  /// In en, this message translates to:
  /// **'Enter the master password used when exporting'**
  String get importPasswordHint;

  /// Paste button label
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// Import button label
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get import;

  /// Reset vault dialog title
  ///
  /// In en, this message translates to:
  /// **'Reset local vault?'**
  String get resetLocalVaultQuestion;

  /// System biometric prompt reason for resetting the vault
  ///
  /// In en, this message translates to:
  /// **'Confirm vault reset'**
  String get biometricResetReason;

  /// Reset vault confirmation message
  ///
  /// In en, this message translates to:
  /// **'All local vault data will be erased permanently after biometric verification.'**
  String get resetLocalVaultConfirm;

  /// Reset button label
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// Current password field label
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// New password field label
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// Change button label
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// Language setting label
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// Follow system language option
  ///
  /// In en, this message translates to:
  /// **'Follow System'**
  String get followSystem;

  /// English language option
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// Chinese language option
  ///
  /// In en, this message translates to:
  /// **'中文'**
  String get chinese;

  /// Generator screen title and nav label
  ///
  /// In en, this message translates to:
  /// **'Generator'**
  String get generator;

  /// Password length display in generator
  ///
  /// In en, this message translates to:
  /// **'Length: {length}'**
  String generatorLength(int length);

  /// Uppercase option label
  ///
  /// In en, this message translates to:
  /// **'Uppercase'**
  String get uppercase;

  /// Lowercase option label
  ///
  /// In en, this message translates to:
  /// **'Lowercase'**
  String get lowercase;

  /// Numbers option label
  ///
  /// In en, this message translates to:
  /// **'Numbers'**
  String get numbers;

  /// Symbols option label
  ///
  /// In en, this message translates to:
  /// **'Symbols'**
  String get symbols;

  /// Regenerate password button label
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get regenerate;

  /// Copy password button label
  ///
  /// In en, this message translates to:
  /// **'Copy password'**
  String get copyPassword;

  /// FAB add button label
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// Error when vault data is missing
  ///
  /// In en, this message translates to:
  /// **'Vault not found. Please create a new vault.'**
  String get errorVaultNotFound;

  /// Error when master password is wrong
  ///
  /// In en, this message translates to:
  /// **'Incorrect master password.'**
  String get errorIncorrectPassword;

  /// Generic biometric unavailable error
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is unavailable.'**
  String get errorBiometricUnavailable;

  /// Generic biometric canceled error
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication was cancelled.'**
  String get errorBiometricCanceled;

  /// Generic biometric failure error
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication failed.'**
  String get errorBiometricFailed;

  /// Error when biometric enrollment is incomplete
  ///
  /// In en, this message translates to:
  /// **'Biometric setup was not completed.'**
  String get errorBiometricSetupIncomplete;

  /// Error when biometric verification is required but not provided
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is required to complete this action.'**
  String get errorBiometricRequired;

  /// Error when device has no biometric hardware
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is not available on this device.'**
  String get errorBiometricNotAvailable;

  /// Error when trying to access locked vault
  ///
  /// In en, this message translates to:
  /// **'Vault is locked. Please unlock first.'**
  String get errorVaultLocked;

  /// Error when import data format is invalid
  ///
  /// In en, this message translates to:
  /// **'Unsupported vault backup format.'**
  String get errorUnsupportedBackupFormat;

  /// Error when password does not meet strength requirements
  ///
  /// In en, this message translates to:
  /// **'Password is too weak. Please choose a stronger password.'**
  String get errorPasswordTooWeak;

  /// Generic error for unexpected failures
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorUnexpected;

  /// Biometric unavailable during unlock
  ///
  /// In en, this message translates to:
  /// **'Biometric unlock is unavailable. Use your master password to continue.'**
  String get errorBiometricUnavailableUnlock;

  /// Biometric canceled during unlock
  ///
  /// In en, this message translates to:
  /// **'Biometric unlock was cancelled. Use your master password or try again.'**
  String get errorBiometricCanceledUnlock;

  /// Biometric failed during unlock
  ///
  /// In en, this message translates to:
  /// **'Biometric unlock could not be completed. Use your master password or try again.'**
  String get errorBiometricFailedUnlock;

  /// Biometric unavailable during vault reset
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication is unavailable. Reset the vault on a device with enrolled biometrics.'**
  String get errorBiometricUnavailableReset;

  /// Biometric canceled during vault reset
  ///
  /// In en, this message translates to:
  /// **'Vault reset was cancelled because biometric verification did not complete.'**
  String get errorBiometricCanceledReset;

  /// Biometric failed during vault reset
  ///
  /// In en, this message translates to:
  /// **'Biometric verification could not be completed. Try again to reset the vault.'**
  String get errorBiometricFailedReset;

  /// Password strength hint for minimum length
  ///
  /// In en, this message translates to:
  /// **'Use at least 12 characters.'**
  String get hintMinLength;

  /// Password strength hint for character variety
  ///
  /// In en, this message translates to:
  /// **'Use uppercase, lowercase, numbers, and symbols.'**
  String get hintCharacterVariety;

  /// Share text for vault backup export
  ///
  /// In en, this message translates to:
  /// **'Secure Vault encrypted backup'**
  String get exportShareText;

  /// WebDAV configuration menu label
  ///
  /// In en, this message translates to:
  /// **'WebDAV settings'**
  String get webdavSettings;

  /// WebDAV server URL field label
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get webdavServerUrl;

  /// WebDAV server URL hint
  ///
  /// In en, this message translates to:
  /// **'https://dav.example.com/dav/'**
  String get webdavServerUrlHint;

  /// WebDAV username field label
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get webdavUsername;

  /// WebDAV password field label
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get webdavPassword;

  /// WebDAV remote backup path field label
  ///
  /// In en, this message translates to:
  /// **'Remote path'**
  String get webdavRemotePath;

  /// WebDAV test connection button
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get webdavTestConnection;

  /// WebDAV connection test success message
  ///
  /// In en, this message translates to:
  /// **'Connection successful'**
  String get webdavConnectionSuccess;

  /// WebDAV connection test failure message
  ///
  /// In en, this message translates to:
  /// **'Connection failed: {error}'**
  String webdavConnectionFailed(String error);

  /// Error when WebDAV is not configured
  ///
  /// In en, this message translates to:
  /// **'Please configure WebDAV settings first'**
  String get webdavNotConfigured;

  /// WebDAV export backup label
  ///
  /// In en, this message translates to:
  /// **'Export to WebDAV'**
  String get webdavExportBackup;

  /// WebDAV import backup label
  ///
  /// In en, this message translates to:
  /// **'Import from WebDAV'**
  String get webdavImportBackup;

  /// WebDAV export success message
  ///
  /// In en, this message translates to:
  /// **'Backup uploaded: {fileName}'**
  String webdavExportSuccess(String fileName);

  /// WebDAV export failure message
  ///
  /// In en, this message translates to:
  /// **'Upload failed: {error}'**
  String webdavExportFailed(String error);

  /// WebDAV backup file picker title
  ///
  /// In en, this message translates to:
  /// **'Select backup file'**
  String get webdavSelectBackup;

  /// WebDAV empty backup list message
  ///
  /// In en, this message translates to:
  /// **'No backup files found'**
  String get webdavNoBackups;

  /// WebDAV loading backup list message
  ///
  /// In en, this message translates to:
  /// **'Loading backup files...'**
  String get webdavLoadingBackups;

  /// WebDAV import failure message
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String webdavImportFailed(String error);

  /// Save button label
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// WebDAV clear config button label
  ///
  /// In en, this message translates to:
  /// **'Clear configuration'**
  String get webdavClearConfig;

  /// WebDAV config cleared confirmation
  ///
  /// In en, this message translates to:
  /// **'WebDAV configuration cleared'**
  String get webdavConfigCleared;

  /// Toast shown after password is copied to clipboard
  ///
  /// In en, this message translates to:
  /// **'Password copied'**
  String get passwordCopied;

  /// Import mode selection dialog title
  ///
  /// In en, this message translates to:
  /// **'Import Mode'**
  String get importModeTitle;

  /// Overwrite import mode option
  ///
  /// In en, this message translates to:
  /// **'Overwrite'**
  String get importModeOverwrite;

  /// Overwrite import mode description
  ///
  /// In en, this message translates to:
  /// **'Replace all current data with backup data. Existing entries will be deleted.'**
  String get importModeOverwriteDesc;

  /// Merge import mode option
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get importModeMerge;

  /// Merge import mode description
  ///
  /// In en, this message translates to:
  /// **'Keep existing entries and add new ones from backup. Duplicate entries (same site + username) will be skipped.'**
  String get importModeMergeDesc;

  /// Merge import result message
  ///
  /// In en, this message translates to:
  /// **'Merged: {added} added, {skipped} skipped (duplicates)'**
  String importMergeResult(int added, int skipped);

  /// LAN sync settings entry label
  ///
  /// In en, this message translates to:
  /// **'LAN sync'**
  String get lanSync;

  /// LAN sync settings entry subtitle
  ///
  /// In en, this message translates to:
  /// **'Sync passwords directly with devices on the same Wi-Fi'**
  String get lanSyncSubtitle;

  /// Local device status card header
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get lanSyncDeviceCardTitle;

  /// Device name field label
  ///
  /// In en, this message translates to:
  /// **'Device name'**
  String get lanSyncDeviceName;

  /// Rename local device dialog title
  ///
  /// In en, this message translates to:
  /// **'Rename device'**
  String get lanSyncRenameDevice;

  /// Toggle label for LAN discovery and listener
  ///
  /// In en, this message translates to:
  /// **'Discoverable on LAN'**
  String get lanSyncListening;

  /// Local LAN IP and port label
  ///
  /// In en, this message translates to:
  /// **'LAN address'**
  String get lanSyncAddressLabel;

  /// Toast when LAN address is copied
  ///
  /// In en, this message translates to:
  /// **'Address copied'**
  String get lanSyncAddressCopied;

  /// Subtitle when LAN sync listener is turned off
  ///
  /// In en, this message translates to:
  /// **'Discovery and listener paused'**
  String get lanSyncNotListening;

  /// Section header for discovered LAN devices
  ///
  /// In en, this message translates to:
  /// **'Nearby devices'**
  String get lanSyncNearbyDevices;

  /// Status text while scanning LAN
  ///
  /// In en, this message translates to:
  /// **'Scanning local network...'**
  String get lanSyncScanning;

  /// Empty state when no LAN peers discovered
  ///
  /// In en, this message translates to:
  /// **'No nearby NeoPass devices found. Open LAN Sync on another device on the same network.'**
  String get lanSyncNoDevices;

  /// Manual IP connection button label
  ///
  /// In en, this message translates to:
  /// **'Connect by IP'**
  String get lanSyncConnectByIp;

  /// Manual IP input label
  ///
  /// In en, this message translates to:
  /// **'IP address or host'**
  String get lanSyncHostLabel;

  /// Manual IP input hint
  ///
  /// In en, this message translates to:
  /// **'192.168.1.100'**
  String get lanSyncHostHint;

  /// Manual port input label
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get lanSyncPortLabel;

  /// Connect button label
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get lanSyncConnect;

  /// Badge shown for trusted peer
  ///
  /// In en, this message translates to:
  /// **'Trusted'**
  String get lanSyncTrustedBadge;

  /// Trusted devices section header
  ///
  /// In en, this message translates to:
  /// **'Trusted devices'**
  String get lanSyncTrustedDevices;

  /// Empty state for trusted devices list
  ///
  /// In en, this message translates to:
  /// **'No trusted devices yet'**
  String get lanSyncNoTrustedDevices;

  /// Last sync timestamp label
  ///
  /// In en, this message translates to:
  /// **'Last synced: {time}'**
  String lanSyncLastSynced(String time);

  /// Label when peer has not completed a sync yet
  ///
  /// In en, this message translates to:
  /// **'Never synced'**
  String get lanSyncNeverSynced;

  /// Dialog title for removing a trusted peer
  ///
  /// In en, this message translates to:
  /// **'Remove trust'**
  String get lanSyncRevokeTrust;

  /// Confirmation message for revoking peer trust
  ///
  /// In en, this message translates to:
  /// **'Remove {deviceName} from trusted devices? Next sync will require verifying the 6-digit code again.'**
  String lanSyncRevokeTrustConfirm(String deviceName);

  /// Approval dialog title on receiving device
  ///
  /// In en, this message translates to:
  /// **'Incoming sync request'**
  String get lanSyncIncomingTitle;

  /// Approval dialog body for previously trusted peer
  ///
  /// In en, this message translates to:
  /// **'{deviceName} ({host}) wants to sync passwords with this device.'**
  String lanSyncIncomingTrustedBody(String deviceName, String host);

  /// Approval dialog body for new peer pairing
  ///
  /// In en, this message translates to:
  /// **'{deviceName} ({host}) wants to pair and sync passwords. Verify that both devices show the exact same code:'**
  String lanSyncIncomingUntrustedBody(String deviceName, String host);

  /// Security warning when peer public key changed
  ///
  /// In en, this message translates to:
  /// **'Warning: This device\'s identity key has changed since the last sync! Only allow if you reinstalled or reset the app on that device.'**
  String get lanSyncKeyChangedWarning;

  /// Label above 6-digit SAS code
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get lanSyncVerifyCodeLabel;

  /// Allow button for trusted incoming sync
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get lanSyncAllow;

  /// Verify and allow button for new peer
  ///
  /// In en, this message translates to:
  /// **'Codes match, allow'**
  String get lanSyncVerifyAndAllow;

  /// Client pairing verification dialog title
  ///
  /// In en, this message translates to:
  /// **'Verify device'**
  String get lanSyncOutgoingVerifyTitle;

  /// Client pairing verification dialog body
  ///
  /// In en, this message translates to:
  /// **'Confirm that {deviceName} displays the same 6-digit verification code:'**
  String lanSyncOutgoingVerifyBody(String deviceName);

  /// Client confirm SAS match button
  ///
  /// In en, this message translates to:
  /// **'Codes match'**
  String get lanSyncCodesMatch;

  /// Sync preview dialog title
  ///
  /// In en, this message translates to:
  /// **'Sync preview'**
  String get lanSyncPreviewTitle;

  /// Warning when device clocks differ significantly
  ///
  /// In en, this message translates to:
  /// **'Large clock difference detected between devices ({minutes} min). Check conflict choices carefully.'**
  String lanSyncClockSkewWarning(int minutes);

  /// Summary of changes to apply locally
  ///
  /// In en, this message translates to:
  /// **'This device: +{added} added, ~{updated} updated, -{deleted} deleted'**
  String lanSyncThisDeviceChanges(int added, int updated, int deleted);

  /// Summary of changes to apply on peer
  ///
  /// In en, this message translates to:
  /// **'Peer device: +{added} added, ~{updated} updated, -{deleted} deleted'**
  String lanSyncPeerDeviceChanges(int added, int updated, int deleted);

  /// Preview message when zero changes exist
  ///
  /// In en, this message translates to:
  /// **'Both devices are already up to date.'**
  String get lanSyncAlreadyUpToDate;

  /// Header for conflict resolution list
  ///
  /// In en, this message translates to:
  /// **'Conflicts ({count})'**
  String lanSyncConflictsHeader(int count);

  /// Conflict reason label for concurrent edits
  ///
  /// In en, this message translates to:
  /// **'Modified on both devices'**
  String get lanSyncConflictConcurrent;

  /// Conflict reason label for duplicate accounts
  ///
  /// In en, this message translates to:
  /// **'Same site & username with different content'**
  String get lanSyncConflictDuplicate;

  /// Local entry update timestamp
  ///
  /// In en, this message translates to:
  /// **'Local: {time}'**
  String lanSyncConflictLocalUpdated(String time);

  /// Remote entry update timestamp
  ///
  /// In en, this message translates to:
  /// **'Peer: {time}'**
  String lanSyncConflictRemoteUpdated(String time);

  /// Conflict choice to keep local version
  ///
  /// In en, this message translates to:
  /// **'Keep local'**
  String get lanSyncKeepLocal;

  /// Conflict choice to adopt peer version
  ///
  /// In en, this message translates to:
  /// **'Use peer'**
  String get lanSyncKeepRemote;

  /// Conflict choice to keep both versions
  ///
  /// In en, this message translates to:
  /// **'Keep both'**
  String get lanSyncKeepBoth;

  /// Confirm and apply sync button
  ///
  /// In en, this message translates to:
  /// **'Apply sync'**
  String get lanSyncApplySync;

  /// Confirm button when already up to date
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get lanSyncDone;

  /// Completion banner / snackbar summary
  ///
  /// In en, this message translates to:
  /// **'Synced with {deviceName}: +{added} added, ~{updated} updated, -{deleted} deleted, {pushed} sent'**
  String lanSyncResultSummary(
    String deviceName,
    int added,
    int updated,
    int deleted,
    int pushed,
  );

  /// Sync stage label
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get lanSyncStageConnecting;

  /// Sync stage label
  ///
  /// In en, this message translates to:
  /// **'Waiting for verification...'**
  String get lanSyncStageVerifying;

  /// Sync stage label
  ///
  /// In en, this message translates to:
  /// **'Waiting for peer approval...'**
  String get lanSyncStageWaitingApproval;

  /// Sync stage label
  ///
  /// In en, this message translates to:
  /// **'Comparing encrypted vault...'**
  String get lanSyncStageExchanging;

  /// Sync stage label
  ///
  /// In en, this message translates to:
  /// **'Reviewing changes...'**
  String get lanSyncStagePreviewing;

  /// Sync stage label
  ///
  /// In en, this message translates to:
  /// **'Applying changes...'**
  String get lanSyncStageApplying;

  /// LAN sync connection error
  ///
  /// In en, this message translates to:
  /// **'Could not connect to device. Check IP, port, and Wi-Fi network.'**
  String get lanSyncErrConnection;

  /// LAN sync busy error
  ///
  /// In en, this message translates to:
  /// **'Peer or local device is busy with another sync.'**
  String get lanSyncErrBusy;

  /// LAN sync auth error
  ///
  /// In en, this message translates to:
  /// **'Device authentication failed.'**
  String get lanSyncErrAuth;

  /// LAN sync rejected error
  ///
  /// In en, this message translates to:
  /// **'The other device declined the sync request.'**
  String get lanSyncErrRejected;

  /// LAN sync cancelled notice
  ///
  /// In en, this message translates to:
  /// **'Sync cancelled.'**
  String get lanSyncErrCancelled;

  /// LAN sync timeout error
  ///
  /// In en, this message translates to:
  /// **'Sync timed out.'**
  String get lanSyncErrTimeout;

  /// LAN sync protocol error
  ///
  /// In en, this message translates to:
  /// **'Sync protocol error.'**
  String get lanSyncErrProtocol;

  /// LAN sync vault locked error
  ///
  /// In en, this message translates to:
  /// **'Vault is locked.'**
  String get lanSyncErrLocked;

  /// Sidebar filter for all passwords
  ///
  /// In en, this message translates to:
  /// **'All passwords'**
  String get allPasswords;

  /// Sidebar filter for favorite entries
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favorites;

  /// Sidebar filter for weak passwords
  ///
  /// In en, this message translates to:
  /// **'Weak passwords'**
  String get weakPasswords;

  /// Sidebar section label for categories
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categories;

  /// Sidebar section label for vault filters
  ///
  /// In en, this message translates to:
  /// **'Vault views'**
  String get vaultViews;

  /// Sidebar section label for tools and settings
  ///
  /// In en, this message translates to:
  /// **'Tools & settings'**
  String get toolsAndSettings;

  /// Desktop primary button to create a password entry
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newEntry;

  /// Desktop sidebar lock button
  ///
  /// In en, this message translates to:
  /// **'Lock now'**
  String get lockNow;

  /// Desktop sidebar local encryption status
  ///
  /// In en, this message translates to:
  /// **'SQLCipher local encryption'**
  String get localEncryptedVault;

  /// Count of displayed entries in list header
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String totalEntriesCount(int count);

  /// Empty state when filter or search has no matches
  ///
  /// In en, this message translates to:
  /// **'No matching password entries.'**
  String get noMatchingEntries;

  /// Button to reset filters and view all entries
  ///
  /// In en, this message translates to:
  /// **'View all passwords'**
  String get viewAllPasswords;

  /// Desktop detail pane empty state title
  ///
  /// In en, this message translates to:
  /// **'Select an entry to view details'**
  String get selectEntryHint;

  /// Desktop detail pane empty state subtitle
  ///
  /// In en, this message translates to:
  /// **'Or click New Password to add an encrypted credential.'**
  String get selectEntrySubhint;

  /// Badge warning for weak password entries
  ///
  /// In en, this message translates to:
  /// **'Weak password · Consider updating'**
  String get weakPasswordHint;

  /// Copy button label
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// Toast shown when username is copied
  ///
  /// In en, this message translates to:
  /// **'Username copied'**
  String get usernameCopied;

  /// Toast shown when website URL is copied
  ///
  /// In en, this message translates to:
  /// **'Website copied'**
  String get websiteCopied;

  /// Edit button label
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// Creation timestamp footer label
  ///
  /// In en, this message translates to:
  /// **'Created: {time}'**
  String createdAtLabel(String time);

  /// Update timestamp footer label
  ///
  /// In en, this message translates to:
  /// **'Updated: {time}'**
  String updatedAtLabel(String time);

  /// Quick password generation button in inline editor
  ///
  /// In en, this message translates to:
  /// **'Generate'**
  String get quickGenerate;

  /// Header for password generator length preset buttons
  ///
  /// In en, this message translates to:
  /// **'Quick presets'**
  String get lengthPresets;

  /// Header for password generator character set toggles
  ///
  /// In en, this message translates to:
  /// **'Character options'**
  String get characterOptions;

  /// Desktop settings group title for security
  ///
  /// In en, this message translates to:
  /// **'Security & unlock'**
  String get securityAndUnlock;

  /// Desktop settings group title for backup and sync
  ///
  /// In en, this message translates to:
  /// **'Backup & sync'**
  String get backupAndSync;

  /// Desktop settings group title for language and shortcuts
  ///
  /// In en, this message translates to:
  /// **'General & shortcuts'**
  String get generalAndShortcuts;

  /// Desktop settings group title for destructive actions
  ///
  /// In en, this message translates to:
  /// **'Danger zone'**
  String get dangerZone;

  /// Keyboard shortcut description for search
  ///
  /// In en, this message translates to:
  /// **'Focus search'**
  String get shortcutSearch;

  /// Keyboard shortcut description for new entry
  ///
  /// In en, this message translates to:
  /// **'New entry'**
  String get shortcutNewEntry;

  /// Keyboard shortcut description for locking vault
  ///
  /// In en, this message translates to:
  /// **'Lock vault'**
  String get shortcutLock;

  /// Keyboard shortcut description for canceling edit
  ///
  /// In en, this message translates to:
  /// **'Cancel edit'**
  String get shortcutCancelEdit;

  /// Brand subtitle on desktop split auth screen
  ///
  /// In en, this message translates to:
  /// **'Local encrypted password vault'**
  String get desktopBrandTagline;

  /// Brand description on desktop split auth screen
  ///
  /// In en, this message translates to:
  /// **'All passwords and settings stay in a local encrypted database, with direct LAN sync and WebDAV backup—zero cloud lock-in.'**
  String get desktopBrandDesc;

  /// Security highlight on desktop split auth screen
  ///
  /// In en, this message translates to:
  /// **'SQLCipher full-database encryption'**
  String get desktopFeatureSqlcipher;

  /// Biometric highlight on desktop split auth screen
  ///
  /// In en, this message translates to:
  /// **'Touch ID / Windows Hello hardware protection'**
  String get desktopFeatureBiometrics;

  /// Sync highlight on desktop split auth screen
  ///
  /// In en, this message translates to:
  /// **'End-to-end LAN sync & WebDAV backup'**
  String get desktopFeatureSync;

  /// Notice when user tries disabling all generator character classes
  ///
  /// In en, this message translates to:
  /// **'At least one character type must remain enabled.'**
  String get atLeastOneCharClass;

  /// Subtitle shown in desktop inline entry editor
  ///
  /// In en, this message translates to:
  /// **'Edit and encrypt directly in the workspace without switching screens.'**
  String get desktopInlineEditHint;

  /// Tooltip for opening entry website
  ///
  /// In en, this message translates to:
  /// **'Open in browser'**
  String get openInBrowser;

  /// Tooltip for hover quick copy password button
  ///
  /// In en, this message translates to:
  /// **'Copy password'**
  String get quickCopyPassword;

  /// Theme mode setting label
  ///
  /// In en, this message translates to:
  /// **'Theme mode'**
  String get themeMode;

  /// Light color mode option
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// Dark color mode option
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// Settings section title for app version and updates
  ///
  /// In en, this message translates to:
  /// **'About & updates'**
  String get aboutAndUpdates;

  /// Label showing installed app version
  ///
  /// In en, this message translates to:
  /// **'Current version'**
  String get currentVersionLabel;

  /// Toggle for automatic update checks
  ///
  /// In en, this message translates to:
  /// **'Auto-check updates'**
  String get autoCheckUpdates;

  /// Subtitle for automatic update check toggle
  ///
  /// In en, this message translates to:
  /// **'Check GitHub Releases automatically after unlocking'**
  String get autoCheckUpdatesSubtitle;

  /// Toggle for beta/RC pre-release updates
  ///
  /// In en, this message translates to:
  /// **'Include pre-releases'**
  String get includePrereleases;

  /// Subtitle for pre-release toggle
  ///
  /// In en, this message translates to:
  /// **'Receive beta and release candidate versions'**
  String get includePrereleasesSubtitle;

  /// Action button to check for new versions
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// Status shown while querying GitHub Releases
  ///
  /// In en, this message translates to:
  /// **'Checking for updates...'**
  String get checkingForUpdates;

  /// Status shown when running the latest version
  ///
  /// In en, this message translates to:
  /// **'You\'re up to date'**
  String get upToDateStatus;

  /// Badge showing an available update version
  ///
  /// In en, this message translates to:
  /// **'New: {version}'**
  String updateAvailableBadge(String version);

  /// Title of the update dialog
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateDialogTitle;

  /// Badge indicating a pre-release build
  ///
  /// In en, this message translates to:
  /// **'Pre-release'**
  String get updatePrereleaseBadge;

  /// Version transition indicator
  ///
  /// In en, this message translates to:
  /// **'{current} -> {latest}'**
  String updateVersionTransition(String current, String latest);

  /// Release publication date label
  ///
  /// In en, this message translates to:
  /// **'Released {date}'**
  String updatePublishedAt(String date);

  /// Package size label
  ///
  /// In en, this message translates to:
  /// **'Size: {size}'**
  String updatePackageSize(String size);

  /// Section header for release notes
  ///
  /// In en, this message translates to:
  /// **'Release notes'**
  String get updateReleaseNotes;

  /// Fallback when release body is empty
  ///
  /// In en, this message translates to:
  /// **'No release notes provided.'**
  String get updateNoReleaseNotes;

  /// Progress text while downloading update package
  ///
  /// In en, this message translates to:
  /// **'Downloading update...'**
  String get updateDownloading;

  /// Progress text while verifying SHA-256 digest
  ///
  /// In en, this message translates to:
  /// **'Verifying SHA-256 checksum...'**
  String get updateVerifyingChecksum;

  /// Progress text while launching platform installer
  ///
  /// In en, this message translates to:
  /// **'Preparing installer...'**
  String get updateInstalling;

  /// Button to ignore the currently offered update version
  ///
  /// In en, this message translates to:
  /// **'Skip this version'**
  String get updateSkipVersion;

  /// Button to dismiss the update dialog for now
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateLater;

  /// Primary CTA button to download and install update
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// Primary CTA button when verified package is cached and ready to install
  ///
  /// In en, this message translates to:
  /// **'Install now'**
  String get updateInstallNow;

  /// Retry button on update error
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get updateRetry;

  /// Button to open the GitHub Release page
  ///
  /// In en, this message translates to:
  /// **'View on GitHub'**
  String get updateViewOnGitHub;

  /// Primary CTA on iOS to open IPA download URL
  ///
  /// In en, this message translates to:
  /// **'Download IPA'**
  String get updateDownloadIpa;

  /// macOS button to reveal downloaded DMG in Finder
  ///
  /// In en, this message translates to:
  /// **'Show in Finder'**
  String get updateShowInFinder;

  /// Button to copy terminal xattr command
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get updateCopyCommand;

  /// Toast shown after copying terminal command
  ///
  /// In en, this message translates to:
  /// **'Command copied to clipboard'**
  String get updateCommandCopied;

  /// Title shown after macOS DMG opens
  ///
  /// In en, this message translates to:
  /// **'DMG verified and opened'**
  String get updateMacosGuidanceTitle;

  /// macOS DMG installation and quarantine removal guide
  ///
  /// In en, this message translates to:
  /// **'Drag password_manager.app into Applications. If macOS reports it is damaged or unverified, run this command in Terminal:'**
  String get updateMacosGuidanceBody;

  /// Title when Android needs unknown sources permission
  ///
  /// In en, this message translates to:
  /// **'Install permission required'**
  String get updateAndroidPermissionTitle;

  /// Android permission guidance
  ///
  /// In en, this message translates to:
  /// **'Allow NeoPass to install unknown apps in system settings, then return and tap Install now.'**
  String get updateAndroidPermissionBody;

  /// Confirmation after launching Android APK installer
  ///
  /// In en, this message translates to:
  /// **'System installer opened. Follow the prompts to finish updating.'**
  String get updateAndroidLaunched;

  /// Windows read-only install directory guidance
  ///
  /// In en, this message translates to:
  /// **'The current app directory is not writable. Explorer opened the verified ZIP archive; please extract and overwrite the app folder manually.'**
  String get updateWindowsReadOnlyBody;

  /// iOS sideload notice in update dialog
  ///
  /// In en, this message translates to:
  /// **'Unsigned iOS IPAs require sideloading with AltStore, Sideloadly, or TrollStore.'**
  String get updateIosSideloadHint;

  /// Network error during update
  ///
  /// In en, this message translates to:
  /// **'Unable to reach GitHub. Check your network connection and try again.'**
  String get updateErrorNetwork;

  /// GitHub API rate limit error
  ///
  /// In en, this message translates to:
  /// **'GitHub API rate limit reached. Please try again later or open GitHub directly.'**
  String get updateErrorRateLimited;

  /// SHA-256 verification failure message
  ///
  /// In en, this message translates to:
  /// **'Security verification failed: SHA-256 checksum mismatch. The downloaded file was deleted.'**
  String get updateErrorChecksumMismatch;

  /// Missing SHA-256 checksum error
  ///
  /// In en, this message translates to:
  /// **'Release SHA-256 checksum is missing. Unverified installation was blocked.'**
  String get updateErrorChecksumMissing;

  /// Untrusted URL host error
  ///
  /// In en, this message translates to:
  /// **'Blocked download from an untrusted host.'**
  String get updateErrorUntrustedHost;

  /// Generic installation error
  ///
  /// In en, this message translates to:
  /// **'Installation failed: {detail}'**
  String updateErrorInstallFailed(String detail);

  /// Fallback update error message
  ///
  /// In en, this message translates to:
  /// **'Update check failed. Please retry or view the release on GitHub.'**
  String get updateErrorGeneric;

  /// Navigation label and title for TOTP authenticator view
  ///
  /// In en, this message translates to:
  /// **'Authenticator'**
  String get authenticator;

  /// Subtitle on desktop authenticator header
  ///
  /// In en, this message translates to:
  /// **'Built-in two-factor verification codes encrypted in your vault'**
  String get authenticatorSubtitle;

  /// Section title for TOTP configuration in entry form
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication (TOTP)'**
  String get totpSectionTitle;

  /// Compact badge shown on entries with TOTP configured
  ///
  /// In en, this message translates to:
  /// **'2FA'**
  String get totpBadgeLabel;

  /// Label above live TOTP code in entry details
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get totpCodeLabel;

  /// Toast shown when TOTP code is copied
  ///
  /// In en, this message translates to:
  /// **'Verification code copied'**
  String get totpCopied;

  /// Hint showing upcoming TOTP code when current code is about to expire
  ///
  /// In en, this message translates to:
  /// **'Next: {code}'**
  String totpNextCodeHint(String code);

  /// Remaining seconds label on TOTP countdown
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String totpRemainingSeconds(int seconds);

  /// Input label for Base32 secret or otpauth URI
  ///
  /// In en, this message translates to:
  /// **'Secret key or otpauth:// link'**
  String get totpSecretOrUriLabel;

  /// Input hint for Base32 secret or otpauth URI
  ///
  /// In en, this message translates to:
  /// **'Enter Base32 key or paste otpauth://totp/...'**
  String get totpSecretOrUriHint;

  /// Button to open QR code camera scanner
  ///
  /// In en, this message translates to:
  /// **'Scan QR'**
  String get totpScanQr;

  /// Button to paste TOTP secret or URI from clipboard
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get totpPaste;

  /// Button to paste otpauth or migration URI
  ///
  /// In en, this message translates to:
  /// **'Paste link'**
  String get totpPasteUriOrMigration;

  /// Button to add a new TOTP account manually
  ///
  /// In en, this message translates to:
  /// **'Add manually'**
  String get totpAddManually;

  /// Expandable section for TOTP algorithm, digits, and period
  ///
  /// In en, this message translates to:
  /// **'Advanced parameters'**
  String get totpAdvancedSettings;

  /// TOTP HMAC algorithm selector label
  ///
  /// In en, this message translates to:
  /// **'Algorithm'**
  String get totpAlgorithmLabel;

  /// TOTP code length selector label
  ///
  /// In en, this message translates to:
  /// **'Digits'**
  String get totpDigitsLabel;

  /// Digit count option label
  ///
  /// In en, this message translates to:
  /// **'{digits} digits'**
  String totpDigitsOption(int digits);

  /// TOTP time step selector label
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get totpPeriodLabel;

  /// Period option label in seconds
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String totpPeriodOption(int seconds);

  /// Live preview label in TOTP form section
  ///
  /// In en, this message translates to:
  /// **'Live preview'**
  String get totpLivePreview;

  /// Button to remove TOTP from an entry
  ///
  /// In en, this message translates to:
  /// **'Remove 2FA'**
  String get totpRemove;

  /// Confirmation dialog title before clearing TOTP
  ///
  /// In en, this message translates to:
  /// **'Remove two-factor authentication?'**
  String get totpRemoveConfirmTitle;

  /// Warning shown before removing saved TOTP configuration
  ///
  /// In en, this message translates to:
  /// **'Once removed and saved, this entry will no longer generate TOTP codes. Make sure 2FA is disabled or migrated on the website first to avoid locking yourself out.'**
  String get totpRemoveConfirmBody;

  /// Action to view TOTP secret and export QR code
  ///
  /// In en, this message translates to:
  /// **'QR & Secret'**
  String get totpShowQrExport;

  /// Title of QR export dialog
  ///
  /// In en, this message translates to:
  /// **'Export 2FA configuration'**
  String get totpExportTitle;

  /// Security warning inside TOTP export dialog
  ///
  /// In en, this message translates to:
  /// **'Anyone who scans this QR code or copies this secret can generate your verification codes. Keep it private.'**
  String get totpExportWarning;

  /// Label for Base32 secret inside export dialog
  ///
  /// In en, this message translates to:
  /// **'Base32 secret key'**
  String get totpSecretKeyLabel;

  /// Button to copy raw Base32 secret
  ///
  /// In en, this message translates to:
  /// **'Copy secret'**
  String get totpCopySecret;

  /// Toast shown after copying TOTP secret
  ///
  /// In en, this message translates to:
  /// **'Secret key copied'**
  String get totpSecretCopied;

  /// Button to copy otpauth URI
  ///
  /// In en, this message translates to:
  /// **'Copy otpauth:// link'**
  String get totpCopyOtpAuthUri;

  /// Toast shown after copying otpauth URI
  ///
  /// In en, this message translates to:
  /// **'otpauth:// link copied'**
  String get totpUriCopied;

  /// Search input placeholder on authenticator screen
  ///
  /// In en, this message translates to:
  /// **'Search sites, issuers, or usernames'**
  String get totpSearchHint;

  /// Empty state title on authenticator screen
  ///
  /// In en, this message translates to:
  /// **'No two-factor codes yet'**
  String get totpEmptyTitle;

  /// Empty state description on authenticator screen
  ///
  /// In en, this message translates to:
  /// **'Scan a 2FA QR code, paste an otpauth:// link, or import from Google Authenticator.'**
  String get totpEmptySubtitle;

  /// Empty search result text on authenticator screen
  ///
  /// In en, this message translates to:
  /// **'No matching authenticator accounts'**
  String get totpNoMatching;

  /// Action to open the linked vault entry
  ///
  /// In en, this message translates to:
  /// **'Open vault entry'**
  String get totpOpenEntryDetails;

  /// Title on QR scanner screen
  ///
  /// In en, this message translates to:
  /// **'Scan 2FA QR Code'**
  String get totpScannerTitle;

  /// Instruction overlay on QR scanner screen
  ///
  /// In en, this message translates to:
  /// **'Align the 2FA or Google Authenticator migration QR code inside the frame'**
  String get totpScannerHint;

  /// Error message when camera permission is denied
  ///
  /// In en, this message translates to:
  /// **'Camera permission was denied. Enable camera access in system settings or paste the setup key manually.'**
  String get totpScannerPermissionDenied;

  /// Fallback message when camera is unavailable
  ///
  /// In en, this message translates to:
  /// **'Camera scanner is unavailable on this device. Paste the setup key or otpauth:// link instead.'**
  String get totpScannerUnavailable;

  /// Dialog title for Google Authenticator migration import
  ///
  /// In en, this message translates to:
  /// **'Import Google Authenticator codes'**
  String get totpMigrationTitle;

  /// Dialog title when importing a single otpauth account
  ///
  /// In en, this message translates to:
  /// **'Import 2FA account'**
  String get totpSingleImportTitle;

  /// Batch progress pill for Google Authenticator migration QR codes
  ///
  /// In en, this message translates to:
  /// **'Batch {current} of {total}'**
  String totpMigrationBatchLabel(int current, int total);

  /// Notice when some accounts in migration QR were skipped
  ///
  /// In en, this message translates to:
  /// **'Skipped {hotp} HOTP and {unsupported} unsupported accounts (only 6/8-digit TOTP with SHA-1/256/512 is supported).'**
  String totpMigrationSkippedNotice(int hotp, int unsupported);

  /// Count of selected accounts to import
  ///
  /// In en, this message translates to:
  /// **'{count} of {total} selected'**
  String totpMigrationSelectedCount(int count, int total);

  /// Toggle all items in migration import dialog
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get totpMigrationSelectAll;

  /// Badge when migration item creates a new entry
  ///
  /// In en, this message translates to:
  /// **'Create new entry'**
  String get totpMigrationStatusNew;

  /// Badge when migration item attaches to an existing matching entry
  ///
  /// In en, this message translates to:
  /// **'Link to {siteName}'**
  String totpMigrationStatusLink(String siteName);

  /// Badge when matching secret already exists in vault
  ///
  /// In en, this message translates to:
  /// **'Already configured'**
  String get totpMigrationStatusExists;

  /// Primary confirm button on TOTP import dialog
  ///
  /// In en, this message translates to:
  /// **'Import ({count})'**
  String totpImportAction(int count);

  /// Toast shown after importing TOTP accounts
  ///
  /// In en, this message translates to:
  /// **'Imported {added} new and updated {updated} entries'**
  String totpImportSuccess(int added, int updated);

  /// Title of quick paste dialog on authenticator screen
  ///
  /// In en, this message translates to:
  /// **'Paste 2FA link or migration code'**
  String get totpQuickAddDialogTitle;

  /// Field label inside quick paste dialog
  ///
  /// In en, this message translates to:
  /// **'otpauth://, otpauth-migration://, or Base32 secret'**
  String get totpQuickAddInputLabel;

  /// Confirm button inside quick paste dialog
  ///
  /// In en, this message translates to:
  /// **'Parse'**
  String get totpParseAction;

  /// Toast shown when clipboard has no text
  ///
  /// In en, this message translates to:
  /// **'Clipboard is empty'**
  String get totpClipboardEmpty;

  /// Error when Base32 secret is malformed
  ///
  /// In en, this message translates to:
  /// **'Invalid Base32 secret key (only A-Z and 2-7 are allowed)'**
  String get totpErrorInvalidSecret;

  /// Error when URI cannot be parsed
  ///
  /// In en, this message translates to:
  /// **'Invalid otpauth:// or migration link'**
  String get totpErrorInvalidUri;

  /// Error when scanning or pasting HOTP URI
  ///
  /// In en, this message translates to:
  /// **'Counter-based HOTP accounts are not supported yet; only time-based TOTP is supported'**
  String get totpErrorHotpUnsupported;

  /// Error when TOTP algorithm is unsupported
  ///
  /// In en, this message translates to:
  /// **'Unsupported TOTP hash algorithm (use SHA-1, SHA-256, or SHA-512)'**
  String get totpErrorAlgorithmUnsupported;

  /// Error when TOTP digits are not 6 or 8
  ///
  /// In en, this message translates to:
  /// **'Only 6-digit or 8-digit verification codes are supported'**
  String get totpErrorDigitsInvalid;

  /// Error when TOTP period is out of range
  ///
  /// In en, this message translates to:
  /// **'Refresh period must be between 5 and 300 seconds'**
  String get totpErrorPeriodInvalid;

  /// Error when migration payload is malformed
  ///
  /// In en, this message translates to:
  /// **'Could not decode Google Authenticator migration payload'**
  String get totpErrorMigrationInvalid;

  /// Error when migration batch contains zero valid TOTP entries
  ///
  /// In en, this message translates to:
  /// **'No supported TOTP accounts were found in this migration QR code'**
  String get totpErrorMigrationNoTotp;

  /// Close dialog button label
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Settings label for timed clipboard clearing
  ///
  /// In en, this message translates to:
  /// **'Auto-clear clipboard'**
  String get clipboardAutoClear;

  /// Settings subtitle for timed clipboard clearing
  ///
  /// In en, this message translates to:
  /// **'Automatically clear clipboard after copying secrets'**
  String get clipboardAutoClearSubtitle;

  /// Duration option: 15 seconds
  ///
  /// In en, this message translates to:
  /// **'15 seconds'**
  String get fifteenSec;

  /// Duration option: 30 seconds
  ///
  /// In en, this message translates to:
  /// **'30 seconds'**
  String get thirtySec;

  /// Duration option: 2 minutes
  ///
  /// In en, this message translates to:
  /// **'2 minutes'**
  String get twoMin;

  /// Settings toggle label for OS sensitive clipboard marker
  ///
  /// In en, this message translates to:
  /// **'Mark clipboard as sensitive'**
  String get clipboardSensitiveMarker;

  /// Settings toggle subtitle for sensitive clipboard metadata
  ///
  /// In en, this message translates to:
  /// **'Prevent clipboard history, preview popups, and cross-device sync'**
  String get clipboardSensitiveMarkerSubtitle;

  /// Settings toggle label to wipe clipboard when vault locks
  ///
  /// In en, this message translates to:
  /// **'Clear clipboard on lock'**
  String get clipboardClearOnLock;

  /// Settings toggle subtitle for clearing clipboard on lock
  ///
  /// In en, this message translates to:
  /// **'Clear copied secrets immediately when vault locks'**
  String get clipboardClearOnLockSubtitle;

  /// Toast shown after copying a secret when auto-clear is enabled
  ///
  /// In en, this message translates to:
  /// **'{message} · clears in {seconds}s'**
  String clipboardCopiedWithAutoClear(String message, int seconds);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
