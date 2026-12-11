# Mac 工时间轴编辑（Issue #29）

关联：[Issue #29](https://github.com/TianchunGu/lorvex/issues/29)。

## 实现契约

- Mac 今天与日历日视图对今天／过去日期保留 42% 实际工时带；未来日期隐藏。
  周视图只拆分有工时的列，空列保留 Option 拖选与右键补录。
- 空白拖选打开预填弹窗并聚焦任务搜索；已结束记录支持平移和上下边调整。
  进行中记录只允许点击修正，拖动写入前还会复查当前记录是否已结束。
- 右侧任务落点按预估时长（默认 30 分钟）补录，截断到当前时刻；无冲突直接写入，
  冲突或写入时新出现冲突则转预填弹窗。左侧继续设置计划时间。
- 两种弹窗共用日期／时间胶囊、72pt／小时的水平轨道和时长预设。
  默认五分钟步进，Option 一分钟，邻近边缘磁吸；轨道显示其他工时、未来区域、
  当前时刻及重叠片段，并支持拖拽边缘自动横向滚动。
- 时间胶囊仅在显示的日期内编辑，禁用未来时间及不足一分钟的调整；
  到达一分钟时，结束时间的「−1 分钟」禁用。选择小于等于开始的结束时间不会隐式翻日。
- 起止时间计算使用显式产品时区；网格的设备日历坐标先转换为产品日期。
  跨午夜记录显示结束日期，相邻日显示 `+1 天`。轨道按实际经过的时间绘制，
  夏令时切换日可为 23／25 小时，刻度标记该时区实际时钟。
- 拖动写入成功后先将规范服务返回的记录更新到日历，再清除预览并释放忙碌状态；
  后续同步不占用拖动状态。短块上下把手按块高缩小，点击把手也可打开编辑。
- 新建和已结束记录的调整支持窗口级撤销／重做。重做新建使用新规范 ID；
  同一记录的后续撤销项共享身份，所有工时撤销写入串行执行。
- 不修改 schema、CloudKit 协议、备份和 MCP 工具，不增加其他平台界面。

## 验证

运行目录为 `apps/apple`：

```sh
script/verify_swift.sh --filter 'WorkSession(CreateSheet|Interval|Undo)Tests'
script/verify_swift.sh
script/verify_static_gates.sh
swift build -j 4 --product LorvexApple
LORVEX_TOUR_EXTRA_ARGS='-uiPreviewPastWork' script/ui_tour_macos.sh light <outdir>
LORVEX_TOUR_EXTRA_ARGS='-uiPreviewPastWork' script/ui_tour_macos.sh dark <outdir>
```

定向用例覆盖今日／历史默认区间、多时区、进行中记录避让、时长锚点、
五分钟／一分钟吸附、非整点边缘磁吸、未来截断、跨午夜、DST 日界、
创建与调整撤销、快速撤销／重做、创建后调整的完整重做链和冲突写入拒绝。

### 2026-12-11 评审修复

针对 [PR #31 的评审](https://github.com/TianchunGu/lorvex/pull/31#issuecomment-7606561947)：

- 删除结束时间隐式加一天的分支，时间胶囊与端点写入共用合法区间校验。
  新增一分钟减量、提前结束、未来小时禁用、零时长记录和显式跨午夜回归用例。
- 水平与垂直把手均使用原生 pointer style，移除全局光标栈 push／pop。
- 已有工时底块保留 tooltip 和扫选手势；扫选起点与拖动更新共用一分钟／五分钟步进、
  邻边与磁吸阈值；增加 `14:23` 非整五分钟起点回归。
- 日历先接收规范写入结果再撤掉预览；12pt 短块的上下热区各为 3pt，中间保留 6pt 平移区。
- 水平卡扣可见宽 6pt、抓取区宽 14pt，重叠态使用警告色；今天／昨天采用小号边框按钮和选中态。
- 工时带右键仅传产品日期，由弹窗读取工作时间配置；自动滚动等待视口宽度大于 56pt。
- 已同步 `origin/main` 的 `fb63cf3a`（#28）。继续保持 Draft，真实交互验收未勾选。

### 2026-12-11 验证记录

| 检查 | 结果 |
| --- | --- |
| `swift build -j 4 --product LorvexApple` | 通过 |
| 定向 `verify_swift.sh --filter 'WorkSession(CreateSheet\|Interval\|Undo)Tests'` | 20 个测试、3 个套件通过；默认区间用例另覆盖 3 个产品时区 |
| 最终时间轴与工时定向回归 | 工时套件加 `CalendarGridMoveTests`，共 38 个测试通过；另加入 `ReviewAutosaveCompositionTests`，39 个测试、4 个套件通过 |
| 默认区域环境下 `script/verify_swift.sh` | 构建通过；727 个 XCTest 无失败、2 个跳过；核心 Swift Testing 的 234 个测试通过；应用 Swift Testing 的 5531 个测试报告 111 个问题：110 个区域相关文案／日期问题，另有回顾页中文组合输入自动保存等待超时一次 |
| 固定 `en_US`／`(en)` 的完整应用 Swift Testing | 5531 个测试、362 个套件全部通过（133.211 秒）；区域断言及回顾组合输入用例均通过 |
| `script/verify_static_gates.sh` | 已包含新增源文件、测试和文档，交付前整套静态门禁通过 |
| 中文 Mac 无头截图 | 浅色 14 张、深色 14 张，全部完成并审查；使用预览内存库 |

默认区域运行的典型失败是 `reviewSentenceWording` 输出 `1 tasks` 而断言要求
`1 task`，以及 Spotlight、分享文本和日期短语的固定英文断言。本改动未调整这些
被测业务文案和测试。默认完整运行还在 `ReviewAutosaveCompositionTests.swift:69`
出现一次 5 秒自动保存等待超时；该用例在英文完整套件及默认区域定向复跑中通过，
保留原始失败记录，不将这次超时归因为区域问题。默认 `verify_swift.sh` 未标记全绿。

英文完整应用套件的复现方式（先由 `verify_swift.sh` 构建当前测试和编译字符串目录）：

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

### 截图审查

原始产物留在忽略目录 `dist/issue29-review-qa/{light,dark}`，未写入真实用户数据库，
不将构建、测试日志和整批原始截图提交 Git。另选五张合成数据界面图供 PR 直接查看：
[日视图](../../../../docs/images/mac-work-session-day-29.png)、
[区间编辑器](../../../../docs/images/mac-work-session-editor-29.png)、
[深色重叠修正](../../../../docs/images/mac-work-session-overlap-dark-29.png)、
[五分钟选区](../../../../docs/images/mac-work-session-short-29.png)、
[一分钟与当前时刻边界](../../../../docs/images/mac-work-session-minute-boundary-29.png)。
两种外观均检查了以下 14 个状态：

| 预览停点 | 结论 |
| --- | --- |
| `work-today`、`work-calendar-day` | 计划／实际标签和 58%／42% 分栏清晰；短记录按最小显示矩形分列并使用单行标签，相邻工时文字没有相互遮挡 |
| `work-calendar-week` | 有工时的列拆分，空列与未来列保持全宽；窄列标题截断保留 tooltip，未越过列边界 |
| `work-create`、`work-create-search` | 今天按钮有明确的选中描边；长标题可换行；任务候选列表、轨道、未来斜纹、当前时刻线、预设与保存按钮均可见；未选任务时保存禁用 |
| `work-edit`、`work-edit-overlap` | 编辑时排除自身；重叠片段与冲突列表一致，删除和保存并确认按钮无遮挡 |
| `work-overlap`、`work-overlap-many` | 单条／多条冲突均显示警告；较长冲突列表可滚动，未挤掉底部按钮 |
| `work-cross-midnight` | 显示结束日期和 `+1 天`；午夜两侧轨道连续，40 分钟选区可见 |
| `work-short-interval` | 五分钟选区的把手位于区间外，保留主体拖动区域；外侧留白让午夜端点把手也可见 |
| `work-minute-precision` | 一分钟区间的结束时间网格仅开放合法时间；`−1 分钟` 因最小时长禁用，`+1 分钟` 因当前时刻上限禁用 |
| `work-task`、`work-review` | 原有详情与复盘工时入口、汇总及区间列表保留 |

浅色与深色的正常选区、警告选区、已有工时底块和未来斜纹均可辨认。
这是视觉审查结论，没有将其表述为经过仪器测量的对比度认证。

## 待人工验收

- 真正 Mac 窗口中的空白拖选、Option 拖选、右键补录和上下把手命中／磁吸手感。
- 触控板横向滚动、拖动靠近轨道边缘时的自动滚动、Option 一分钟精调。
- 列表任务跨计划区／实际区拖放、与双指缩放及纵向滚动的手势协调。
- 中文 IME 组合态搜索与 Return 保存、Tab 焦点顺序及 VoiceOver。

截图只证明布局和可见状态；不将这些人工项视为已通过。
