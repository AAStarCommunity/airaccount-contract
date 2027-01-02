# A1 盘点：KMS 里经 passkey 授权的 TA 命令

A1 任务 2、4 的产出。只读核对 AirAccount 仓库 `origin/main`（`2145264`，2027-01-02），没有在真机或线上验证。由 grok 起草；另有一个 Opus 子 agent 独立读同一份代码作交叉核对，两份在命令表和随机数处理上一致。Claude 逐行复核了其中五处（`main.rs` 1108–1142、1260–1284、1385–1408、1722–1742、2146–2172 及 `ta_client.rs` 573–583），其余行号未逐条复核。结论和任务调整见 `A1-kms-auth-binding.md` 的修订小段。

以下为盘点原文。

只读 `kms/ta/src/main.rs`、`kms/ta/src/wallet.rs`、`kms/ta/src/eip712.rs`、`kms/proto/src/lib.rs`、`kms/proto/src/in_out.rs`、`kms/host/src/api_server.rs`、`kms/host/src/ta_client.rs`（分发入口）、`kms/host/src/db.rs`（host challenge 表）、`kms/host/Cargo.toml` / `kms/ta/Cargo.toml`（`strict-challenge` feature 声明）。命令号来自 `kms/proto/src/lib.rs` 的 `Command`（25–98 行）及同文件测试 `command_to_u32`（122–155 行）。`handle_invoke` 分发在 `kms/ta/src/main.rs:2733–2769`。

`verify_passkey_for_wallet` 的第三参即 `expected_payload`（`kms/ta/src/main.rs:879–886`）。有 `client_data_json` 时，challenge 必须等于 `SHA-256(nonce || payload)`（`Some`）或等于 `nonce`（`None`）（`1111–1142`）。下文「已覆盖」表示：影响该命令效果的请求字段都进入了这个 32 字节。按代码，没有一条命令达到已覆盖。

## 表 A — 校验 passkey 断言，或用用户凭证授权

