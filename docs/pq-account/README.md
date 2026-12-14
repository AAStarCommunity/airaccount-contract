# 抗量子 AirAccount：分析、设计与计划

2026-12-14 整理。这个目录收齐了到目前为止的全部分析、设计、调研和计划，供独立评审。代码尚未开始写。

## 阅读顺序

| 文件 | 内容 | 状态 |
|---|---|---|
| `05-decisions.md` | Jason 做过的决定，含被推翻的；仍未定的事项 | 先读这个 |
| `01-research.md` | 各算法的官方口径、leanSPHINCS、五个问题的调研、时间线、本仓库代码盘点 | 已评审（PR #296，批准） |
| `02-design.md` | 设计稿 v1.1：TEE 持后量子根钥匙；自检出的 12 个缺口；根钥匙轮换；两种日常签名 | v1 已评审（PR #297，批准）；v1.1 待评审（PR #298） |
| `03-reference-survey.md` | 开源后量子账户调研，哪些可借鉴 | 未评审；多数内容只有单一来源 |
| `04-prototype-plan.md` | 原型的范围、借用、已知的坑、验收标准 | 未评审 |
| `archive/account-v2-framework-rejected.md` | 最早的一版草案，已被否定，只供对照 | 作废 |
| `../../vendor/README.md` | 16 个参考仓库的来源和提交（仓库内容不进版本库） | |

相关但不在本目录：`docs/eip-8141-analysis.md`、`docs/eip-8141-action-plan.md`（更早的 8141 分析，PR #293 已合并；其中部分判断早于后量子方向的决定）。

## 一句话结论

把账户的根钥匙换成后量子钥匙，放在 KMS 的 TEE 里，passkey 只在链下开锁；链上只出现后量子签名。**这还不是一个抗量子账户**：它让日常签名这条路在信任 TEE 的前提下抗量子，恢复路径、DVT、取消权等缺口仍在（`02-design.md` 第 6 节）。

## 哪些是实测，哪些不是

**实测过的**

- 官方 leanSPHINCS 验证器：36/36 测试通过，验证 81,846–84,345 gas，调用数据 5,860 B，合约 11,535 B（提交 `a6d1db6`）。
- 本仓库代码盘点：17 个 `onlyOwner` 函数、4 个 `onlyOwnerOrSelf` 函数、主合约余量 371 B。前两项经 PR-Daemon 逐个复核。
- `kms.aastar.io`、`kms1.aastar.io` 协商到后量子混合密钥交换 X25519MLKEM768。
- KMS 中 passkey 公钥的三处存放位置、远程证明的现状（只读核对 kms 仓库 `01404b4`）。

**没有实测的**

- leanSPHINCS 在 TEE 内的签名性能（AirAccount#230）。
- TEE 保存一次性签名状态的可靠性（AirAccount#231）。
- WebAuthn PRF 在真机上的表现。
- cloudflared 到 Cloudflare 一段是否后量子。
- bundler 和 SuperPaymaster 对签名长度、验证 gas 的上限。
- 其它开源项目自述的 gas 和签名长度。
- 外部标准与厂商口径（EIP、NIST、Apple、Signal 等）是读原文或由调研 agent 转述，未做二次核对；已发现并更正过的错误见 `01-research.md` 第 6 节。

## 请评审重点看

1. `02-design.md` 第 2 节的前提："passkey 公钥和签名不上链，量子攻击者就没有攻击对象"。这是本设计自己的推论，不是业界现成的推荐做法。它成立吗？还有哪里会泄露公钥？
2. `02-design.md` 第 6 节的缺口清单有没有漏项。
3. 用户失去独立签名能力（缺口 5）这个倒退，是否可接受，有没有更好的解法。
4. `04-prototype-plan.md` 的范围：不含 guardian 恢复就先做原型，顺序对不对。
5. "新写精简合约、之后并回主线"与"直接改现有主合约"的取舍。
6. `05-decisions.md` 里"仍未定"的事项，哪些必须在写原型之前定。

## 相关的 PR 和 issue

| 编号 | 内容 | 状态（2026-12-14） |
|---|---|---|
| airaccount-contract#295 | ecrecover 不再写死 3,000 gas | 已批准，未合并 |
| airaccount-contract#296 | 调研记录 | 已批准，未合并 |
| airaccount-contract#297 | 设计稿 v1 | 已批准，未合并 |
| airaccount-contract#298 | 设计稿 v1.1 加 vendor 清单 | 待评审 |
| AirAccount#230 | TEE 内实测 leanSPHINCS | 开着 |
| AirAccount#231 | TEE 内一次性签名状态的实验 | 开着 |

本目录所在的 PR 包含 #296、#297、#298 的全部内容并重新归档。合并本 PR 后，那三个可以直接关闭。
