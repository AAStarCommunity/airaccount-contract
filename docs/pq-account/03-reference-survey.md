# 03 开源后量子账户调研

日期：2026-12-14。

**来源与可信度**：下面“怎么核对的”起的全文是 grok 一家的检索报告，原样收录。原计划两家交叉，agy 额度用完没跑成。Claude 另外把其中 16 个仓库下载到 `vendor/`（清单见 `vendor/README.md`），并亲自读了 4 个的合约和说明：PQAI-Accounts、RivaLabs、rolling-xmss、dangerousfood 的 Kernel 模块。其余项目的细节只有 grok 单方说法。所有 gas 和签名长度都是各仓库自述，未复测；唯一复测的是官方 leanSPHINCS 验证器（见 `01-research.md` 8.1）。

## Claude 亲自核对的四个

| 项目 | 做法 | 可借鉴 | 许可证 |
|---|---|---|---|
| ethlabs PQAI-Accounts | ERC-4337 账户，leanSPHINCS 做全部签名，也能发 8141 帧交易。`execute` 只认 EntryPoint，管理函数只认账户自己，有 `rotateOwnerKey`。验证器是无状态独立合约，接口与 8141 协议验证器一致 | 账户结构。不该学：恢复钥匙是用一次即毁的 ECDSA | 无许可证文件，只能借思路 |
| RivaLabs NiceTry | 日常用一次一换的 FORS+C（2,448 B，约 3.5 万 gas），另有一把无状态冷钥匙写进账户地址，链断了用它恢复 | 日常成本的解法；恢复路径也抗量子的做法 | 无许可证文件，只能借思路 |
| rolling-xmss | 每笔交易一棵 4 叶小树，签名带下一棵树的根；签名 572 B，整笔约 6.7 万 gas；恢复用无状态 FORS。README 记录了 Sepolia 上每字节至少 64 gas 的实测 | 最短的签名；“字节数才是成本” | MIT。作者写明参数未经密码学家复核 |
| dangerousfood 的 Kernel 模块 | 后量子验证器做 Kernel 的根验证器 | README 的警告：旁边留着 ECDSA 的根验证器或恢复路径，量子攻击者就从那里改权限 | 有 LICENSE，API 标为未识别 |

**调研带出的三点**

1. leanSPHINCS 参数在变：PQAI-Accounts 钉的版本是公钥 32 B、签名 7,740 B、每钥 2^30 次；`01-research.md` 记录的是 36 B、5,646 B、34 万次；`vendor/ethereum_lean-sphincs` 的验证器接口是 `verify(P, root, m0, m1, sig)`，编译器钉 0.8.39。
2. 没有任何一个项目把后量子钥匙放 TEE，也没有一个带 guardian 社交恢复。
3. 官方的 Safe、Kernel、Rhinestone、Biconomy、Argent、Braavos 都没有后量子账户。

**不建议借鉴的**：Kohaku / ZKNOX 系（经典加后量子双签，ML-DSA 或 Falcon，验证 190 万到 810 万 gas）；Quip（AGPL-3.0，非 4337）；ERC-8553 参考实现（需要 24 词助记词）。

---

## 怎么核对的

已打开并确认存在的，用 GitHub API 的 `pushed_at` 当作最近一次推送时间。它不一定是默认分支上最后一次提交的日期。许可证以 API 的 SPDX 为准；API 为空时，再看仓库根目录的 `LICENSE` 或源码里的 SPDX。没有打开到的路径标成未核对。

官方 Safe、Rhinestone、Biconomy 的后量子验证器模块，这次检索没有找到公开仓库。Argent 和 Braavos 自己的仓库里也没有后量子账户实现。第三方有迁移器和 Kernel 模块，见下文。

## 总表