| 命令 | handler | `expected_payload` | 影响效果的请求字段 | 不在 `expected_payload` 里的字段 | 判决 |
|---|---|---|---|---|---|
| `RemoveWallet` = 1 | `remove_wallet` `kms/ta/src/main.rs:1344`；调用 `1358` | `None`（`1358`） | `wallet_id`：按它加载并 `delete_entry`（`1353–1367`） | `wallet_id`。nonce 表用 `wallet.get_id()` 做键（`966`，`get_id` 在 `kms/ta/src/wallet.rs:130–131`），不写入 commitment | 未覆盖(None) |
| `DeriveAddress` = 2 | `derive_address` `1410`；调用 `1412` | `None`（`1412`） | `wallet_id` 选钱包；`hd_path` 传给 `wallet.derive_address`（`1413`） | `wallet_id`、`hd_path` | 未覆盖(None) |
| `SignTransaction` = 3 | `sign_transaction` `1420`；调用 `1425` | `Some(&tx_hash)`，`tx_hash = Wallet::tx_signing_hash(&input.transaction)`（`1424–1425`）。`tx_signing_hash` 把 `chain_id, nonce, gas_price, gas, to, value, data` 放进 legacy tx 再 `.hash()`（`kms/ta/src/wallet.rs:230–240`）。`sign_transaction` 用同一组字段签名（`206–224`） | 上述 transaction 字段决定被签摘要；`hd_path` 决定用哪把私钥（`207`）；`wallet_id` 选种子 | `wallet_id`、`hd_path`。transaction 字段在 `tx_hash` 内 | 部分覆盖 |
| `SignMessage` = 4 | `sign_message` `1430`；调用 `1435` | `Some(&msg_hash)`，`msg_hash = keccak256(input.message)` 的前 32 字节（`1433–1435`）。`Wallet::sign_message` 签的是同一个 `keccak_hash_to_bytes(message)`（`kms/ta/src/wallet.rs:243–253`） | `message` 决定摘要；`hd_path` 选私钥；`wallet_id` 选种子 | `wallet_id`、`hd_path` | 部分覆盖 |
| `SignHash` = 5 | `sign_hash` `1440`；调用 `1445` | `Some(&input.hash)`（`1445`）。`Wallet::sign_hash` 对 `&input.hash` 做 ECDSA（`kms/ta/src/wallet.rs:265–271`） | `hash` 是被签摘要；`hd_path` 选私钥；`wallet_id` 选种子 | `wallet_id`、`hd_path` | 部分覆盖 |
| `ExportPrivateKey` = 7，仅 `--features export-secrets` 且 `passkey_assertion.is_some()` | `export_private_key` `1688`；调用 `1700` | `None`（`1700`） | `wallet_id` 选钱包；`derivation_path` 传给 `wallet.export_private_key`（`1705`） | `wallet_id`、`derivation_path` | 未覆盖(None) |
| `RegisterPasskeyTa` = 10 | `register_passkey_ta` `1722`；调用 `1739` | `None`（`1739`） | `wallet_id` 选钱包；通过后 `wallet.set_passkey(input.passkey_pubkey.clone())`（`1740`）并 `save_wallet`（`1745`） | `wallet_id`、`passkey_pubkey`（新公钥不进入 commitment） | 未覆盖(None) |
| `CreateAgentKey` = 11 | `create_agent_key` `1814`；调用 `1838` | `Some(&mint_digest)`（`1833–1838`）。`is_refresh == false`：`mint_label_digest(&input.wallet_id, &input.label, b"AA-AGENT-MINT-v2")` = `SHA-256(tag \|\| wallet_id.as_bytes() \|\| SHA-256(label.as_bytes()))`（`2610–2616`）。`is_refresh == true`：`agent_refresh_digest` = `SHA-256(b"AA-AGENT-REFRESH-v2" \|\| wallet_id.as_bytes() \|\| agent_index.to_be_bytes())`（`2625–2631`） | 两条分支都把 `subject`、`agent_index`、`ttl_secs` 写进 JWT（`1841–1866`）；`agent_index` 还决定派生路径 `m/44'/60'/0'/1/{agent_index}`（`1789–1790`、`1847`）。CREATE 的 `label` 只出现在 digest 里，不进入 JWT。`is_refresh` 选择哪条 digest，客户端签过的 commitment 对不上另一条分支（`1827–1829`） | CREATE：`agent_index`、`subject`、`ttl_secs`（注释写明这三项不绑定，`1831–1832`）。REFRESH：`subject`、`ttl_secs`。`label` 在 REFRESH 分支不被读取 | 部分覆盖 |
| `CreateP256SessionKey` = 18 | `create_p256_session_key` `2063`；调用 `2083–2087` | `Some(&mint_label_digest(&input.wallet_id, &input.label, b"AA-P256-SESSION-MINT-v2"))`（`2086`），字节布局同 `2610–2616` | `session_index` 决定存储 id `p256sk_{wallet}_{session_index}`（`484–485`、`2108–2109`）和 JWT 里的 `agent_index` 字段（`2126–2131`）；`subject`、`ttl_secs` 进入 JWT（`2089–2131`）；密钥对在 TA 内 `p256_gen_keypair` 生成（`2095–2099`），不是请求字段。`label` 只在 digest 里 | `session_index`、`subject`、`ttl_secs`（注释 `2080–2082`） | 部分覆盖 |
| `SignTypedData` = 17，passkey 臂：`passkey_assertion = Some` 且 `jwt_kid = None` | `sign_typed_data` `2335`；调用 `2360` | `Some(&digest)`，`digest = eip712::eip712_digest(&input.domain, primary_type_def, &input.message)`（`2346–2351`、`2360`）。`eip712_digest` 只接收 domain、名字等于 `primary_type` 的那一条 `Eip712TypeDef`、以及 `message`（`kms/ta/src/eip712.rs:171–183`） | `domain`、`primary_type`、匹配到的 type def、`message` 决定摘要；`hd_path` 选私钥（`2402`）；`wallet_id` 选种子。`types` 里其余未传给 `eip712_digest` 的条目不参与这次调用 | `wallet_id`、`hd_path` | 部分覆盖 |
| `SignGrantSession` = 21 | `sign_grant_session` `2634`；调用 `2641` | `Some(&final_hash)`（`2638–2641`）。`final_hash = eip191_hash(&build_grant_session_inner(input))`。inner 吃 `chain_id, verifying_contract, account, session_key, expiry, contract_scope, selector_scope, velocity_limit, velocity_window, call_targets, selector_allowlist, nonce` 加常量 `"GRANT_SESSION_V2"`（`2490–2534`）；外层是 `"\x19Ethereum Signed Message:\n32" \|\| inner` 的 keccak（`2594–2598`） | 上列 grant 字段决定被签摘要；`hd_path` 选私钥（`2643`）；`wallet_id` 选种子 | `wallet_id`、`hd_path` | 部分覆盖 |
| `SignP256GrantSession` = 22 | `sign_p256_grant_session` `2657`；调用 `2664` | `Some(&final_hash)`（`2661–2664`）。inner 同上，但 `session_key` 换成 `key_x, key_y`，常量是 `"GRANT_P256_SESSION_V2"`（`2544–2590`） | 同左列字段；`hd_path` 选私钥（`2666`）；`wallet_id` 选种子 | `wallet_id`、`hd_path` | 部分覆盖 |

