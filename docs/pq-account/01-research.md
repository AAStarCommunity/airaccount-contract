# 后量子账户调研记录（2026-12-14）

> 性质：调研事实与可选方向，**不含方案决定**。决定由 Jason 做。
> 来源：EIP-8141 / 7851 / 8151 的 GitHub master 原文与 EF 博文 PQAI #1、#2（直接阅读）；本仓库 v0.33.0 代码与 kms 仓库（直接阅读）；标准机构、厂商、ERC 草案由外部调研整理，表中"未复核"的即未逐条对照原文。
> `archive/account-v2-framework-rejected.md` 是更早的一版草案，直接给了结论而没有分析过程，已被否定，保留仅供对照。

## 0. 已确认的前提（Jason，2026-12-14）

- 尚未上线，没有存量用户，不考虑迁移。
- 修整，不重盖：ERC-4337 基座、按金额分级、全局守卫、社交恢复流程、algId 路由都保留。
- 不向用户引入助记词。
- 日常签名被量子伪造的损失由日限额封顶，可以接受。
- 决定抛弃的算法直接从代码移除，不做"用户停用"。
- AirAccount 主要管理社区代币和资产，被盗的影响范围有限。

## 1. 现状：账户里每一种签名算法都不抗量子

| 算法 | 用在哪 | 公钥暴露程度 |
|---|---|---|
| secp256k1 ECDSA | owner（0x02、0x06、加权分量）、guardian、会话密钥、T3 的 guardian 分量 | 只存地址，首次签名后可推出 |
| P-256 | passkey（0x03、0x09、0x0a）、P-256 guardian、P-256 会话 | 建账户时写入存储，始终公开 |
| BLS12-381 | DVT 共签（0x01、0x04、0x05） | 注册表公开 |

## 2. 各算法的官方方案

| 算法 | 官方方案 | 状态 |
|---|---|---|
| secp256k1 ECDSA | NIST IR 8547：2030 后弃用、2035 后禁用。以太坊：EIP-7851（EOA 永久停用 ECDSA）、EIP-8151（限制 ecRecover）。EF 对用户：Bunker Mode 或 4337 后量子账户 | NIST 终稿；EIP 为草案，已进 hegota-devnet-0 |
| P-256 | 链上预编译 2025-12 上线；PR #12811 提议移除；8141 的 P-256 协议验证器 2026-12-11 移除 | 预编译在线；移除提案未合并 |
| BLS12-381 | 信标链改用哈希签名 leanXMSS。两条路：pq-orbit（不聚合，部分验证者签，经济安全降到 60–80%）；pq-gasper（STARK 聚合，2027 上半年以后）。预编译无退役计划 | 草案 |
| 后量子选型 | 以太坊协议层选 leanSPHINCS；ML-DSA、Falcon、SLH-DSA 预编译未进 Hegotá | leanSPHINCS 审计中，参数"即将冻结" |
| 门限签名 | NIST 征集中，材料 2027-03 截止 | 无标准、无生产实现 |
| 混合签名 | NIST 允许作过渡，要求所有组件都验证通过 | — |

生态分三派：以太坊协议层用哈希签名；设备、云 KMS、FIDO 用 ML-DSA（RFC 9964 已注册，Apple 安全芯片与 Android Keystore 已有接口，系统 passkey 尚未切换）；EF 支持的 Kohaku pq-account 用 ML-DSA / Falcon 与经典算法混合（170 万–840 万 gas，测试网）。

## 3. leanSPHINCS 要点

- 无状态；但安全证明只覆盖有限次签名：标准档 340,000，自动化档 32,610,000。超限后验证仍通过，链上不计数，未产出签名的请求也计入。
- 安全证明只覆盖经典攻击者：官方 `formal/SECURITYMODEL.md:33-34` 明说对量子攻击者不给界（2026-12-15 补，独立评审指出）。
- 公钥 36 B，签名 5,646 B。合约内验证 ≤82,952 gas；8141 协议验证器 21,200 gas；Glamsterdam 后 calldata 下限约 39 万 gas。
- PR #90 若合并：签名约 6.7 KB，公钥 40 B（两个来源数字不一致：6,732 / 6,772）。
- 官方仓库只有 Python 签名器。Rust crate `leansphincs` 为第三方，0.1.0，2026-12-10 发布；可编译到无标准库环境；密钥材料标准档 37 KB、自动化档 9.4 MB；Apple M4 签名 5.8 ms。**没有 ARM / OP-TEE 上的数据，本仓库也未实测。**
- 不能聚合，没有门限。

## 4. 五个问题的调研结果