| 项目 | 仓库（已打开） | 许可证 | 最近推送 | 签名 | 账户形态 | 链上密钥 | 经典+后量子 | 恢复 / 轮换 | 气体 / 签名长度（仓库自称） | 私钥位置 | 审计 | 成熟度 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Kohaku pq-account | https://github.com/ethereum/kohaku/tree/master/packages/pq-account | MIT（根 `package.json`；无根 `LICENSE` 文件） | 2026-12-03 | ML-DSA、MLDSAETH、Falcon、ETHFALCON + ECDSA secp256k1 或 P-256 | ERC-4337 | 经典：地址或 64 字节 P-256 点；ML-DSA：公钥合约地址；Falcon：公钥字节 | AND（两份签名都要过） | README 未写监护人；换钥要看合约，本次未逐行读完 | 见 ZKNOX 验证器行，账户本身未给总气体 | 示例是浏览器生成；ZKNOX 另有硬件线 | 仓库 `audits/` 是隐私池，不是这份账户 | 部署 JSON 含地址；示例支持 Ethereum、Sepolia、Arbitrum Sepolia |
| ZKNOX ETHFALCON | https://github.com/ZKNoxHQ/ETHFALCON | MIT | 2026-12-13 | Falcon-512（SHAKE）与 ETHFALCON（Keccak） | 验证器，不是账户 | 公钥传入验证函数 | 不适用 | 不适用 | 见下方冲突 | Python 签名器 | README 写了 KAT；未见独立审计报告 | 库，被账户引用 |
| ZKNOX ETHDILITHIUM | https://github.com/ZKNoxHQ/ETHDILITHIUM | MIT | 2026-12-13 | ML-DSA 与 ETHDilithium | 验证器 | 同上 | 不适用 | 不适用 | README：Dilithium 810 万 gas，ETHDilithium 490 万 gas | Python | 同上 | 库 |
| ZKNOX pq-wallet | https://github.com/ZKNoxHQ/pq-wallet | API 无许可证 | 2026-10-28 | ML-DSA + ECDSA；另有 Falcon 适配器 | ERC-4337 克隆；EIP-7702 satellite；Safe 1.5.0 的后量子 owner | README：金库无单独 EOA 密钥 | 金库是 AND；satellite 只用 EOA 的 ECDSA | README 写了 Safe owner，没有监护人细节 | 未在打开的 README 里给出 | 应用在 `app/`，具体存储未逐文件确认 | 未在 README 看到审计 | 实验仓库，13 次提交 |
| ZKNOX ETHSHRINCS | https://github.com/ZKNoxHQ/ethshrincs | MIT | 2026-12-12 | SHRINCS：有状态 FXMSS/WOTS+C，无状态回退接近 SLH-DSA | 验证器，接口对准 Kohaku | 48 字节公钥原样保存；合约无存储 | 由调用它的账户决定 | 链上不记录已用叶子；同一叶子签两次可被伪造 | 有状态深度 1：548 B，执行约 67,744 gas；无状态 5,777 B，约 42–45 万 gas | 签名器在链下；丢失计数器必须走无状态路径 | README：未审计，规范仍是草案 | 实验验证器 |
| ZKNOX PQKINGS | https://github.com/ZKNoxHQ/PQKINGS | API 无许可证 | 2025-06-29 | ECDSA + Falcon | EIP-7702 委托合约 | README 写双验证，未写存储布局 | AND | 未在打开的 README 写明 | 未给出 | 浏览器 JS + 手环 ECDSA（黑客松描述） | 未见 | ETHPrague 黑客松原型 |
| leanSPHINCS | https://github.com/ethereum/lean-sphincs | Apache-2.0 | 2026-12-14 | leanSPHINCS（FORS + hypertree + WOTS+C，Keccak-256） | 不是账户。EVM 验证器，给 EIP-8141 frame 用 | 36 字节公钥 | 方案本身只有后量子 | 每钥签名次数有上限（34 万 / 3261 万），参考签名器不强制 | 签名 5,646 B；执行 ≤82,952 gas；calldata 地板 390,040 gas（Glamsterdam 后，仓库原文） | 32 字节种子；参考签名器是 Python | README：审计中，不要用于生产 | 规范 + 验证器，尚未冻结 |
| ethlabs PQAI-Accounts | https://github.com/ethlabs-org/PQAI-Accounts | API 无许可证 | 2026-12-06 | leanSPHINCS；另有 bunker mode（一次性 ECDSA，不是后量子） | ERC-4337（EntryPoint v0.9）+ EIP-8141 frame；另有 EIP-7702 sweeper | README 未写字节布局 | leanSPHINCS 账户：后量子做日常，ECDSA 只做一次紧急退出并烧毁 | 无监护人。紧急密钥用一次即毁 | 未在打开的 README 给出 | 未写 | 未见 | 原型，对齐一份 EIP-8141 提交 |
| andreysobol quantum-smart-wallet | https://github.com/andreysobol/quantum-smart-wallet | MIT | 2026-11-06 | SLH-DSA-SHA2-128s | 原生账户抽象：EIP-8141 + ERC-8421 | README 未写 | 后量子唯一授权（README 如此写） | 未在打开的 README 写轮换 | 未给出 | Rust，再编译成浏览器 WASM | README：未审计 | 研究代码 |
| rolling-xmss | https://github.com/artemmartyhin/rolling-xmss | MIT | 2026-12-05 | 目标和平 Winternitz + 每笔交易一棵小 XMSS；恢复用 TSFORS | 自有账户，另有 ERC-4337 v0.7 包装；也有 ERC-1167 克隆 | README 未写是全公钥还是哈希 | 后量子；恢复是另一把无状态哈希密钥 | 无状态恢复密钥 | 未在打开的摘要里 | Rust 签名器在 `signer/` | README：未审计，参数未经密码学家复核 | 研究原型 |
| Quip ethereum-sdk | https://github.com/QuipNetwork/ethereum-sdk | AGPL-3.0 | 2026-12-12 | SHRINCS（有状态哈希一次性 + 无状态回退）；旧 WOTS+ 在 `deprecated/` | 自有智能合约钱包（工厂 + UUPS），不是 ERC-4337 | 文档写承诺后量子公钥；精确槽位本次未读合约 | 现有 EVM 钱包提交交易并付费；花费授权是哈希签名。不是同一笔交易里的 ECDSA AND | 文档：SHRINCS 有恢复/轮换用的无状态路径。细节未逐函数核对 | 本次未打开气体表 | 网页账户客户端；`hashsigs-wasm` 文档写 Node 可用，浏览器打包在 0.2.1 有导入问题 | 2026-04 博客写审计进行中；2026-09 博客写 Oak Security 已审。两处说法冲突，审计 PDF 未打开 | 文档写 Ethereum 主网与 Base 主网已部署 |
| ERC-8553 / fly.ai | 规范页 https://eip.tools/eip/8553 ；仓库 https://github.com/alextitonis/fly.ai | 仓库 MIT | 仓库 2026-12-13 | 链式 Winternitz（keccak256） | ERC 要求 4337 / 7579 / 7913。ERC 正文写参考账户不是 7579 模块 | 验证器只存当前密钥哈希和索引 | AND：钱包 ECDSA 与一次性签名都要 | 丢失助记词后，钱包可启动恢复，延迟后换到下一索引；旧链可取消。ERC 写 30 天时间锁 | ERC 摘录写测试里有轮换、重放拒绝。气体数字未在打开的正文里看到 | 24 词短语（项目 README 与推文） | 未见独立审计 | ERC 是 2026-12-08 草案。合约文件路径未打开成功，见冲突 |
| krzysu/pq-wallet | https://github.com/krzysu/pq-wallet | MIT | 2026-04-09 | ETHFALCON、MLDSAETH，经适配器 | ERC-7579 validator，用在 ZeroDev Kernel v3.3 | 未在摘要写明 | 可先 ECDSA，登记后量子密钥，再在一笔交易里关掉 ECDSA | 关掉 ECDSA 即轮换路径；无监护人描述 | 作者在 Kohaku issue 写标准 ML-DSA 约 800 万 gas，太贵 | viem SDK | 未见 | 过渡期原型 |
| SPHINCS+C Kernel 模块 | https://github.com/dangerousfood/sphincs-plus-c-validator | API 为 `NOASSERTION` | 2026-10-08 | Quip 的 SPHINCSPlusC256sKeccak（作者声明不是 FIPS ML-DSA） | ERC-7579 validator，给 Kernel 当 root validator | 未读存储布局 | 只有把它做成 root，且恢复路径也是后量子，才去掉 ECDSA | README 警告：旁边留着 ECDSA root 就还能被量子攻击改权限 | 未给出 | 未写 | Foundry / Halmos 测试；未见外部审计 | 模块原型 |
| LimeChain FlyFlow | https://github.com/LimeChain/FlyFlow | GPL-3.0 | 2026-06-15 | Falcon-512 与 ML-DSA-44（钉 ZKNOX 验证器） | ERC-4337 账户模块 | 未读 | README 表把 ECDSA 与后量子并列，组合方式未在摘要写死 | 未在摘要写 | README 表：Falcon 签名 1064 B，ML-DSA 2420 B | TypeScript 仓库 | 描述写“使用 ZKNOX 已审计实现”。ZKNOX 仓库本身未见审计报告，此说法存疑 | 集成仓库 |
| RivaLabs Post-Quantum-AA-Infra | https://github.com/RivaLabs-Core/Post-Quantum-AA-Infra | API 无许可证 | 2026-11-12 | FORS+C、SPHINCS-（keccak，作者称 SLH-DSA 变体） | ERC-4337 | 冷密钥承诺进地址 | 后量子；备份密钥也是哈希签名 | SPHINCS- 冷密钥可恢复断掉的轮换链 | README 表：FORS+C 2448 B / 约 3.5 万 gas；若干 SPHINCS- 变体 6524–8400 B、约 7–26.8 万 gas | 未在摘要写 | 未见 | 研究实现。另有 ethresear.ch 帖给出 Sepolia 示例交易，本次未打开交易 |
| Cointrol QuantumAccount | https://github.com/Cointrol-Limited/QuantumAccount | MIT | 2026-03-19 | Falcon-512 / Falcon-1024（仓库称 FIPS 206） | ERC-4337 `BaseAccount` | 原始公钥字节进合约，512 为 1026 B，1024 为 2050 B（含头） | 后量子验证 `_validateSignature` | `updatePublicKeys` 轮换 | 未给出 | 未写 | 未见 | Sepolia 上有作者给出的已验证合约地址 |
| poqeth | https://github.com/ruslan-ilesik/poqeth | 根目录无 `LICENSE`（API 亦空） | 2026-12-10 | WOTS+、XMSS、SPHINCS+、MAYO | 不是钱包。Solidity 验证库，含全验证与 naysayer | 不适用 | 不适用 | 不适用 | 论文与 ethresear.ch 帖讨论气体；本次未打开论文 PDF | 不适用 | 学术实现 | 研究库 |
| Tetration falcon-solidity | https://github.com/Tetration-Lab/falcon-solidity | API 无许可证；`Falcon.sol` 顶部 SPDX 为 `UNLICENSED` | 2025-04-02 | Falcon（n=512，签名 666 B） | 验证合约，不是账户 | 公钥 `h` 长度 512 | 不适用 | 不适用 | 合约常量 `sigBytesLen = 666` | Python 修改版签名器 | 未见。源码注释提到 ZKNOX 的一处检查 | 库，2024 黑客松谱系 |
| Pauli Lamport | https://github.com/Pauli-Group/lamportVerifier ；https://github.com/Pauli-Group/walletV2 ；https://github.com/Pauli-Group/anchor-contracts-public | 三个 API 都无许可证 | 分别 2022-10-03、2024-01-03、2023-07-04 | Lamport | `LamportBase` 库；产品页称 ERC-4337 | 存公钥哈希 `pkh`，下次公钥哈希随签名提交 | 产品页写可在 ECDSA 与 Lamport 间切换。公开合约 README 是 Lamport-only | 每次签名带下一把公钥哈希 | 未在打开的 README 给出 | Chrome 扩展 Anchor Vault（产品页） | 未见公开报告 | 网站称主网产品；公开 Solidity 仓库更旧，且无许可证。两边是否同一套代码未核对 |
| OpenZeppelin Cairo PQ | https://github.com/OpenZeppelin/cairo-pq-verifiers | MIT（文件已打开；API 标成 Other） | 2026-11-13 | Falcon-512（BLAKE2s / SHAKE-256 / Poseidon 等变体） | Starknet 账户验证器，可放进 `__validate__` | 未在摘要写存储 | 替换账户类后，验证的是所选后量子方案 | Starknet.js 文档写 OZ 账户可 `set_public_key` | README 表：Falcon-512 hint+BLAKE2s 约 1280 万 L2 gas | 未在本仓库写钱包 | README 测量向；未见外部审计声明 | 实验。pqtracker 写 2026-07 有一笔主网 Falcon-512 转账，且未审计 |
| 0xjuno starknet-pq-account | https://github.com/0xjuno/starknet-pq-account | MIT | 2026-12-11 | ECDSA + Falcon-512 | 替换现有 Starknet 账户类，地址不变 | 迁移时写入两把新密钥 | AND（迁移和之后的替换都要混合签名） | 验证器、Falcon 密钥、ECDSA 密钥以后都可用混合签名自调用替换 | 未给出 | 浏览器；一把助记词备份两把密钥 | README：实验 | 仅测试网 |
| Winternitz Cairo | https://github.com/1Caine/winternitz-contracts | MIT | 2026-12-10 | WOTS+ over Poseidon，XMSS 风格树 | Starknet SRC6 账户 + QuantumVault | 未在摘要写 | 未在摘要写混合 | README 写账户有三种模式，本次未读完该节 | 仓库含 gas benchmark，数字未打开 | 未写 | 仓库自带攻击者复核，不是外部审计所报告 | README：vault 类哈希对得上主网部署；账户类只在 Sepolia declared |
| Solana Winternitz Vault | https://github.com/blueshift-gg/solana-winternitz-vault | MIT | 2025-01-09（提交历史页） | Winternitz 一次性签名，截断 Keccak-256 | 原生 Solana 程序：开仓、拆仓、关仓 | PDA 由公钥哈希派生（相关页面如此描述） | 后量子一次性，无 Ed25519 共同签名 | 一次性；拆仓把剩余交给新仓 | 本仓库 README 未给字节数。另一页面 pqsolana.space 写 624 B、约 43 万 CU，未核对是否同一程序 | 浏览器签名（pqsolana.space 自称） | 未见 | 程序仓库停在 2025-01；是否主网部署本次未上链核对 |
| z0s-vault | https://github.com/z0s-app/z0s-vault | MIT | 2026-10-09 | 带校验和的 Winternitz | 原生程序，fork 自上面的 vault | 同上思路 | 后量子一次性 | 一次性 | README 写主网程序 id 与 20,792 字节二进制 | 未写 | README：未审计 | 自称主网，且升级权限仍在一把经典密钥上 |
| oryxonchain lean-pqc | https://github.com/oryxonchain/lean-pqc | Apache-2.0 | 2026-12-09 | Falcon-512、XMSS、缩小的 SLH-DSA；Lamport / WOTS+ / ML-DSA-65 在表中为完成度不同 | Solana 程序（注册表 + 金库），Lean 4 编译到 sBPF | Falcon 公钥放在链上注册账户 | 后量子门控金库；README 未写与 Ed25519 的 AND | XMSS 热路径 + 无状态冷恢复 | README 表：Falcon 压缩约 666 B；XMSS 热签名 688–816 B | 未写 | 仓库自称 Lean 证明；未见外部审计 | README 写主网程序地址。未上链核对 |
| Nervos SPHINCS+ lock | https://github.com/nervosnetwork/quantum-resistant-lock-script | MIT | 2026-12-14 | SLH-DSA / SPHINCS+，一个 lock 覆盖 FIPS 205 的 12 组参数 | CKB lock script，不是 EVM | 128s：32 字节公钥，7856 字节签名（README 表） | 后量子 lock 本身不含 secp256k1 AND | 标准 CKB 换 lock 即迁走资产；脚本内无监护人 | 周期数：SHA2-128s 的 C 实现约 1150 万 cycles（README 表） | 未在本仓库写钱包 | 文档站与论坛帖写 ScaleBit 审计（帖子日期 2025-12-16）。PDF 未打开 | 文档站写 2025 年起主网部署 |
| CKB ML-DSA lock | https://github.com/LusoCryptoLabs/ckb-mldsa-lock | MIT | 2026-11-15 | ML-DSA（FIPS 204） | CKB lock | 未在 API 描述里 | 论坛帖把“仅混合”列为未决问题，不是已实现的 AND | 未写 | 论坛帖称同安全级别约为 SPHINCS+ 的三分之一成本。数字未复测 | 未写 | 帖子称原型 | 仅测试网 |
| QRL 钱包 | https://github.com/theQRL/qrl-wallet | MIT | 2026-12-05 | XMSS | 不是智能合约账户。QRL 链原生地址 | XMSS 公钥树 | 后量子唯一 | 一次性叶子用尽即地址耗尽；Ledger 应用可存多棵树 | NIST XMSS 尺寸，本次未从代码读出 | 浏览器 / Electron 内 WASM；另有 Ledger Nano | 文档站写第三方审计。报告未打开 | 主网钱包（项目自 2016 年起）。v2 在 `go-qrllib`，含 ML-DSA-87，本次未把那个仓库当账户打开 |

