# 后量子账户跨仓库接口草案

2027-01-02，A8 任务 1–3。接口顺序见 `plans/A8-cross-repo-interfaces.md:13-24`。
后续保留原文，在对应节末追加“修订 YYYY-MM-DD”，写明改动、原因和新做法。

## 1. 参数表

上游列记录 lean-sphincs 和 EIP-8141 截至 2027-01-02 的参数。
原型列用于复现现有测试。表中名称供本文引用，只有部分名称也是合约常量。

| 参数 | 含义 | 原型 | 上游 |
|---|---|---|---|
| `SIG_LEN` | leanSPHINCS 签名，不含公钥 | 5,646 B | 6,772 B |
| `PK_LEN` | 完整公钥 | 36 B | 40 B |
| `MSG_LEN` | 签名器接收的消息 | 36 B | 40 B |
| `MAX_SIGS_PER_KEY` | 每钥签名次数上限 | 340,000 | 130,687 |
| `KEY_ID_MODE` | 可切换的钥匙标识形式 | `HASH`，即 `keccak256(P \|\| root)` | 未定（B2），`HASH` 或 `PUBLIC_KEY`（公钥本身） |
| `BLOB_LEN` | 按原型拼接时的 `PK_LEN + SIG_LEN` | 5,682 B | 沿用该拼法时为 6,812 B，非上游账户格式约定 |

原型依据为 `src/pq/LeanSphincsKeyVerifier.sol:10-21,35-40,50-65`。每钥上限见
`02-design.md:104,116`。切换 `KEY_ID_MODE` 是草案预留的选择。现有工厂和验证器都用
`bytes32 keyId`，无法直接装入完整公钥。选用 `PUBLIC_KEY` 时须重新约定接口和建户盐的编码。

下表只描述本地编码。长度指字段本身，不含外层 ABI 的偏移、长度字和填充。

| 参数 | 原型值 | 用途 |
|---|---|---|
| `PK_PART_LEN` | 18 B | `P`、`root` 各自的长度 |
| `WORD_LEN` | 32 B | `bytes32`、`uint256` 和 ABI 字长 |
| `HASH_LEN`、`KEY_ID_LEN` | 各 32 B | 账户摘要和哈希形式的钥匙标识 |
| `MSG_TAIL_LEN` | 4 B | `MSG_LEN - HASH_LEN`，消息末尾补零 |
| `ADDR_LEN` | 20 B | `address` 在 `abi.encodePacked` 中的长度 |
| `SALT_TAG_LEN` | 13 B | 工厂盐前缀 `"PQ_ACCOUNT_V1"` |
| `VERIFY_RET_LEN` | 64 B | 验证器返回的 `(ok, nextKey)` 的 ABI 总长 |

公共内存池约束和测量值分列如下。设计文档未给出上游新参数下的 gas 实测值。

| 参数 | 原型或当前约束 | 上游变化或适用范围 |
|---|---|---|
| `MAX_USEROP_BYTES` | 8,192 B，含等号 | 整笔 UserOp，按 `02-design.md:94-101` 的 ERC-7562 口径 |
| `VALIDATION_GAS_CEILING` | 500,000 gas，不含等号 | 同上，验证阶段 |
| `SINGLE_OP_BYTES` | 6,304 B | 上游提案估算 7,424 B |
| `SINGLE_OP_REMAINING` | 1,888 B | 上游估算 768 B，按 `MAX_USEROP_BYTES - SINGLE_OP_BYTES` 计算 |
| `DOUBLE_OP_BYTES` | 12,000 B | 原型双签样例 |
| `CREATE_GAS` | 892,831 gas | 克隆账户并部署守卫 |
| `GUARD_CODE_GAS` | 687,600 gas | 已计入 `CREATE_GAS` 的守卫代码存储开销 |
| `VERIFY_GAS` | 96,016 gas | 单独调用适配器 |
| `HANDLE_OPS_GAS` | 311,349 gas | 带签名的整笔 `handleOps` |
| `E2E_VERIFICATION_GAS_LIMIT` | 1,000,000 gas | 仅为测试中 `accountGasLimits` 的验证部分 |
| `E2E_CALL_GAS_LIMIT`、`E2E_PRE_VERIFICATION_GAS` | 200,000 gas、50,000 gas | 同一测试的调用部分和 `preVerificationGas` |

