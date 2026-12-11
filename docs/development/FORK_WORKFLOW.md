# 个人 fork 的分支与 PR 流程

本规则适用于 [TianchunGu/lorvex](https://github.com/TianchunGu/lorvex)。
个人功能先在 fork 内合并、使用和验证；使用满意并得到仓库所有者明确指示后，
再向 [boyugou/lorvex](https://github.com/boyugou/lorvex) 提交新的上游 PR。
不要因 GitHub 将上游识别为默认目标而误投 PR。

## 个人使用与验证范围

本个人 fork 以 **macOS 日常使用**为唯一默认维护与验收目标。本节是平台范围的规则来源，
优先于上游两份 `CLAUDE.md` 中的全平台验证与交付要求；两份手册保持原文，
其架构、数据兼容性、隐私与公开安全规则继续适用。扩大到其他平台的维护、验证或发布，
仅按用户当前明确指令执行。提交推送、合并、安装和发布仍分别遵循已有授权边界，
不因完成 Mac 验证而自动发布 Mac 或其他端构建。

| 变更范围 | 默认验证与处理 |
| --- | --- |
| Mac 应用、MCP、Mac 小组件及其实际依赖 | Mac 构建与相关测试；界面变化检查受影响 Mac 页面的无头截图及必要交互 |
| Mac 使用的共享核心、数据存储、同步、数据库迁移 | 保留共享测试与数据兼容性门禁；核心包变更增加独立核心包测试 |
| 纯 iOS／iPadOS／watchOS 等其他客户端 | 尽力保留完整上游实现；默认不构建、不测试、不截图、不安装运行时，也不承担专属兼容性修复 |
| 其他客户端问题影响 Mac 构建、行为或数据安全 | 按 Mac 问题处理，解决后再合入；成本不合适时暂缓该批同步 |
| 纯文档／Skill | 内容与链接核对、静态门禁；不为此启动应用或截图 |

Swift 默认入口为 `apps/apple/script/verify_mac.sh`，核心变更加 `--core`，
迭代时使用 `--filter <正则>`。该入口显式启用 `LORVEX_VERIFY_MAC_ONLY=1` 的 SwiftPM
清单配置：从 Mac 应用、MCP 和 Mac 小组件的实际依赖图保留目标，
保留核心服务测试，排除其他客户端及导入它们的混合测试文件。
混合文件中的 Mac 用例也会随文件排除，不能将结果描述为完整全平台套件通过；
需要的 Mac 回归应独立放在不依赖其他客户端的文件中。
`--print-scope` 仅输出保留目标和测试排除清单，不构建或运行测试。
普通构建与 `verify_swift.sh` 继续保留完整上游范围，不作为本 fork 的默认入口。

现有 Swift Testing 含固定英文日期、复数与文案断言，Mac 入口默认仅给测试进程设置
`en_US`／英文参数，不修改系统偏好；`--system-locale` 用于另行检查当前区域。
截图按实际使用语言检查。报告必须区分完整 Mac 范围、定向过滤、排除项与已知失败，
不得把缩小测试范围或切换区域描述为修复了产品问题。

推送前仍运行 `apps/apple/script/verify_static_gates.sh`。公开安全、schema／迁移／同步载荷
契约和影响 Mac 的门禁不得跳过。若失败已证实仅属于其他客户端，记录检查、原因和
不影响 Mac 的依据，可按本节缩小验收范围；不能称整套静态门禁通过，也不顺带维修其他端。

同步上游时先保留完整上游实现，明确且低成本的冲突直接解决。其他端专属构建或测试问题
不单独阻塞 Mac 更新。若仍需大量其他端维护，或共享冲突无法保证 Mac 安全，
放弃／暂缓本轮集成，保持个人 `main` 的稳定版本，记录目标提交与阻塞原因；
`upstream-sync` 仍只镜像完整上游。不要一律选择个人版本解决冲突后宣称完整同步，
那会让后续 Git 将未接收的上游变化视为已经集成。

## 分支职责

| 分支 | 用途 | 更新规则 |
| --- | --- | --- |
| `main` | 个人日常使用的稳定版本 | 仅通过 fork 内部 PR 合入（个人功能／修复用 Squash，上游同步用 Merge commit） |
| `upstream-sync` | 上游 `main` 的镜像 | 只快进至 `upstream/main`，不加入个人提交 |
| `codex/<功能名>` | 一项个人功能或修复 | 从最新个人 `main` 创建，向 fork 的 `main` 提 PR，以 Squash and merge 合入 |
| `codex/sync-upstream-<日期>` | 集成一次上游更新 | 从个人 `main` 创建，合并镜像分支并解决冲突，再提内部 PR 并以 Merge commit 合入 |
| `site`、`gh-pages` | 独立网站源码和发布结果 | 保持独立，不合入应用分支 |

远程 `origin` 指向 `TianchunGu/lorvex`，`upstream` 指向 `boyugou/lorvex`。
`main` 继续作为默认分支，日常工作区停留在 `main`，功能开发使用独立工作区。
不要重新引入一个长期存在的个人集成分支来代替 `main`。

## Issue 先行与多 Agent 协作分工

统一入口是根目录 [AGENTS.md](../../AGENTS.md)，用于分流工具身份；仓库硬规则和
Apple 应用操作规范仍以 `CLAUDE.md`、`apps/apple/CLAUDE.md` 为准，保持两份文件原文，
不将它们改成重定向，也不在入口中复制正文。

1. **问题定位与方案对齐（Antigravity）**：只读排查代码，与用户对齐需求、技术方案及验收边界，
   按 [codex-issue Skill](../../.agents/skills/codex-issue/SKILL.md) 在 `TianchunGu/lorvex`
   创建结构化 Issue，并可参与 PR 审查。未经用户当场明确指示，禁止修改工作区代码，
   尤其不得在日常 `main` 工作区直接写入；即使获明确编码授权，也必须先创建
   `codex/<功能名>` 分支及独立 worktree。
2. **独立分支实现与验证（Codex）**：基于 Issue 或用户直接给出的明确实现指令，
   拉取并快进个人 `main`，创建 `codex/<功能名>` 分支与独立 worktree，按下节完成实现、
   测试及适用门禁；平台范围按本文件的个人使用与验证规则，UI 默认完成受影响 Mac 页面的无头截图 QA。向 `TianchunGu/lorvex:main`
   创建关联 Issue 的 Draft PR（如有 Issue，正文写 `Closes #编号`），附验证证据与待人工验收项。
   不在日常 `main` 工作区直接开发，也不因形式要求为明确的直接指令另建 Issue。
3. **Review 与合入**：检查方案、最终差异和验证证据，完成必要人工验收；获得用户确认后，
   个人功能／修复以 Squash and merge 合入 `main`，按下节清理已合并分支与工作区。
   上游同步 PR 仍使用 Merge commit。建单、提 PR 不自动授权合并、发布或向上游贡献。

开始前先核对工作区；若其他 Agent 留有未提交改动，保留现场，不 reset、stash 或提交他人的文件，
也不切走其分支。独立实现工作可从最新 `origin/main` 创建 worktree；日常 `main` 的快进等现场
干净后再做，不用清理并发改动来满足“干净”的形式要求。验证按本文件的平台范围和改动类型选取：Swift 改动运行
`apps/apple/script/verify_mac.sh`（核心改动另加 `--core`）；推送前运行
`apps/apple/script/verify_static_gates.sh`；纯文档改动核对内容与静态门禁，不启动应用或截图流程。

## 个人修改

1. 拉取 `origin`，让本地 `main` 快进至 `origin/main`。
2. 从最新个人 `main` 创建 `codex/<功能名>` 分支及独立工作区。
3. 完成修改、自审及适用检查。Swift 修改执行
   `apps/apple/script/verify_mac.sh`，核心修改另加 `--core`；推送前执行
   `apps/apple/script/verify_static_gates.sh`。提交只包含本任务内容，使用中文语义提交
   和 GitHub noreply 提交身份，遵循仓库的公开安全要求。
4. 将功能分支推送到 `origin`，显式指定目标仓库与基分支创建 Draft PR：

   ```sh
   gh pr create --repo TianchunGu/lorvex --base main --head codex/<功能名> --draft
   ```

   命令中的 `<功能名>` 是占位符，运行前替换为真实名称。PR 附相关 Issue、
   验证结果及必要的界面截图，验证通过后转为可合并。
5. 使用 **Squash and merge**（`gh pr merge --squash`）合并，随后更新本地 `main`。
   仓库已开启自动删除已合并分支，远程功能分支会在合并后自动清理；确认 `main` 已包含
   压缩提交后，可删除对应的本地已完成分支（使用 `git branch -D`）；仍被其他 PR 或
   工作区引用的分支继续保留。

`main` 强制要求 PR，审批人数为 0，管理员同样遵循规则，禁止强推和删除。
仓库启用 Squash and merge（默认用于个人 PR，默认提交标题取 PR 标题）和 Merge commit
（仅保留给上游同步 PR，以维持与 `upstream-sync` 的共同祖先），禁用 Rebase 合并，
开启合并后自动删除头分支，不要求线性历史。`main` 上已有的历史合并提交保持原状，不做重写。
Apple CI 当前仅手动触发，因此不把它绑定为必需状态检查；本地验证证据仍需提供。

## 构建产物与增量缓存管理

`.build` 是可重新生成的本地构建缓存，不是交付物。按任务生命周期管理，
清理缓存不等于删除工作区；分支与工作区的删除仍按上节的合并与保留规则处理。

1. **开发期间保留增量缓存。** 正在修改、调试或验证的工作区保留 `.build`，
   不在每次构建或测试后清空。各工作区使用独立构建目录，不把不同分支的 `.build`
   链接到同一目录，以免并行构建互相影响。
2. **任务完成或工作区闲置后清理。** 完成该任务的实现、验证与提交，且不再继续近期迭代，
   或工作区已暂停使用时，应回收构建产物；等待评审也不需要长期保留完整编译缓存。
   同时检查 `apps/apple/.build` 和单独构建核心包产生的 `apps/apple/core/.build`。
3. **清理前检查进程占用。** 结合 `ps` 与 `lsof` 核对进程的工作目录、可执行文件和打开文件，
   确认没有编译、测试、预览、应用或 MCP 服务正在使用目标工作区及其构建目录。
   最近修改时间只能作为辅助依据；占用或并发 Agent 的工作状态不明确时，跳过并报告，
   不为清理强制终止进程，也不删除正在使用的产物。
4. **先保留验证记录，再清理产物。** 源代码、未提交改动、`Package.resolved`、Git 分支、
   工作区和历史会话必须保留。测试日志、截图、审核证据、发布归档及配套调试符号不是
   可随缓存丢弃的文件；若有记录暂存在 `.build`，先迁出并核对完整性，遵守现有隐私与
   忽略规则，不将本地敏感记录提交到公开仓库。
5. **只清理已核对的构建目录。** 日常优先使用 `swift package clean` 回收编译产物并保留
   已下载依赖；长期闲置时可完整移除目标包的 `.build`，下次使用时重新准备依赖和构建。
   不用跨工作区的通配符批量删除，也不把 `swift package reset` 作为每次验证后的固定动作。
   从目标工作区根目录执行下面的命令，且仅处理实际构建过的包：

   ```sh
   (cd apps/apple && swift package clean)
   (cd apps/apple/core && swift package clean)
   ```

6. **收尾核对并报告。** 核对工作区仍存在、源代码与 Git 状态未被清理改变、验证记录可用；
   记录清理目录、因占用而保留的目录及磁盘可用空间的前后差值，不把目录占用之和当作
   实际释放空间。纯文档任务不为清理或核对缓存而启动新的构建、应用或截图流程。

## 同步上游

先检查工作区干净，并核对远程地址。以下命令在日常工作区执行，镜像分支不得在其他
工作区被检出；若 Git 拒绝切换，应先检查工作区占用，不能强制覆盖。

```sh
git fetch upstream
git fetch origin
git switch upstream-sync
git merge --ff-only origin/upstream-sync
git merge-base --is-ancestor upstream-sync upstream/main
git merge --ff-only upstream/main
git push origin upstream-sync
git switch main
git merge --ff-only origin/main
git switch -c codex/sync-upstream-YYYYMMDD
git merge --no-ff upstream-sync
```

将 `YYYYMMDD` 替换为日期；同日再次集成时使用不同后缀。各命令依次执行，任何一步
失败即停止，不继续运行后续命令。祖先检查也会拦住上游回退到较早提交的情况，
不能只依赖 merge 的“已经是最新”提示。如果祖先检查或快进失败，检查是否发生上游历史改写或镜像
误入个人提交，保留现状并报告，不 reset 或强推。

在同步集成分支解决冲突、审查上游变化、运行适用验证，再向
`TianchunGu/lorvex:main` 提 PR，**必须使用 Merge commit 合并**（不要对上游同步 PR
使用 Squash，否则 Git 会丢失与 `upstream-sync` 的共同祖先，导致后续同步重复冲突）。
冲突修复和个人适配都留在集成分支，不能写回 `upstream-sync`。合并后更新本地 `main`，
镜像分支仍与上游一致。

## 已有分支的保留依据

2026-12-10 整理时：

- `codex/personal` 曾通过 [fork PR #1](https://github.com/TianchunGu/lorvex/pull/1)
  集成输入法修复；通过 [fork PR #2](https://github.com/TianchunGu/lorvex/pull/2)
  合入 `main` 后，停止其第二主分支用途，与已完成的
  `codex/personal-ime-composition` 一起清理。
- `codex/fix-ime-composition` 被
  [上游 PR #16](https://github.com/boyugou/lorvex/pull/16) 和现有工作区使用，保留。
  在该 PR 关闭或合并并确认工作区不再使用前，不删除或重写。
- `codex/lorvex-182-runtime-check` 相对整理前的 `main` 尚有 5 个未合入提交，
  同时落后 163 个提交；保留待独立审查，不自动合入或删除。
- `codex/lorvex-sequoia-ios18` 相对整理前的 `main` 没有独有提交，落后 159 个提交；
  本次仍保留，不扩大清理范围。这些数量是整理时的历史快照。

## 后续向上游贡献

向上游贡献是独立决定，不随 fork 内部合并自动发生。获得明确指示后，
从最新 `upstream-sync` 创建只包含目标功能的贡献分支，排除 fork 专属的
`docs/development/FORK_WORKFLOW.md`、根目录 `AGENTS.md` 与整个 `.agents/` 目录，
以及个人 Mac 验证脚本、配套测试、`Package.swift` 中的可选 Mac 验证配置等其他个人修改，
按上游贡献的明确范围验证后再向 `boyugou/lorvex:main` 创建 Draft PR。
现有上游 PR #16 继续保留原有关系。