### 4.1 "owner 是地址"换成什么

现状：`owner` 是 `address`，用于三个权限修饰符（`msg.sender == owner`）、所有 ECDSA 比对、工厂 salt。因此"删 ECDSA"有三层：签名分支；owner 直接发交易（协议层的 ECDSA）；guardian 是地址。只删第一层，ECDSA 仍是最高权限。跨仓库影响：KMS 的 owner 钥匙是 secp256k1；DVT `isValidOwnerAuth` tag 0x01 是 ECDSA。

| 方案 | owner 表示 | owner 可直接发交易 |
|---|---|---|
| Coinbase Smart Wallet | 字节数组（地址或 P-256 公钥） | 可以 |
| Safe | 地址；passkey 包成代理合约 | 可以 |
| Soul Wallet / Elytro | 32 字节（地址或公钥哈希） | 不可以，只能自调用 |
| Argent（Starknet） | 签名者枚举 | 不可以 |
| ERC-7913（Final） | 验证器地址 + 钥匙字节 | 规范不管 |
| EIP-8141 | 验证器地址 + 32 字节钥匙 | 不依赖 |
| ERC-8403（草案） | 权限 ID + 谓词，支持增 / 换 / 撤 | 不依赖 |

可选方向：32 字节钥匙哈希；验证器 + 钥匙；保留地址但只作标识。去掉直接调用后管理操作走 EntryPoint，任何 EOA 都能调 `handleOps`，不构成对 bundler 的依赖。

### 4.2 passkey 与 TEE

| 结构 | 薄弱点 |
|---|---|
| A. TEE 持后量子钥匙，passkey 断言认证（KMS 现状的形态） | P-256 可被伪造；公钥只在 TEE，不在链上 |
| B. TEE 持后量子钥匙，passkey PRF 认证 | 无公钥可攻击；规范未把 PRF 定位为服务端认证；平台支持不齐 |
| C. 钥匙在设备上，PRF 派生密钥加密 | 签名时钥匙进入应用内存；passkey 丢则钥匙丢 |
| D. 设备安全芯片原生 ML-DSA | 需原生应用；链上验证约 120 万 gas |

PRF 支持：iOS 18+ / macOS Safari 本机可用；Android Chrome 可用；Windows Hello 需 2026-02 后的 Win11 更新，Win10 无；扫码跨设备得到的值与本机不同。先例只有 Bitwarden 解密保险库，未找到合约钱包实例。

KMS 事实：TEE 内验证 passkey 断言，挑战值由 TEE 发放（2026-12-15 补：默认构建是"过渡模式"，授权只绑随机数、不绑被签内容；换绑不把新公钥绑定到挑战值。见 `02-design.md` 第 5 节）；TEE 内已有助记词熵，用户不可见；防回滚计数器依赖硬件烧录（FRDM-IMX93 开箱没有）。

Signal 与 Apple 的官方立场：认证环节仍用经典算法，量子攻击者在场时不保证身份；理由是认证不能被事后追溯攻击。

### 4.3 一次性哈希钥匙做日常签名

| 方案 | 状态 | 每次签名 | 验证 gas | 现在能否用 |
|---|---|---|---|---|
| ERC-8553 | 草案，2026-12-08 | 2,144 B | 约 9.6 万 | 能（合约层，4337） |
| E-SHRINCS | 论坛帖，2026-12-12 | 350–600 B | 总计约 5.6 万 | 不能（要改协议） |

NIST SP 800-208 对有状态哈希签名的要求：硬件模块内签名；私钥不得导出；先把计数器写入非易失存储再交出签名。交易被丢弃、替换或重组会造成状态失步；ERC-8553 用链上序号并要求在最终确认后重读。其参考实现的换钥后备是 ECDSA 钱包加 30 天延时。

### 4.4 DVT 共签

防的对象（本仓库文档）：双设备确认，防单点被盗。节点签前检查 owner 授权与可选策略。

| | 链上验证 | TEE 内把关 |
|---|---|---|
| KMS 被攻破 | 攻击者仍缺 DVT 签名 | 一起失守 |
| 链上成本 | 每节点一个签名 | 一个签名 |

链上的选项（2–3 节点）：leanSPHINCS 每个 5.6 KB；leanXMSS 每个约 2 KB，有状态；ERC-8553 式每个 2.1 KB、约 9.6 万 gas，有状态；ECDSA k-of-n 两个签名者实测 2.9 万 gas，不抗量子。DVT 节点钥匙已在各自 TEE 内。

### 4.5 官方推荐的后量子合约账户

