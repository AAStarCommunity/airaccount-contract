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
| 2027-01-02 | 第 1、2、3 项完成；第 4、5 项只读了文档和源码。结果见下 |
| 2027-01-02 | 第 4 项在 OP Sepolia 实测通过，见修订（二） |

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

## 修订 2027-01-02（二）：OP Sepolia 实测

第 4 项和第 7 项的一部分。脚本在 `scripts/pq/a6-public-bundler.mjs` 和 `scripts/pq/a6-sign.py`。部署和充值用一次性地址 `0xDf3db6062FF2c963B578D4A186665ea9F2b9667b`（由主测试账户转入 0.05 测试 ETH）。后量子测试钥匙出自公开的固定种子，任何人都能替这两个测试账户签名，账户里只有几千分之一个测试 ETH。

原型部署（OP Sepolia，合并 #318 之后的 `main`）：

| 合约 | 地址 | 部署 gas |
|---|---|---|
| `LeanSphincs` | `0xf3a26bc48248ac8a3a06883c63543cb310feef5c` | 1,244,888 |
| `LeanSphincsKeyVerifier` | `0x09310d32cd3768cda38ba8aa238ce85c41bc622b` | 194,002 |
| `PQSharedGuard` | `0x88b5fca760e6b51917b8a90d6894f1ba740105e6` | 305,702 |
| `PQAccount` 实现 | `0x45eb01b07941fd714ea8bf60d0b224fe1b5b511a` | 1,029,326 |
| `PQAccountFactory` | `0x4c323d20c8eadcf359e1f2e640ac67e5d5d0ecc2` | 265,642 |

两笔交易做的是同一件事：经 `initCode` 建户，同一笔里用真实的 leanSPHINCS 签名（连公钥 5,682 字节）授权一次 0.0001 ETH 的转账。`verificationGasLimit` 设为 480,000，低于规范的 500,000。工厂没有质押。没有用代付。

| 项 | Pimlico 公共端点 | Candide 公共端点 |
|---|---|---|
| 端点 | `public.pimlico.io/v2/11155420/rpc` | `api.candide.dev/public/v4/11155420` |
| `eth_supportedEntryPoints` 含 v0.9 | 是 | 是 |
| `eth_sendUserOperation` | 接受 | 接受 |
| 结果 | 成功 | 成功 |
| 账户 | `0x17a3029A3808069f179A5E96FB2C0ae16ED3B6fb` | `0x8B727B5269e00bBC9331b86F100687e598A9dD2d` |
| 交易 | `0x274282fa8e1915f435ae375b948eca0e3395d379fcee426b313ea79301dda4b1` | `0xd36f88cd274da992a2870e262efd56d09d13971863deb9676fe9b20c9d5a41f6` |
| 整笔交易 gas（建户加验证加执行） | 535,519 | 535,744 |
| `handleOps` 调用数据 | 6,596 字节 | 6,596 字节 |
| L1 数据费（测试网价格） | 40,909 wei，计 83,758 单位 L1 gas | 36,408 wei，计 83,785 单位 |

读出的结论：

- 决定 23（对准 v0.9）和决定 26（先用公共 bundler）可以同时成立，已由实测证实，不再只是读文档。
- 两家都没有因为工厂未质押而拒单。规范的 STO-022 要求质押，它们没有执行这一条，或对这种访问网开一面；哪一种没有查。质押仍应列为上主网前的事项，不能指望一直不查。
- 两家的 `eth_estimateUserOperationGas` 都返回 `AA21 didn't pay prefund`，原因没有查清（估算时 `preVerificationGas` 填的是 0，账户余额 0.003 ETH）。脚本改用固定的 `preVerificationGas` 600,000 后发送成功。SDK 接入时这一点要弄清楚，否则估算接口用不了。
- 535,519 是整笔交易的 gas，不是验证阶段的 gas；验证阶段在 480,000 的上限内跑通了，确切用量没有单独量。
- 离线签名器（纯 Python）生成钥匙加签一次名约 134 秒，只说明参考实现的速度。

