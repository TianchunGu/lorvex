# Mac 时间轴缩放与精确选时（#5）

目标：今天右侧日程和日历日／周网格支持指针锚定的纵向缩放；默认 15 分钟，精细级别 5 分钟。月视图不变，不修改数据库、同步或 MCP。

前提：复用 CalendarWeekGridView 与 CalendarGridMove；保留移动的相对偏移，并保留现有最短时长（新建／任务拉伸 15 分钟，事件拉伸 20 分钟）。48–240pt/小时，144pt/小时进入精细级别。各网格持有自己的视图状态。

实施：
1. 提取比例、锚点与新建范围的纯函数；将当前步长传到新建、移动、拉伸、任务拖入和预览。
2. 为滚动视口加入 AppKit 捏合事件桥，仅消费本网格内的捏合；拖动中冻结比例和步长，普通滚动照常分发。
3. 加入原生缩放菜单、键盘快捷键和辅助功能标签；刻度随精度更新，文字和列宽不缩放。
4. 验证时间换算、连续锚定、极限、日边界、非整刻偏移和预览；运行 Swift 全量与静态门禁；检查浅／深色截图。
5. 提交并推送至个人 fork，建立关联 issue 的 Draft PR，记录真实触控板和 VoiceOver 的待验收项。

验收风险：SwiftUI 滚动布局异步，缩放定位必须等待新内容高度；初始自动定位不得覆盖手动缩放。截图与合成输入不能替代真实触控板冲突验收。

回退：撤销功能提交即可恢复固定时间轴，无业务数据迁移。人工验收前保持 PR 为 Draft；不发布 TestFlight，也不向上游提交。

## 实现与验收记录

- 日／周／今天共用同一比例状态与换算；300% 起启用 5 分钟步长，范围 100%–500%。缩放只写视图状态。
- 捏合由仅覆盖滚动视口的 AppKit 事件桥接收，命中测试继续交给原有事件块；普通滚动事件不被拦截。拖动中不改变比例或步长。
- 缩放定位等新内容高度就绪后执行，并丢弃旧定位请求；菜单缩放以视口中心为锚点。
- 新建预览与提交共享范围计算，短拖动的 60 分钟回退一致；事件／任务的移动和拉伸预览共享最终落点算法。
- 任务拖入：Mac 原生拖动剪贴板识别任务，以已加载任务的实际时长预览范围，按现有顺序放置并钳制在日内；不改写拖动载荷。不认识的任务不显示推测范围，释放后的载荷读取和写入仍走原来的路径。
- 依据：[AppKit 拖动更新与剪贴板检查](https://developer.apple.com/documentation/appkit/nsdraggingdestination/draggingupdated(_:))；[SwiftUI 的 itemProviders 只在 performDrop 内有效](https://developer.apple.com/documentation/swiftui/dropinfo/itemproviders(for:)-93409)。实现没有在 SwiftUI 的 hover 回调中提前调用 itemProviders。

自动验证：`apps/apple/script/verify_swift.sh`、`apps/apple/script/verify_static_gates.sh`。
截图复现：在 `apps/apple` 执行 `LORVEX_TOUR_LAST_STOP=calendar-day LORVEX_TOUR_EXTRA_ARGS='-uiPreviewTimelineHourHeight 144 -AppleLanguages (zh-Hans)' script/ui_tour_macos.sh light <本地截图目录>`；深色替换 `light` 为 `dark`，默认倍率移除 `-uiPreviewTimelineHourHeight 144`。该参数仅在 DEBUG 的 `--ui-preview` 中生效。

人工验收（合并前）：

- [ ] 空白时段与事件／任务块上捏合均正常，左侧任务列表不缩放；普通双指滚动正常。
- [ ] 指针约 10:00 处连续缩放、日首／日尾、100%／500% 边界无明显跳动。
- [ ] 300% 下新建 09:05—09:35，09:00 移至 09:05；两端拉伸、任务从列表拖入及日尾预览与保存一致。
- [ ] 拖动期间捏合不改变本次操作，取消、选择、撤销与重做正常。
- [ ] ⌥⌘=／⌥⌘−／⌥⌘0 可用，VoiceOver 可识别缩放菜单、当前倍率与步长。

## 2026-12-10 自动验证结果

- `verify_swift.sh` 完成所有目标及测试目标编译、字符串目录编译。XCTest 零失败（含原有跳过）；核心服务 Swift Testing 234 项通过。
- 本机地区 `zh_CN` 下，应用 Swift Testing 5483 项产生 110 条地区相关问题报告：既有测试固定期待英文日期、时区名称、时长单位等；本次新增 8 项缩放测试均通过。
- 同一构建产物仅对测试进程指定 `en_US` 与英文后，应用 Swift Testing **5483 项／355 个套件全部通过**；没有修改系统语言／地区设置或这些既有测试。
- `verify_static_gates.sh` 对暂存的完整变更通过，包括新文件的公开安全检查；`git diff --cached --check` 通过。
- 已审查并本地保留今天、日视图、周视图共 9 张截图：100% 浅色、300% 浅色、300% 深色。文字与列宽保持正常尺寸，事件、刻度、当前时间线位置一致。截图不是实际手势或 VoiceOver 验收。

英文地区复测入口（先完成正常脚本的构建与字符串编译，在 `apps/apple` 执行；使用当前所选 Xcode 工具链）：

```sh
lorvex_developer_dir="$(xcode-select -p)"
DYLD_FRAMEWORK_PATH="$lorvex_developer_dir/Platforms/MacOSX.platform/Developer/Library/Frameworks" \
DYLD_LIBRARY_PATH="$lorvex_developer_dir/Platforms/MacOSX.platform/Developer/usr/lib" \
"$lorvex_developer_dir/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper" \
  --test-bundle-path .build/debug/LorvexAppleTests.xctest/Contents/MacOS/LorvexAppleTests \
  --experimental-maximum-parallelization-width 4 \
  -AppleLanguages '(en)' -AppleLocale en_US --testing-library swift-testing
```
