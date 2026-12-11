# 2026-12-11 上游同步验证

## 同步范围

- 个人基线：`1e0d9e2e`（PR #31）。
- 上游目标：[`c8f951c6`](https://github.com/boyugou/lorvex/commit/c8f951c63196dfa778837dca957337abf24b175a)。
- 新增上游提交：`4a09161d` 修复 Mac 编辑器文档隔离、输入法组合态和撤销历史；
  `c8f951c6` 记录剩余验证与测试区域问题。
- `upstream-sync` 保持纯上游镜像；集成分支使用双亲合并提交 `cb7bc488`，
  不改写上游历史，不将个人修复写回镜像。
- 18 个上游变更文件自动合并，无文本冲突。保留个人回顾任务卡片、优先级分组和工时功能。
- 无核心包、数据库 schema、同步载荷或 CloudKit 协议变更。

## 集成修正

首轮完整运行在新增的 `DailyReviewFormBindingTests` 中中断；定向运行复现相同的
`No Observable object of type ReviewTaskPresentation found`，崩溃报告为环境对象读取断言。
该用例直接构建 `DailyReviewForm`，而个人分支的回顾任务卡片要求宿主注入
`store.mainReviewTask`。按现有 `DailyReviewJournalTests` 的方式添加环境注入，
保留上游原有的“旧日期表单不能写入当前草稿”断言。

## 验证结果

环境：macOS 27.2.1、Xcode 27.2（27B52）。命令在 `apps/apple` 中执行。

| 检查 | 结果 |
| --- | --- |
| 完整构建 | 通过；首次冷构建 283.05 秒 |
| 定向回归 | 96 个测试、12 个套件通过；覆盖编辑器、任务备注、草稿绑定、回顾、记忆、任务卡片、工时和日历拖动 |
| XCTest | 核心服务 712 项、应用 15 项，无失败；共 2 项跳过 |
| 核心 Swift Testing | 234 项、36 个套件通过 |
| 英文／en_US 完整应用 Swift Testing | 5552 项、366 个套件全部通过（138.952 秒） |
| 默认区域完整应用 Swift Testing | 5552 项、366 个套件运行完成；61 个用例、110 个区域相关断言问题 |
| 静态门禁 | 整套通过；提交前再次核对最终测试修正、文档和截图 |
| 中文 Mac 截图 | 常规预览浅色 37 张、深色 37 张；回顾任务卡片每种外观 3 张，共 80 张 |

将本轮默认区域失败名称与 PR #31 修复时保存的同步前日志逐项比较：新增失败为 0；
此前回顾中文组合输入自动保存的等待超时本轮未复现。不能据此将默认
`verify_swift.sh` 标记为全绿，非英文环境的固定英文／复数／日期断言问题仍在上游 ROADMAP 中。

定向命令：

```sh
script/verify_swift.sh --filter '(PlainTextEditorComposition|TaskNotesComposition|TaskDetailDraftBinding|DailyReviewFormBinding|DailyReviewJournal|MemoryComposerEditor|ReviewAutosaveComposition|ReviewTask.*|WorkSession.*|CalendarGridMove)Tests'
script/verify_swift.sh
script/verify_static_gates.sh
```

英文完整应用套件在上述构建和字符串目录编译后运行，不修改系统偏好：

```sh
qa_developer=$(xcode-select -p)
qa_platform="$qa_developer/Platforms/MacOSX.platform/Developer"
qa_product="$PWD/.build/out/Products/Debug"
qa_test="$qa_product/LorvexAppleTests.xctest/Contents/MacOS/LorvexAppleTests"
DYLD_FRAMEWORK_PATH="$qa_platform/Library/Frameworks:$qa_platform/Library/PrivateFrameworks:$qa_product" \
DYLD_LIBRARY_PATH="$qa_platform/usr/lib:$qa_product" \
"$qa_developer/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper" \
  --test-bundle-path "$qa_test" --experimental-maximum-parallelization-width 4 \
  "$qa_test" --testing-library swift-testing -AppleLocale en_US -AppleLanguages '(en)'
```

## 截图审查与边界

仅使用 DEBUG 预览内存库，原始截图与日志保留在忽略目录
`dist/upstream-sync-20261211`。检查任务备注长文本、每日／每周回顾、日期切换后的日回顾、
事件详情、记忆列表，以及回顾任务卡片和长清单滚动状态，两种外观下未发现新的布局问题。
记忆编辑器的草稿身份、首次保存后保留编辑器和拒绝旧草稿写入，由定向 AppKit 用例覆盖；
记忆列表截图不作为这些交互通过的证据。

常规 tour 的浅色 `calendar-search` 出现一次截图稳定性告警；另有两对日历停点捕获相同内容。
原始日志保留这些告警，不将其表述为新增编辑器回归。

合成数据代表图：

- [任务备注](../../../../docs/images/mac-upstream-sync-20261211-task-notes.png)
- [日回顾编辑区](../../../../docs/images/mac-upstream-sync-20261211-review.png)
- [深色回顾任务卡片备注](../../../../docs/images/mac-upstream-sync-20261211-review-task-dark.png)
- [深色事件详情](../../../../docs/images/mac-upstream-sync-20261211-event-dark.png)

截图证明可见布局；自动化组合输入测试直接调用文本视图方法，不等同于真实系统输入法。
真实拼音输入法、切换文档期间的晚到提交，以及 macOS 15／26 的运行验证仍按上游 ROADMAP 保留。
