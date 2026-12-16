# AirAccount 抗量子升级独立评审

2026-12-14 · PR #299 @ `14201ec` · 评审建议，供 Jason 定案

**继续无资产原型。撤回“只要信任 TEE，日常交易就抗量子”的结论。** 原型要验证的是链上只接受后量子（PQ）签名。若 P-256 断言就能授权签名，即使 TEE 完好，能伪造断言的人也能拿到真实的 PQ 签名。

## 决策取舍

| 决策 | 建议 |
|---|---|
| D1、1–4、9、13 | **继续。** 保留 4337、不可升级、无助记词。独立原型通过后开发新账户版本，移除经典授权入口。建议 v0.33.0 留在测试网，先上线会打破“无存量、免迁移”的前提。 |
| D2 | **撤回 BLS → ECDSA k-of-n 的跨仓实施计划。** 两者都不能提供独立抗量子保障。保留成员证明和门槛逻辑。大额先要求独立设备或 guardian 以 PQ 密钥确认同一操作，未实现就拒绝超额交易。节点只复核同一份 KMS 授权不能算第二因子。 |
| D3 | **采纳混合守卫。** 余额差额看不到未来扣款权。日常权限默认拒绝未知调用和无限授权，另管 `approve`、Permit2、ERC-1271、存款提取和 gas。每日重置的额度也无法限制跨日总损失。 |
| 5、10 | **先做 TEE，生产版拆分日常和管理权限。** 链上只给 TEE 日常额度。建户时预置用户独持的离线 PQ 凭据，KMS 停服时可自行付费换钥。社会恢复保留为多人协助的后备路径。 |
| 12 | **无状态先行，一次性仅做 [AirAccount#231](https://github.com/AAStarCommunity/AirAccount/issues/231) 实验。** 草稿会按 `nextKey` 改写根钥匙，本版应拒绝非零值。以后只允许推进独立的日常密钥。 |

## 现在就改原型验收

对照了 `proto/pq-account` 未提交草稿。可以先不做 guardian、DVT 和 8141。首轮守卫只验 [ETH 支出](../../src/core/AAStarGlobalGuard.sol#L155)，要求 `0 < minDailyLimit ≤ dailyLimit`，覆盖批量累计和边界值，无需改 `AlgTierLib`。上线前另验社区代币。

1. **用真实 v0.7 跑通一笔。** 草稿的账户测试使用 Mock 验证器和 [v0.9 子模块](https://github.com/eth-infinitism/account-abstraction/blob/1c6b669d0eea734e09a87e095ba15e076151718a/contracts/core/EntryPoint.sol#L160-L166)，哈希规则不同。锁定 [v0.7 EntryPoint](https://github.com/eth-infinitism/account-abstraction/blob/v0.7.0/contracts/core/EntryPoint.sol#L339-L344)，对 `getUserOpHash` 的返回值做 leanSPHINCS 签名，经适配器和 `handleOps` 核对成功事件、余额和限额。另验错链、错账户和消息篡改。
2. **账户和守卫先在同一笔独立交易中部署、初始化。** [现有工厂](../../src/core/AAStarAirAccountFactoryV7.sol#L593) 为启用限额的每户新建守卫。本次重编运行码 3,438 B，按 Cancun [每字节 200 gas](https://eips.ethereum.org/EIPS/eip-3860#motivation)，仅存代码就需 687,600 gas。走 [`initCode` 会计入验证](https://github.com/eth-infinitism/account-abstraction/blob/v0.7.0/contracts/core/EntryPoint.sol#L604-L621)，超过[标准内存池](https://eips.ethereum.org/EIPS/eip-7562#limitations)要求的 `verificationGasLimit < 500,000`。若坚持首笔建户，另测轻量守卫或专用通道。
3. **多方确认分笔提交。** 标准池单笔完整 UserOp 上限 8,192 B。下表用 `cast abi-encode` 复算 v0.7 的 `abi.encode(op)`，按 `execute(to, value, "")`、空 `initCode`、无代付、每份带公钥计算。另测批量和代付的 bundler 接纳、数据费与总费用。

   | 签名方案 | 整笔字节 | 剩余空间 |
   |---|---:|---:|
   | 当前单签，36 + 5,646 B | 6,304 | 1,888 B |
   | 当前双签 | 12,000 | 超出 3,808 B |
   | [上游 #90 提案](https://github.com/ethereum/lean-sphincs/pull/90) 单签，40 + 6,772 B | 7,424 | 768 B |

4. **换钥要验证新钥持有权。** 原型固定可信、不可升级的验证器，禁止任意换地址。[路由登记](../../src/validators/AAStarValidator.sol#L93)不证明实现可信。旧钥提案，新钥另签同一提案。所有分笔审批均绑定链、账户、用途、完整参数、权限版本、序号和有效期，按不同签名人计票。换钥延时两天，到期任何人可执行一次，不能改参数。
5. **轮换和恢复共用权限版本。** 将版本签入 `callData`，执行时再核对。[EntryPoint 先验完整包再执行](https://eips.ethereum.org/EIPS/eip-4337#required-entrypoint-contract-functionality)。测试同包或同批换钥后旧权限立即失效，取消后旧提案不能重放。换钥同步作废旧会话和未决授权。

## 可以后做，承载资产前必须通过

- **恢复和取消。** 仅由旧根取消只够验证流程。生产版由用户离线 PQ 凭据发起或确认换根，无需旧 TEE 配合。用户或 2/3 独立 PQ guardian 可否决轮换。丢钥后由 2/3 发起恢复，延时至少两天，取消恢复同门槛。恢复优先，旧根不得单方阻止。实测 KMS 断网、根泄露和换钥冲突。逐项关闭 EOA、[ERC-1271](../../src/core/AAStarAirAccountV7.sol#L158)、[ForceExit](../../src/core/ForceExitModule.sol#L180)、模块、会话及 DVT 的经典单独授权入口。
- **用户授权。** [注册会交出公钥](https://www.w3.org/TR/webauthn-3/#sctn-registering-a-new-credential)，完整 ES256 断言和签名输入能[恢复候选公钥](https://www.secg.org/sec1-v2.pdf#page=53)。不上链只减少暴露。要抵抗主动量子伪造，TEE 须逐笔核验独立设备 PQ 授权，覆盖换绑和恢复策略变更。passkey 用于本地解锁。设备方案用 [PRF](https://www.w3.org/TR/webauthn-3/#prf-extension) 派生密钥加密随机种子，先测换机、丢失和恢复。
- **KMS 接入。** [源码过渡模式](https://github.com/AAStarCommunity/AirAccount/blob/01404b4b0e94c09adc1d52769f22146b56dc7624/kms/ta/src/main.rs#L1111-L1143)允许仅绑定随机数，[换绑](https://github.com/AAStarCommunity/AirAccount/blob/01404b4b0e94c09adc1d52769f22146b56dc7624/kms/ta/src/main.rs#L1737-L1740)未将新公钥绑定到挑战。上线镜像须严格校验来源、用户验证和一次性挑战，绑定完整操作或新公钥。若不信任 CDN 和主机，注册、签名、换绑都要端到端认证加密，可信客户端须独立验证 TEE、通道密钥和账户根的绑定。[现有 RSA 首次信任](https://github.com/AAStarCommunity/AirAccount/blob/01404b4b0e94c09adc1d52769f22146b56dc7624/kms/ta/src/attestation.rs#L29-L44)不足。
- **签名器。** 本次重跑上游 `a6d1db6` 测试 36/36 通过。[安全证明](https://github.com/ethereum/lean-sphincs/blob/a6d1db60a25539857124079b45ddc0c08d9fca65/formal/SECURITYMODEL.md#L31-L34)只覆盖经典模型。待审计和参数冻结后重验编码、成本和密钥预算。标准档每钥 34 万次，跨设备、跨链累计，含重试和未出签。计数要防回滚并预留轮换额度。#231 另须签前持久消耗叶子、签入下一钥承诺，验证并发、丢单、重组及快照回滚均不复用。

## 调研纠偏

以 [05](05-decisions.md) 和 [04](04-prototype-plan.md) 为准，停用 01 §9 的旧 T3 顺序及 02 §4 的主合约叠加步骤。

03 的项目只做重点抽核。可借鉴 [Kohaku 的双签逻辑](https://github.com/ethereum/kohaku/blob/80ab3b587178514f931dc367f341c73da928410b/packages/pq-account/src/ZKNOX_ERC4337_account.sol#L60-L72)，要求独立授权同时成立，无需照搬算法。02 §9 引用的 [rolling-xmss 67,297 gas](https://github.com/artemmartyhin/rolling-xmss/blob/dc8d2bcec2ef7490c33f0b34784e5a5f8f1c6bac/README.md#L36-L87)是直接空调用总成本，同源 v0.7 稳态为 113,299，两者均为作者自报。

本次未验收原型端到端交易，未实测线上 KMS、真机、bundler 或代付。
