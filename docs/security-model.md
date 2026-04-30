# NeoPass 密码存储安全性说明

## 目录

- [1. 加密体系总览](#1-加密体系总览)
- [2. 密钥层次结构](#2-密钥层次结构)
- [3. 站点密码存储流程](#3-站点密码存储流程)
- [4. 主密码解锁流程](#4-主密码解锁流程)
- [5. 生物识别解锁流程](#5-生物识别解锁流程)
- [6. 数据库存储结构](#6-数据库存储结构)
- [7. 安全性保障说明](#7-安全性保障说明)
- [8. 攻击面分析](#8-攻击面分析)
- [9. 导出与备份安全](#9-导出与备份安全)
- [10. 改进建议](#10-改进建议)

---

## 1. 加密体系总览

NeoPass 采用 **信封加密（Envelope Encryption）** 模型，由两层密钥保护用户数据：

- **DEK（Data Encryption Key，数据加密密钥）**：256 位随机数，用于加解密每条站点密码记录
- **KEK（Key Encryption Key，密钥加密密钥）**：由用户主密码通过 PBKDF2 派生，用于保护 DEK

```mermaid
graph TD
    subgraph "永不落盘"
        MP[主密码<br/>用户记忆]
    end

    subgraph "数据库中存储"
        SALT[盐值 Salt<br/>16字节随机数<br/>明文存储]
        WRAPPED_DEK_NONCE[Wrapped DEK Nonce<br/>AES-GCM 12字节随机数]
        WRAPPED_DEK_CT[Wrapped DEK CipherText<br/>AES-256-GCM 密文]
        WRAPPED_DEK_MAC[Wrapped DEK MAC<br/>GCM 16字节认证标签]
        ENTRY_NONCE[Entry Nonce<br/>AES-GCM 12字节随机数]
        ENTRY_CT[Entry CipherText<br/>AES-256-GCM 密文]
        ENTRY_MAC[Entry MAC<br/>GCM 16字节认证标签]
    end

    subgraph "内存中（解锁后）"
        DEK[DEK<br/>256位随机密钥]
        PLAIN[站点密码明文<br/>username / password / website / notes]
    end

    MP -->|"PBKDF2-HMAC-SHA256<br/>600,000 轮迭代"| KEK[KEK<br/>256位派生密钥]
    SALT --> KEK

    KEK -->|"AES-256-GCM 解密"| DEK
    WRAPPED_DEK_NONCE --> DEK
    WRAPPED_DEK_CT --> DEK
    WRAPPED_DEK_MAC --> DEK

    DEK -->|"AES-256-GCM 解密"| PLAIN
    ENTRY_NONCE --> PLAIN
    ENTRY_CT --> PLAIN
    ENTRY_MAC --> PLAIN
```

---

## 2. 密钥层次结构

```
┌─────────────────────────────────────────────────────────────┐
│ 主密码 (Master Password)                                     │
│ ├─ 用户记忆，永不落盘                                         │
│ ├─ 最少要求: 12 字符 + 至少 3 种字符类型                        │
│ └─ 通过 PBKDF2-HMAC-SHA256 派生 KEK                           │
│                                                               │
│   ┌─────────────────────────────────────────────────────┐    │
│   │ KEK (Key Encryption Key)                             │    │
│   │ ├─ 256 位                                              │    │
│   │ ├─ PBKDF2 参数: 600,000 轮 / HMAC-SHA256 / 16字节Salt │    │
│   │ └─ 用于包装/解包 DEK                                   │    │
│   │                                                       │    │
│   │   ┌─────────────────────────────────────────────┐    │    │
│   │   │ DEK (Data Encryption Key)                   │    │    │
│   │   │ ├─ 256 位随机数（加密安全随机源）              │    │    │
│   │   │ ├─ 创建保管库时生成，终身不变                  │    │    │
│   │   │ ├─ 落盘时被 KEK 加密包装                      │    │    │
│   │   │ ├─ 生物识别启用后：存入系统安全存储            │    │    │
│   │   │ └─ 用于加解密每条站点密码记录                  │    │    │
│   │   │                                               │    │    │
│   │   │   ┌─────────────────────────────────────┐    │    │    │
│   │   │   │ 站点密码记录                          │    │    │    │
│   │   │   │ ├─ username    (加密)                │    │    │    │
│   │   │   │ ├─ password    (加密)                │    │    │    │
│   │   │   │ ├─ website     (加密)                │    │    │    │
│   │   │   │ └─ notes       (加密)                │    │    │    │
│   │   │   └─────────────────────────────────────┘    │    │    │
│   │   └─────────────────────────────────────────────┘    │    │
│   └─────────────────────────────────────────────────────┘    │
└─────────────────────────────────────────────────────────────┘
```

---

## 3. 站点密码存储流程

当用户在 App 中保存一条站点密码时，完整的数据流转如下。

```mermaid
sequenceDiagram
    actor User as 用户
    participant UI as App UI
    participant VC as VaultController
    participant VR as VaultRepository
    participant VCS as VaultCryptoService
    participant DB as SQLCipher Database

    User->>UI: 填写并保存站点密码
    UI->>VC: saveEntry(entry)
    VC->>VR: saveEntry(entry, dek)
    Note over VR: 提取敏感字段

    rect rgb(40, 50, 60)
        Note over VR,VCS: 加密过程
        VR->>VCS: encryptJson({username, password, website, notes}, dek)
        Note over VCS: 生成 12 字节随机 Nonce
        VCS->>VCS: AES-256-GCM 加密
        VCS-->>VR: EncryptedPayload{nonce, cipherText, mac}
    end

    Note over VR: site_name, category 等明文存储用于搜索

    VR->>DB: INSERT INTO encrypted_entries
    Note over DB: id (UUID, 明文)<br/>site_name (明文)<br/>category (明文)<br/>nonce (base64)<br/>cipher_text (base64)<br/>mac (base64)

    DB-->>VR: 写入成功
    VR-->>VC: 完成
    VC-->>UI: 刷新列表

    Note over User,DB: 敏感字段 username / password / website / notes 从未以明文落盘
```

### 加密细节

| 参数 | 值 | 说明 |
|------|-----|------|
| 算法 | AES-256-GCM | 提供机密性 + 完整性/认证 |
| 密钥 | DEK（256 位） | 存储在内存中的随机密钥 |
| Nonce | 12 字节随机数 | 每条记录独立生成，永不重用 |
| MAC | 16 字节 | GCM 认证标签，防止密文篡改 |
| 明文载荷 | `{"username","password","website","notes"}` | JSON 序列化后加密 |

---

## 4. 主密码解锁流程

用户通过输入主密码解锁保管库，获取 DEK 的过程。

```mermaid
sequenceDiagram
    actor User as 用户
    participant UI as UnlockScreen
    participant VC as VaultController
    participant VR as VaultRepository
    participant VCS as VaultCryptoService
    participant DB as SQLCipher Database

    User->>UI: 输入主密码
    UI->>VC: unlock(masterPassword)
    VC->>VR: unlockWithMasterPassword(masterPassword)

    rect rgb(40, 50, 60)
        Note over VR,DB: 第1步: 读取元数据
        VR->>DB: SELECT * FROM vault_metadata
        DB-->>VR: kdf_salt, wrapped_dek_nonce, wrapped_dek_cipher_text, wrapped_dek_mac
    end

    rect rgb(40, 50, 60)
        Note over VR,VCS: 第2步: 派生 KEK
        VR->>VCS: deriveKey(masterPassword, salt)
        Note over VCS: PBKDF2-HMAC-SHA256<br/>600,000 轮迭代<br/>salt 来自数据库
        VCS-->>VR: KEK (256位)
    end

    rect rgb(40, 50, 60)
        Note over VR,VCS: 第3步: 用 KEK 解包 DEK
        VR->>VCS: unwrapDek(wrappedPayload, kek)
        VCS->>VCS: AES-256-GCM 解密
        Note over VCS: GCM MAC 校验

        alt MAC 校验通过 (密码正确)
            VCS-->>VR: DEK (256位)
            VR-->>VC: DEK
            Note over VC: DEK 存入内存 (_dek)
            VC-->>UI: unlocked = true
            UI-->>User: 进入主页面
        else MAC 校验失败 (密码错误)
            VCS-->>VR: SecretBoxAuthenticationError
            VR-->>VC: VaultAuthException(incorrectPassword)
            VC-->>UI: 错误提示
            UI-->>User: 提示密码错误
        end
    end
```

### 关键设计点

- **主密码从不落盘**：没有任何地方存储主密码或其哈希值
- **密码正确性由 MAC 校验判定**：GCM 认证标签替代了传统的密码哈希比对
- **KEK 仅临时存在于函数局部变量**：`deriveKey` 的返回值使用后不持久化

---

## 5. 生物识别解锁流程

启用生物识别后，DEK 被直接存入操作系统安全存储，解锁时直接读取，全程不涉及主密码。

### 5.1 启用生物识别

```mermaid
sequenceDiagram
    actor User as 用户
    participant UI as SettingsScreen
    participant VC as VaultController
    participant VR as VaultRepository
    participant LA as LocalAuth (系统)
    participant BKS as BiometricVaultKeyStore
    participant SS as System Secure Storage

    User->>UI: 开启生物识别开关
    UI->>VC: enableBiometrics(dek)
    Note over VC: DEK 已在内存中

    VC->>VR: enableBiometrics(dek)

    rect rgb(40, 50, 60)
        Note over VR,LA: 第1步: 系统生物识别验证
        VR->>LA: authenticate(biometricOnly: true)
        LA->>User: 弹出指纹/Face ID 验证
        User-->>LA: 验证指纹/Face ID
        LA-->>VR: 验证成功
    end

    rect rgb(40, 50, 60)
        Note over VR,SS: 第2步: DEK 存入系统安全存储
        VR->>BKS: storeDek(dek)
        BKS->>SS: write(key: 'biometric_protected_dek', value: base64(DEK))
        Note over SS: Android: Android Keystore (TEE)<br/>enforceBiometrics: true<br/><br/>iOS: Keychain (Secure Enclave)<br/>accessControl: biometryCurrentSet
    end

    VR-->>VC: 启用成功
    VC-->>UI: 状态更新
```

### 5.2 生物识别解锁

```mermaid
sequenceDiagram
    actor User as 用户
    participant UI as UnlockScreen
    participant VC as VaultController
    participant VR as VaultRepository
    participant LA as LocalAuth (系统)
    participant BKS as BiometricVaultKeyStore
    participant SS as System Secure Storage

    User->>UI: 打开 App
    UI->>VC: unlock() (检测到生物识别已启用)
    VC->>VR: unlockWithBiometrics()

    rect rgb(40, 50, 60)
        Note over VR,LA: 第1步: 系统生物识别验证
        VR->>LA: authenticate(biometricOnly: true)
        LA->>User: 弹出指纹/Face ID 提示
        User-->>LA: 验证指纹/Face ID

        alt 验证成功
            LA-->>VR: true
        else 用户取消 / 验证失败
            LA-->>VR: false / Exception
            VR-->>VC: null
            VC-->>UI: 回退到主密码解锁
        end
    end

    rect rgb(40, 50, 60)
        Note over VR,SS: 第2步: 从系统安全存储读取 DEK
        VR->>BKS: readDek()
        BKS->>SS: read(key: 'biometric_protected_dek')
        Note over SS: OS 再次校验生物特征后解密<br/>(TEE / Secure Enclave 内部操作)
        SS-->>BKS: base64(DEK)
        BKS-->>VR: DEK (Uint8List)
    end

    VR-->>VC: DEK
    Note over VC: DEK 存入内存 (_dek)
    VC-->>UI: unlocked = true
    UI-->>User: 进入主页面
```

### 5.3 新旧存储迁移

```mermaid
flowchart TD
    A[用户请求生物识别解锁] --> B{biometricProtected 中有 DEK?}
    B -->|是| C[直接读取 DEK<br/>解锁完成]
    B -->|否| D{legacyMaterial 存在?}
    D -->|否| E[回退到主密码解锁]
    D -->|是| F[进行生物识别验证]
    F --> G{验证通过?}
    G -->|否| E
    G -->|是| H[从旧存储读取 wrappingKey + wrappedDek]
    H --> I[用 wrappingKey 解密 wrappedDek]
    I --> J[获得 DEK]
    J --> K[将 DEK 存入新存储<br/>biometricProtected]
    K --> L[删除旧存储数据]
    L --> C
```

### 新旧存储对比

| 维度 | 旧版（Legacy） | 新版（当前） |
|------|---------------|-------------|
| 存储内容 | DEK 被随机密钥包装 | DEK 直接存储 |
| 保护方式 | `flutter_secure_storage` 普通存储 | `flutter_secure_storage` + 生物识别保护 |
| Android 保护 | 无硬件绑定 | Android Keystore + enforceBiometrics |
| iOS 保护 | Keychain 无额外保护 | Keychain + biometryCurrentSet |

---

## 6. 数据库存储结构

数据库文件 `secure_vault.db` 包含以下四张表：

### 6.1 vault_metadata — 保管库元数据

| Key | Value | 是否密文 |
|-----|-------|---------|
| `schema_version` | `"1"` | 明文 |
| `kdf` | `"PBKDF2-HMAC-SHA256"` | 明文 |
| `kdf_iterations` | `"600000"` | 明文 |
| `kdf_salt` | base64(16字节随机Salt) | 明文 |
| `wrapped_dek_nonce` | base64(12字节GCM Nonce) | 密文载体 |
| `wrapped_dek_cipher_text` | base64(AES-GCM密文) | **密文** |
| `wrapped_dek_mac` | base64(16字节GCM MAC) | 密文载体 |
| `created_at` | ISO 8601 时间戳 | 明文 |

### 6.2 encrypted_entries — 加密的站点密码记录

| 列名 | 类型 | 内容 | 保护状态 |
|------|------|------|---------|
| `id` | TEXT | UUID | **明文** |
| `site_name` | TEXT | 站点名称 | **明文** |
| `normalized_site_name` | TEXT | 小写站点名（用于搜索） | **明文** |
| `category` | TEXT | 分类 | **明文** |
| `is_favorite` | INTEGER | 是否收藏 | **明文** |
| `strength_score` | INTEGER | 密码强度评分 | **明文** |
| `created_at` | TEXT | 创建时间 | **明文** |
| `updated_at` | TEXT | 更新时间 | **明文** |
| `nonce` | TEXT | GCM 12字节随机数 | 密文载体 |
| `cipher_text` | TEXT | AES-256-GCM 密文 | **密文** |
| `mac` | TEXT | GCM 16字节认证标签 | 密文载体 |

**cipher_text 解密后的 JSON 内容：**
```json
{
  "username": "...",
  "password": "...",
  "website": "...",
  "notes": "..."
}
```

### 6.3 app_settings — 应用设置

| Key | Value | 示例 |
|-----|-------|------|
| `biometric_enabled` | `"true"` / `"false"` | 明文 |
| `auto_lock_seconds` | 秒数 | `"300"` |

### 6.4 generator_preferences — 密码生成器偏好

存储密码生成器的用户偏好设置。

---

## 7. 安全性保障说明

### 7.1 算法保障

| 算法 | 参数 | 安全评级 | 说明 |
|------|------|---------|------|
| AES-256-GCM | 256位密钥 / 12字节Nonce / 16字节MAC | 高 | 无已知实用攻击，提供认证加密 |
| PBKDF2-HMAC-SHA256 | 600,000 轮迭代 / 256位输出 / 16字节Salt | 高 | 达到 OWASP 2023 推荐值，显著提高离线暴力破解成本 |
| 随机数生成 | `Random.secure()` | 高 | 使用平台加密安全随机源 |

### 7.2 设计保障

| 保障措施 | 说明 |
|---------|------|
| **主密码零落盘** | 主密码永不存储，无哈希、无明文残留 |
| **DEK 随机性** | 256 位加密安全随机数，不可预测 |
| **每记录独立 Nonce** | 每条站点记录使用独立的 12 字节随机 Nonce，无重用的密钥-明文对隐患 |
| **认证加密（AEAD）** | GCM 模式同时提供机密性和完整性保护，密文篡改会被检测到 |
| **自动锁定** | 默认 5 分钟无操作后清空内存中的 DEK，需重新解锁 |
| **密码修改低开销** | 修改主密码只需重新包装 DEK，无需重加密所有站点记录 |
| **备份排除** | Android 云备份和设备间迁移均排除数据库文件 |
| **保管库重置保护** | 清空保管库需通过生物识别验证 |

### 7.3 生物识别存储保障

| 平台 | 存储位置 | 安全机制 |
|------|---------|---------|
| Android | Android Keystore (TEE) | `enforceBiometrics: true`，密钥在 TrustZone 中，每次访问需生物识别 |
| iOS | Keychain (Secure Enclave) | `biometryCurrentSet`，生物特征变更后自动失效 |

### 7.4 解锁后内存保护

| 机制 | 说明 |
|------|------|
| DEK 存储 | 作为 `Uint8List` 持有，非 String（避免进入字符串常量池） |
| 锁定操作 | `lock()` 方法将 DEK 引用设为 `null`，依赖 GC 回收 |
| 自动锁定 | 5 分钟空闲超时，通过 Pointer/Signal 事件检测交互活动 |

---

## 8. 攻击面分析

### 8.1 数据库文件被获取

**攻击路径**：攻击者获取 `secure_vault.db` 文件

> 注意：数据库文件本身已使用 SQLCipher 全库加密，加密密钥存储在系统安全存储中。攻击者需要同时获取数据库文件和设备安全存储中的数据库密钥才能读取内容。

**可获取的信息（假设攻击者已突破 SQLCipher）：**

| 信息类型 | 是否泄露 | 风险 |
|---------|---------|------|
| 站点密码（username / password / website / notes） | **不直接泄露**（AES-256-GCM 加密） | 低 |
| 站点名称列表 | 可见（SQLite 表内明文） | 中等 |
| 站点分类 | 可见（SQLite 表内明文） | 中等 |
| 密码强度评分 | 可见（SQLite 表内明文） | 低 |
| 加密参数（KDF、迭代次数、Salt） | 可见（SQLite 表内明文） | 中等（辅助攻击） |

**进一步破解可能性：**

- AES-256-GCM 在数学上无法直接破解
- **唯一可行路径：离线暴力破解主密码**
  - 攻击者可利用 Salt + 迭代次数 等信息，在本地高速尝试主密码
  - 破解时间取决于主密码强度（见下表）

| 主密码类型 | 示例 | 单 GPU 破解时间 |
|-----------|------|----------------|
| 弱密码（字典可及） | `Password1234!` | **秒级 ~ 小时级** |
| 中等密码 | 10 位随机混合字符 | **数十年** |
| 强密码 | 16 位随机混合字符 / 6词随机短语 | **不可行** |

### 8.2 Root / 越狱设备

| 攻击方式 | 可行性 | 说明 |
|---------|-------|------|
| 绕过系统安全存储直接读 DEK | **极难** | TEE / Secure Enclave 是独立硬件安全域，Root/越狱仅获取内核权限，无法攻破 |
| 内存转储 | **可行** | 用户解锁后 DEK 以明文存在于进程内存，Root 权限可 dump |
| 方法 Hook | **可行（越狱）** | 动态注入 hook `readDek()` 等方法截获返回值 |

### 8.3 设备备份泄露

| 平台 | 风险 | 说明 |
|------|------|------|
| Android 云备份 | 低 | `backup_rules.xml` 已排除数据库和 secure storage 文件 |
| Android 设备间迁移 | 低 | `data_extraction_rules.xml` 已排除 |
| iOS iTunes 备份 | 取决于备份加密 | 未加密的 iTunes 备份可能包含 App 沙箱数据 |

---

## 9. 导出与备份安全

### 9.1 导出格式（v2 加密格式）

导出文件采用全加密 payload 设计，不暴露任何明文用户数据：

```json
{
  "format": "secure-vault-export-v2",
  "kdf": "PBKDF2-HMAC-SHA256",
  "kdf_iterations": 600000,
  "kdf_salt": "<base64>",
  "wrapped_dek_nonce": "<base64>",
  "wrapped_dek_cipher_text": "<base64>",
  "wrapped_dek_mac": "<base64>",
  "payload": {
    "nonce": "<base64>",
    "cipherText": "<base64>",
    "mac": "<base64>"
  }
}
```

**可见信息**（公开参数，不含用户数据）：
- KDF 算法名称和迭代次数
- KDF 盐值（随机值）
- 被 KEK 包裹的 DEK 密文

**加密保护的 payload 内容**（需主密码解密）：
- 所有条目完整数据（站点名称、用户名、密码、网址、备注、分类等）
- 用户偏好设置（自动锁定时间等）
- 导出时间戳

### 9.2 导入流程

导入时需提供导出文件对应的主密码：

1. 解析导出 JSON，提取 KDF 参数和密钥包裹材料
2. 用主密码 + Salt 通过 PBKDF2 派生 KEK
3. 用 KEK 解包 DEK（密码错误时 MAC 校验失败）
4. 用 DEK 解密 payload，获取明文条目和设置
5. 清空当前数据库，恢复元数据和加密条目
6. 自动关闭生物识别（设备相关，不可迁移）

### 9.3 安全保障

| 保障措施 | 说明 |
|---------|------|
| **无明文用户数据** | 导出 JSON 中不含任何站点名称、分类、时间戳等明文信息 |
| **AES-256-GCM 加密** | 整个 payload 使用 DEK 加密，提供机密性 + 完整性 |
| **主密码保护** | 导入必须提供正确的主密码才能解密 payload |
| **排除设备数据** | 不导出生物识别设置、密码生成器偏好等设备相关数据 |
| **Android 备份排除** | 自动备份已显式排除数据库与安全存储文件 |

---

## 10. 改进建议

1. **元数据加密**：`site_name` 和 `category` 在数据库中仍为明文（用于搜索排序），可考虑盲索引或可搜索加密方案
2. **迁移至 Argon2id**：虽然 PBKDF2 迭代已达 OWASP 推荐值，Argon2id 提供更强的 GPU/ASIC 抗性
3. **主密码黑名单检查**：当前强度评估仅检查长度和字符类型，不防字典攻击（如 `Password1234!` 可通过校验）
4. **iOS 文件保护**：配置 `NSFileProtectionComplete`，确保数据库文件在锁屏状态下不可访问
5. **内存中 DEK 保护**：考虑使用 `dart:ffi` 调用平台加密 API，将 DEK 置于不可交换的内存区域
