# Lorvex Agent 协作入口

本文件是 `TianchunGu/lorvex` 的薄指针与角色分流表。仓库硬规则仍由原有操作手册维护，
不在此复制，也不替换两份 `CLAUDE.md`。

## 共用前置必读

所有 Agent 开始工作前，按顺序阅读并遵守：

1. [CLAUDE.md](CLAUDE.md)：仓库硬规则、架构边界与公开安全要求。
2. [docs/development/FORK_WORKFLOW.md](docs/development/FORK_WORKFLOW.md)：个人 fork、
   独立 worktree、Draft PR 与 Squash／Merge 规则。
3. [apps/apple/CLAUDE.md](apps/apple/CLAUDE.md)：Apple 应用开发、设计令牌、验证与无头截图 QA。

本个人 fork 默认仅维护和验收 Mac。平台范围、共享核心门禁及上游尽力同步策略统一见
[个人使用与验证范围](docs/development/FORK_WORKFLOW.md#个人使用与验证范围)，
该范围优先于上游手册的全平台验证／发布要求，其他硬规则继续适用。

涉及 SwiftUI 视图、手势、状态、同步或架构的方案／改动前，还须阅读
[ENGINEERING_TRAPS.md](apps/apple/docs/development/ENGINEERING_TRAPS.md)。

## 按运行身份分工

身份按当前运行工具判断，不因所用模型或另一 Agent 留下的上下文而互换职责。

| 运行身份 | 默认职责 | 写入边界 |
| --- | --- | --- |
| **Antigravity（方案与评审顾问）** | 只读调研、需求与设计对齐（如 `/grill-me`）、技术方案、结构化 Issue、PR 审查 | 未经用户当场明确指示，禁止修改工作区代码，尤其不得在日常 `main` 工作区写入修改；即使获得明确编码授权，也须先按 fork 流程创建 `codex/<功能名>` 独立 worktree。 |
| **Codex（实现与验证工程师）** | 根据 Issue 或用户明确的实现指令，在独立分支完成实现、测试、适用门禁和 UI 无头截图 QA，向 `TianchunGu/lorvex:main` 提关联 Issue 的 Draft PR | 同样禁止在日常 `main` 工作区直接开发；从最新个人 `main` 创建 `codex/<功能名>` 分支与独立 worktree，遵守两份操作手册的硬规则与隐私要求。 |

标准闭环为：**Antigravity 对齐方案并建 Issue → Codex 独立 worktree 实现与验证 → Review → 确认后合入**。
用户直接给 Codex 的明确实现指令也可进入实现阶段，无需为形式另建 Issue。
合并、上游贡献与发布遵循 fork 流程及用户当前授权，不因建单或提 PR 自动执行。

## UI 设计与开发

涉及 Lorvex Apple 应用的 UI 方案、实现或界面评审时，使用项目级
[lorvex-ui Skill](.agents/skills/lorvex-ui/SKILL.md)，复用现有设计规范、组件与验收流程。
`ui-ux-pro-max` 仅作为按需辅助，未安装时不阻断工作；调用方式见该 Skill 的可选参考。
本入口不改变上表的身份分工与写入边界。

## Issue 交接

起草或创建供 Codex 执行的 Issue 时，使用项目级
[codex-issue Skill](.agents/skills/codex-issue/SKILL.md)。按改动类型执行验证：
Swift 改动默认运行 `apps/apple/script/verify_mac.sh`，核心改动另加 `--core`；
推送前运行 `apps/apple/script/verify_static_gates.sh`；UI 默认检查受影响 Mac 页面的无头截图。
其他端的维护、验证与发布仅按用户明确指令扩大范围，不作为个人 Mac 更新的默认验收项。
纯文档改动执行静态门禁与内容核对，不启动应用或无关的构建／截图流程。

任务收尾与工作区闲置时，遵守 fork 流程中的
[构建产物与增量缓存管理](docs/development/FORK_WORKFLOW.md#构建产物与增量缓存管理)。

本入口和 `.agents/` 为个人 fork 专属，后续向上游贡献时一并排除，详见 fork 流程。
