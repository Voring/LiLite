# iOS 16.4 移植

部署目标从 iOS 17.0 降到 **16.4**（覆盖 16.4.1）。做法是：构建配置直接改低，凡是 iOS 17 之后才有的
接口在 `Sources/PiliNative/Settings/PlatformCompat16.swift` 里给出降级实现（和既有的
`PlatformCompat.swift` 分工一样：那边是 17 → 18/26，这边是 16.4 → 17）。少数没有等价物的能力降级，
列在文末。

## 构建配置

| 位置 | 原值 | 现值 |
|---|---|---|
| `LiLite.xcodeproj` Debug / Release | `IPHONEOS_DEPLOYMENT_TARGET = 17.0` | `16.4` |
| `Package.swift`（PiliNative） | `.iOS("17.0")` | `.iOS("16.4")` |
| `Wire/Package.swift`、`ArchiveKit/Package.swift` | `.iOS(.v17)` | `.iOS("16.4")` |
| `MediaKit/Package.swift` | `.iOS(.v17)` | `.iOS("16.4")` |
| `README.md`、`MediaKit/README.md` | iOS 17+ / iOS 17 floor | iOS 16.4+ |

macOS 平台声明保持不变（那些包只用来跑 `Tools/` 里的宿主工具）。

## 兼容层：同名降级

调用点没改，全靠这一层接住。

| iOS 17（含 18）接口 | 用量 | 16.4 上的实现 |
|---|---|---|
| `ContentUnavailableView` | 74 | 同名结构体，三种构造方式（标题+图标、标题+图标+说明、label/description/actions）全部支持 |
| `onChange(of:initial:_:)` 双值 | 219 | 记住上一次的值补出旧值，`initial` 语义一致 |
| `.symbolEffect` / `ContentTransition.symbolEffect` | 48 | 静态图标；内容过渡退化成不透明度 |
| `.contentTransition(.numericText(value:))` | 2 | iOS 16 的 `numericText()` |
| `.safeAreaPadding` | 3 | `safeAreaInset` + 空白占位（语义一致） |
| `.scrollClipDisabled` | 24 | 保持默认裁剪 |
| `.defaultScrollAnchor` | 5 | 忽略（从顶部开始） |
| `.listSectionSpacing` | 4 | 忽略（用系统段间距） |
| `onGeometryChange`（iOS 18） | 21 | background `GeometryReader` + PreferenceKey，值变化才回调；`PiliGeometryProxy` 转发 `size` / `safeAreaInsets` / `frame(in:)` |
| `scrollTargetLayout` / `scrollTargetBehavior(.paging)` | 6 / 3 | 忽略（不吸附，自由滚动） |
| `scrollPosition(id:)` | 6 | `ScrollViewReader`：选中项变化就滚过去；手指拖动回写选中项仍由各页自己的 `piliOnScrollGeometryChange` 完成 |
| `sensoryFeedback(.selection, trigger:)` | 1 | 直接调 `UISelectionFeedbackGenerator`，触感一致 |
| `keyframeAnimator` | 2 | `piliPop`：0.12 s 到峰值再弹簧回 1（曲线用 `.liBouncy`） |
| `.onKeyPress`、`.focusable`、`.focusEffectDisabled` | 1 / 1 / 1 | 17 以上原样转发 `KeyPress`；16.4 上不挂观察者 |
| `MainActor.assumeIsolated` | 17 | `piliAssumeMainActor`：17+ 走系统，16.4 断言在主线程后同步执行 |

另外顺手改掉的、不需要兼容层的：

- `.snappy` / `.smooth` / `.bouncy` 曲线 **94 处** → `.liSnappy(...)` / `.liSmooth(...)` / `.liBouncy(...)`，
  响应时长保留，阻尼取最接近的值（`snappy` 0.86、`smooth` 0.96、`bouncy` 0.70）。
- `.toolbar(placement: .topBarLeading/.topBarTrailing)` **12 处** → `.navigationBarLeading/.navigationBarTrailing`（iOS 16 原名）。
- `.contentShape(.rect)` **6 处** → `Rectangle()` / `RoundedRectangle(cornerRadius:)`。
- `.toolbarTitleDisplayMode(.inline)` **2 处** → `.navigationBarTitleDisplayMode(.inline)`。
- `containerRelativeFrame` **3 处** 改为各自量容器宽度：`RetainedDeck` 用已有的 `pageWidth`，
  `SeasonPager` 和 `ProfileShelf` 自己 `onGeometryChange` 量一次，卡片宽度公式不变。