`passkey_assertion` 是门槛，不改变签出来的字节或写入的业务字段，上表不把它算进「影响效果的字段」。

同一命令的非 passkey 臂见下表：`ExportPrivateKey` 无断言、`SignTypedData` 的 JWT 臂。

## 表 B — 动到 TA 内密钥、且该路径不校验 passkey

TA 命令本身不看 HTTP API key。下表「谁授权」先写 TA 里实际检查了什么，再写 host 在调用前做的检查。

| 命令 | handler | 谁授权 |
|---|---|---|
| `CreateWallet` = 0 | `create_wallet` `1260`。不调用 `verify_passkey_for_wallet`。把 `input.passkey_pubkey` 存进钱包（`1284`）；`entropy_seed = Some` 时用 CA 给的种子，否则 `Wallet::new()`（`1274–1282`） | TA 内无断言。host `CreateKey` 在登记 passkey 之前创建钱包；本清单没有把 host 的注册流程逐行展开。TA 侧没找到对 `passkey_pubkey` 的签名证明 |
| `DeriveAddressAuto` = 6 | `derive_address_auto` `1638`。无 `passkey_assertion` 字段（`kms/proto/src/in_out.rs:158–160`）。`increment_address_index` 后按 `m/44'/60'/0'/0/{index}` 派生并 `save_wallet`（`1658–1667`） | TA 内无鉴权。函数上方注释写明调用发生在创建之后、当时没有断言（`1626–1637`） |
| `ExportPrivateKey` = 7，生产构建 | `#[cfg(not(feature = "export-secrets"))]` `1679–1683`，直接 `Err("ExportPrivateKey is disabled in production TA builds")` | 不导出。无 passkey 检查 |
| `ExportPrivateKey` = 7，`export-secrets` 且断言为 `None` | `1699–1703`：`passkey_assertion.is_some()` 才验证，否则打印 `dev admin mode` 后仍然 `export_private_key`（`1705`） | 该分支不经 passkey |
| `VerifyPasskey` = 8 | 分发处 `bail!`（`2742–2745`）。`verify_passkey`（`1713–1719`）会返回 `valid: true`，但标了 `#[allow(dead_code)]`，`handle_invoke` 不调用它 | 命令被拒绝。stub 本身不验证签名 |
| `WarmupCache` = 9 | `warmup_cache` `1752–1758`。`load_wallet_cached` 后只返回 `cached` 和 `cache_size` | TA 内无鉴权。不返回私钥。输入只有 `wallet_id`（`in_out.rs:224–226`） |
| `SignAgentUserOp` = 12 | `sign_agent_user_op` `1879`。无 passkey。先 `jwt_hmac_verify`（`1888–1896`），再 `verify_jwt_wallet_claims` 核对 JWT 里的 `wallet_id`、`agent_index`、`exp/iat`（`1900`、`2000–2060`），然后用 `m/44'/60'/0'/1/{agent_index}` 的私钥签 EIP-191(`user_op_hash`)（`1903–1916`）。`account_address` 只拼进 106 字节输出（`1922–1924`），不参与摘要 | TA 内是 JWT HMAC + claim 绑定，不是 passkey。`user_op_hash` 与 `account_address` 不在任何 passkey commitment 里 |
| `JwtHmacVerify` = 14 | `jwt_hmac_verify` `2680–2693`。用存储的 HMAC secret 对 `message` 验证 `expected_hmac` | TA 内无 passkey。知道 kid 对应 secret 才能得到 `valid: true`。它不签名，但给上面的 JWT 路径当门 |
| `JwtRotateSecret` = 15 | `jwt_rotate_secret` `2696–2719`。`force == false` 且没有 current 时初始化，否则 `store.rotate(input.force)` | TA 内无鉴权。host 侧没找到对外 HTTP 路由；`api_server.rs:7056–7063` 的后台任务每 24 小时调用 `jwt_rotate_secret(false)` |
| `SignTypedData` = 17，JWT 臂：`passkey_assertion = None` 且 `jwt_kid = Some` | `2362–2391`。`jwt_hmac_verify` 之后 `jwt_parse_claims`，要求 JWT 的 `wallet_id` 等于请求，且 `hd_path == format!("m/44'/60'/0'/1/{}", jwt_agent_index)` | JWT HMAC + path 绑定。这条臂不调用 `verify_passkey_for_wallet`。两臂都缺或都在则拒绝（`2393–2398`） |
| `SignP256UserOp` = 19 | `sign_p256_user_op` `2146`。`jwt_hmac_verify`（`2157–2165`）后按 `(wallet_id, session_index)` 加载 P-256 私钥（`2169`），签 EIP-191(`user_op_hash`)（`2183–2198`）。`account_address` 只写入 149 字节输出（`2207–2209`） | TA 内只验 JWT HMAC。没找到对 JWT claim 与 `wallet_id` / `session_index` 的比对（对比 `sign_agent_user_op` 的 `1900` 行）。不经 passkey |
| `DeleteP256SessionKey` = 20 | `delete_p256_session_key` `2312–2332`。按 `p256sk_{wallet_id}_{session_index}` 删除，没有断言参数（`in_out.rs:516–518`） | TA 内无鉴权 |
| `ForceRemoveWallet` = 23 | `force_remove_wallet` `1385–1407`。不调用 `verify_passkey_for_wallet`。`1396–1403` 的 `if let Some(pk)` 体内只有注释，没有 `return Err`，因此公钥是合法 P-256 点时也会 `delete_entry`（`1405`） | TA 内无 passkey。host `delete_key` 仅在判定 gap key 时调用（`api_server.rs:2233–2246`）。TA 不重复做这个判定 |
| `BlsGenKey` = 27 | `bls_gen_key` `1454`。注释写「无 passkey 门」（`1453`）。TEE RNG 生成并 `db.put`（`1467–1477`） | TA 内无 passkey。host `bls_gen_handler` 要求 `KMS_BLS_PROVISIONING=1`，并走 `check_signer_token`（`6107–6122`、`6086–6104`）。token 未设置时 `check_signer_token` 返回 `Ok(())`（`6102–6103`） |
| `BlsSign` = 28 | `bls_sign` `1485–1494`。按 `key_id` 取出密封私钥，签 `input.message` | TA 内无 passkey。host `bls_sign_handler` 调用 `check_signer_token`（`6164–6169`），规则同上 |
| `BlsPubKey` = 29 | `bls_pubkey` `1514–1521`。只返回已存公钥 | TA 内无鉴权 |
| `KeeperGenKey` = 30 | `keeper_gen_key` `1550`。注释写授权在 host provisioning-gate + `X-Signer-Token`（`1549`） | TA 内无 passkey。host `keeper_gen_handler`：`KMS_KEEPER_PROVISIONING=1` 且 `check_keeper_token`（`6256–6265`）。`check_keeper_token` 在 `KMS_KEEPER_SIGNER_TOKEN` 为空时直接拒绝（`6030–6038`） |
| `KeeperSign` = 31 | `keeper_sign` `1589–1602`。用密封 secp256k1 私钥签 `input.digest`，返回 65 字节 | TA 内无 passkey。host `keeper_sign_handler` 只调用 `check_keeper_token`（`6280–6285`） |
| `KeeperPubKey` = 32 | `keeper_pubkey` `1606–1622` | TA 内无鉴权 |
| `BlsRemove` = 33 | `bls_remove` `1526–1534`。枚举并删除全部 `BlsKey`，不看 `key_id` | TA 内无 passkey。host 要求 `KMS_BLS_PROVISIONING=1`、`KMS_BLS_ALLOW_REMOVE=1`，以及 `check_signer_token_required`（`6136–6155`、`6058–6078`）。token 未设置时拒绝 |
| `BlsPopSign` = 34 | `bls_pop_sign` `1500–1510`。`bls::sign_pop(&k.private_key)`，调用方不提供 message | TA 内无 passkey。host `pop_sign_handler` 调用 `check_signer_token`（`6220–6225`） |
| `GetChallenge` = 25 | `get_challenge` `1774–1786`。钱包必须存在（`1778`），然后 `challenge_issue` | 不签名。无 passkey。发行 nonce，见第 3 节 |
| `ReadRollbackCounter` = 24 | `read_rollback_counter` `1761–1766` | 无鉴权。返回 RPMB 计数器，不读钱包私钥。注释写 counter 不敏感（`in_out.rs:527–528`） |
| `GetAttestation` = 26 | `attestation::get_attestation`（分发 `2761`） | 枚举注释写 no auth（`kms/proto/src/lib.rs:62–63`）。绑定的是调用方传入的 attestation nonce，不是 WebAuthn nonce。没在 `attestation.rs` 里找到 passkey 检查（只看到空 nonce 拒绝，`kms/ta/src/attestation.rs:72–74`） |