## 分项说明

Kohaku 的账户 README 写明：一笔操作验两份签名，目的是保留 ECDSA 的同时加上后量子。经典公钥是 20 字节地址或 64 字节 P-256 点。后量子侧，ML-DSA 存的是公钥合约地址，Falcon 存公钥字节。示例站写 ML-DSA-44 加 secp256k1，并且可以在浏览器里生成密钥。部署 JSON 里有多组工厂盐和地址。这些地址没有在链上复核。根 `package.json` 是 MIT。`audits/tc-ppv1-11-21-2026/` 的 README 写的是 2026 年 11 月隐私池和 Tornado Cash 相关审查，不是 pq-account。

ETHFALCON / ETHDILITHIUM 是验证器库。Kohaku、FlyFlow、krzysu 的 Kernel 模块都引用它们。ETHFALCON 同时有 NIST 风格（SHAKE）和把哈希换成 Keccak 的 ETHFALCON。气体有两套互相不一致的自述，见文末。

ETHSHRINCS 已读完整 README。它验的是草案 BIP SHRINCS，不是 FIPS 205。公钥 48 字节。有状态签名最短 548 字节，无状态 5777 字节。验证器不记录叶子是否用过。作者写明未审计。

leanSPHINCS 是以太坊基金会的哈希签名规范和 EVM 验证器，不是钱包。README 写审计未完成。公钥 36 字节，签名 5646 字节，执行气体上限 82952。EIP-8141 打算在协议里验它。ethlabs 的 PQAI-Accounts 在此之上做了 ERC-4337 账户：日常用 leanSPHINCS，ECDSA 只能做一次紧急退出。同一仓库的 bunker mode 是轮换的一次性 ECDSA，不是后量子。

