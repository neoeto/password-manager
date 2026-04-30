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