`Command::Unknown` 以及已删除的 13、16 走到 `handle_invoke` 的 `_ => bail!("Unsupported command")`（`2770`；id 测试在 `kms/proto/src/lib.rs:204–205`）。

## 3. Nonce

生成：`challenge_issue`（`kms/ta/src/main.rs:405–428`）。`Random::generate` 填 32 字节（`406–407`），`issued_at = tee_unix_secs()`（`408`，实现 `1808–1811`，读 REE 时间）。同一 `wallet_id` 已有条目先 `retain` 删掉（`410–411`），表满 256 时按 `issued_at` 最小的删一条（`413–420`，上限 `331`），再 push。

存储：进程全局 `PENDING_CHALLENGES`（`390–391`）。记录只有三个字段（`358–362`）：

```rust
struct PendingChallenge {
    wallet_id: Uuid,
    nonce: [u8; 32],
    issued_at: i64,
}
```

没找到 purpose、command id、hd_path、account、key id（除 `wallet_id`）、或单独的 expiry 字段。

消费：

- 成功路径在全部比较通过之后 `challenge_consume(wallet_id)`（`1145–1148`）。`challenge_consume` 按 `wallet_id` 相等 `swap_remove`（`447–455`）。
- 校验用 `challenge_peek`，不先删除（`436–441`、`1063–1068`）。对不上或过期时在 `consume` 之前 `return Err`（`1130–1141`、`1074–1079`），这次失败不烧掉 nonce。
- 例外：`client_data_json` 缺失且 `ENFORCE_TA_CHALLENGE == false` 时，接受之前就 `challenge_consume`（`1031–1039`）。

