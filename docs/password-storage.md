# 密码存储流程技术介绍

本文档基于当前代码实现，说明本项目中主密码、密钥和站点凭据的存储与解锁流程。

## 结论

当前实现中，**站点账号密码不是明文存储**。业务密码数据会先使用 `AES-GCM-256` 加密，再写入 SQLite。数据库文件本身使用 **SQLCipher** 进行全库加密，加密密钥由系统安全存储管理。

同时，**主密码本身也不会被直接保存**。系统只使用主密码通过 `PBKDF2-HMAC-SHA256` 派生出密钥加密数据密钥（DEK），数据库中保存的是被包裹后的 DEK 和派生参数。

## 核心组件

| 组件 | 位置 | 作用 |
| --- | --- | --- |
| `VaultCryptoService` | `lib/core/security/password_tools.dart` | 负责密钥派生、AES-GCM 加解密、DEK 包裹与解包 |
| `VaultRepository` | `lib/features/entries/data/vault_repository.dart` | 负责保险库创建、解锁、条目加密落库、主密码轮换、生物识别解锁 |
| `VaultDatabase` | `lib/core/storage/vault_database.dart` | 定义 SQLite 表结构，使用 SQLCipher 全库加密 |

## 存储结构

### 1. SQLite：`vault_metadata`

用于保存保险库元数据，包括：

- `kdf = PBKDF2-HMAC-SHA256`
- `kdf_iterations = 600000`
- `kdf_salt`
- `wrapped_dek_nonce`
- `wrapped_dek_cipher_text`
- `wrapped_dek_mac`

这部分不保存主密码明文，只保存用于重新派生 KEK 和解包 DEK 的参数。

### 2. SQLite：`encrypted_entries`

该表中只有检索和排序所需的部分字段明文保存，例如：

- `site_name`
- `normalized_site_name`
- `category`
- `is_favorite`
- `strength_score`
- `created_at`
- `updated_at`

敏感业务字段不会明文保存，而是加密后拆分存储为：

- `nonce`
- `cipher_text`
- `mac`

加密载荷中实际包含：

- `username`
- `password`
- `website`
- `notes`

### 3. Secure Storage

启用生物识别后，当前实现会把 **明文 `DEK` 的 Base64 表示** 写入受平台访问控制保护的 `flutter_secure_storage` 条目：

- `biometric_protected_dek`

该条目不进入 SQLite，并依赖平台安全存储自身提供的访问控制：

- **Android**：使用 `AndroidOptions.biometric(enforceBiometrics: true)`
- **iOS**：使用 Keychain access control，并绑定 `biometryCurrentSet`

兼容旧版本时，应用仍会识别早期遗留的：

- `biometric_wrapping_key`
- `biometric_wrapped_dek`

一旦旧数据被成功读取，会自动迁移到新的受保护条目，并删除旧材料。

## 密码存储流程

### 1. 创建保险库

入口：`VaultRepository.createVault`

流程如下：

1. 校验主密码强度。
2. 生成随机 `DEK`（32 字节）。
3. 生成随机盐值 `salt`（16 字节）。
4. 用主密码 + `salt` 通过 `PBKDF2-HMAC-SHA256` 派生 `KEK`。
5. 用 `KEK` 对 `DEK` 做一次 `AES-GCM-256` 包裹。
6. 将 `salt`、包裹后的 `DEK`、KDF 参数写入 `vault_metadata`。
7. 返回明文 `DEK` 到内存，供当前会话使用。

此时：

- 主密码不落盘
- DEK 明文不落盘
- 数据库中只有被包裹后的 DEK

### 2. 保存一条密码记录

入口：`VaultRepository.saveEntry`

流程如下：

1. 调用方传入当前已解锁会话中的 `DEK`。
2. 将 `username`、`password`、`website`、`notes` 组成 JSON。
3. 使用 `AES-GCM-256` 加密该 JSON。
4. 将 `nonce`、`cipher_text`、`mac` 写入 `encrypted_entries`。

