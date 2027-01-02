# 抗量子 AirAccount：分析、设计与计划

2026-12-14 整理，2026-12-15 更新。这个目录收齐了到目前为止的全部分析、设计、调研和计划。设计文档是正式产品（新账户版本）的设计稿；原型（PR #300）是技术实验。

## 阅读顺序

| 文件 | 内容 | 状态 |
|---|---|---|
| `00-migration-plan.md` | 迁移方案：目标、各仓库现状、各仓库要做的变动、现在做的和等上游的、开发计划索引。唯一的方案文档，只追加 | 先读这个（2027-01-02 建立） |
| `interfaces.md` | 跨仓库接口草案：参数表、账户签名编码、建户、用户到 TEE 的认证、尺寸和 gas 上限。只追加 | 草案，部分待定（2027-01-02 建立） |
| `05-decisions.md` | Jason 做过的决定，含被推翻的；仍未定的事项 | 其次读这个 |
| `01-research.md` | 各算法的官方口径、leanSPHINCS、五个问题的调研、时间线、本仓库代码盘点 | 已评审（PR #296，批准） |
| `02-design.md` | 设计稿 v1.2：TEE 持后量子根钥匙；用户到 TEE 的对称认证；缺口；公共内存池约束；根钥匙轮换 | v1、v1.1 已评审并批准；v1.2 按独立评审修订，待评审 |
| `03-reference-survey.md` | 开源后量子账户调研，哪些可借鉴 | 多数内容只有单一来源 |
| `04-prototype-plan.md` | 原型的范围、借用、已知的坑、验收标准、实测结果 | 原型已完成，PR #300 |
| `08-upstream-log.md` | 上游进展记录：按日期记以太坊后量子路线的变化和对本设计的影响 | 2026-12-16 起 |
| `06-independent-review.md` | 独立评审（外部评审方撰写，原文未改） | |
| `07-response-to-review.md` | 对独立评审的回应：接受的、撤回的反驳、仍请评审方修正的 | |
| `archive/account-v2-framework-rejected.md` | 最早的一版草案，已被否定，只供对照 | 作废 |
| `../../vendor/README.md` | 16 个参考仓库的来源和提交（仓库内容不进版本库） | |

相关但不在本目录：`docs/eip-8141-analysis.md`、`docs/eip-8141-action-plan.md`（更早的 8141 分析，PR #293 已合并；其中部分判断早于后量子方向的决定）。

## 一句话结论

把账户的根钥匙换成后量子钥匙，放在 KMS 的 TEE 里；链上只出现后量子签名；用户向 TEE 授权用 PRF 派生的对称密钥，不单靠 passkey。**这还不是一个抗量子账户**：恢复路径、KMS 停服退出、大额的第二签名方、否决权等缺口仍在（`02-design.md` 第 6 节）。

01 第 9 节的 T3 顺序和 02 旧版的"叠加到主合约"步骤已停用，以 02 v1.2 和 05 为准。

## 哪些是实测，哪些不是

**实测过的**

- 官方 leanSPHINCS 验证器：36/36 测试通过，验证 81,846–84,345 gas，调用数据 5,860 B，合约 11,535 B（提交 `a6d1db6`，上游编译设置）。
- 原型：真实 leanSPHINCS 签名经 EntryPoint v0.9 执行一笔转账，311,349 gas，调用数据 6,404 B；建户 892,831 gas（`04-prototype-plan.md` 文末）。
- 本仓库代码盘点：17 个 `onlyOwner` 函数、4 个 `onlyOwnerOrSelf` 函数、主合约余量 371 B。前两项经 PR-Daemon 逐个复核。
- `kms.aastar.io`、`kms1.aastar.io` 协商到后量子混合密钥交换 X25519MLKEM768。
- KMS 中 passkey 公钥的三处存放位置、远程证明的现状（只读核对 kms 仓库 `01404b4`）。

**没有实测的**

- leanSPHINCS 在 TEE 内的签名性能（AirAccount#230）。
- TEE 保存一次性签名状态的可靠性（AirAccount#231）。
- WebAuthn PRF 在真机上的表现。
- cloudflared 到 Cloudflare 一段是否后量子。
- 各家 bundler 对 8,192 字节和 50 万验证 gas 两个上限的实际执行；对 EntryPoint v0.9 的支持。SuperPaymaster 的上限。
- 线上 KMS 镜像是否处于"过渡模式"。
- 其它开源项目自述的 gas 和签名长度。
- 外部标准与厂商口径（EIP、NIST、Apple、Signal 等）是读原文或由调研 agent 转述，未做二次核对；已发现并更正过的错误见 `01-research.md` 第 6 节。

## 相关的 PR 和 issue

| 编号 | 内容 | 状态（2026-12-15） |
|---|---|---|
| airaccount-contract#295 | ecrecover 不再写死 3,000 gas | 已合并 |
| airaccount-contract#296–#299 | 调研记录、设计稿 v1 和 v1.1、本目录第一版归档 | 已合并 |
| airaccount-contract#300 | 原型 | 已合并 |
| airaccount-contract#301 | 设计稿 v1.2 | 待评审 |
| airaccount-contract#302 | 原型补测：真实签名的根钥匙轮换 | 待评审 |
| AirAccount#232 | 换绑 passkey 未绑定新公钥；确认线上镜像的 strict 状态 | 开着 |
| AirAccount#230 | TEE 内实测 leanSPHINCS | 开着 |
| AirAccount#231 | TEE 内一次性签名状态的实验 | 开着 |