过期：`CHALLENGE_TTL_SECS = 300`（`325`）。`age = now.saturating_sub(issued_at)`，`age < 0 || age > CHALLENGE_TTL_SECS` 则拒绝（`1072–1079`）。`i64::saturating_sub` 的结果不会小于 0，所以 `age < 0` 这个子条件按这段写法不会成立。没找到按账户或命令单独设置的 TTL。

发行入口：`GetChallenge` 的输入只有 `wallet_id`（`kms/proto/src/in_out.rs:545–556`）。`get_challenge` 把 `challenge_issue(&input.wallet_id)` 的结果原样返回（`1774–1786`）。注释写明发行时不接收 payload（`1779–1782`）。

和命令的关系：`verify_challenge_binding` 的参数是 `wallet_id`、assertion、`expected_payload`（`1017–1020`），没有 command id。查找只比较 `wallet_id`（`436–440`）。因此：

- `expected_payload = None` 时，challenge 只要等于该钱包当前 nonce 就通过（`1137–1141`）。`RemoveWallet`、`DeriveAddress`、`RegisterPasskeyTa`、以及 `export-secrets` 下带断言的 `ExportPrivateKey` 都传 `None`。同一条「challenge = nonce」的断言，在被 consume 之前可以交给其中任意一条，不要求它是 `GetChallenge` 时 host 打算用的那条命令。
- `expected_payload = Some(P)` 时，strict 下 challenge 必须等于 `SHA-256(nonce || P)`（`1111–1120`）。两条命令若传入相同的 32 字节 `P`，绑定函数分不出它们。当前各 `Some` 调用的 `P` 构造不同（tx hash、keccak(message)、原始 hash、EIP-712、grant 的 EIP-191、mint digest），但函数本身不附带命令标签。
- transition 下 `Some(P)` 还接受 challenge 等于裸 nonce（`1121–1129`）。这时上面 `None` 命令能用的那条断言，也能用于每一条签名命令。