Quip 的账户代码在 `QuipNetwork/ethereum-sdk`，AGPL-3.0，API 显示 2026-12-12 仍在推。当前合约目录是 SHRINCS 钱包家族；WOTS+ 在 `deprecated/`。文档写 Ethereum 主网和 Base 主网，费用仍由普通 EVM 钱包付。签名授权是哈希签名。审计状态前后两篇官方博客不一致，PDF 没有打开。API 显示约 11319 star、74 fork。这个比例异常，star 是否真实没有另行核对。

ERC-8553（2026-12-08，作者 alextitonis）规定链式 Winternitz：每条消息承诺下一把一次性密钥的哈希，链上只留当前哈希和索引。恢复由钱包发起、延迟、旧链可取消。规范页点名 `QuantumAccount.sol`。仓库 `alextitonis/fly.ai` 存在且为 MIT，但 `flytrade/contracts/src/QuantumAccount.sol` 返回 404，同路径的 `QuantumVault.sol` 用 Contents API 也是 404。因此参考实现文件本身未核对。

Kernel 上没有官方后量子模块。第三方有两个：krzysu 的 `PQValidator`（ZKNOX Falcon / ML-DSA 适配器，可先 ECDSA 再原子关掉），以及 dangerousfood 的 SPHINCS+C root validator（明确要求 root 和恢复路径都是后量子）。Rhinestone 与 Biconomy 没有找到对应公开仓库。ZKNOX 的 `pq-wallet` 写了 Safe 1.5.0 的后量子 owner，这不是 Safe 官方模块。

