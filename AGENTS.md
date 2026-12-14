# Lorvex Agent 协作入口

始终使用简体中文回答，代码、命令、专有名词和用户明确要求保留的原文除外。

本文件适用于个人 fork [TianchunGu/lorvex](https://github.com/TianchunGu/lorvex)，
参考归档分支 `archive/personal-219` 中的 Agent 协作约定，按当前仓库结构整理。
本入口维护个人工作流程与授权边界；产品架构、数据契约及安全规则由现有操作手册维护。

## 共用前置必读

开始工作前阅读：

1. [CLAUDE.md](CLAUDE.md)：仓库硬规则、架构边界与公开安全要求。
2. [apps/apple/CLAUDE.md](apps/apple/CLAUDE.md)：Apple 应用开发、设计规范与验证流程。
3. [ROADMAP.md](ROADMAP.md)：当前工作范围；结合工作区状态和近期提交确认任务背景。

涉及视图、手势、异步状态、存储或同步时，还须阅读
[ENGINEERING_TRAPS.md](apps/apple/docs/development/ENGINEERING_TRAPS.md)。
扩展核心前阅读 [Swift 核心决策记录](docs/decisions/pure-swift-core-port.md) 与
[架构说明](apps/apple/docs/architecture/apple-native-architecture.md)。

用户当前明确指令优先。个人 fork 的默认平台范围和交付范围按本文件执行，
上游手册中的架构、数据兼容性、隐私和公开安全规则继续适用。

## 工作原则

- 从用户目标、事实依据、约束和验收标准出发；区分事实、推断与待验证假设。
- 优先选择生命周期综合成本低、概念少、边界清晰的实现，不为假设需求预先增加复杂度。
- 目标明确时直接执行；能通过代码、文档或工具查明的信息先自行核实。
  不同选择会显著影响数据、兼容性或任务方向时，再确认关键问题。
- 完成授权范围内的实现、验证和交付；报告实际检查结果、失败及验证边界。
  不把缩小测试范围、切换语言或单独重跑通过描述为修复了产品问题。

## 按运行身份分工

身份按当前运行工具判断，不因使用的模型或其他 Agent 留下的上下文而互换职责。

| 运行身份 | 默认职责 | 写入边界 |
| --- | --- | --- |
| Antigravity | 只读调研、需求与设计对齐、技术方案、Issue 起草与 PR 审查 | 修改代码须有用户明确授权；获得授权后也在独立分支和 worktree 中实现。 |
| Codex | 根据 Issue 或用户直接给出的实现指令，完成修改、自审、验证及授权交付 | 从最新个人 `main` 创建 `codex/<任务名>` 分支和独立 worktree，不在日常 `main` 工作区直接开发。 |

用户直接给出的明确实现指令无需为形式另建 Issue。已有 Issue 时，在 PR 中关联它并说明验收结果。
如使用子 Agent，每个只承担一个边界明确的目标，由主会话验收；不在仓库规则中固定模型或推理设置。

## 分支、提交与 PR

- `origin` 指向个人 fork `TianchunGu/lorvex`，`upstream` 指向 `boyugou/lorvex`；操作前核对实际地址。
- 日常工作区保留在 `main`。从最新 `origin/main` 创建任务分支及独立 worktree。
  保留其他任务或 Agent 的未提交改动，不擅自 reset、stash、切换其分支或将其文件纳入提交。
- 使用中文语义提交和 GitHub noreply 提交身份，只提交本任务文件；尊重忽略规则，不创建空提交。
- 检查通过后推送任务分支，显式向 `TianchunGu/lorvex:main` 创建 Draft PR。
  PR 说明最终行为、验证证据和限制，避免将上游误设为目标仓库。
- 个人功能、修复及文档 PR 默认使用 **Squash and merge**；上游同步 PR 使用 **Merge commit**，
  保留上游提交关系。不要强推 `main`、重写已有历史或关闭分支保护来绕过 PR。
- 合并、向上游贡献、安装应用和发布按用户授权执行。用户已明确要求“推送到 fork 的 main”时，
  完成检查、PR 和合并，再同步本地 `main`，无需为同一动作重复确认。
- 合并后核对本地与远程提交、文件内容及工作区状态；确认不再被使用后清理任务分支和 worktree。

## 上游同步与贡献

上游同步从最新个人 `main` 创建 `codex/sync-upstream-<日期>` 分支，合并最新 `upstream/main`，
检查差异、解决冲突并完成适用验证，再通过 fork 内部 PR 合入。
保留本文件等 fork 专属约定，不恢复旧归档分支中的产品实现或已移除的工作流程依赖。

同步报告区分“保留完整上游提交历史”和“文件内容完全一致”；存在个人文件或冲突适配时明确说明。
不要一律选用个人版本解决冲突后声称完整同步。数据兼容性或共享核心冲突无法可靠解决时，
保留现场并报告阻塞原因，不强行覆盖。

向 `boyugou/lorvex` 提交新的 Issue 或 PR 须有用户明确授权。
获准后从最新上游创建只包含目标改动的贡献分支，排除根目录 `AGENTS.md` 及其他 fork 专属文件。
个人 fork 内部合并不自动授权上游贡献或产品发布。

## 默认维护与验证范围

本个人 fork 默认以 **macOS 使用和贡献验证**为目标，保留完整上游实现。
纯 iOS、iPadOS 或 watchOS 的专属构建、截图、运行时安装与发布不属于默认交付范围；
共享核心、存储、同步和数据库兼容性门禁继续适用。其他端问题影响 Mac 或数据安全时必须处理或报告阻塞。

| 改动类型 | 验证要求 |
| --- | --- |
| 纯文档 | 核对内容、链接与命令；运行静态门禁，不额外运行 Swift 全量套件或 UI 截图。 |
| Swift 或 MCP | 使用现有 `apps/apple/script/verify_swift.sh` 构建与测试；迭代时可用 `--filter`。 |
| 核心包 | 在 Swift 验证入口增加 `--core`，检查存储、迁移和同步契约。 |
| Mac UI | 使用现有设计令牌和组件，完成受影响 Mac 页面的无头截图与必要交互验收。 |
| 推送前 | 运行 `apps/apple/script/verify_static_gates.sh`，保留验证证据。 |

当前 `verify_swift.sh` 覆盖完整 SwiftPM 目标图，不能称为专用 Mac 验证入口。
测试细节、语言环境和截图命令见
[VERIFICATION.md](apps/apple/docs/development/VERIFICATION.md) 与
[DESIGN_SYSTEM.md](apps/apple/docs/design/DESIGN_SYSTEM.md)。
测试语言参数仅限定到测试进程，不修改系统语言或用户偏好；报告区分完整运行、过滤运行、跳过项和已知失败。
架构、数据契约及公开安全检查失败时，不通过删除检查或放宽断言掩盖问题。

## 本机应用与用户数据

日常使用默认选择官方签名发布版；源码同步、官方安装包版本和本机安装版本分别核对、分别报告。
不得因完成代码修改而自动覆盖已安装应用，也不得用本地开发构建替代官方日常版本，除非用户明确要求。

用户授权重装或升级时，先核对安装来源、版本、签名和存储权限，保留可用的数据备份，
仅替换应用包并验证启动、数据和同步状态。不要将常规重装当作恢复出厂或清空数据授权。
旧 MCP 连接中断时，区分新 helper 的可用性与已有客户端的缓存连接状态。

持有真实 Lorvex 数据的机器不得运行 `verify_all.sh`、`reset_production_app_group.py`
或带真实 App Group 重置的 MCP smoke 流程。需要制作 DMG 时，按
[分发说明](apps/apple/docs/DISTRIBUTION.md) 使用 `--skip-runtime-verification`。
签名材料、个人数据、备份与本机路径仅保留在本地忽略目录或仓库外，不写入公开文件。

## 构建缓存与收尾

开发期间保留增量缓存，各 worktree 使用独立构建目录，不共享或链接不同分支的 `.build`。
任务完成或工作区长期闲置后，先用 `ps`、`lsof` 核对占用并保留测试日志、截图等验证材料，
再清理实际使用过的包缓存。优先使用 `swift package clean`；不每次重置依赖、不跨 worktree 通配删除，
不为清理而终止仍在使用缓存的进程。

清理不得删除源代码、未提交改动、`Package.resolved`、发布归档或配套调试符号。
构建产物清理、已完成分支删除与 worktree 删除分别核对，不能将缓存视为唯一交付证据。
