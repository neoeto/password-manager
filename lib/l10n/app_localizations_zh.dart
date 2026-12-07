// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appTitle => 'NeoPass';

  @override
  String get secureYourVault => '保护你的密码库';

  @override
  String get createMasterPasswordSubtitle => '创建主密码，它用于保护你的加密密钥。';

  @override
  String get masterPassword => '主密码';

  @override
  String get confirmPassword => '确认密码';

  @override
  String get passwordsDoNotMatch => '两次密码不一致。';

  @override
  String get createVault => '创建密码库';

  @override
  String get unlockVault => '解锁密码库';

  @override
  String get unlockVaultSubtitle => '请输入主密码，或使用已启用的生物识别解锁。';

  @override
  String get unlock => '解锁';

  @override
  String get useBiometricUnlock => '使用生物识别解锁';

  @override
  String get biometricUnlockReason => '解锁 NeoPass';

  @override
  String get forgotMasterPassword => '忘记主密码？';

  @override
  String get forgotPasswordBody =>
      'NeoPass 无法恢复已忘记的主密码。你可以重置本地密码库，但这会永久清除所有已保存条目，并且现在必须通过生物识别验证。';

  @override
  String get cancel => '取消';

  @override
  String get resetVault => '重置密码库';

  @override
  String get forgotPassword => '忘记密码？';

  @override
  String strengthLabel(String label) {
    return '强度：$label';
  }

  @override
  String get strengthWeak => '弱';

  @override
  String get strengthFair => '一般';

  @override
  String get strengthStrong => '强';

  @override
  String get strengthExcellent => '极强';

  @override
  String get vault => '密码库';

  @override
  String get searchBySiteName => '按网站名称搜索';

  @override
  String get noPasswordsSaved => '暂无保存的密码。';

  @override
  String get password => '密码';

  @override
  String get username => '用户名';

  @override
  String get website => '网站';

  @override
  String get notSet => '未设置';

  @override
  String get notes => '备注';

  @override
  String get strength => '强度';

  @override
  String get deleteEntry => '删除条目';

  @override
  String get deletePasswordTitle => '删除密码？';

  @override
  String get deleteEntryConfirm => '此条目将从本地存储中删除。';

  @override
  String get delete => '删除';

  @override
  String get addPassword => '添加密码';

  @override
  String get editPassword => '编辑密码';

  @override
  String get siteName => '网站名称';

  @override
  String get category => '分类';

  @override
  String get favorite => '收藏';

  @override
  String get saveEncryptedEntry => '保存加密条目';

  @override
  String get settings => '设置';

  @override
  String get enableBiometricUnlock => '启用生物识别解锁';

  @override
  String get biometricEnableReason => '启用生物识别解锁';

  @override
  String get biometricSubtitle => '存储设备保护的密钥包装。';

  @override
  String get autoLock => '自动锁定';

  @override
  String get autoLockSubtitle => '闲置后需重新解锁。';

  @override
  String get oneMin => '1 分钟';

  @override
  String get fiveMin => '5 分钟';

  @override
  String get fifteenMin => '15 分钟';

  @override
  String get never => '从不';

  @override
  String get changeMasterPassword => '修改主密码';

  @override
  String get exportBackup => '导出加密备份';

  @override
  String get importBackup => '导入加密备份';

  @override
  String get resetLocalVault => '重置本地密码库';

  @override
  String get resetLocalVaultSubtitle => '通过生物识别验证后清除本地密码库数据，此操作不可恢复。';

  @override
  String get importBackupHint => '请在此处粘贴加密的 NeoPass 备份 JSON。';

  @override
  String get importPasswordLabel => '导出时的主密码';

  @override
  String get importPasswordHint => '请输入导出备份时使用的主密码';

  @override
  String get paste => '粘贴';

  @override
  String get import => '导入';

  @override
  String get resetLocalVaultQuestion => '重置本地密码库？';

  @override
  String get biometricResetReason => '确认重置密码库';

  @override
  String get resetLocalVaultConfirm => '通过生物识别验证后，所有本地密码库数据将被永久清除。';

  @override
  String get reset => '重置';

  @override
  String get currentPassword => '当前密码';

  @override
  String get newPassword => '新密码';

  @override
  String get change => '修改';

  @override
  String get language => '语言';

  @override
  String get followSystem => '跟随系统';

  @override
  String get english => 'English';

  @override
  String get chinese => '中文';

  @override
  String get generator => '生成器';

  @override
  String generatorLength(int length) {
    return '长度：$length';
  }

  @override
  String get uppercase => '大写字母';

  @override
  String get lowercase => '小写字母';

  @override
  String get numbers => '数字';

  @override
  String get symbols => '符号';

  @override
  String get regenerate => '重新生成';

  @override
  String get copyPassword => '复制密码';

  @override
  String get add => '添加';

  @override
  String get errorVaultNotFound => '未找到密码库，请创建新的密码库。';

  @override
  String get errorIncorrectPassword => '主密码不正确。';

  @override
  String get errorBiometricUnavailable => '生物识别认证不可用。';

  @override
  String get errorBiometricCanceled => '生物识别认证已取消。';

  @override
  String get errorBiometricFailed => '生物识别认证失败。';

  @override
  String get errorBiometricSetupIncomplete => '生物识别设置未完成。';

  @override
  String get errorBiometricRequired => '需要生物识别认证才能完成此操作。';

  @override
  String get errorBiometricNotAvailable => '此设备不支持生物识别认证。';

  @override
  String get errorVaultLocked => '密码库已锁定，请先解锁。';

  @override
  String get errorUnsupportedBackupFormat => '不支持的备份格式。';

  @override
  String get errorPasswordTooWeak => '密码强度不足，请选择更强的密码。';

  @override
  String get errorUnexpected => '出了点问题，请重试。';

  @override
  String get errorBiometricUnavailableUnlock => '生物识别解锁不可用，请使用主密码继续。';

  @override
  String get errorBiometricCanceledUnlock => '生物识别解锁已取消，请使用主密码或重试。';

  @override
  String get errorBiometricFailedUnlock => '生物识别解锁未能完成，请使用主密码或重试。';

  @override
  String get errorBiometricUnavailableReset => '生物识别认证不可用，请在已注册生物识别的设备上重置密码库。';

  @override
  String get errorBiometricCanceledReset => '由于生物识别验证未完成，密码库重置已取消。';

  @override
  String get errorBiometricFailedReset => '生物识别验证未能完成，请重试以重置密码库。';

  @override
  String get hintMinLength => '请至少使用 12 个字符。';

  @override
  String get hintCharacterVariety => '请使用大写字母、小写字母、数字和符号。';

  @override
  String get exportShareText => '安全密码库加密备份';

  @override
  String get webdavSettings => 'WebDAV 设置';

  @override
  String get webdavServerUrl => '服务器地址';

  @override
  String get webdavServerUrlHint => 'https://dav.example.com/dav/';

  @override
  String get webdavUsername => '用户名';

  @override
  String get webdavPassword => '密码';

  @override
  String get webdavRemotePath => '远程路径';

  @override
  String get webdavTestConnection => '测试连接';

  @override
  String get webdavConnectionSuccess => '连接成功';

  @override
  String webdavConnectionFailed(String error) {
    return '连接失败：$error';
  }

  @override
  String get webdavNotConfigured => '请先配置 WebDAV 设置';

  @override
  String get webdavExportBackup => '导出到 WebDAV';

  @override
  String get webdavImportBackup => '从 WebDAV 导入';

  @override
  String webdavExportSuccess(String fileName) {
    return '备份已上传：$fileName';
  }

  @override
  String webdavExportFailed(String error) {
    return '上传失败：$error';
  }

  @override
  String get webdavSelectBackup => '选择备份文件';

  @override
  String get webdavNoBackups => '未找到备份文件';

  @override
  String get webdavLoadingBackups => '正在加载备份文件…';

  @override
  String webdavImportFailed(String error) {
    return '导入失败：$error';
  }

  @override
  String get save => '保存';

  @override
  String get webdavClearConfig => '清除配置';

  @override
  String get webdavConfigCleared => 'WebDAV 配置已清除';

  @override
  String get passwordCopied => '密码已复制';

  @override
  String get importModeTitle => '导入方式';

  @override
  String get importModeOverwrite => '覆盖';

  @override
  String get importModeOverwriteDesc => '用备份数据完全替换当前数据，现有条目将被删除。';

  @override
  String get importModeMerge => '合并';

  @override
  String get importModeMergeDesc => '保留现有条目，从备份中添加新条目。相同站点和用户名的条目将跳过。';

  @override
  String importMergeResult(int added, int skipped) {
    return '合并完成：新增 $added 条，跳过 $skipped 条（重复）';
  }

  @override
  String get lanSync => '局域网同步';

  @override
  String get lanSyncSubtitle => '在同一局域网内的设备间直接同步密码';

  @override
  String get lanSyncDeviceCardTitle => '本机设备';

  @override
  String get lanSyncDeviceName => '设备名称';

  @override
  String get lanSyncRenameDevice => '重命名设备';

  @override
  String get lanSyncListening => '局域网可发现并监听同步';

  @override
  String get lanSyncAddressLabel => '局域网地址';

  @override
  String get lanSyncAddressCopied => '地址已复制';

  @override
  String get lanSyncNotListening => '已暂停发现与监听';

  @override
  String get lanSyncNearbyDevices => '附近的设备';

  @override
  String get lanSyncScanning => '正在扫描局域网设备…';

  @override
  String get lanSyncNoDevices => '未发现附近的 NeoPass 设备。请确保两台设备在同一局域网并打开此页面。';

  @override
  String get lanSyncConnectByIp => '手动输入 IP 连接';

  @override
  String get lanSyncHostLabel => 'IP 地址或主机名';

  @override
  String get lanSyncHostHint => '192.168.1.100';

  @override
  String get lanSyncPortLabel => '端口';

  @override
  String get lanSyncConnect => '连接';

  @override
  String get lanSyncTrustedBadge => '已信任';

  @override
  String get lanSyncTrustedDevices => '已信任的设备';

  @override
  String get lanSyncNoTrustedDevices => '暂无已信任设备';

  @override
  String lanSyncLastSynced(String time) {
    return '上次同步：$time';
  }

  @override
  String get lanSyncNeverSynced => '尚未同步';

  @override
  String get lanSyncRevokeTrust => '移除信任';

  @override
  String lanSyncRevokeTrustConfirm(String deviceName) {
    return '确定将「$deviceName」从已信任设备中移除吗？下次同步将需要重新核对 6 位验证码。';
  }

  @override
  String get lanSyncIncomingTitle => '收到同步请求';

  @override
  String lanSyncIncomingTrustedBody(String deviceName, String host) {
    return '已信任设备「$deviceName」($host) 请求与本机同步密码。';
  }

  @override
  String lanSyncIncomingUntrustedBody(String deviceName, String host) {
    return '「$deviceName」($host) 请求配对并同步密码。请核对两台设备显示的 6 位验证码是否完全一致：';
  }

  @override
  String get lanSyncKeyChangedWarning =>
      '警告：该设备的身份密钥与上次不同！仅当你重装或重置过该设备上的应用时才允许连接。';

  @override
  String get lanSyncVerifyCodeLabel => '配对验证码';

  @override
  String get lanSyncAllow => '允许';

  @override
  String get lanSyncVerifyAndAllow => '核对一致，允许';

  @override
  String get lanSyncOutgoingVerifyTitle => '核对配对设备';

  @override
  String lanSyncOutgoingVerifyBody(String deviceName) {
    return '请确认「$deviceName」上显示相同的 6 位验证码：';
  }

  @override
  String get lanSyncCodesMatch => '验证码一致';

  @override
  String get lanSyncPreviewTitle => '同步预览';

  @override
  String lanSyncClockSkewWarning(int minutes) {
    return '检测到两台设备系统时间相差 $minutes 分钟，请注意核对下方冲突处理方式。';
  }

  @override
  String lanSyncThisDeviceChanges(int added, int updated, int deleted) {
    return '本机变更：新增 $added，更新 $updated，删除 $deleted';
  }

  @override
  String lanSyncPeerDeviceChanges(int added, int updated, int deleted) {
    return '对方变更：新增 $added，更新 $updated，删除 $deleted';
  }

  @override
  String get lanSyncAlreadyUpToDate => '两端密码库已是最新状态，无需变更。';

  @override
  String lanSyncConflictsHeader(int count) {
    return '检测到 $count 条冲突';
  }

  @override
  String get lanSyncConflictConcurrent => '两端同时修改';

  @override
  String get lanSyncConflictDuplicate => '同站点同用户名但内容不同';

  @override
  String lanSyncConflictLocalUpdated(String time) {
    return '本机修改：$time';
  }

  @override
  String lanSyncConflictRemoteUpdated(String time) {
    return '对方修改：$time';
  }

  @override
  String get lanSyncKeepLocal => '保留本机';

  @override
  String get lanSyncKeepRemote => '使用对方';

  @override
  String get lanSyncKeepBoth => '保留两份';

  @override
  String get lanSyncApplySync => '执行同步';

  @override
  String get lanSyncDone => '确定';

  @override
  String lanSyncResultSummary(
    String deviceName,
    int added,
    int updated,
    int deleted,
    int pushed,
  ) {
    return '已与「$deviceName」完成同步：新增 $added，更新 $updated，删除 $deleted，发送 $pushed';
  }

  @override
  String get lanSyncStageConnecting => '正在连接设备…';

  @override
  String get lanSyncStageVerifying => '等待核对验证码…';

  @override
  String get lanSyncStageWaitingApproval => '等待对方点击允许…';

  @override
  String get lanSyncStageExchanging => '正在比对加密密码库…';

  @override
  String get lanSyncStagePreviewing => '正在确认同步变更…';

  @override
  String get lanSyncStageApplying => '正在写入同步结果…';

  @override
  String get lanSyncErrConnection => '无法连接到设备，请检查 IP、端口及是否处于同一局域网。';

  @override
  String get lanSyncErrBusy => '本机或对方正在进行另一场同步。';

  @override
  String get lanSyncErrAuth => '设备身份认证失败。';

  @override
  String get lanSyncErrRejected => '对方拒绝了本次同步请求。';

  @override
  String get lanSyncErrCancelled => '同步已取消。';

  @override
  String get lanSyncErrTimeout => '同步超时，请重试。';

  @override
  String get lanSyncErrProtocol => '同步协议异常。';

  @override
  String get lanSyncErrLocked => '密码库已锁定。';

  @override
  String get allPasswords => '全部密码';

  @override
  String get favorites => '收藏夹';

  @override
  String get weakPasswords => '弱密码';

  @override
  String get categories => '分类标签';

  @override
  String get vaultViews => '密码库视图';

  @override
  String get toolsAndSettings => '工具与设置';

  @override
  String get newEntry => '新建密码';

  @override
  String get lockNow => '立即锁定';

  @override
  String get localEncryptedVault => 'SQLCipher 本地加密';

  @override
  String totalEntriesCount(int count) {
    return '共 $count 条';
  }

  @override
  String get noMatchingEntries => '暂无符合条件的密码条目';

  @override
  String get viewAllPasswords => '查看全部密码';

  @override
  String get selectEntryHint => '在左侧选择一个密码条目';

  @override
  String get selectEntrySubhint => '或点击左上角「新建密码」添加新的加密凭证';

  @override
  String get weakPasswordHint => '弱密码 · 建议更新';

  @override
  String get copy => '复制';

  @override
  String get usernameCopied => '用户名已复制';

  @override
  String get websiteCopied => '网址已复制';

  @override
  String get edit => '编辑';

  @override
  String createdAtLabel(String time) {
    return '创建时间：$time';
  }

  @override
  String updatedAtLabel(String time) {
    return '上次修改：$time';
  }

  @override
  String get quickGenerate => '随机生成';

  @override
  String get lengthPresets => '快速长度预设';

  @override
  String get characterOptions => '字符集选项';

  @override
  String get securityAndUnlock => '安全与解锁';

  @override
  String get backupAndSync => '备份与同步';

  @override
  String get generalAndShortcuts => '通用与快捷键';

  @override
  String get dangerZone => '危险操作';

  @override
  String get shortcutSearch => '聚焦搜索';

  @override
  String get shortcutNewEntry => '新建密码';

  @override
  String get shortcutLock => '立即锁定';

  @override
  String get shortcutCancelEdit => '退出编辑';

  @override
  String get desktopBrandTagline => '桌面端本地加密密码库';

  @override
  String get desktopBrandDesc => '所有密码与配置均保存在本地加密数据库中，无需依赖第三方云服务即可跨设备安全同步。';

  @override
  String get desktopFeatureSqlcipher => 'SQLCipher 全库静态加密';

  @override
  String get desktopFeatureBiometrics => 'Touch ID / Windows Hello 硬件钥匙保护';

  @override
  String get desktopFeatureSync => '端到端局域网直连同步与 WebDAV 备份';

  @override
  String get atLeastOneCharClass => '至少需要保留一种字符类型';

  @override
  String get desktopInlineEditHint => '在右侧工作区直接完成编辑与加密保存，无需跳转全屏页面';

  @override
  String get openInBrowser => '在浏览器中打开';

  @override
  String get quickCopyPassword => '快捷复制密码';

  @override
  String get themeMode => '色彩模式';

  @override
  String get themeLight => '亮色模式';

  @override
  String get themeDark => '暗色模式';

  @override
  String get aboutAndUpdates => '关于与更新';

  @override
  String get currentVersionLabel => '当前版本';

  @override
  String get autoCheckUpdates => '自动检查更新';

  @override
  String get autoCheckUpdatesSubtitle => '解锁后定期检查 GitHub Releases 新版本';

  @override
  String get includePrereleases => '接收预发布版本';

  @override
  String get includePrereleasesSubtitle => '包含 Beta / RC 测试版本';

  @override
  String get checkForUpdates => '检查更新';

  @override
  String get checkingForUpdates => '正在检查更新...';

  @override
  String get upToDateStatus => '已是最新版本';

  @override
  String updateAvailableBadge(String version) {
    return '新版本 $version';
  }

  @override
  String get updateDialogTitle => '发现新版本';

  @override
  String get updatePrereleaseBadge => '预发布';

  @override
  String updateVersionTransition(String current, String latest) {
    return '$current → $latest';
  }

  @override
  String updatePublishedAt(String date) {
    return '发布于 $date';
  }

  @override
  String updatePackageSize(String size) {
    return '包体大小：$size';
  }

  @override
  String get updateReleaseNotes => '更新说明';

  @override
  String get updateNoReleaseNotes => '暂无更新说明。';

  @override
  String get updateDownloading => '正在下载更新包...';

  @override
  String get updateVerifyingChecksum => '正在校验文件完整性 (SHA-256)...';

  @override
  String get updateInstalling => '正在启动安装...';

  @override
  String get updateSkipVersion => '忽略此版本';

  @override
  String get updateLater => '稍后提醒';

  @override
  String get updateNow => '立即更新';

  @override
  String get updateInstallNow => '立即安装';

  @override
  String get updateRetry => '重试';

  @override
  String get updateViewOnGitHub => '前往 GitHub';

  @override
  String get updateDownloadIpa => '下载 IPA';

  @override
  String get updateShowInFinder => '在访达中显示';

  @override
  String get updateCopyCommand => '复制命令';

  @override
  String get updateCommandCopied => '命令已复制到剪贴板';

  @override
  String get updateMacosGuidanceTitle => 'DMG 已校验并打开';

  @override
  String get updateMacosGuidanceBody =>
      '请将 password_manager.app 拖入「应用程序」完成覆盖更新。如系统提示「已损坏」或「无法验证开发者」，请在终端执行：';

  @override
  String get updateAndroidPermissionTitle => '需要安装权限';

  @override
  String get updateAndroidPermissionBody =>
      '请在系统设置中允许 NeoPass 安装未知应用，返回后点击「立即安装」即可覆盖升级。';

  @override
  String get updateAndroidLaunched => '已拉起系统安装器，请按屏幕提示完成升级。';

  @override
  String get updateWindowsReadOnlyBody =>
      '当前程序目录无写入权限，已在资源管理器中定位已校验的更新压缩包，请手动解压覆盖原目录。';

  @override
  String get updateIosSideloadHint =>
      'iOS 未签名 IPA 需使用 AltStore、Sideloadly 或 TrollStore 等工具覆盖安装。';

  @override
  String get updateErrorNetwork => '无法连接 GitHub，请检查网络后重试。';

  @override
  String get updateErrorRateLimited =>
      'GitHub API 请求达到频率限制，请稍后重试或前往 GitHub 页面下载。';

  @override
  String get updateErrorChecksumMismatch =>
      '安全校验失败：安装包 SHA-256 摘要不匹配，已自动删除临时文件。';

  @override
  String get updateErrorChecksumMissing => '该发行版缺少 SHA-256 校验摘要，为确保安全已阻止安装。';

  @override
  String get updateErrorUntrustedHost => '已拦截来自非受信任域名的下载链接。';

  @override
  String updateErrorInstallFailed(String detail) {
    return '安装失败：$detail';
  }

  @override
  String get updateErrorGeneric => '更新检查失败，请重试或前往 GitHub 查看。';

  @override
  String get authenticator => '验证器';

  @override
  String get authenticatorSubtitle => '安全保存在本地加密库中的内置两步验证码';

  @override
  String get totpSectionTitle => '两步验证 (TOTP)';

  @override
  String get totpBadgeLabel => '2FA';

  @override
  String get totpCodeLabel => '动态验证码';

  @override
  String get totpCopied => '验证码已复制';

  @override
  String totpNextCodeHint(String code) {
    return '下一组：$code';
  }

  @override
  String totpRemainingSeconds(int seconds) {
    return '$seconds秒';
  }

  @override
  String get totpSecretOrUriLabel => '密钥或 otpauth:// 链接';

  @override
  String get totpSecretOrUriHint => '输入 Base32 密钥或粘贴 otpauth:// 链接';

  @override
  String get totpScanQr => '扫一扫';

  @override
  String get totpPaste => '粘贴';

  @override
  String get totpPasteUriOrMigration => '粘贴链接';

  @override
  String get totpAddManually => '手动添加';

  @override
  String get totpAdvancedSettings => '高级参数';

  @override
  String get totpAlgorithmLabel => '哈希算法';

  @override
  String get totpDigitsLabel => '位数';

  @override
  String totpDigitsOption(int digits) {
    return '$digits 位';
  }

  @override
  String get totpPeriodLabel => '刷新周期';

  @override
  String totpPeriodOption(int seconds) {
    return '$seconds 秒';
  }

  @override
  String get totpLivePreview => '实时预览';

  @override
  String get totpRemove => '移除两步验证';

  @override
  String get totpRemoveConfirmTitle => '移除两步验证？';

  @override
  String get totpRemoveConfirmBody =>
      '移除并保存后，该条目将不再生成动态验证码。请先确认已在目标网站关闭或迁移两步验证，以免账号被锁定。';

  @override
  String get totpShowQrExport => '查看密钥与二维码';

  @override
  String get totpExportTitle => '导出两步验证配置';

  @override
  String get totpExportWarning => '任何扫描此二维码或获取密钥的人都能生成您的两步验证码，请妥善保管。';

  @override
  String get totpSecretKeyLabel => 'Base32 密钥';

  @override
  String get totpCopySecret => '复制密钥';

  @override
  String get totpSecretCopied => '密钥已复制';

  @override
  String get totpCopyOtpAuthUri => '复制 otpauth:// 链接';

  @override
  String get totpUriCopied => 'otpauth:// 链接已复制';

  @override
  String get totpSearchHint => '搜索站点、签发方或账号';

  @override
  String get totpEmptyTitle => '暂无两步验证账号';

  @override
  String get totpEmptySubtitle =>
      '支持扫描服务提供的 2FA 二维码、粘贴 otpauth:// 链接，或直接导入 Google Authenticator 迁移码。';

  @override
  String get totpNoMatching => '没有匹配的两步验证账号';

  @override
  String get totpOpenEntryDetails => '在密码库中查看';

  @override
  String get totpScannerTitle => '扫描两步验证二维码';

  @override
  String get totpScannerHint => '将网站 2FA 二维码或 Google Authenticator 导出二维码放入框内';

  @override
  String get totpScannerPermissionDenied => '未获得相机权限，请在系统设置中开启权限或返回手动粘贴密钥。';

  @override
  String get totpScannerUnavailable => '当前设备无法使用摄像头扫码，请改用粘贴密钥或 otpauth:// 链接。';

  @override
  String get totpMigrationTitle => '导入 Google Authenticator 验证码';

  @override
  String get totpSingleImportTitle => '导入两步验证账号';

  @override
  String totpMigrationBatchLabel(int current, int total) {
    return '第 $current / $total 批二维码';
  }

  @override
  String totpMigrationSkippedNotice(int hotp, int unsupported) {
    return '已跳过 $hotp 个 HOTP 计数型账号和 $unsupported 个不支持格式的账号（仅支持 6/8 位 TOTP）。';
  }

  @override
  String totpMigrationSelectedCount(int count, int total) {
    return '已选 $count / $total 项';
  }

  @override
  String get totpMigrationSelectAll => '全选';

  @override
  String get totpMigrationStatusNew => '新建验证器条目';

  @override
  String totpMigrationStatusLink(String siteName) {
    return '绑定到已有条目「$siteName」';
  }

  @override
  String get totpMigrationStatusExists => '已存在相同密钥';

  @override
  String totpImportAction(int count) {
    return '导入 ($count)';
  }

  @override
  String totpImportSuccess(int added, int updated) {
    return '成功导入：新建 $added 项，更新 $updated 项';
  }

  @override
  String get totpQuickAddDialogTitle => '粘贴 2FA 链接或迁移码';

  @override
  String get totpQuickAddInputLabel =>
      'otpauth://、otpauth-migration:// 或 Base32 密钥';

  @override
  String get totpParseAction => '解析';

  @override
  String get totpClipboardEmpty => '剪贴板为空';

  @override
  String get totpErrorInvalidSecret => '无效的 Base32 密钥（仅支持 A-Z 和数字 2-7）';

  @override
  String get totpErrorInvalidUri => '无效的 otpauth:// 或迁移链接格式';

  @override
  String get totpErrorHotpUnsupported => '暂不支持基于计数器的 HOTP，仅支持时间型 TOTP';

  @override
  String get totpErrorAlgorithmUnsupported =>
      '不支持的哈希算法（仅支持 SHA-1、SHA-256、SHA-512）';

  @override
  String get totpErrorDigitsInvalid => '仅支持 6 位或 8 位动态验证码';

  @override
  String get totpErrorPeriodInvalid => '刷新周期需在 5 至 300 秒之间';

  @override
  String get totpErrorMigrationInvalid => '无法解析 Google Authenticator 迁移数据';

  @override
  String get totpErrorMigrationNoTotp => '该迁移二维码中未包含可导入的 TOTP 账号';

  @override
  String get close => '关闭';

  @override
  String get clipboardAutoClear => '剪贴板自动清空';

  @override
  String get clipboardAutoClearSubtitle => '复制密码或验证码后自动清除剪贴板';

  @override
  String get fifteenSec => '15 秒';

  @override
  String get thirtySec => '30 秒';

  @override
  String get twoMin => '2 分钟';

  @override
  String get clipboardSensitiveMarker => '标记剪贴板为敏感内容';

  @override
  String get clipboardSensitiveMarkerSubtitle => '阻止系统剪贴板历史、预览浮窗与跨设备同步';

  @override
  String get clipboardClearOnLock => '锁定时立即清空剪贴板';

  @override
  String get clipboardClearOnLockSubtitle => '手动锁定或自动锁定时清除已复制的敏感内容';

  @override
  String clipboardCopiedWithAutoClear(String message, int seconds) {
    return '$message · $seconds 秒后自动清空';
  }
}