Starknet 上，OpenZeppelin 的 `cairo-pq-verifiers` 是 Falcon-512 验证器和可部署账户实验，MIT。0xjuno 的仓库把已有账户换成 ECDSA AND Falcon-512，并声明能迁 Argent / Braavos，且仅测试网。1Caine 的 Winternitz 合约是另一条哈希路线，README 称金库类哈希与主网部署一致。Argent、Braavos 自己的签名类型列表，在 pqtracker 引用里仍是 Starknet、secp256k1、P-256、WebAuthn，没有后量子。

Solana 上，Dean Little / blueshift-gg 的 Winternitz 金库是 2025 年 1 月的 MIT 程序，一次性哈希签名。z0s-vault 与 rabb757/winternitz-vault 是后续金库。rabb757 的仓库 API 无许可证，推送停在 2026-08-16，且自称“标准”，本次没有核对其审计页。oryxonchain/lean-pqc 是另一套 Lean 编译的 Falcon / XMSS 程序，README 自称主网，未上链核对。

CKB 的 `nervosnetwork/quantum-resistant-lock-script` 是主网向的 SPHINCS+ lock，MIT，2026-12-14 仍有推送。LusoCryptoLabs 的 ML-DSA lock 是 2026-11 的测试网原型。

QRL 钱包是独立链的 XMSS 钱包，不是 EVM 合约账户。密钥在浏览器 WASM 或 Ledger 里。