没有官方推荐的合约账户；leanSPHINCS 不是"默认私钥"。

- EF 博文未写账户形态、默认算法、钥匙保管、passkey、恢复。
- 8141 规范示例：账户存 `keccak256(公钥)`，交易带证明帧，账户代码用 `HASCLAIM` 查询后放行；换钥方式规范不管。
- 协议验证器只有 secp256k1 与 leanSPHINCS；无代码 EOA 的默认代码只认 secp256k1。
- ERC-8549（草案）的标签：有任何经典权限为 classical；有经典共签为 hybrid；否则 post-quantum only。
- Ledger、Trezor 未宣布支持 leanSPHINCS。

## 5. 时间与未定项

| 项 | 现状 |
|---|---|
| Glamsterdam | 内容冻结；Hoodi 2026-12-15；主网非官方目标 2027-01-26。合约上限 64 KiB、状态创建涨价 5–8 倍、calldata 下限 64 gas/字节（日报口径，未对照原文） |
| Hegotá | EF "支持以 2027 Q1 为目标"，无正式日期 |
| L2（含 OP） | 何时支持 8141 无时间表；Base 走 EIP-8130 |
| leanSPHINCS 参数 | "即将冻结"，无日期；审计未完成 |
| `MAX_VERIFY_GAS` | 100,000；提到 300,000 的 PR 未合并 |
| EIP-8151 的 ecRecover 定价 | 成功时 3,200–6,100 gas；保留 3,000 的 PR 未合并。本仓库 `_validateECDSA`、`_validateCombinedT1` 两处写死 3,000（#295 已改） |
| 聚合（EIP-8288） | 草案，排在 Hegotá 之后 |
| 设备侧后量子 passkey | 标准已注册，三大平台未切换 |

## 6. 更正记录

- EIP-7851 保留的是 EOA 的地址，对本仓库的克隆账户无效（仅对 7702 的 `AirAccountDelegate` 路径有意义）。
- "passkey 没有后量子接班人"不准确：接班人是 ML-DSA，问题是与以太坊选的哈希签名不同族。
- "AI 实验室披露经典密码弱点、政府发警告"来自二手站点；EF 博文只把 AI 列为预防性因素，未提具体事件。
- 一份调研称 8151 返回零地址；规范原文为返回空。

## 7. 持续观测的信号

日报 <https://blog.mushroom.cv/ethereum/>。关注：leanSPHINCS 参数冻结与审计结论；8141 的 `MAX_VERIFY_GAS`、PROOF 帧结构；8151 定价；P-256 预编译去留；OP Stack 对 8141 或 8130 的表态；ERC-8553 是否合并；平台 passkey 切换 ML-DSA。

## 8. 结构问题：不依赖未定项、现在可以做的（2026-12-14 补）

> 本节含建议，标了"建议"的是我的看法，决定由 Jason 做。

### 8.1 本机实测

| 项 | 结果 |
|---|---|
| leanSPHINCS 官方 Solidity 验证器（`ethereum/lean-sphincs` @ `a6d1db6`，foundry 1.7.1） | 36/36 通过；验证 81,846–84,345 gas；calldata 5,860 B；验证器合约 11,535 B，可作为独立合约部署 |
| ECDSA k-of-n 委员会原型（2026-11 实测） | 2 个签名者 29,277 gas；每增一人约 9.8k gas、310 B |
| 两处写死的 ecrecover gas | 已改为转发全部 gas，947 通过 / 0 失败 / 1 跳过，PR #295 |
| leanSPHINCS 在 OP-TEE 内 | 未测，已提 AirAccount#230 |
| PRF 在目标设备上 | 未测，需要真机 |

### 8.2 代码盘点

