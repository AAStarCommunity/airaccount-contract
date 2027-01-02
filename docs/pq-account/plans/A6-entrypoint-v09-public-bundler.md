# A6 开发计划：EntryPoint v0.9 与公共 bundler 核实

来自 `../00-migration-plan.md` 第 5.1 节的 A6。建立于 2027-01-02。

## 目标

回答一个问题：新账户版本能不能只靠公共的 RPC 和公共的 bundler 跑起来。

Jason 已定先用公共设施，自建 super-relay 推迟（`../05-decisions.md` 第 26 条）。新账户版本对准 EntryPoint v0.9（第 23 条）。这两条能不能同时成立，目前没有核实。

## 要回答的问题

| 序 | 问题 | 怎么查 |
|---|---|---|
| 1 | EntryPoint v0.9 的官方地址是什么。原型用的 `0x433709009B8330FDa32311DF1C2AFA402eD8D009` 是不是官方部署 | 对照 `eth-infinitism/account-abstraction` 的发布说明和部署记录；在目标链上比对运行码 |
| 2 | 在我们的目标链（OP 主网、OP Sepolia、Sepolia）上，v0.9 是否已部署 | 读链上代码。只读调用 |
| 3 | 哪些公共 bundler 服务支持 v0.9，在哪些链上 | 各家文档，加 `eth_supportedEntryPoints` 实际查询 |
| 4 | 这些 bundler 是否执行单笔 8,192 字节和验证 gas 500,000 的上限，是否接受约 6.8 KB 的签名 | 先读文档；再用原型在测试网上发一笔真实的后量子签名交易 |
| 5 | 它们是否接受由我们的 SuperPaymaster 代付的交易，对代付合约有什么要求（质押、信誉） | 文档加测试网实测。SuperPaymaster 现在按 v0.7 构建，这一项可能要等它有 v0.9 的版本，如实记录 |
| 6 | 公共 RPC 的限制：请求频率、单次调用数据大小、是否支持所需的模拟和追踪方法 | 文档加实测 |
| 7 | 费用：一笔带 6.8 KB 签名的交易在 OP 上的数据费和执行费 | 测试网实测，再按主网价格换算 |

## 做法

1. 第 1、2、3 项是只读的，先做。
2. 第 4、6、7 项要在测试网上发交易，用仓库里已有的原型和测试账户，不碰主网。
3. 需要注册第三方 bundler 服务的账号或申请密钥时，先问 Jason，用哪个账号由他定。不把项目或个人信息填进第三方表单。
4. 每一家 bundler 记录：查的日期、文档链接、实测的交易哈希。

## 交付

- 一张表：bundler × 链 × v0.9 支持 × 上限执行 × 代付支持 × 实测结果。
- 对决定 23 和 26 的结论，三种之一：
  - 两条同时成立，列出可用的 bundler。
  - 公共 bundler 还不支持 v0.9：列出它们支持的最高版本，以及原型退到那个版本要改什么。
  - 部分成立：写明缺口。
- 后两种情况下，是换 EntryPoint 版本还是提前自建，由 Jason 定。本计划只给数据。

结果追加到 `../00-migration-plan.md` 第 3.6 节的修订小段。

## 不在本计划内

- 改 SDK、SuperPaymaster、DVT 的 EntryPoint 版本（B5）。
- 自建 relay。

## 状态

| 日期 | 内容 |
|---|---|
| 2027-01-02 | 建立。未开始 |
| 2027-01-02 | 第 1、2、3 项完成；第 4、5 项只读了文档和源码，没有发交易。结果见下 |

## 修订 2027-01-02：只读部分的结果

标注：已读原文 = 子 agent 读了该页面或源码文件；Claude 只复核了链上代码和 ERC-7562 的两个常量，其余没有逐条复核。查询日期都是 2027-01-02。

第 1、2 项：

- 官方地址 `0x433709009B8330FDa32311DF1C2AFA402eD8D009`，来自 eth-infinitism/account-abstraction 的 v0.9.0 发布说明（2025-11-16）。OpenZeppelin 的 `draft-ERC4337Utils.sol` 里的 `ENTRYPOINT_V09` 是同一个地址。之后没有更新的版本。
- OP 主网、OP Sepolia、Sepolia、以太坊主网上该地址都有代码，长度 22,425 字节（Claude 用公共 RPC 的 `eth_getCode` 查的）。各链的字节内容不完全相同，推断是链相关的不可变量（EIP-712 域）所致，没有逐段比对。
- v0.9 相对 v0.7 与我们有关的变化：`userOpHash` 按 EIP-712 计算且绑定新的 EntryPoint 地址；`paymasterAndData` 末尾新增不计入哈希的 `paymasterSignature`；账户已存在时 `initCode` 被忽略而不是回退；有效期字段最高位置 1 时表示块号。