还没做的：

- 不建户的普通交易（账户已存在时的一笔）。
- 经代付的交易。要等 SuperPaymaster 有 v0.9 的实例。
- 主网价格下的费用换算。测试网的 L1 费单价没有参考意义，能用的是"约 83,800 单位 L1 gas"这个数。
- Sepolia（以太坊测试网）上的同样测试。
- 公共 RPC 的限制（第 6 项）。这次用 `sepolia.optimism.io` 没有遇到限制。


## 修订 2027-01-02（三）：估算接口报 AA21 的原因

原因在账户，不在 bundler。`PQAccount.validateUserOp` 在签名无效时直接返回，没有付预付款。bundler 估算时用的是假签名，EntryPoint 先检查预付款，于是报 `AA21 didn't pay prefund`，而不是给出估算值。

已用测试复现：签名错误的交易经真实 EntryPoint，修改前报 AA21。修改后账户不论签名是否有效都付预付款，同一笔报 `AA24 signature error`。签名无效时 EntryPoint 回退整笔 `handleOps`，预付款不会真的花掉；这也是参考实现 SimpleAccount 的做法。

还没做：修改后的账户没有重新部署到测试网，所以"两家公共端点的估算接口能返回数值"还没有实测。

## 修订 2027-01-02（四）：修复后重新部署，估算接口和普通交易的实测

#324 合并后把原型重新部署到 OP Sepolia（一次性部署地址不变），再测两笔。

新部署的地址：

| 合约 | 地址 |
|---|---|
| LeanSphincs | `0x69ef1ce6667d4623ef02e1024a8fd28e0918b7bc` |
| LeanSphincsKeyVerifier | `0x2814beebda2399794a758d0cb6d8906153dcfca4` |
| PQSharedGuard | `0x196c0b0970fa2fa95d346c119c0acd87fd26ec8c` |
| PQAccount 实现 | `0xc202ab08252a70d68d902782063c94b9c3645153` |
| PQAccountFactory | `0x585fb582464893b7ad35287a155d769fcaac7927` |

测试账户 `0xfBfB1231C87fa699B2EA1452faCbaFDDf06B87A0`（salt 9101）。

| 项 | 建户加转账，经 Pimlico | 不建户的普通转账，经 Candide |
|---|---|---|
| 估算接口 | 返回了数值：`preVerificationGas` 148,794，`verificationGasLimit` 368,104，`callGasLimit` 50,180 | 返回了数值：`preVerificationGas` 247,431；另两项与请求里填的相同（200,000、100,000），看起来是原样返回 |
| 发送时用的值 | `preVerificationGas` 取估算值的 1.2 倍；`verificationGasLimit` 仍用 480,000 | `preVerificationGas` 取估算值的 1.2 倍；`verificationGasLimit` 200,000 |
| 结果 | 成功 | 成功 |
| 整笔 gas | 535,661 | 297,394 |
| L1 数据用量 | 83,704 | 82,165 |
| 交易 | `0x070a736ff8d0d5e0ad0a5ed40af43b8b0bf3a2b2880ef37eeece3bfe5a7bf884` | `0x3e15c79f0dc0e3d8f087c6025419ff86fc5f8ee67e230be6cca210c99262f7dc` |

能说的：

- AA21 的原因确认是账户不付预付款，修复后两家的估算接口都能用。
- 账户已存在时，一笔带后量子签名的普通转账整笔约 29.7 万 gas。
- Pimlico 对建户估出的验证 gas 是 368,104，在 500,000 的上限内。这个数是用假签名估的，假签名在验证器里走的路径可能比真签名短，不能当作真实用量。

另外查清了上次 `fund` 第一次失败的原因：部署刚完成就读工厂合约，公共 RPC 还没同步到新合约，读取失败；隔几秒重试就好。脚本没有改。

还没做的不变：经代付的交易、主网价格换算、Sepolia、公共 RPC 的限制。
