# Mac 时间轴两档精度（#13）

目标：今天、日历日／周全局共享 15 分钟（48pt/小时）与 5 分钟（144pt/小时），保留现有时间语义；不修改 DB、Sync、MCP 或月视图。

实施与检查点：
1. 将密度收敛为枚举，AppSettingsStore 以本地 UserDefaults 持久化；DEBUG 预览覆盖只读，不污染偏好。
2. 单次捏合累计 ±12% 后只决策一次；同向边界也锁定；拖动阻断整次手势；阈值前仅做最大 2.5% 的渲染变换，Reduce Motion 跳过拉伸，回位使用 settle 令牌。
3. 用拥有 NSScrollView/NSClipView 和 NSHostingView 的桥接统一更新内容、文档高度及指针／视口中心偏移；同一同步布局中完成，取消原异步缩放补滚动路径。普通滚动仍由 AppKit 处理，捏合期间吞掉伴随滚动。
4. 网格线改为整个时间网格的一个 Canvas，保留字号、列宽、工作时段带区和拖放预览。
5. 两档原生控件、快捷键及无障碍朗读；清除废弃本地化 key，复用本地化时长格式。
6. 行为测试覆盖模型、手势、AppKit 同步锚定、持久化、预览和现有拖放；执行全量 Swift、英文地区复测、静态门禁及两档浅／深色截图审查。
7. 中文语义提交并推送，仅向个人 fork 的 main 创建 Draft PR，Closes #13。不合并、不发布、不向上游提交。

风险：合成输入和截图不能证明真实 120Hz 触控板的帧体验；人工验收前保持 Draft。桥接需保持环境传递、窗口尺寸变化、初始定位与普通滚动行为。
回退：撤销本功能提交，无业务数据迁移；本地精度偏好可安全忽略。

## 人工验收（合并前）

- [ ] 120Hz 触控板，块上与空白处张开／缩小：阈值、单次切换、回位、同向边界、指针锚定、日首／日尾无抖动。
- [ ] 普通双指滚动、点击、顶部两档按钮、⌥⌘=／⌥⌘−／⌥⌘0；VoiceOver 朗读当前精度；Reduce Motion 不拉伸。
- [ ] 创建 09:05—09:35、移动、两端拉伸、未安排任务与未知任务落点线；拖动中冻结档位，取消／撤销／重做。
- [ ] 今天／日／周与窗口切换、重启保留精度；月视图不受影响。

## 英文地区复测

本机 zh_CN 下部分既有测试固定期待英文。先执行 verify_swift.sh 完成构建及字符串编译，再只对测试进程指定英文地区（不修改系统设置）：

```sh
lorvex_developer_dir="$(xcode-select -p)"
DYLD_FRAMEWORK_PATH="$lorvex_developer_dir/Platforms/MacOSX.platform/Developer/Library/Frameworks" \
DYLD_LIBRARY_PATH="$lorvex_developer_dir/Platforms/MacOSX.platform/Developer/usr/lib" \
"$lorvex_developer_dir/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper" \
  --test-bundle-path .build/debug/LorvexAppleTests.xctest/Contents/MacOS/LorvexAppleTests \
  --experimental-maximum-parallelization-width 4 \
  -AppleLanguages '(en)' -AppleLocale en_US --testing-library swift-testing
```

## 2026-12-10 实现与验证记录

- 分支基于个人 `main` 的 `b08ffdd3`。两档由同一个 `AppSettingsStore` 实例共享；独立日历窗口也注入该实例。拖动中的网格保留已应用档位，操作结束后同步待应用偏好。
- 原生视口接管初始定位、普通滚动、尺寸变化和精度锚定；删除 SwiftUI 缩放补滚动与滚动阶段回调。捏合时不更新相同档位的宿主文档，视觉采样仅更新独立修饰器；切档才同步更新文档和 clip origin。
- `CalendarTimelineZoomTests` 共 16 项：两档、阈值单次锁定、同向边界、弹性上限、Reduce Motion、拖动阻断、持久化、DEBUG 覆盖、指针／中心锚定、日边界、窗口尺寸、真实宿主标记位置、Canvas 像素层次与原拖放时间语义。
- `verify_swift.sh` 完成全部目标／测试目标及字符串目录编译；XCTest 710 项（原有跳过 2 项）与另一个测试包 15 项均零失败，核心服务 Swift Testing 234 项通过。应用 Swift Testing 在本机 `zh_CN` 下运行 5489 项／355 套件，报告与既有记录同类的 110 条英文文本／地区断言差异；时间轴 16 项通过。
- 复用已有时长本地化，移除三个无引用菜单 key，30 种语言目录完整；无第三方 UI 依赖与 DB／Sync／MCP 变更。
- 无头截图矩阵：今天、日历周、日历日 × 15／5 分钟 × light／dark，共 12 张逐张审查。分段控件选中状态、原生字号、列宽和列对齐正常，当前时间线、日程／任务和实际工作时段带区保留。原图和唯一 SHA-256 清单按仓库约定仅保留在本地 `_shots/timeline-two-step/`，不提交生成的截图。
- 截图只运行 DEBUG `--ui-preview` 的内存样例与独立预览偏好，不激活窗口，不打开真实数据库。它不替代上述人工触控板、快捷键、重启与 VoiceOver 验收。

截图复现：在 `apps/apple` 中执行以下命令，将 `48` 换成 `144` 得到 5 分钟档，将 `light` 换成 `dark` 得到深色；每轮使用独立输出目录。

```sh
LORVEX_TOUR_LAST_STOP=calendar-day \
LORVEX_TOUR_EXTRA_ARGS='-uiPreviewTimelineHourHeight 48 -AppleLanguages (zh-Hans)' \
script/ui_tour_macos.sh light <本地输出目录>
```

AppKit API 依据：[NSClipView.scroll(to:)](https://developer.apple.com/documentation/appkit/nsclipview/scroll(to:))、[NSView.layoutSubtreeIfNeeded()](https://developer.apple.com/documentation/appkit/nsview/layoutsubtreeifneeded())、[NSHostingView.sizingOptions](https://developer.apple.com/documentation/swiftui/nshostingview/sizingoptions)。

最终结果：同一最终构建按上面的英文地区入口复测，应用 Swift Testing **5489 项／355 套件全部通过**（160.832 秒），含时间轴全部 16 项。`verify_static_gates.sh` 全部通过，暂存区公开安全与 `git diff --cached --check` 通过。上述 `zh_CN` 的 110 条地区差异保留记录，不修改系统语言或既有英文断言。