因此数据库中看不到站点密码的明文内容。

### 3. 用主密码解锁

入口：`VaultRepository.unlockWithMasterPassword`

流程如下：

1. 从 `vault_metadata` 读取 `kdf_salt` 和被包裹的 `DEK`。
2. 用用户输入的主密码重新派生 `KEK`。
3. 用 `KEK` 解包 `DEK`。
4. 若认证标签校验失败，则认为主密码错误。
5. 解锁成功后，`DEK` 仅保留在内存中，用于读取和写入条目。

### 4. 读取一条密码记录

入口：`VaultRepository.entry` / `VaultRepository.entries`

流程如下：

1. 从 `encrypted_entries` 读取 `nonce`、`cipher_text`、`mac`。
2. 使用当前会话内存中的 `DEK` 做 `AES-GCM` 解密。
3. 还原出 `username`、`password`、`website`、`notes`。

### 5. 修改主密码

入口：`VaultRepository.changeMasterPassword`

流程如下：

1. 先用旧主密码解锁，取回原始 `DEK`。
2. 用新主密码 + 新盐值派生新的 `KEK`。
3. 使用新的 `KEK` 重新包裹同一个 `DEK`。
4. 仅更新 `vault_metadata` 中的盐值和包裹结果。

该设计意味着：

- 业务数据无需逐条重加密
- 只需重包裹 DEK 即可完成主密码轮换

## 加密算法与参数

| 项目 | 当前实现 |
| --- | --- |
| 条目加密算法 | `AES-GCM-256` |
| DEK 长度 | 32 字节 |
| KEK 派生算法 | `PBKDF2-HMAC-SHA256` |
| PBKDF2 迭代次数 | `600000` |
| KDF 盐值长度 | 16 字节 |
| AES-GCM nonce 长度 | 12 字节 |
| 数据库加密 | SQLCipher (256-bit AES) |
| 数据库密钥存储 | 系统安全存储 (Keychain / EncryptedSharedPreferences) |

## 当前安全边界

### 已实现的保护

1. 主密码不明文存储。
2. 站点密码、备注等敏感字段不明文存储。
3. 条目密文具备完整性校验，错误密钥无法正常解密。
4. 主密码轮换不需要重写全部业务密文。

### 仍然是明文的字段

以下字段为了列表展示、搜索和排序仍然明文保存在 SQLite 表中（但由于数据库文件本身已使用 SQLCipher 加密，攻击者无法在不获取设备安全存储的情况下读取这些字段）：

- `site_name`
- `normalized_site_name`
- `category`
- `is_favorite`
- `strength_score`
- 时间戳等元数据

这意味着数据库文件本身仍会泄露站点名称、分类与使用习惯等元信息，但不会直接泄露站点密码正文。

### 攻击者拿到数据库后能做什么

需要特别说明的是，当前实现里**不存在“加密后的主密码”**这一份落盘数据。数据库中保存的是：

- 条目密文
- KDF 参数（如 `salt`、迭代次数）
- 被 `KEK` 包裹后的 `DEK`

因此，如果攻击者拿到数据库文件：

1. **不能直接还原出站点密码明文。**
2. **可以发起离线猜解**：反复猜测主密码，基于已知 `salt` 和迭代次数重新派生 `KEK`，再尝试解包 `DEK`。
3. **一旦猜中主密码**，就能解出 `DEK`，进而解密全部条目。

这意味着该方案的安全性最终仍然强依赖于：

- 主密码强度
- PBKDF2 的成本参数
- 攻击者是否还能接触到设备上的其他敏感材料（如已解锁会话内存或平台安全存储内容）

所以准确的结论不是“拿到数据库后绝对无法恢复明文”，而是：

- **无法直接恢复明文**
- **可被转化为对主密码的离线猜解问题**
- **主密码越强，恢复明文的现实成本越高**

