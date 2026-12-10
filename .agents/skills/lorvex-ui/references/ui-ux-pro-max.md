# ui-ux-pro-max 可选辅助

仅在需要交互方案、信息层级、无障碍或 SwiftUI 实现的额外参考时读取。
外部来源为 [ui-ux-pro-max-skill](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill)，
用法以实际安装版本的 `SKILL.md` 为准；
[上游 Skill](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill/blob/main/.claude/skills/ui-ux-pro-max/SKILL.md)
用于核对来源，不代表当前会话已经安装或加载它。

## 可用性与降级

1. 先检查当前会话可用的 Skill，或用户明确提供的安装目录。找到 `ui-ux-pro-max` 后，
   阅读其 `SKILL.md`，确认搜索脚本、数据文件和所需 Python 可用；不猜测固定安装路径。
2. 若 Skill 不存在、文件缺失或执行失败，说明本次未获得可用的辅助结果，继续使用 Lorvex
   现有规范、源码和验证流程。不要为了一个可选查询自动安装软件、下载并执行远端代码，
   或修改 Agent 的全局配置。用户另行要求安装时，按该安装任务处理。
3. 此接入采用按需调用，不在仓库内复制第三方 Skill、脚本或数据；它不是构建或验收依赖。

## 定向查询

先用一个明确问题组织查询，再选择该版本支持的参数。当前上游支持 UX 领域与 SwiftUI
技术栈查询。以下示例从仓库根目录执行；先将 `uiux_skill_dir` 设为已核实、包含
`SKILL.md` 和 `scripts/search.py` 的安装目录，使用该版本支持的 Python 命令：

```sh
python3 "$uiux_skill_dir/scripts/search.py" "keyboard focus visibility" --domain ux
python3 "$uiux_skill_dir/scripts/search.py" "accessible labels" --stack swiftui
```

只执行与问题有关的查询，不要求两条都运行。查询仅使用通用交互术语，不放入真实任务、
评论、日历或其他私人数据。结果为空或偏题时，可缩小问题重试一次；仍不匹配就按降级路径
继续，不把通用建议冒充该工具的有效结论。

## 将建议落实到 Lorvex

- 把结果当作候选建议，逐条检查平台、API 与当前源码是否适用。SwiftUI 指南不能自动覆盖
  AppKit、watchOS 或 WidgetKit 的限制，Web 的 CSS／ARIA 示例也不能直接转成原生实现。
- 用户当前需求和仓库规则优先。视觉规则映射到 `LorvexDesign` 与现有共享组件，
  动效走项目的 Reduce Motion 辅助函数，验证沿用 [主 Skill](../SKILL.md) 的流程。
- Lorvex 已有设计系统。即使新增页面，也先沿用现有体系；不因外部 Skill 的新页面流程
  自动运行 `--design-system`、`--persist` 或 `--force`，不生成第二份 `MASTER.md`、
  独立令牌集或逐页覆盖文件。用户明确要求整体视觉重设计时，将其作为单独范围对齐。
- 在工作说明或 PR 中简要记录实际采用的建议、对应改动和验证结果；不写入完整搜索输出。
  未使用该辅助时无需补跑，调用成功也不能替代项目门禁与截图 QA。
