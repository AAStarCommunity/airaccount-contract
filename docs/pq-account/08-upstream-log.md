# 上游进展记录

按日期记录以太坊后量子路线的变化，以及它对本设计的影响。每条标明是我核对过原文，还是只有转述。影响一栏里的"建议"是建议，由 Jason 决定。

跟踪来源：

- `ethereum/lean-sphincs`、`ethereum/EIPs`、`leanEthereum/leanVM`：用 `gh` 直接读，可核对。
- Forkcast 的会议纪要：网页是前端渲染，抓不到正文；原始文件在 `ethereum/forkcast` 仓库的 `public/artifacts/<系列>/<日期>/`，可读。
- Jason 的专题仓库 `jhfnetboy/topic-research`（私有，`gh` 可读）：`topics/eth-post-quantum/` 下的 `updates.md`（每日进展）、`article.md`（专题正文）、`watchlist.json`（跟踪的仓库和日程）。机器人每天约 02:10 UTC 提交一次。它是转述，关键数字仍要回到原始仓库核对。
- `ethlabs-org/PQAI-Accounts`：Ethlabs 的后量子账户原型，官方账户目前能看到的候选。

## 2026-12-16

### 已核对原文的事实

| 事项 | 内容 | 来源 |
|---|---|---|
| leanSPHINCS 换了参数集 | 2026-12-14 合并：哈希从 18 字节改为 20 字节。公钥 36 → 40 B，签名 5,646 → 6,772 B，被签消息 36 → 40 B。标准档上限 340,000 → 130,687 次，自动档 33,981,680 次。安全强度标 159 位，证明仍只针对经典对手 | `ethereum/lean-sphincs` PR #90（`b8baf1b`），README @ `27c690a` |
| 上限的计数口径 | 按"签名请求"计，重复请求和没有返回签名的请求都算。参考实现和验证器都不检查上限 | 同上 README |
| EVM 里验证的开销 | 合约验证不超过 91,330 gas（Cancun，热调用）。Glamsterdam 之后，这笔签名的 calldata 地板价是 461,720 gas，并且覆盖执行开销 | 同上 README |
| leanVM 跟进 | 2026-12-15 合并 160 位版本，与 lean-sphincs `27c690a` 字节兼容；leanXMSS 签名 2,264 B。PR 自述由 agent 撰写、未经人工评审 | `leanEthereum/leanVM` PR #1182 |
| EIP-8141 还没跟进 | 正文仍指向旧提交 `e03316d`：公钥 36 B、签名 5,646 B、输入必须正好 5,746 B、上限 340,000。协议内验证器地址 `0x81a3`（标明是开发网临时值），验证本身 21,200 gas | `ethereum/EIPs` `eip-8141.md` |
| EIP-8141 的声明形状 | 证明帧的数据是 `key (32 B) || msg (32 B) || proof`，leanSPHINCS 的 key 是 `keccak256(公钥)`；账户用 `HASCLAIM(verifier, key, msg)` 检查 | 同上 |
| EIP-8558 | pq-orbit 已成为草案，2026-12-11 创建。共识层方案，不涉及账户 | `ethereum/EIPs` `eip-8558.md` |
| 首次 PQAI 社区电话会（12-15） | 纪要写明这是信息通报会，**没有做任何决定**。会上的说法：Hegotá 执行层范围是 EIP-8141、7851、8151；8151 是否纳入未定。面向用户的账户目标 2027 年一季度，Hegotá 在一季度末或二季度初 | `ethereum/forkcast` `pqai/2026-12-15_001/tldr.json` |
| 同上：开销 | 聚合（EIP-8288）不进 Hegotá，在那之前每个 leanSPHINCS 签名约 20 万到 30 万 gas；8288 暂定放在随后的一次小分叉 | 同上 |
| 同上：官方账户 | 以太坊基金会和 Ethlabs 正与 MetaMask、Offchain Labs 等一起做**官方的 leanSPHINCS 验证器和官方后量子账户**（帧交易加 ERC-4337）。另有"引导合约"原型（各链同一地址）和账户互通标准。Ansgar 希望钱包团队在标准化层定下来之前不要发布后量子账户，认为一月份推出比较合适 | 同上 |
| 同上：其它 | 不设迁移期限。L1 有意不做 ML-DSA 加速，需要 NIST 合规的建议用 SLH-DSA。leanSPHINCS 不会改用 SHA，全协议统一 Keccak。验证 gas 上限 10 万是占位值，Nethermind 的基准建议 30 万。EF 将发布 leanSPHINCS 钥匙的 BIP32 派生标准。签名时间经剪枝后预计约 10 秒 | 同上 |

