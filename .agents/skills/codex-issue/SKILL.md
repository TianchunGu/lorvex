---
name: codex-issue
description: 将已对齐的 Lorvex 需求整理为供 Codex 执行的结构化 GitHub Issue，适用于起草执行单或用户明确要求建单的场景。
---

# Codex 执行 Issue

将问题、代码依据、已确认设计、工程约束和验收标准交接给 Codex。本技能只读调研与建单，
不修改工作区代码，不创建实现分支或 PR。角色边界见 [AGENTS.md](../../../AGENTS.md)，
分支与交付规则以 [FORK_WORKFLOW.md](../../../docs/development/FORK_WORKFLOW.md) 为准。
下文命令从仓库根目录执行，正文中的源码路径均使用仓库相对路径。
默认验收范围为 Mac，统一引用
[个人使用与验证范围](../../../docs/development/FORK_WORKFLOW.md#个人使用与验证范围)；
不要将上游全平台测试／发布要求原样加入个人 Issue，其他端仅按用户明确指令纳入。

## 只读前置检查

1. 阅读 `CLAUDE.md`、`docs/development/FORK_WORKFLOW.md`、`apps/apple/CLAUDE.md`。
   用 `git status --short` 核对现场；保留其他工作，不清理、暂存或改写工作区。
2. 阅读相关源码与测试，定位精确文件、调用链和触发机制。区分已确认事实、推断和待验证假设，
   不把 Issue 描述或历史结论直接当作现状证据。关键设计尚未对齐时，先向用户澄清再建执行单。
3. 核对 `apps/apple/docs/development/ENGINEERING_TRAPS.md`、
   `apps/apple/script/source_hygiene_rules/` 与 `apps/apple/docs/design/DESIGN_SYSTEM.md`，
   只把本问题相关的陷阱、令牌和静态门禁项写进约束。实现行绑定若仅复述旧实现，
   按操作手册要求建议以行为测试替代，不机械要求保留旧代码结构。
4. 查询 `TianchunGu/lorvex` 当前标签、近期 Issue 与重复问题；参考 #13、#15 的结构和证据粒度，
   不复制其结论或把其特定 UI 方案泛化。优先关联已有 Issue，避免重复建单。
5. 对照 `CLAUDE.md` 与 `apps/apple/script/verify_public_safety.py` 审查公开正文、附件和命令输出：
   不含本机绝对路径、个人邮箱、密钥或签名信息，仅使用仓库相对路径。

可用只读查询示例：

```sh
gh label list --repo TianchunGu/lorvex
gh issue list --repo TianchunGu/lorvex --state all --limit 20
gh issue view 13 --repo TianchunGu/lorvex
gh issue view 15 --repo TianchunGu/lorvex
```

## 正文模板

根据真实证据填写以下五节，删掉说明占位文字。写明方案的适用边界与非目标；不能确认的部分
明确标记待验证，并说明验证方法。根因尚未证实时，不写成已确认结论。

```markdown
## 背景 / 问题现象

描述触发条件、实际与预期行为、影响范围，以及关联 Issue / PR。

## 现状根因定位

列出仓库相对路径、相关符号与触发机制；分别标注已确认事实、推断和待验证假设。

## 目标设计（已确认）

写清已对齐的交互、结构、状态与数据边界、必要的兼容行为，以及非目标。

## 工程约束与陷阱提醒

引用 CLAUDE.md、docs/development/FORK_WORKFLOW.md、apps/apple/CLAUDE.md、
apps/apple/docs/development/ENGINEERING_TRAPS.md，以及与本任务相关的设计令牌和门禁项。
要求 Codex 从最新个人 main 创建 codex/<功能名> 分支及独立 worktree，
向 TianchunGu/lorvex:main 提关联本 Issue 的 Draft PR；不在日常 main 直接开发。

## 验收标准

- 给出可验证的行为、边界与适用的定向测试命令。
- Swift 改动默认运行 apps/apple/script/verify_mac.sh；核心改动另加 --core。
- 推送前运行 apps/apple/script/verify_static_gates.sh；纯文档改动做静态门禁与内容核对。
- UI 改动按 apps/apple/CLAUDE.md 检查受影响 Mac 页面的无头截图，记录视觉结论。
- 平台范围按 docs/development/FORK_WORKFLOW.md；其他端问题只有影响 Mac 或数据安全时才作为默认阻塞项。
- 列出必须人工验收的交互、设备条件及自动验证的局限；未实测的项目保持待验收。
```

## 建单与交接

仅在用户要求起草时，交付可审阅正文，不发布。用户已明确要求建 Issue 且方案对齐后，
直接创建，不重复请求相同授权。查询到重复单、关键决策未定或发布失败时停止创建，
报告已有链接、缺失决策或失败原因，不盲目重试而产生重复 Issue。

使用连接器时，将目标仓库显式设为 `TianchunGu/lorvex`。使用 CLI 时，所有建单命令必须带
`--repo TianchunGu/lorvex`，不能依赖远程默认值；标签从当前查询结果中选择。
例如新功能可选 `enhancement`，缺陷用 `bug`，文档用 `documentation`。

最终正文写入工作区外的临时文件，以 `--body-file` 传递，保留真实换行；不要把多行正文
拼进 shell 命令或把示例占位内容直接发布：

```sh
lorvex_issue_body="$(mktemp -t lorvex-issue)"
# 将已完成公开安全检查的最终正文写入该临时文件，再按实际问题替换标题和标签。
gh issue create --repo TianchunGu/lorvex \
  --title '功能：简述已确认的目标' \
  --label enhancement \
  --body-file "$lorvex_issue_body"
```

创建后读取返回的 Issue，核对仓库、标题、标签与正文完整性，交付 Issue 链接及未解决的验收项。
建单不授权实施、合并、发布或向上游贡献；后续执行由 Codex 按 fork 流程承接。