测量值和上游尺寸估算见 `02-design.md:98-104,167-168`。测试设置见
`test/pq/PQAccountLeanSphincsE2E.t.sol:32-39`。样例大小会随调用内容变化。

## 2. EntryPoint 版本和 `userOpHash` 的算法

待定，等 A6 确认公共 bundler 支持的 EntryPoint 版本。

## 3. 账户签名的编码

只有账户指定的 EntryPoint 能调用 `validateUserOp`。账户将
`(rootKeyId, userOpHash, userOp.signature)` 原样传给 `rootVerifier` 的 `IKeyVerifier.verify`。
下表适用于建户时选用 `LeanSphincsKeyVerifier` 的账户。
见 `src/pq/PQAccount.sol:83-86,151-175`、`src/pq/IKeyVerifier.sol:7-11`。

`userOp.signature` 是 `bytes`，内容为 `P || root || sig`。偏移从内容首字节起算，区间左闭右开。
没有算法前缀、独立的 `keyId`、消息或字段间填充。

| 字段 | 偏移区间 | 类型和长度 | 谁产生 | 谁检查 |
|---|---|---|---|---|
| `P` | `[0, PK_PART_LEN)` | 原始字节，`PK_PART_LEN` | 建钥方，取自公钥前半段 | 适配器连同 `root` 核对公钥哈希，再交给 `LeanSphincs.verify` |
| `root` | `[PK_PART_LEN, PK_LEN)` | 原始字节，`PK_PART_LEN` | 建钥方，取自公钥后半段 | 适配器连同 `P` 核对公钥哈希，再交给 `LeanSphincs.verify` |
| `sig` | `[PK_LEN, BLOB_LEN)` | 原始字节，`SIG_LEN` | 签名方对下述消息签名 | 适配器检查总长，`LeanSphincs.verify` 验签 |

适配器的形参 `sig` 指整个 `userOp.signature`。它要求总长恰为 `BLOB_LEN`，
且 `keccak256(sig[:PK_LEN]) == keyId`。适配器把公钥各段左对齐放入
`bytes32` 并清零低位，调用 `verifier.verify(P, root, hash, bytes32(0), sig[PK_LEN:])`。
签名方使用的消息为 `userOpHash || zeroes(MSG_TAIL_LEN)`，其中 `userOpHash` 长 `HASH_LEN`。
验证时 `m0 = userOpHash`，`m1 = bytes32(0)`，仅取 `m1` 高位的消息尾部。
见 `src/pq/LeanSphincsKeyVerifier.sol:10-27,50-69`。

账户只接受成功的 `staticcall`，返回数据须恰为 `VERIFY_RET_LEN`，解码后
`ok == 1 && nextKey == bytes32(0)`。验签失败返回 `SIG_VALIDATION_FAILED`，通过则按需补款并返回 `0`。
见 `src/pq/PQAccount.sol:148-175`。

测试向量由离线参考签名器生成。按表切开 `E2EFixture.blob()`，公钥前缀的哈希对应
`E2EFixture.KEY_ID`，余下签名对应补零后的 `E2EFixture.USER_OP_HASH`。
测试用该标识建户，断言 `entryPoint.getUserOpHash(_op())` 与夹具一致，再直接把
`blob()` 赋给 `op.signature`。改动签名或更换转账内容的用例都要求验签失败。
见 `test/pq/fixtures/E2EFixture.sol:4-12`、`test/pq/PQAccountLeanSphincsE2E.t.sol:23-39,50-84`。

## 4. 按钥匙引用建户

`createAccount` 和 `getAddress` 共用下列入参顺序，都返回 `address`（`ADDR_LEN`）。
长度列按工厂计算盐时的紧凑编码填写。见 `src/pq/PQAccountFactory.sol:28-72`。