"20 万到 30 万 gas"和 README 的 461,720 gas 地板价对不上，我没有找到两者口径的说明。

### 官方账户候选的现状（已核对）

`ethlabs-org/PQAI-Accounts` 最近一次提交是 2026-12-06，还停在更早的参数（公钥 32 B、签名 7,740 B、哈希 16 字节），比 EIP-8141 正文落后一代，比 lean-sphincs 当前落后两代。README 写明未经审计、验证器是手写 EVM 汇编、应视为原型。

它的 `SimpleSphincsAccount` 基于 SimpleAccount（EntryPoint v0.9）：一把 leanSPHINCS 钥匙管全部操作，另有一把只能用一次的 ECDSA 应急钥匙；有 `rotateOwnerKey(bytes32)`，没有 timelock 和新钥匙持有证明；同一账户也能发 EIP-8141 帧交易。电话会上说的"官方验证器和官方账户"是否就是这个仓库的后续，我没有找到明确说法。

三处参数对不齐：lean-sphincs 是 6,772 B，EIP-8141 是 5,646 B，PQAI-Accounts 是 7,740 B。专题仓库的日程里记着"leanSPHINCS 与 leanXMSS 参数冻结"预计在 12 月中旬。

### 接下来要看的日期

| 日期 | 事项 |
|---|---|
| 2026-12-17 14:00 UTC | ACDE #251，定 Hegotá 范围，含 EIP-8151 是否纳入 |
| 2026-12-18 前后 | hegota-devnet-1，需带 160 位参数的 leanVM |
| 2026-12 中旬 | leanSPHINCS 参数冻结（PQAI #2 的说法） |
| 2026-12 至 2027-01 | EF 部署 leanSPHINCS 验证器（Four Pillars 转述） |
| 2027-01 | Glamsterdam 主网；Ansgar 认为钱包后量子方案此时上线合理 |

### Jason 的答复（2026-12-16）

- 参数：等。原型暂不换新参数集。
- 官方验证器和官方账户：持续跟进。
- 定期查看专题仓库里的后量子进展，有变化就记到本文件，并相应调整设计。

### 只有转述、我没有核对的

- Glamsterdam 已在 Hoodi 测试网激活并最终确定，主网 2027-01-26 上线（Jason 转述 terencechain 12-16 的帖子）。
- 共识层部分：验证者规模、EIP-8502、EIP-8530、pq-devnet-1 到 3、hegota-devnet-0 和 1、ARM 板证明时间（Jason 贴的 topic-research 摘录）。这些不影响账户设计，不再展开。

### 对本设计的影响

**没有变的**

- 根钥匙用 leanSPHINCS、由 TEE 持有、验证器在建账户时写死、根钥匙可轮换，这几项与上游方向一致。
- 账户里"验证器地址加 32 字节钥匙标识，标识等于公钥的 keccak256"的写法，与 EIP-8141 的声明形状相同。
- 我们的账户走 ERC-4337，不依赖 Glamsterdam 或 Hegotá 上线。2027-01-26 上线的是 Glamsterdam，它不含后量子账户的内容，只是把 calldata 地板价抬高了。

**需要跟着改的**

