import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:webdav_client/webdav_client.dart' as webdav;

import '../security/biometric_key_store.dart';

/// WebDAV 配置信息
class WebDavConfig {
  const WebDavConfig({
    required this.serverUrl,
    required this.username,
    required this.password,
    this.remotePath = '/NeoPass/',
  });

  final String serverUrl;
  final String username;
  final String password;
  final String remotePath;

  bool get isValid =>
      serverUrl.isNotEmpty && username.isNotEmpty && password.isNotEmpty;

  Map<String, String> toMap() => {
        'serverUrl': serverUrl,
        'username': username,
        'password': password,
        'remotePath': remotePath,
      };

  factory WebDavConfig.fromMap(Map<String, String> map) => WebDavConfig(
        serverUrl: map['serverUrl'] ?? '',
        username: map['username'] ?? '',
        password: map['password'] ?? '',
        remotePath: map['remotePath'] ?? '/NeoPass/',
      );
}

/// WebDAV 备份服务：管理配置持久化、上传导出文件、列出和下载备份文件
class WebDavService {
  WebDavService(this._secretStorage);

  final VaultSecretStorage _secretStorage;

  static const _configKeyPrefix = 'webdav_config_';

  /// 从安全存储加载 WebDAV 配置
  Future<WebDavConfig?> loadConfig() async {
    final serverUrl = await _secretStorage.read(
      key: '${_configKeyPrefix}serverUrl',
      scope: VaultSecretScope.standard,
    );
    if (serverUrl == null || serverUrl.isEmpty) return null;

    final username = await _secretStorage.read(
      key: '${_configKeyPrefix}username',
      scope: VaultSecretScope.standard,
    );
    final password = await _secretStorage.read(
      key: '${_configKeyPrefix}password',
      scope: VaultSecretScope.standard,
    );
    final remotePath = await _secretStorage.read(
      key: '${_configKeyPrefix}remotePath',
      scope: VaultSecretScope.standard,
    );

    return WebDavConfig(
      serverUrl: serverUrl,
      username: username ?? '',
      password: password ?? '',
      remotePath: remotePath ?? '/NeoPass/',
    );
  }

  /// 保存 WebDAV 配置到安全存储
  Future<void> saveConfig(WebDavConfig config) async {
    for (final entry in config.toMap().entries) {
      await _secretStorage.write(
        key: '$_configKeyPrefix${entry.key}',
        value: entry.value,
        scope: VaultSecretScope.standard,
      );
    }
  }

  /// 清除 WebDAV 配置
  Future<void> clearConfig() async {
    for (final key in ['serverUrl', 'username', 'password', 'remotePath']) {
      await _secretStorage.delete(
        key: '$_configKeyPrefix$key',
        scope: VaultSecretScope.standard,
      );
    }
  }

  /// 测试 WebDAV 连接是否可用（使用 PROPFIND 而非 OPTIONS，兼容性更好）
  Future<void> testConnection(WebDavConfig config) async {
    final client = _createClient(config);
    // 使用 readDir 发送 PROPFIND 请求，比 ping() 的 OPTIONS 兼容性更好
    await client.readDir('/');
  }

  /// 上传导出 JSON 到 WebDAV，文件名包含精确到天的日期
  Future<String> uploadBackup(WebDavConfig config, String jsonContent) async {
    final client = _createClient(config);

    // 确保远程备份目录存在
    await client.mkdirAll(config.remotePath);

    // 生成带日期的文件名
    final now = DateTime.now();
    final dateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final fileName = 'neopass-backup-$dateStr.json';
    final remotePath = '${config.remotePath}$fileName';

    // 上传文件内容
    final bytes = Uint8List.fromList(utf8.encode(jsonContent));
    await client.write(remotePath, bytes);

    return fileName;
  }

  /// 列出 WebDAV 备份目录中的所有备份文件
  Future<List<WebDavBackupFile>> listBackups(WebDavConfig config) async {
    final client = _createClient(config);

    List<webdav.File> files;
    try {
      files = await client.readDir(config.remotePath);
    } catch (_) {
      // 目录不存在时返回空列表
      return [];
    }

    // 过滤出 JSON 备份文件，按修改时间倒序排列
    final backups = files
        .where(
          (f) =>
              !f.isDir! &&
              f.name != null &&
              f.name!.endsWith('.json') &&
              f.name!.startsWith('neopass-backup'),
        )
        .map(
          (f) => WebDavBackupFile(
            name: f.name!,
            path: f.path!,
            size: f.size ?? 0,
            lastModified: f.mTime,
          ),
        )
        .toList();

    // 按修改时间倒序（最新在前）
    backups.sort((a, b) {
      if (a.lastModified == null && b.lastModified == null) {
        return b.name.compareTo(a.name);
      }
      if (a.lastModified == null) return 1;
      if (b.lastModified == null) return -1;
      return b.lastModified!.compareTo(a.lastModified!);
    });

    return backups;
  }

  /// 从 WebDAV 下载备份文件内容
  /// 使用 dart:io HttpClient 直接发送 GET 请求，自动跟随 302 重定向，
  /// 绕过 webdav_client 的 read() 方法（该方法在 GET 前强制发 OPTIONS 预检，
  /// 部分 WebDAV 服务器对文件路径的 OPTIONS 不返回 200 导致下载失败）
  Future<String> downloadBackup(
    WebDavConfig config,
    String remotePath,
  ) async {
    var baseUrl = config.serverUrl.trim();
    if (!baseUrl.endsWith('/')) baseUrl = '$baseUrl/';

    // 拼接完整 URL：去掉 remotePath 前导 '/' 避免重复
    var path = remotePath;
    if (path.startsWith('/')) path = path.substring(1);
    final url = Uri.parse('$baseUrl$path');

    final httpClient = HttpClient();
    httpClient.connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await httpClient.getUrl(url);
      // 使用 Basic 认证
      final credentials =
          base64Encode(utf8.encode('${config.username}:${config.password}'));
      request.headers.set('Authorization', 'Basic $credentials');
      request.followRedirects = true;
      request.maxRedirects = 5;

      var response = await request.close();

      // 手动处理 30x 重定向（部分服务器返回 302 到 CDN 地址）
      var redirectCount = 0;
      while (response.isRedirect && redirectCount < 5) {
        response.drain<void>();
        final location = response.headers.value('location');
        if (location == null) break;
        final redirectUri = Uri.parse(location);
        final redirectRequest = await httpClient.getUrl(redirectUri);
        redirectRequest.followRedirects = true;
        redirectRequest.maxRedirects = 5;
        response = await redirectRequest.close();
        redirectCount++;
      }

      if (response.statusCode != 200) {
        response.drain<void>();
        throw Exception(
          'HTTP ${response.statusCode} ${response.reasonPhrase}',
        );
      }
      return await response.transform(utf8.decoder).join();
    } finally {
      httpClient.close();
    }
  }

  webdav.Client _createClient(WebDavConfig config) {
    // 确保 URL 以 '/' 结尾，webdav_client 内部依赖此格式拼接路径
    var url = config.serverUrl.trim();
    if (!url.endsWith('/')) url = '$url/';

    final client = webdav.newClient(
      url,
      user: config.username,
      password: config.password,
    );
    client.setConnectTimeout(15000);
    client.setSendTimeout(30000);
    client.setReceiveTimeout(30000);
    return client;
  }
}

/// WebDAV 上的备份文件信息
class WebDavBackupFile {
  const WebDavBackupFile({
    required this.name,
    required this.path,
    required this.size,
    this.lastModified,
  });

  final String name;
  final String path;
  final int size;
  final DateTime? lastModified;

  /// 格式化文件大小
  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
