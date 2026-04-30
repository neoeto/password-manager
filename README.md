# NeoPass — 本地密码管理器

<p align="center">
  <img src="assets/neopass.png" width="128" alt="NeoPass Logo" />
</p>

NeoPass 是一款基于 Flutter 开发的**离线优先**密码管理器，所有数据均存储在设备本地并采用多层加密保护。支持 Android 和 iOS 平台。

## 核心特性

### 🔐 安全架构
- **信封加密（Envelope Encryption）**：DEK / KEK 两层密钥分离设计
- **PBKDF2-HMAC-SHA256**：600,000 轮迭代派生密钥，符合 OWASP 推荐标准
- **AES-256-GCM**：所有敏感字段（用户名、密码、网址、备注）均加密存储
- **SQLCipher 全库加密**：数据库文件本身由 256-bit AES 加密，密钥由平台安全存储管理
- **主密码永不落盘**：数据库中仅保存 KDF 参数和被 KEK 包裹的 DEK

### 🔑 密码管理
- 创建、编辑、删除密码条目
- 按站点名称搜索和过滤
- 收藏标记和分类管理
- 密码强度评估（基于 zxcvbn 算法）
- 长按条目快速复制密码

### 🎲 密码生成器
- 可配置长度、字符类型（大小写字母、数字、特殊字符）
- 生成后可直接填入密码表单

### 👆 生物识别解锁
- 支持指纹 / Face ID 快速解锁
- DEK 存储在平台受控访问的安全存储中（Android Keystore / iOS Keychain）
- 可随时启用或关闭

### ☁️ WebDAV 云备份
- 支持任意 WebDAV 服务器（坚果云、天翼云、NextCloud 等）
- 备份文件采用 v2 全加密格式，不含任何明文用户数据
- 支持**覆盖导入**（仅替换密码条目，保留设置）和**合并导入**（按站点+用户名去重）
- 连接信息保存在平台安全存储中

### 📤 本地导出 / 导入
- 导出为 v2 加密 JSON 文件，可通过系统分享功能发送
- 导入时需提供备份文件对应的主密码
- 支持覆盖和合并两种导入模式

### 🌐 多语言
- 中文 / English 双语支持
- 跟随系统语言或手动切换

### ⚙️ 其他功能
- 可配置自动锁定时间（即时 / 1分钟 / 5分钟 / 15分钟 / 30分钟 / 永不）
- 修改主密码（无需重新加密所有条目）
- 下拉刷新密码列表
- 保险库重置（需生物识别确认）

## 安全模型

```
主密码（用户记忆，永不落盘）
    │
    ▼ PBKDF2-HMAC-SHA256 (600K 轮, 16字节 Salt)
    │
   KEK ──── AES-256-GCM 包裹 ────▶ DEK (256位随机密钥)
                                      │
                                      ▼ AES-256-GCM
                                  站点密码密文
```

- 攻击者拿到数据库后**无法直接还原密码明文**
- 可被转化为对主密码的**离线猜解问题**（PBKDF2 600K 轮大幅增加猜解成本）
- 数据库文件本身已由 SQLCipher 加密，需先获取设备安全存储中的密钥才能打开

详细安全分析请参阅 [`docs/security-model.md`](docs/security-model.md) 和 [`docs/password-storage.md`](docs/password-storage.md)。

## 项目结构

```
lib/
├── main.dart                          # 应用入口、Provider 配置
├── core/
│   ├── security/
│   │   ├── password_tools.dart        # 密钥派生、AES-GCM 加解密、DEK 包裹
│   │   ├── biometric_key_store.dart   # 生物识别密钥存储管理
│   │   └── vault_reset_biometric_guard.dart
│   ├── storage/
│   │   └── vault_database.dart        # SQLCipher 数据库管理
│   ├── i18n/                          # 国际化辅助
│   ├── theme/                         # 主题配置
│   └── webdav/
│       └── webdav_service.dart        # WebDAV 备份服务
├── features/
│   ├── bootstrap/
│   │   ├── application/
│   │   │   └── vault_controller.dart  # 状态管理（ChangeNotifier）
│   │   └── presentation/
│   │       └── auth_screens.dart      # 登录 / 注册界面
│   ├── entries/
│   │   ├── data/
│   │   │   └── vault_repository.dart  # 数据访问层（CRUD、导出导入）
│   │   ├── domain/
│   │   │   └── vault_entry.dart       # 密码条目模型
│   │   └── presentation/
│   │       └── entry_screens.dart     # 密码列表 / 详情 / 表单界面
│   ├── generator/                     # 密码生成器
│   └── settings/                      # 设置界面
├── l10n/                              # 本地化资源文件 (ARB)
```

## 技术栈

| 类别 | 技术 |
|------|------|
| 框架 | Flutter (Dart ^3.11.5) |
| 状态管理 | flutter_riverpod |
| 路由 | go_router |
| 数据库 | sqflite_sqlcipher (SQLCipher) |
| 加密 | cryptography (AES-GCM, PBKDF2) |
| 安全存储 | flutter_secure_storage |
| 生物识别 | local_auth |
| WebDAV | webdav_client + dart:io HttpClient |
| 国际化 | flutter_localizations + intl |

## 快速开始

### 环境要求

- Flutter SDK ≥ 3.11.5
- Android SDK ≥ 21 (Android 5.0)
- iOS ≥ 12.0
- Xcode (macOS，iOS 开发)

### 构建运行

```bash
# 安装依赖
flutter pub get

# 生成本地化文件
flutter gen-l10n

# 运行 (Debug)
flutter run

# 构建 Release APK
flutter build apk --release

# 构建 Release IPA
flutter build ios --release
```

### 运行测试

```bash
# 纯 Dart 单元测试（加密、导出导入等）
dart test test/core/

# Flutter Widget 测试
flutter test
```

## 文档

- [`docs/security-model.md`](docs/security-model.md) — 加密体系与攻击面分析
- [`docs/password-storage.md`](docs/password-storage.md) — 密码存储流程技术介绍

## 许可证

本项目为私有项目，未公开发布。