## 冲突和未证实的点

气体数字互相打架，且都不是这次复测的。ZKNOX 2025-03 博文写 ETHFALCON 约 190 万 gas、NIST Falcon 约 700 万、ETHDilithium 约 880 万。ETHDILITHIUM 仓库 README 写 Dilithium 810 万、ETHDilithium 490 万。Falcon 公钥/签名在同一博文是 897/666 字节，ETHFALCON 是 1024/1064 字节。LimeChain 表把 “falcon” 标成 1064 字节，同时又写来源文件是 `ZKNOX_falcon.sol`。1064 更像博文里的 ETHFALCON，不一定是 NIST Falcon。

Starknet 迁移范围不一致。0xjuno README 写 Argent 与 Braavos 可以用它们自己的升级回调迁到混合 Falcon 账户。Starknet.js 文档写：能在一笔交易里 `upgrade` 再 `set_public_key` 的是 OpenZeppelin 可升级账户；Argent、Braavos 和 S2morrow 不能走那条路径。两套机制可能根本不是同一个升级入口，不能合成“Argent 已支持后量子”。

Quip 审计：2026-04-28 博客写审计进行中并提前开源；2026-09-01 博客写 Oak Security 已审。没有打开报告，无法判断审的是钱包、交换还是两者。

Kohaku 的 `audits/` 不是 pq-account 的审计。

fly.ai 的 ERC-8553 参考合约路径没有打开成功。不要把 README 里的 Quantum Vault 句子当成 `QuantumAccount.sol` 已核对。

Pauli 的产品页称 Anchor 已在以太坊等链上线，公开的三个 Solidity 仓库停在 2022–2024，且 API 无许可证。公开代码是否等于线上钱包，未核对。

poqeth、Tetration `falcon-solidity`、ZKNOX `pq-wallet`、PQKINGS、PQAI-Accounts、RivaLabs、Pauli 三个仓库，GitHub API 没有给出 SPDX。Tetration 的 `Falcon.sol` 另写着 `UNLICENSED`。

rabb757 的仓库自称为 Solana 后量子标准，并指向审计页。本次只确认仓库存在，没有打开审计报告，也不把这个自称当事实。