| 入参 | 类型 | 长度 | 来源 | 检查或用途 |
|---|---|---|---|---|
| `verifier` | `address` | `ADDR_LEN` | 调用方提供适配器地址 | 账户初始化时要求非零且有代码，写入 `rootVerifier` |
| `keyId` | `bytes32` | `KEY_ID_LEN` | 建钥所得公钥按 `KEY_ID_MODE` 取标识 | 初始化时仅要求非零，写入 `rootKeyId`。验签时适配器才核对公钥 |
| `dailyLimit` | `uint256` | `WORD_LEN` | 调用方提供 ETH 日限额，单位 wei | 工厂计入盐，账户传给守卫构造函数 |
| `minDailyLimit` | `uint256` | `WORD_LEN` | 调用方提供下调日限额时的下限，单位 wei | 工厂计入盐，账户传给守卫构造函数 |
| `salt` | `uint256` | `WORD_LEN` | 用户选定 | 工厂与其余参数一起计算 `cloneSalt` |

工厂用下式把用户的 `salt` 转为 CREATE2 使用的 `cloneSalt`。固定前缀长 `SALT_TAG_LEN`，
结果长 `HASH_LEN`。

```solidity
keccak256(abi.encodePacked("PQ_ACCOUNT_V1", verifier, keyId, dailyLimit, minDailyLimit, salt))
```

`getAddress` 只调用 `Clones.predictDeterministicAddress(implementation, cloneSalt)`，不检查钥匙。
`createAccount` 先做相同预测，地址已有代码就直接返回。否则调用
`Clones.cloneDeterministic(implementation, cloneSalt)`，随即调用
`initialize(verifier, keyId, dailyLimit, minDailyLimit)`，再发出 `AccountCreated`。
见 `src/pq/PQAccountFactory.sol:40-60`、`src/pq/PQAccount.sol:119-144`。

SDK 必须取得匹配的 `(verifier, keyId)`。KMS 建钥响应格式及验证器地址的提供方，原型未定义。
建议 KMS 返回公钥 `P || root` 和 `keyId`，SDK 按 `KEY_ID_MODE` 复核，并从目标链部署配置取得
`verifier`。若 SDK 没有该配置，建议 KMS 同时返回目标链的适配器地址。
测试中传入的是适配器地址和夹具标识，见 `test/pq/PQAccountLeanSphincsE2E.t.sol:23-28`。

守卫初始化参数：待定，等 A5。以上仅记录原型 ABI。

## 5. 用户到 TEE 的认证

设计要求设备对完整操作做 HMAC，TEE 内核验通过后才签名，保留 passkey 断言作为第二因素。
仅绑定随机数的过渡模式没有绑定操作内容。见 `02-design.md:33-34,42-46,72`。
请求的规范编码、HMAC 字段清单和防重放流程，原型未定义（`00-migration-plan.md:274`）。

建议对 UserOp 采用以下授权输入。设备和 TEE 分别从同一笔操作生成编码。

```text
unsignedOp = PackedUserOperation(sender, nonce, initCode, callData, accountGasLimits,
                                 preVerificationGas, gasFees, paymasterAndData, signature = 0x)
authorised = abi.encode("PQAccount.UserOp", chainId, entryPoint, verifier, keyId, unsignedOp, challenge)
tag = HMAC(sharedKey, authorised)
```

建议按以下规则生成和核验请求。

- 设备用 `uint256 chainId`、`address entryPoint`、`address verifier`、`bytes32 keyId`、
  完整的 `unsignedOp` 和 TEE 发出的 `bytes challenge` 计算 `tag`。固定用途串也在覆盖范围内。
  `sender` 指定账户，`callData` 保留原始字节，费用、gas、建户和代付数据都参与认证。
  待生成的账户签名置空，`tag` 在编码外传送。
- TEE 核对链、入口、账户与钥匙的绑定，重新编码并核验 HMAC。核验通过后，按 A6 确定的算法
  从已授权的操作重算 `userOpHash`，按第 3 节构造签名消息，不直接采用主机另传的摘要。