Host 另有一张 SQLite challenge 表，字段含 `purpose`、`key_id`（`kms/host/src/db.rs:1204–1218`）。`resolve_passkey_assertion` 拒绝 `purpose != "authentication"`（`api_server.rs:1676–1682`）；`resolve_grant_passkey_assertion` 要求 `purpose == required_purpose`（`1865–1870`）。这是 host 在调用 TA 之前的检查。TA 的 `PendingChallenge` 不读这张表。`BeginAuthentication` 和 `BeginGrantSessionAuth` 都把 TA 的同一个 `get_challenge(wallet_uuid)` 当作 WebAuthn challenge 字节（`2646–2657`、`2722–2733`），purpose 字符串只写在 host 行里（`"authentication"` `2678`，`"grant-session"` `2751`）。

## 4. Transition（strict 关闭才走进去的分支）

`ENFORCE_TA_CHALLENGE` 由 feature 决定（`kms/ta/src/main.rs:353–356`）：

```rust
#[cfg(feature = "strict-challenge")]
const ENFORCE_TA_CHALLENGE: bool = true;
#[cfg(not(feature = "strict-challenge"))]
const ENFORCE_TA_CHALLENGE: bool = false;
```

`kms/ta/Cargo.toml:58` 是 `strict-challenge = []`。默认构建常量是 `false`。

运行时只有两处读这个常量：

1. `client_data_json` 为 `None`（`1022–1039`）。`ENFORCE_TA_CHALLENGE == true` 时返回错误（`1025–1029`）。`false` 时 `challenge_consume`、打 transition 日志、`return Ok(())`（`1031–1039`），不比较 nonce，也不看 `expected_payload`。注释写带 `client_data_json` 的断言与该 flag 无关、始终严格（`335–339`）；`1043–1054` 的哈希比对没有 flag。
2. `expected_payload = Some` 且 challenge 不等于 `SHA-256(nonce || payload)` 时（`1119–1129`）：`!ENFORCE_TA_CHALLENGE && challenge == nonce` 则接受裸 nonce。strict 下这条 `else if` 为假，落到 `1130–1134` 的拒绝。

在 `kms/**/*.rs` 里搜 `ENFORCE_TA_CHALLENGE` 和 `strict-challenge`，没找到第三处运行时分支。`dev-rpid`（`920–927`）和 `export-secrets`（`1678–1707`）是别的 feature，不由 `ENFORCE_TA_CHALLENGE` 控制。

Host：`kms/host/Cargo.toml:54–57` 把同名 feature 标成 report-only。`api_server.rs` 里唯一的 `cfg!(feature = "strict-challenge")` 是第 5 节的字符串，不改变校验。`verify_authentication_response` 在 `delegate_challenge_to_ta == true` 时，challenge 不等于 host 保存的字节也继续（`webauthn.rs:580–593`）；这个布尔由调用方传入（例如签名路径 `api_server.rs:2188` 传 `true`，`DeriveAddress` 传 `false`，`1935`），不是 `strict-challenge` feature。

