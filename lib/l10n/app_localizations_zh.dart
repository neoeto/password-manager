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
}