第 3 项，托管 bundler：

| 服务 | v0.9 | OP 主网 / OP Sepolia / Sepolia | 要不要密钥 | 来源 |
|---|---|---|---|---|
| Pimlico | 支持；它自己的代付服务不支持 v0.9 | 三条都有 | 公共端点 `public.pimlico.io/v2/{chainId}/rpc` 不要，每 IP 每分钟 20 次 | docs.pimlico.io，已读原文 |
| Candide | 支持（博客 2026-02-26） | 三条都有公共端点；逐链是否都开了 v0.9 是推断 | 公共端点 `api.candide.dev/public/v4/{chainId}` 不要 | docs.candide.dev，已读原文 |
| Alchemy | 文档写 v0.6、v0.7、v0.8。它用的 Rundler 自 v0.11.0 起支持 v0.9，托管端是否开启不确定 | 未按版本列出 | 要 | alchemy.com/docs，已读原文 |
| Etherspot | 文档只列 v0.6、v0.7 | 有 OP Sepolia | 要 | etherspot.fyi，已读原文 |
| thirdweb | 文档只写 v0.6、v0.7 | 未确认 | 要 | portal.thirdweb.com，已读原文 |
| ZeroDev | 没提 v0.9；它是代理层 | — | 要 | docs.zerodev.app，已读原文 |
| Coinbase CDP | 文档写只支持 v0.6，可能过时 | 代付只在 Base | 要 | docs.cdp.coinbase.com，已读原文 |
| Stackup、Biconomy | 当前文档里没有独立的 bundler 服务 | — | — | 各自文档，已读原文 |
| Gelato | 文档站证书过期，没读到 | — | — | 未查到 |

第 4 项，开源 bundler 的默认上限（都可由运营方改）：

| bundler | 单笔大小 | 验证 gas | 位置 |
|---|---|---|---|
| Rundler | `handleOps` 调用数据超过链配置拒单：默认 131,072，OP 上 90,000 | `max_verification_gas` 默认 5,000,000 | `bin/rundler/chain_specs/optimism.toml`、`bin/rundler/src/cli/mod.rs` |
| Alto | `max-bundle-calldata-size` 默认 90,000 | 只查下限 | `src/cli/config/options.ts` |
| Voltaire | 没找到 | `max_verification_gas` 默认 10,000,000，是否用于拒单未确认 | `voltaire_bundler/cli_manager.py` |
| Skandha | 没找到；代码只到 v0.7 | 没找到 | `packages/executor/src/config.ts` |
| eth-infinitism 参考实现 | 没有 | 500,000 只用于计算，不拦截 | `packages/validation-manager/src/ValidationManager.ts` |

ERC-7562 里 `MAX_USEROP_SIZE` 是 8,192，`MAX_VERIFICATION_GAS` 是 500,000（Claude 已对照原文）。上面五个实现默认都不按这两个数拦截。约 6.8 KB 的签名在默认配置下不会因尺寸被拒。

第 5 项，代付：

- 质押门槛：Alchemy 托管端要求代付合约和工厂各 0.1 ETH、解押延迟 1 天；Rundler 默认 1 ETH、86,400 秒；Alto 默认 1 ETH、1 秒；Skandha 默认 0.01 ETH。
- 是否接受自部署的代付合约：没有找到明文。Pimlico 有"代付方质押或解押延迟太低"的错误码，推断满足质押即接受。需要实测。
- SuperPaymaster 现在按 v0.7 构建，v0.9 上的代付实测要等它有 v0.9 的实例。

共享内存池：没有找到包含 v0.9 且仍在运行的。Voltaire 已删除 P2P；Skandha 的 P2P 只到 v0.7；Rundler 标为即将支持；Alto 没有。

对决定 23 和 26 的结论：部分成立偏向成立。两条可以同时成立，可用的是 Pimlico 和 Candide；缺口是没有实测、只有两家、代付未验证。

剩下要做的（都要在测试网发交易，第 6、7 项也在其中）：用原型经 Pimlico 和 Candide 的公共端点各发一笔带真实签名的交易；量 OP Sepolia 上的数据费。发交易要用测试账户的钥匙，开始前先问 Jason。