如果攻击者进一步拿到设备上的平台安全存储内容，生物识别链路的防护强度还取决于平台是否允许其绕过 Keychain / Keystore 的访问控制。当前实现已经把生物识别解锁材料切换到受平台访问控制约束的条目中，不再长期保存两份应用层可直接组合的解锁材料。

## 生物识别解锁说明

生物识别开启后，系统会：

1. 直接从受平台访问控制保护的 `flutter_secure_storage` 条目读取 `biometric_protected_dek`。
2. 平台在读取时触发生物识别 / 设备认证。
3. 解码得到 `DEK`，完成保险库解锁。

如果检测到旧版本留下的 `biometric_wrapping_key` / `biometric_wrapped_dek`，应用会在一次成功的生物识别认证后迁移到新的受保护条目。

也就是说，当前生物识别流程不再依赖长期保存两份应用层解锁材料，而是把 `DEK` 本身交给平台安全存储做受控访问。

## 导出与备份

入口：`VaultRepository.exportVault`

### 导出格式（v2 加密格式）

导出时，应用会将所有条目解密为明文，连同用户设置一起打包，然后使用 DEK 整体加密。导出 JSON 中**不包含任何明文用户数据**。

导出 JSON 结构：

```json
{
  "format": "secure-vault-export-v2",
  "kdf": "PBKDF2-HMAC-SHA256",
  "kdf_iterations": 600000,
  "kdf_salt": "<base64 盐值>",
  "wrapped_dek_nonce": "<base64>",
  "wrapped_dek_cipher_text": "<base64>",
  "wrapped_dek_mac": "<base64>",
  "payload": {
    "nonce": "<base64>",
    "cipherText": "<base64 全部条目+设置的密文>",
    "mac": "<base64>"
  }
}
```

可见部分仅为 KDF 参数和被 KEK 包裹的 DEK 密文——与数据库中 `vault_metadata` 表存储的信息一致。

payload 解密后包含：
- 所有条目的完整数据（站点名称、用户名、密码、网址、备注、分类、收藏状态、强度评分、时间戳）
- 用户偏好设置（自动锁定时间）
- 导出时间戳

### 导入流程

入口：`VaultRepository.importVault`

导入时需要提供导出文件**对应的主密码**：

1. 解析导出 JSON，验证格式为 `secure-vault-export-v2`
2. 提取 KDF 参数（Salt、迭代次数）和密钥包裹材料
3. 用主密码 + Salt 派生 KEK
4. 用 KEK 解包 DEK（密码错误时 GCM MAC 校验失败，拒绝导入）
5. 用 DEK 解密 payload，获取明文条目和设置
6. 清空当前数据库，恢复元数据
7. 将每条明文条目重新加密后存入数据库
8. 恢复用户设置，关闭生物识别（设备相关，不可迁移）

### 导出排除的内容

- **生物识别材料**：不导出平台安全存储中的 DEK 或生物识别设置
- **密码生成器偏好**：设备个性化设置，非用户核心数据
- **数据库加密密钥**：SQLCipher 密钥存储在设备安全存储中，不导出

需要注意：

- 导入备份后，应用会自动关闭生物识别解锁，需要用户重新启用
- Android 自动备份已显式排除数据库与 secure storage 相关文件，避免敏感材料被系统级云备份带走
- 导出文件本身虽然全加密，仍应作为敏感文件妥善管理（包含可用于离线猜解主密码的材料）

## 对当前实现的判断

从当前代码看，项目已经实现了“**密码密文存储 + 主密码不落盘 + 基于 DEK/KEK 的分层密钥设计**”。

如果问题是“现在密码是否为加密存储”，答案是：

- **站点账号密码：是，已加密存储。**
- **主密码：不直接存储，也不明文落盘。**
- **部分检索元数据：SQLite 表内为明文，但数据库文件已由 SQLCipher 全库加密。**