1. **原型的参数集已经过时。** 原型钉在 `a6d1db6`（36 B、5,646 B、340,000 次）。换成新参数后，单签名交易按我之前的估算约 7,424 B，离 8,192 B 的内存池上限剩约 768 B，这个数没有重新实测。
2. **每把钥匙的上限降到 130,687 次，而且按请求计数。** KMS 必须在 TA 内对每把钥匙计数，被拒绝的请求也要计。轮换会比原先设想的更频繁。
3. **每笔交易的 gas 明显上升。** L1 上单个签名的 calldata 地板价约 46 万 gas。OP 上的实际费用没有测过。
4. **EIP-8151 一旦纳入，`ecrecover` 对带代码的账户不再返回地址。** 现有合约里守护人签名用 `ecrecover`。守护人是普通 EOA 时不受影响，是合约账户时会失效。会上还提到经 user op 或中继到达的账户不能靠"担保"机制修复，这一条我没有核对它是否涉及我们。

**新出现、需要 Jason 决定的**

- 官方验证器和官方账户出来后，我们自带的 `LeanSphincsKeyVerifier` 和搬来的验证库是否换成官方的。建议：验证器跟官方，账户的限额、TEE 托管和守护人恢复保留为我们自己的部分。
- 原型何时换到新参数集。建议：等 EIP-8141 的正文也指到新提交再换，因为那时参数才算两边对齐；在那之前不发布任何带这套参数的账户版本。
- 是否按 Ansgar 的说法，等标准化层定下来再发布后量子账户版本。

## 2026-12-17

三处参数仍未对齐，原型不动（决定 24）。ACDE #251 在今天 14:00 UTC 召开，纪要尚未出现。

### 已核对原文的事实

| 事项 | 内容 | 来源 |
|---|---|---|
| 三处参数 | lean-sphincs 6,772 B，12-16 的三个提交都是形式化文档；EIP-8141 仍钉 `e03316d`、5,646 B，最近一次修改是 12-11；PQAI-Accounts 仍停在 12-06 | 各仓库 |
| EIP-8141 开始跟新参数 | PR #12931（开放，未合并）：把规范签名哈希扩到 40 字节，以匹配新的 leanSPHINCS | `ethereum/EIPs` PR #12931 |
| SLH-DSA 协议验证器草案 | PR #12945（lightclient，开放，未合并）：给证明帧加 SLH-DSA 的协议内验证器 | `ethereum/EIPs` PR #12945 |
| EIP-8151 担保方式 | PR #12949（开放，未合并）：用 `VOUCH` 预编译取代基于临时存储的担保 | `ethereum/EIPs` PR #12949 |
| leanVM 的签名实现 | 展开后的私钥在两次签名之间保留顶层树 | `leanEthereum/leanVM` `e127aad` |

### 只有转述、我没有核对的

- Optimism 12-16 发文：OP Stack 协议层后量子目标提前到 2027 年，钱包迁移 2029 年；签名方案选 leanSPHINCS；保持 EVM 等效，直接采用以太坊的账户和交易升级；须经治理批准（专题仓库转述 Optimism 博客）。
- PR #12945 只选 SHAKE-256s 和 SHAKE-256f 两个参数集，目的是让 HSM、云 KMS 产生的签名能直接用（专题仓库转述，PR 正文我没有读）。

### 对本设计的影响

- **OP 的选择与我们一致。** 我们主要部署在 OP 上。如果 Optimism 的计划通过，L1 的验证器和帧交易会原样到 OP，"验证器跟官方"这条建议在 OP 上同样适用。
- **被签消息会变成 40 字节。** 原型现在是 32 字节的 userOpHash 补零到 36 字节。换参数时这一处要一起改，不是只换验证库。
- **SLH-DSA 是一条新出现的备选。** 如果 #12945 被采纳，TEE 也可以改持 NIST 标准的 SLH-DSA 钥匙。现在只是草案，不改变"根钥匙用 leanSPHINCS"的决定。专题仓库建议两条路都评估；是否评估由 Jason 定。
- **TEE 内的签名耗时。** leanVM 保留顶层树的做法能缩短重复签名的时间，KMS 实现 TA 内签名时可以参考。我们自己测到的是 Python 参考实现每次 15 到 17 秒。