- **17 个管理函数只接受 owner 这个 EOA 直接发交易**（`onlyOwner`，即 `msg.sender == owner`）：`addGuardian`、`removeGuardian`、`proposeGuardianAddition`、`addP256Guardian`、`proposeP256GuardianAddition`、`setP256Key`、`setValidator`、`enrollInCommitteeValidator`、`setParserRegistry`、`guardApproveAlgorithm`、`guardDecreaseDailyLimit`、`guardAddTokenConfig`、`guardDecreaseTokenDailyLimit`、`guardSetStrictMode`、`proposeWeightChange`、`mintAgentIdentity`、`withdrawDepositTo`。这些操作用 passkey 做不了，原因是 `onlyOwner` 只认 `msg.sender == owner`，不认账户自己。账户本身**允许**经 `execute` / `executeBatch` 自调用；被禁的只是执行器模块那条路（`AAStarAirAccountV7` 的 `SelfCallForbidden`，防低级别执行器抬高自己的权限，这条禁令必须保留）。
- 已有 **4 个**函数接受自调用（`onlyOwnerOrSelf`）：`setTierLimits`、`modifyTierLimitsWithGuardians`、`setWeightConfig`、`modifyTierLimitsWithMixedGuardians`。所以第 1 项改造是把这 4 个已有的形态推广到另外 17 个，不是从零造。
- 自调用的金额为 0，现有分级只看金额，所以**今天自调用不要求任何级别**，T1 签名就能发起。那 4 个函数靠自身的闩锁或 guardian 签名保护；推广到 17 个之前必须先加上级别要求。
- owner 地址还用于：工厂计算账户地址的 salt、所有 ECDSA 比对、guardian 不得等于 owner 的检查。恢复操作是把 owner 换成新地址并清空 passkey。
- guardian 是 `address[3]`，P-256 guardian 用哨兵地址加并行的公钥槽表示。
- 算法只能加不能删：路由 `registerAlgorithm` / `proposeAlgorithm`，守卫 `guardApproveAlgorithm`。
- 测试的改动量：我按 `vm.prank(owner)` / `startPrank(owner)` 数是 91 处、7 个文件；评审按"调用这 17 个函数"数是 132 处、24 个文件。口径不同，实际工作量以后者为准。

### 8.3 四个结构问题与顺序

| 序 | 问题 | 为什么现在能做 | 依赖 |
|---|---|---|---|
| 1 | 管理操作改为经签名验证后自调用，不再认 EOA 直接调用 | 与选哪种算法无关；Soul Wallet、Argent 已是这种形态 | 无 |
| 2 | owner 与 guardian 的表示从"地址"改为"钥匙引用" | 8141 的声明、ERC-7913（Final）都是"验证器 + 钥匙"的形状，这个形状已稳定 | 第 1 项 |
| 3 | 决定下一版删除哪些算法分支 | 无存量用户，删除没有迁移成本 | 第 1、2 项 |
| 4 | 为后量子钥匙预留位置（存 32 字节钥匙哈希，验证器为外部合约） | 位置的形状已稳定；填哪个算法等参数冻结 | 第 2 项 |

Extension 是否合并回主合约：等 OP 上 64 KiB 上限生效再议，现在不动。

### 8.4 需要 Jason 定的三件事

1. **管理操作用什么级别的授权。** 管理操作没有金额，不落在 T1/T2/T3 的金额分级里。可选：一律按最高级；按操作分级（如降低限额从宽、换钥匙从严）；沿用现有 timelock。建议：一律最高级，并保留现有 timelock。
2. **owner 的表示用哪种。** 可选见 4.1。建议："验证器地址 + 32 字节钥匙"，与 ERC-7913 和 8141 同形。
3. **下一版删哪些。** 删 ECDSA 会同时带走：0x02、0x06、0x01（三重签名里的 owner ECDSA 绑定）、加权签名的 ECDSA 分量、ECDSA 会话密钥、T3 的 ECDSA guardian。0x05 和 0x0a 的第三个因子是 guardian 的 ECDSA 签名（取签名最后 65 字节做 `tryRecover`），这两条路径上没有 P-256 guardian 分支，所以它们也会被带走。留下的是 passkey（0x03）、P-256 + DVT（0x04）、passkey + DVT（0x09）、P-256 会话。**也就是删 ECDSA 之后 T3 不存在**，要等 guardian 有了非 ECDSA 的形态（第 2 项）才能重建。留下的仍全是经典算法；删 ECDSA 缩小的是攻击面，不等于抗量子。

### 8.5 跨仓库影响（第 2、3 项落地时）

- kms：owner 钥匙现为 secp256k1；`isValidOwnerAuth` 的 tag 0x01。
- dvt：owner-gate 调用 `isValidOwnerAuth`。
- sdk：`createAccount` 参数、签名编码。

## 9. 决定与计划（2026-12-14 补）

> 2026-12-15：本节的 T3 顺序和"先做自调用改造"的做法已停用，以 `02-design.md` v1.2 和 `05-decisions.md` 为准。保留原文只为记录。

### 9.1 已定

| 事项 | 决定 |
|---|---|
| 改还是重盖 | 修整后继续盖 |
| 存量迁移 | 不考虑，未上线 |
| 助记词 | 不引入 |
| 弃用的算法 | 从代码删除，不做用户侧停用 |
| 管理操作的授权 | 一律最高级（T3），保留现有 timelock |
| 顺序 | 先做自调用改造 |