- TEE 为该账户和钥匙签发有时效的挑战，拒绝不匹配、过期或已使用的挑战。
  核验通过后，在签名前原子地将挑战标为已用。重试须重新申请挑战并计算 HMAC。
  `nonce` 参与操作授权，`challenge` 用于拦截同一请求在 TEE 端的重放。

对称密钥来源：待定，等 A2。

## 6. `isValidOwnerAuth` 的替代

待定，等 A7 确认 DVT 是否参与授权。

## 7. ERC-1271 的后量子形式

ERC-1271 入口和返回约定，原型未定义（`00-migration-plan.md:276`）。
账户已有的验签函数是 `_verify(bytes32 keyId, bytes32 hash, bytes calldata sig)`，
见 `src/pq/PQAccount.sol:167-176`、`src/pq/IKeyVerifier.sol:7-11`。

建议仅复用验签部分。调用方提交 `bytes32 hash`（`HASH_LEN`）和签名方生成的
`bytes signature`（`BLOB_LEN`）。账户按授权规则选定钥匙，用传入的 `hash` 替换第 3 节的
`userOpHash`，按同样的补零方式、字段顺序和返回条件验签。只有 `_verify` 返回
`true` 才认定签名有效。签名里附带的公钥须与选定的钥匙标识匹配。

谁可以代表账户签名、是否每次都要经 TEE 授权：待定，等 A4、A7。

## 8. 尺寸和 gas 上限

设计要求整笔 UserOp 的大小 `<= MAX_USEROP_BYTES`，验证阶段 gas
`< VALIDATION_GAS_CEILING`。公共 bundler 是否逐条执行尚未核实。
SDK 和 bundler 的具体检查步骤、整笔 UserOp 的计长算法，原型未定义。
见 `02-design.md:94-104`、`00-migration-plan.md:277`。

| 参与方 | 步骤 | 检查 |
|---|---|---|
| SDK（建议） | 请求签名前 | 按 `BLOB_LEN` 为签名预留空间，带入实际建户、调用和代付数据，估算整笔大小和验证 gas。超出约束就停止组装 |
| SDK（建议） | 收到签名后、提交前 | 核对 `BLOB_LEN`，用最终编码复查 `MAX_USEROP_BYTES`，模拟验证并复查 `VALIDATION_GAS_CEILING` |
| bundler（建议） | 收到操作后、入池前 | 独立按与 SDK 相同的口径核算整笔大小，模拟验证阶段并检查 gas。任一条件不满足就拒收 |
| 合约（原型） | `validateUserOp` 调用适配器时 | 适配器检查 `BLOB_LEN`，账户检查 `VERIFY_RET_LEN`。所列账户和适配器代码未检查整笔大小或验证阶段 gas 上限（`src/pq/PQAccount.sol:151-175`、`src/pq/LeanSphincsKeyVerifier.sol:50-69`） |

单签样例占 `SINGLE_OP_BYTES`，余量为 `SINGLE_OP_REMAINING`。双签样例
`DOUBLE_OP_BYTES` 超过 `MAX_USEROP_BYTES`，设计要求分笔确认。原型的换钥证明由
`confirmRootKeyRotation` 单独接收（`src/pq/PQAccount.sol:233-241`）。

原型建户的 `CREATE_GAS` 超过 `VALIDATION_GAS_CEILING`，仅 `GUARD_CODE_GAS` 已超过该值。
按现有守卫部署方式，设计要求单独建户，不能把建户放入 `initCode`。
`VERIFY_GAS` 仅覆盖适配器，`HANDLE_OPS_GAS` 覆盖整笔调用，两者都不能代替验证阶段的测量。
E2E 设置的 `E2E_VERIFICATION_GAS_LIMIT` 高于公共内存池约束。测试记录的是
`handleOps` 调用的 gas 差值和外层 calldata 长度，不能据此认定已通过入池检查。
见 `test/pq/PQAccountLeanSphincsE2E.t.sol:32-48,57-65`。

每钥次数由 TEE 计数，重试和未出签的请求也计入 `MAX_SIGS_PER_KEY`。部分设备缺少防回滚计数器
（`02-design.md:116`）。建议 TEE 在处理签名请求时检查并记账，达到上限后拒绝继续签名。
