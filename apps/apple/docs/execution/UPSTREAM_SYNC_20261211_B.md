# 2026-12-11 上游同步验证（第二批）

## 同步范围与适配

- 个人基线：`c65adff5`（fork PR #35）。
- 上游目标：[`0ea5e3ed`](https://github.com/boyugou/lorvex/commit/0ea5e3ed4d6880775aaa09cda4ba8ae196693422)，
  包含上游 PR #75、#80，相对个人基线新增 17 个上游提交。
- 使用 `codex/sync-upstream-20261211-b` 独立工作区集成；镜像 `upstream-sync`
  仅快进至上游，个人适配留在集成分支。内部 PR 使用 Merge commit，保留下一次同步的共同祖先。
- 引入日历搜索与重复事件解析、当前时间附近的初始视口、快速添加日期／截止／重复结束解析、
  iPhone 清单目的地与任务规划、回顾、归档清单标识、同步状态和无障碍修复。
- 保留个人工时记录、时间轴两档精度、优先级分组、回顾任务卡片与输入法适配。
- Inspector 继续使用个人版右侧区域 35%、320–520 pt 的统一宽度策略；不并存另一套任务专用宽度策略。
- 将上游搜索时展开 Later／History 的行为扩展到个人优先级分组。搜索折叠只保留在当前搜索中，
  清空搜索后恢复原来的浏览偏好；可见任务 ID 同步使用实际展开状态。
- 上游 PR #80 带入的工具栏贡献早于个人 PR #35。保留后者的稳定工具栏所有权、非负布局内边距、
  邻接边界与搜索编辑宽度修复，并接入上游对未完成布局的模式控件提前提高显示优先级的处理。
- 日历事件使用主窗口 Inspector，与任务互斥；未计划任务栏在事件打开时保留搜索和滚动状态。
  独立日历视图仍使用自己的事件操作宿主。保留回顾任务卡片保存／关闭流程，更新回顾模式绑定。
- 本地化目录按 JSON 键进行三方合并，同一键没有双方不兼容修改。
- 无数据库 schema、迁移、同步载荷版本、依赖锁文件或签名配置变更。

## 验证结果

环境：macOS 27.2.1、Xcode 27.2（27B52）。下列命令在 `apps/apple` 执行。

| 检查 | 结果 |
| --- | --- |
| 最终完整 Swift 构建 | 通过 |
| 应用／核心服务 XCTest | 712 + 15 项，0 失败，2 项预设跳过 |
| 核心服务 Swift Testing | 235 项、36 个套件通过 |
| 最终英文／en_US 完整应用 Swift Testing | 5592 项、371 个套件全部通过，137.210 秒 |
| 默认区域完整应用 Swift Testing | 5592 项、371 个套件运行完成；64 个用例、115 个区域相关断言问题 |
| 独立核心包 | 2645 项 XCTest，0 失败、25 项预设跳过；另 1 项 Swift Testing 通过 |
| 工具栏几何回归 | 显式启用后通过，90.340 秒 |
| iOS 通用模拟器目标编译 | 通过；没有 Simulator Runtime，未执行本机 iOS 截图／UI 测试 |
| 最终受影响 Mac 界面截图 | 浅色 29 张、深色 29 张，均成功捕获并审查 |
| 最终静态门禁 | 整套通过 |

独立核心包与 iOS 编译通过后，后续更新仅涉及 Mac 目标；它们的验证输入保持一致。

默认区域结果不能标为全绿。与[当天第一轮同步](UPSTREAM_SYNC_20261211.md)的失败日志逐项比较，
原有 61 个失败用例仍在；上游新增 3 个同类失败用例、5 个断言问题：
`completedCloudSyncTimeAdvancesAndNeverReadsAsFuture` 期待英文相对时间，Mac 与 mobile 的
`one event is singular and zero events use no separate fragment` 期待英文单数形式。
合入 PR #80 前后的失败用例名单完全一致。英文重跑只设置测试进程的区域与语言参数，
不修改系统偏好。

```sh
script/verify_swift.sh
(cd core && swift test -j 4)
LORVEX_TEST_WORKSPACE_TOOLBAR=1 script/verify_swift.sh --filter WorkspaceToolbarGeometryTests
script/verify_static_gates.sh
LORVEX_TOUR_LAST_STOP=reviews-linked-day script/ui_tour_macos.sh light <outdir>
LORVEX_TOUR_LAST_STOP=reviews-linked-day script/ui_tour_macos.sh dark <outdir>
```

英文完整套件使用[前一轮记录的测试 helper 调用](UPSTREAM_SYNC_20261211.md)，
参数为 `-AppleLocale en_US -AppleLanguages '(en)'`。iOS 编译沿用项目的 XcodeGen 与锁文件准备，
将 destination 设为 `generic/platform=iOS Simulator`，关闭代码签名，未安装额外模拟器运行时。

## 截图审查与边界

最终截图覆盖今天、任务队列／审计与工时 Inspector、日历日／周／月与事件 Inspector、
未计划任务栏、习惯和回顾。仅使用 DEBUG 合成数据；真实用户数据库不参与。
日历事件直接打开与从任务栏打开的停点显示同一事件、任务栏关闭事件后的恢复停点与打开前一致，
脚本据此报告的两对相同图像属于预期内容。首轮较宽的完整 tour 存在菜单栏等辅助窗口截取失败，
没有将那些停点计为通过。

工具栏几何回归保留个人版更严格的左右边界、控件顺序、交叠、搜索边距和安全间隙断言，
并加入上游事件 Inspector、工作区隔离和程序切换回顾模式的验证。
覆盖 1320 pt 窗口、300／520 pt Inspector、隐藏侧栏、任务／事件互斥和搜索编辑状态。
另用英文合成数据补拍任务搜索，确认匹配备注与 History 结果可见；中文合成标题不匹配 tour 固定的 `team` 查询。
截图证明可见布局，合成窗口测试证明所测自动交互；真实输入法、VoiceOver 和跨设备 iCloud
仍不属于本次验证结论。

代表图：

- [浅色日历事件 Inspector](../../../../docs/images/mac-upstream-sync-20261211-b-calendar-event-light.png)
- [深色日历事件 Inspector](../../../../docs/images/mac-upstream-sync-20261211-b-calendar-event-dark.png)
- [优先级审计表与工时 Inspector](../../../../docs/images/mac-upstream-sync-20261211-b-task-audit-light.png)
- [深色今天与建议时段](../../../../docs/images/mac-upstream-sync-20261211-b-today-dark.png)
- [英文任务搜索与 History 结果](../../../../docs/images/mac-upstream-sync-20261211-b-task-search-light.png)