未定：owner 的表示（8.4 第 2 点）、下一版删哪些算法（8.4 第 3 点）、后量子钥匙由谁保管（4.2）。

### 9.2 要改的项

| 序 | 项 | 依赖官方定稿 | 状态 |
|---|---|---|---|
| 0 | ecrecover 不再写死 3,000 gas | 否 | #295 已批准，待合并 |
| 1 | 管理操作改为 T3 签名后自调用，关闭 owner 直接调用 | 否 | 下一步 |
| 2 | owner 与 guardian 改为"验证器 + 钥匙标识" | 否（形状已稳定） | 待定表示方式 |
| 3 | 删除决定弃用的算法分支 | 否 | 待定范围；不能早于第 2 项 |
| 4 | 后量子钥匙填入第 2 项留出的位置 | **是** | 等参数冻结 |
| 5 | 8141 原生路径（帧交易、协议内置验证器） | **是** | 等 Hegotá |

### 9.3 第 1 项的做法

- 在 `execute` / `executeBatch` 里加一条规则：目标是账户自己时，本次签名的级别必须是 3，否则回退。owner 直接调用 `execute` 时级别固定为 1，所以这条规则同时关掉了 owner 直接发起自调用的路。
- 17 个 `onlyOwner` 函数和 4 个 `onlyOwnerOrSelf` 函数统一改为只认账户自己。
- 执行器模块路径的 `SelfCallForbidden` 保持不变。
- 现有 timelock 不动：恢复 2 天、削弱权重 2 天、达到恢复门槛的那次 guardian 添加 2 天、模块安装可选。不新增 timelock。
- 函数内已有的 guardian 签名要求（如 `removeGuardian`、`modifyTierLimitsWithGuardians`）不动。

**"一律 T3"带来的三个启动死锁，动手前要定：**

T3 签名需要三样东西：passkey、DVT 委员会登记、至少一个 guardian。而设置这三样东西的函数本身就是管理操作。

| 函数 | 死锁 |
|---|---|
| `setP256Key`（仅在未设 passkey 时可用） | 没有 passkey 就签不出 T3 |
| `enrollInCommitteeValidator` | 没登记委员会就签不出 T3 |
| `addGuardian` / `addP256Guardian`（第一个 guardian） | 没有 guardian 就签不出 T3 |

可选做法：

- **甲：三样都在建账户时完成，删掉事后补设的入口。** 工厂 `createAccount` 已能在建账户时写入 passkey 和 guardian；委员会登记要挪进初始化。账户从出生起就能签 T3。代价：建账户必须带齐 passkey 和 guardian，没有"先建后补"。
- **乙：保留启动期例外。** 账户尚未具备 T3 条件时，这三个函数允许较低级别调用，条件具备后例外自动关闭。代价：多一段只在启动期生效的分支，是历史上出过问题的那类代码（`setP256Key` 的"仅限首次"就是这样补出来的）。

另有两个后果：

- 管理操作从此依赖 DVT 委员会在线。Sepolia 测试期实测委员会不可用时间约一成（keeper 休眠所致），这段时间里管理操作做不了。收紧类操作（调低限额、开严格模式）也在其内。
- T3 的第三因子现在是 ECDSA guardian。所以第 3 项如果删 ECDSA，必须排在第 2 项之后，否则管理操作无法执行。

### 9.4 时间线

| 阶段 | 内容 | 触发条件 |
|---|---|---|
| 现在 | 第 0、1 项 | 无 |
| 第 1 项合并后 | 第 2 项（新账户版本，破坏性接口变更，kms / dvt / sdk 同步改），随后第 3 项 | Jason 定表示方式与删除范围 |
| 并行 | AirAccount#230：在 OP-TEE 里实测 leanSPHINCS；真机测 WebAuthn PRF | 无 |
| 官方定稿后 | 第 4 项：部署或接入 leanSPHINCS 验证器，按冻结的参数填入钥匙位置；定后量子钥匙的保管方式；T3 与恢复路径加入后量子因子 | leanSPHINCS 审计完成、参数冻结（#90 是否合并） |
| Hegotá 上线后 | 第 5 项：L1 用协议内置验证器；OP 继续用合约验证器；评估是否提供 8141 帧交易入口 | 8141 进入 Final、主网激活 |

完整版本的形态：owner 与 guardian 都是"验证器 + 钥匙标识"；日常签名用 passkey，受日限额封顶；管理、恢复和大额路径要求后量子因子；ECDSA 不在代码里。其中"后量子因子由谁保管、怎么授权"仍是未定项（4.2），不在本计划内预设。

持续观测的信号见第 7 节。