## Observation → ObservableObject

iOS 16.4 没有 Observation 运行时，15 个 `@Observable` 类改为 `ObservableObject`：

| 类 | `@Published` 属性 | `@ObservedObject` 观察点 |
|---|---|---|
| `FeedModel` | videos, error, busy, finished, retainedIndex, autoCursor | `ShelfFooter`、`ShelfActivation` |
| `InlinePager` | items, next, busy, loaded, failure | `InlinePagerFooter` |
| `PagerIndicatorMotion` | progress, nearestIndex | 三处指示条 + `FollowingUnderline` |
| `NativePageMotion` | position, interactive | `PlaybackTabBar` |
| `PanelFold` | offset, folded, limit | `FoldingHeader`、`FoldBar`、`FoldStatusFill`、`FoldAwareReplyPanels` |
| `PlayerChromeVisibility` | shown | `PlayerPageHeaderButtons`、`LiveChromeFade` |
| `ScrollCollapse` | collapsed | `CollapsibleHeader`、`CollapsedTitle` |
| `SpaceFolders` | names, values, counts, next, loading, ready, issue, busy | `SpaceFolderSection` |
| `LiveMatchStore`、`ArchiveCoverHost`、`PullState`、`WindowCanvas`、`NavigationChrome`、`IntroExpansion`、`DownloadProgress` | 见文件 | 同上，`@State` 全部换成 `@StateObject`（19 处） |

原本标了 `@ObservationIgnored` 的属性（`FeedModel` 11 个、`NavigationChrome` 9 个等，共 45 个）保持
普通存储属性，不进 `@Published`：翻页、滚动这些每帧都在变的内部状态不会触发重绘，粒度上尽量贴近
原来的逐属性观察。代价是同一个对象上任何 `@Published` 变化会让持有它的视图整体重绘一次。

## 16.4 上的行为差异

1. **不吸附**：首页频道、UP 主页、季页面板的分页滚动变成自由滚动（页宽仍按整页排），松手后会停在两页之间。
2. **不越界显示**：`scrollClipDisabled` 的 24 处（首页头图、横幅、卡片浮出）在 16.4 上被裁剪。
3. **聊天不在底部**：`LiveRoomChrome`、`ConversationTimeline` 的 `defaultScrollAnchor(.bottom)` 失效，从顶部开始。
4. **符号动效静止**：`.replace` / `.variableColor` / `.drawOn` 不播放（图标状态仍正确）。
5. **硬件键盘**：播放页的快捷键（空格、方向键、字母）只在 17+ 生效。
6. **段间距**：`listSectionSpacing` 的 12/16/20 用系统默认值。
7. **动画手感**：`.snappy`/`.smooth` 换成同响应的弹簧，视觉接近但不是系统曲线。

## 验证

本机是 Linux，没有 Xcode/Swift 工具链，**没有编译过**。请在 macOS 上按顺序验：

```bash
bash build.sh --prepare      # MediaKit 静态库 + Firebase 切片
bash build.sh --sim          # 先看编译错误
bash build.sh --release      # 出包
```

优先看这几处（最可能报错）：

- `PlatformCompat16.swift:359`：16.4 分支用 `unsafeBitCast` 把 `@MainActor` 闭包当普通闭包同步调用。
  如果编译器拒绝，把这个函数整体换成 `DispatchQueue.main.async`（时序会晚一帧）。
- `onChange` / `ContentUnavailableView` / `symbolEffect` 是**同名遮蔽**：靠「本模块优先」选中我们的版本。
  若有站点报「only available in iOS 17.0」或二义性，把那个调用点显式加 `Pili` 前缀即可。
- `@ObservedObject` 的转换点：漏一处不会编译错，只会表现为「状态变了界面不刷新」——
  `PlaybackPanels`、`Feed`、`CreatorSpace`、`RetainedDeck` 这几页要在真机上过一遍。
- `ProfileShelf`、`SeasonPager`、`RetainedDeck` 的首帧：宽度要等 `onGeometryChange` 回填，注意有没有闪一下。