## 5. Host 如何报告模式

`version_check`（`kms/host/src/api_server.rs:4508–4532`）里：

```rust
let challenge_mode = if cfg!(feature = "strict-challenge") {
    "strict"
} else {
    "transition"
};
```

（`4522–4526`）。JSON 字段名是 `"challenge_mode"`（`4527–4531`）。路由是 `warp::path("version").and(warp::get()).and_then(version_check)`（`6607–6610`），即 `GET /version`。`GET /health` 的响应体（`4495–4505`）没有 `challenge_mode`。

## 改动建议

下面每一条都是建议：把传给 `verify_passkey_for_wallet` 的那个 32 字节改成所列表达式。`||` 是字节拼接。`u32be(n)` 是 4 字节大端。`wallet_id` 用 `Uuid::as_bytes()`（16 字节）。

- 建议 `RemoveWallet`：`SHA-256(b"RemoveWallet" || wallet_id)`。
- 建议 `DeriveAddress`：`SHA-256(b"DeriveAddress" || wallet_id || u32be(hd_path.len()) || hd_path.as_bytes())`。
- 建议 `SignTransaction`：`SHA-256(b"SignTransaction" || wallet_id || u32be(hd_path.len()) || hd_path.as_bytes() || tx_hash)`，`tx_hash` 仍是现在的 `Wallet::tx_signing_hash(&transaction)`。
- 建议 `SignMessage`：`SHA-256(b"SignMessage" || wallet_id || u32be(hd_path.len()) || hd_path.as_bytes() || keccak256(message))`。
- 建议 `SignHash`：`SHA-256(b"SignHash" || wallet_id || u32be(hd_path.len()) || hd_path.as_bytes() || input.hash)`。
- 建议 `ExportPrivateKey`（`export-secrets` 且带断言）：`SHA-256(b"ExportPrivateKey" || wallet_id || u32be(derivation_path.len()) || derivation_path.as_bytes())`。
- 建议 `RegisterPasskeyTa`：`SHA-256(b"RegisterPasskeyTa" || wallet_id || passkey_pubkey)`，`passkey_pubkey` 为请求里的 65 字节。
- 建议 `CreateAgentKey` 且 `is_refresh == false`：`SHA-256(b"AA-AGENT-MINT-v2" || wallet_id || SHA-256(label.as_bytes()) || agent_index.to_be_bytes() || ttl_secs.to_be_bytes() || u32be(subject.len()) || subject.as_bytes())`。
- 建议 `CreateAgentKey` 且 `is_refresh == true`：`SHA-256(b"AA-AGENT-REFRESH-v2" || wallet_id || agent_index.to_be_bytes() || ttl_secs.to_be_bytes() || u32be(subject.len()) || subject.as_bytes())`。
- 建议 `CreateP256SessionKey`：`SHA-256(b"AA-P256-SESSION-MINT-v2" || wallet_id || SHA-256(label.as_bytes()) || session_index.to_be_bytes() || ttl_secs.to_be_bytes() || u32be(subject.len()) || subject.as_bytes())`。
- 建议 `SignTypedData` 的 passkey 臂：`SHA-256(b"SignTypedData" || wallet_id || u32be(hd_path.len()) || hd_path.as_bytes() || eip712_digest)`，`eip712_digest` 仍是现在的 `eip712::eip712_digest(...)`。
- 建议 `SignGrantSession`：`SHA-256(b"SignGrantSession" || wallet_id || u32be(hd_path.len()) || hd_path.as_bytes() || final_hash)`，`final_hash` 仍是现在的 `eip191_hash(&build_grant_session_inner(input))`。
- 建议 `SignP256GrantSession`：`SHA-256(b"SignP256GrantSession" || wallet_id || u32be(hd_path.len()) || hd_path.as_bytes() || final_hash)`，`final_hash` 仍是现在的 `eip191_hash(&build_p256_grant_session_inner(input))`。
