import SwiftUI
import UIKit

// iOS 16.4 兼容层。
//
// 部署目标降到 iOS 16.4 以后，凡是 iOS 17 才有的 SwiftUI 接口都在这里给出同名（或有前缀的）降级
// 实现，调用点尽量保持原样。有真实等价物的（触感、几何测量、安全区）用真实实现；纯粹是新增动效
// 的（symbolEffect、snappy/smooth 曲线）退化成静态效果或最接近的旧曲线。
// 与 PlatformCompat.swift 的分工：那里是「17 → 18/26」，这里是「16.4 → 17」。

// MARK: - ContentUnavailableView (iOS 17)

/// `ContentUnavailableView` 的降级版：构造方式与系统一致，内部用 AnyView 抹掉三个泛型参数，
/// 这样 `ContentUnavailableView.search` 这类静态成员也能直接写进 ViewBuilder。
struct ContentUnavailableView: View {
  private let labelContent: AnyView
  private let descriptionContent: AnyView
  private let actionsContent: AnyView

  init(
    @ViewBuilder label: () -> some View,
    @ViewBuilder description: () -> some View = { EmptyView() },
    @ViewBuilder actions: () -> some View = { EmptyView() }
  ) {
    labelContent = AnyView(label())
    descriptionContent = AnyView(description())
    actionsContent = AnyView(actions())
  }

  init<S: StringProtocol>(_ title: S, systemImage name: String) {
    self.init(label: { Label(String(title), systemImage: name) })
  }

  init<S: StringProtocol>(_ title: S, systemImage name: String, description: Text?) {
    self.init(
      label: { Label(String(title), systemImage: name) },
      description: { description ?? Text("") })
  }

  init<S: StringProtocol>(
    _ title: S, systemImage name: String, description: Text?,
    @ViewBuilder actions: () -> some View
  ) {
    self.init(
      label: { Label(String(title), systemImage: name) },
      description: { description ?? Text("") },
      actions: actions)
  }

  var body: some View {
    VStack(spacing: 12) {
      labelContent.font(.title2.weight(.semibold))
      descriptionContent.font(.subheadline).foregroundStyle(.secondary)
      actionsContent.padding(.top, 4)
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(24)
  }
}

extension ContentUnavailableView {
  static var search: ContentUnavailableView {
    ContentUnavailableView(
      label: { Label("无结果", systemImage: "magnifyingglass") },
      description: { Text("换个关键词试试") })
  }

  static func search(text: String) -> ContentUnavailableView {
    ContentUnavailableView(
      label: { Label("无结果", systemImage: "magnifyingglass") },
      description: { Text("没有与“\(text)”相关的内容") })
  }
}

#if canImport(Network)
  import Network

  /// `Network.ProxyConfiguration` 是 iOS 17 才有的。这里保存同样的信息（类型 + 端点 + 认证），
  /// 只有 iOS 17 才转成真正能塞进 `NWParameters.PrivacyContext` 的对象；16.4 上 HTTP/1.1 走直连。
  struct PiliProxyConfiguration {
    enum Kind { case httpCONNECT, socksv5 }
    let kind: Kind
    let endpoint: NWEndpoint
    var allowFailover = true
    private var credential: (username: String, password: String)?

    init(httpCONNECTProxy endpoint: NWEndpoint) {
      kind = .httpCONNECT
      self.endpoint = endpoint
    }

    init(socksv5Proxy endpoint: NWEndpoint) {
      kind = .socksv5
      self.endpoint = endpoint
    }

    mutating func applyCredential(username: String, password: String) {
      credential = (username, password)
    }

    @available(iOS 17.0, *)
    var raw: ProxyConfiguration {
      var proxy: ProxyConfiguration =
        kind == .httpCONNECT
        ? .init(httpCONNECTProxy: endpoint) : .init(socksv5Proxy: endpoint)
      proxy.allowFailover = allowFailover
      if let credential { proxy.applyCredential(username: credential.username, password: credential.password) }
      return proxy
    }
  }
#endif

// MARK: - ShapeStyle.separator (iOS 17)

extension ShapeStyle where Self == Color {
  /// iOS 17 的 `.separator`（分隔线颜色）。16.4 上用 UIColor 的同名颜色。
  static var separator: Color { Color(uiColor: .separator) }
}

// MARK: - navigationDestination(item:destination:) (iOS 17)

extension View {
  /// iOS 17 才有「绑定可选值」的导航目标。
  ///
  /// 16.4 上不能拿 `navigationDestination(isPresented:)` 顶替：它只能挂在导航栈的页面上，
  /// 一旦这页又推入一页（详情页 → 底部推荐视频的详情页），栈里就出现两份同名目标，推入停在
  /// 半路、整页不再响应。隐藏的 `NavigationLink(isActive:)` 是每个页面自己的一条链接，叠几层
  /// 都不会互相干扰。
  @ViewBuilder
  func piliNavigationDestination<D: Hashable, C: View>(
    item: Binding<D?>, @ViewBuilder destination: @escaping (D) -> C
  ) -> some View {
    if #available(iOS 17.0, *) {
      navigationDestination(item: item, destination: destination)
    } else {
      background {
        NavigationLink(
          isActive: Binding(
            get: { item.wrappedValue != nil },
            set: { if !$0 { item.wrappedValue = nil } }
          )
        ) {
          if let value = item.wrappedValue { destination(value) } else { EmptyView() }
        } label: {
          EmptyView()
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
      }
    }
  }
}

// MARK: - onChange(of:initial:_:) 双值版本 (iOS 17)

/// iOS 17 的 `onChange` 会把旧值一起给出来。这里记住上一次的值补上，语义一致（首帧按 `initial` 决定是否回调）。
extension View {
  func onChange<V: Equatable>(
    of value: V, initial: Bool = false, _ action: @escaping (V, V) -> Void
  ) -> some View {
    modifier(TwoValueOnChange(value: value, initial: initial, action: action))
  }
}

private struct TwoValueOnChange<V: Equatable>: ViewModifier {
  let value: V
  let initial: Bool
  let action: (V, V) -> Void
  @State private var previous: V?

  func body(content: Content) -> some View {
    content
      .onAppear {
        guard previous == nil else { return }
        previous = value
        if initial { action(value, value) }
      }
      .onChange(of: value) { new in
        let old = previous ?? new
        previous = new
        action(old, new)
      }
  }
}

// MARK: - Symbol 动效 (iOS 17)

/// 只有 iOS 17 能播放的 `SymbolEffect`。16.4 上按静态图标绘制，不改变布局。
struct PiliSymbolEffect {
  let name: String
  static var replace: PiliSymbolEffect { .init(name: "replace") }
  static var drawOn: PiliSymbolEffect { .init(name: "drawOn") }
  static var appear: PiliSymbolEffect { .init(name: "appear") }
  static var disappear: PiliSymbolEffect { .init(name: "disappear") }
  static var breathe: PiliSymbolEffect { .init(name: "breathe") }
  static var pulse: PiliSymbolEffect { .init(name: "pulse") }
  static var variableColor: PiliVariableColor { .init() }
}

struct PiliVariableColor {
  var cumulative: PiliSymbolEffect { .init(name: "variableColor.cumulative") }
  var iterative: PiliSymbolEffect { .init(name: "variableColor.iterative") }
  var reversing: PiliSymbolEffect { .init(name: "variableColor.reversing") }
}

struct PiliSymbolEffectOptions: OptionSet {
  let rawValue: Int
  init(rawValue: Int) { self.rawValue = rawValue }
  static let `default` = PiliSymbolEffectOptions([])
  static let repeating = PiliSymbolEffectOptions(rawValue: 1 << 0)
  static let nonRepeating = PiliSymbolEffectOptions(rawValue: 1 << 1)
}

extension View {
  /// 16.4 没有符号动效，保持静态图标。
  func symbolEffect(
    _ effect: PiliSymbolEffect, options: PiliSymbolEffectOptions = [], isActive: Bool = true
  ) -> some View {
    self
  }
}

extension ContentTransition {
  /// `.contentTransition(.symbolEffect(.replace))`：16.4 没有符号内容过渡，用不透明度代替。
  static func symbolEffect(_ effect: PiliSymbolEffect) -> ContentTransition { .opacity }
  /// `.contentTransition(.numericText(value:))`（iOS 17）退化成 iOS 16 的 `numericText()`。
  static func numericText(value: Double) -> ContentTransition { .numericText() }
}

// MARK: - 动画曲线 (iOS 17)

/// iOS 17 的 `.liSnappy / .liSmooth / .liBouncy` 曲线在 16.4 不存在，用响应/阻尼最接近的弹簧代替。
extension Animation {
  static var liSnappy: Animation { liSnappy() }
  static func liSnappy(_ duration: Double = 0.32, extraBounce: Double = 0) -> Animation {
    .spring(response: max(0.02, duration), dampingFraction: bounce(0.86, extraBounce))
  }
  static var liSmooth: Animation { liSmooth() }
  static func liSmooth(_ duration: Double = 0.42, extraBounce: Double = 0) -> Animation {
    .spring(response: max(0.02, duration), dampingFraction: bounce(0.96, extraBounce))
  }
  static var liBouncy: Animation { liBouncy() }
  static func liBouncy(_ duration: Double = 0.46, extraBounce: Double = 0) -> Animation {
    .spring(response: max(0.02, duration), dampingFraction: bounce(0.70, extraBounce))
  }
  /// `extraBounce` 越大越弹，对应到更小的阻尼比。
  private static func bounce(_ base: Double, _ extra: Double) -> Double {
    min(1, max(0.25, base - extra * 0.5))
  }
}

// MARK: - 滚动与安全区 (iOS 17)

extension View {
  /// `.scrollClipDisabled()`（iOS 17）：16.4 的 ScrollView 无法关闭裁剪，保持默认裁剪。
  func scrollClipDisabled(_ disabled: Bool = true) -> some View { self }
  /// `.defaultScrollAnchor(_:)`（iOS 17）：16.4 只能从顶部开始。
  func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View { self }
  /// `.listSectionSpacing(_:)`（iOS 17）：16.4 没有这个旋钮，保持 List 自己的段间距。
  func listSectionSpacing(_ spacing: CGFloat) -> some View { self }
  /// `.safeAreaPadding` 由 `safeAreaInset` 补出来：两者都是加在滚动内容的安全区上。
  func safeAreaPadding(_ length: CGFloat? = nil) -> some View { safeAreaPadding(.all, length) }
  /// iOS 17 的三参 `safeAreaPadding(_ insets: EdgeInsets)`：16.4 上用 `padding` 近似。
  func safeAreaPadding(_ insets: EdgeInsets) -> some View {
    padding(insets)
  }
  func safeAreaPadding(_ edges: Edge.Set, _ length: CGFloat? = nil) -> some View {
    modifier(SafeAreaPaddingCompat(edges: edges, length: length ?? 0))
  }
}

private struct SafeAreaPaddingCompat: ViewModifier {
  let edges: Edge.Set
  let length: CGFloat

  func body(content: Content) -> some View {
    content
      .safeAreaInset(edge: .top, spacing: 0) {
        if edges.contains(.top) { Color.clear.frame(height: length) }
      }
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if edges.contains(.bottom) { Color.clear.frame(height: length) }
      }
      .safeAreaInset(edge: .leading, spacing: 0) {
        if edges.contains(.leading) { Color.clear.frame(width: length) }
      }
      .safeAreaInset(edge: .trailing, spacing: 0) {
        if edges.contains(.trailing) { Color.clear.frame(width: length) }
      }
  }
}

// MARK: - 几何回调 (iOS 18)

/// `GeometryProxy` 在 16.4 上可用，这里原样转发，调用点的 transform 不用改。
struct PiliGeometryProxy {
  private let base: GeometryProxy
  init(_ base: GeometryProxy) { self.base = base }
  var size: CGSize { base.size }
  var safeAreaInsets: EdgeInsets { base.safeAreaInsets }
  func frame(in coordinateSpace: CoordinateSpace) -> CGRect { base.frame(in: coordinateSpace) }
}

private struct PiliGeometryKey<T: Equatable>: PreferenceKey {
  static var defaultValue: T? { nil }
  static func reduce(value: inout T?, nextValue: () -> T?) { if let next = nextValue() { value = next } }
}

private final class LastGeometry<T> {
  var value: T?
}

/// `onGeometryChange(for:of:action:)`（iOS 18）的降级：测量放到 background 的 GeometryReader 里，
/// 值真的变了才回调。
extension View {
  func onGeometryChange<T: Equatable>(
    for type: T.Type, of transform: @escaping (PiliGeometryProxy) -> T, action: @escaping (T) -> Void
  ) -> some View {
    modifier(GeometryChangeCompat(transform: transform, action: action))
  }
}

private struct GeometryChangeCompat<T: Equatable>: ViewModifier {
  let transform: (PiliGeometryProxy) -> T
  let action: (T) -> Void
  @State private var last = LastGeometry<T>()

  func body(content: Content) -> some View {
    content
      .background(
        GeometryReader { proxy in
          Color.clear.preference(key: PiliGeometryKey<T>.self, value: transform(PiliGeometryProxy(proxy)))
        }
      )
      .onPreferenceChange(PiliGeometryKey<T>.self) { value in
        guard let value, last.value != value else { return }
        last.value = value
        action(value)
      }
  }
}

// MARK: - 触感 (iOS 17)

/// `sensoryFeedback` 的降级：直接打 UIKit 的反馈器，触感与系统一致。
enum PiliSensoryFeedback {
  case success, warning, error, selection
  case impact(weight: UIImpactFeedbackGenerator.FeedbackStyle)
  case notification(UINotificationFeedbackGenerator.FeedbackType)
}

extension View {
  func sensoryFeedback<T: Equatable>(_ feedback: PiliSensoryFeedback, trigger: T) -> some View {
    modifier(SensoryFeedbackCompat(feedback: feedback, trigger: trigger))
  }
}

private struct SensoryFeedbackCompat<T: Equatable>: ViewModifier {
  let feedback: PiliSensoryFeedback
  let trigger: T
  @State private var fired = LastTrigger<T>()

  func body(content: Content) -> some View {
    content
      .onAppear { if fired.value == nil { fired.value = trigger } }
      .onChange(of: trigger) { value in
        guard let last = fired.value, last != value else { fired.value = value; return }
        fired.value = value
        play()
      }
  }

  private func play() {
    switch feedback {
    case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
    case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
    case .selection: UISelectionFeedbackGenerator().selectionChanged()
    case .impact(let weight):
      let generator = UIImpactFeedbackGenerator(style: weight)
      generator.prepare()
      generator.impactOccurred()
    case .notification(let type):
      UINotificationFeedbackGenerator().notificationOccurred(type)
    }
  }
}

private final class LastTrigger<T> {
  var value: T?
}

// MARK: - 分页滚动 (iOS 17)

/// `.scrollTargetLayout()`（iOS 17）：16.4 没有可标记的滚动目标，保持原布局。
extension View {
  func scrollTargetLayout(isEnabled: Bool = true) -> some View { self }
  /// `.scrollTargetBehavior(.paging)`（iOS 17）：16.4 的 ScrollView 无法吸附，退化为自由滚动。
  func scrollTargetBehavior(_ behavior: PiliScrollTargetBehavior) -> some View { self }
}

struct PiliScrollTargetBehavior {
  enum Kind { case paging }
  let kind: Kind
  static var paging: PiliScrollTargetBehavior { .init(kind: .paging) }
}

/// `.scrollPosition(id:)`（iOS 17）：16.4 上用 `ScrollViewReader` 补齐「选中项 → 滚过去」这一个方向，
/// 手指拖动时由页面自己的几何回调（`piliOnScrollGeometryChange`）回写选中项。
extension View {
  func scrollPosition<ID: Hashable>(id: Binding<ID?>, anchor: UnitPoint? = nil) -> some View {
    modifier(ScrollPositionCompat(value: id, anchor: anchor))
  }
}

private struct ScrollPositionCompat<ID: Hashable>: ViewModifier {
  @Binding var value: ID?
  let anchor: UnitPoint?

  func body(content: Content) -> some View {
    ScrollViewReader { proxy in
      content
        .onAppear { scroll(proxy, to: value) }
        .onChange(of: value) { id in scroll(proxy, to: id) }
    }
  }

  private func scroll(_ proxy: ScrollViewProxy, to id: ID?) {
    guard let id else { return }
    // 选中项可能还没进懒加载的行，等一帧再滚。
    DispatchQueue.main.async {
      if let anchor {
        proxy.scrollTo(id, anchor: anchor)
      } else {
        proxy.scrollTo(id)
      }
    }
  }
}

// MARK: - 主 actor 同步入口 (iOS 17)

/// `piliAssumeMainActor`（iOS 17）的降级。调用点都注册在 `.main` 队列的回调里
/// （Timer / NotificationCenter / AVPlayer 观察者），这里断言后同步执行。
@inline(__always)
func piliAssumeMainActor<T>(
  file: StaticString = #fileID, line: UInt = #line, _ body: @MainActor () -> T
) -> T {
  if #available(iOS 17, *) { return MainActor.assumeIsolated(body) }
  precondition(Thread.isMainThread, "piliAssumeMainActor 必须在主线程调用", file: file, line: line)
  // 16.4 没有 assumeIsolated：断言已在主线程，把演员隔离擦掉后同步执行。
  return withoutActuallyEscaping(body) { escaping in
    unsafeBitCast(escaping, to: (() -> T).self)()
  }
}

// MARK: - 键盘焦点与按键 (iOS 17)

/// `.focusable(_:)`（iOS 17）：16.4 没有 iPad 硬件键盘焦点，`true` 时保持原样。
extension View {
  @ViewBuilder func piliFocusable(_ isFocusable: Bool = true) -> some View {
    if #available(iOS 17, *) { focusable(isFocusable) } else { self }
  }
  /// `.focusEffectDisabled()`（iOS 17）：16.4 没有焦点光效。
  @ViewBuilder func piliFocusEffectDisabled(_ disabled: Bool = true) -> some View {
    if #available(iOS 17, *) { focusEffectDisabled(disabled) } else { self }
  }
}

/// `KeyPress.Phases` 在 16.4 不存在，这里给出同名的成员，调用点的 `[.down, .up, .repeat]` 照旧。
struct PiliKeyPressPhases: OptionSet {
  let rawValue: Int
  init(rawValue: Int) { self.rawValue = rawValue }
  static let down = PiliKeyPressPhases(rawValue: 1 << 0)
  static let up = PiliKeyPressPhases(rawValue: 1 << 1)
  static let `repeat` = PiliKeyPressPhases(rawValue: 1 << 2)
}

enum PiliKeyPressResult { case handled, ignored }

struct PiliKeyPress {
  var key: KeyEquivalent
  var characters: String
  var modifiers: EventModifiers
  var phase: PiliKeyPressPhases

  @available(iOS 17, *)
  init(_ press: KeyPress) {
    key = press.key
    characters = press.characters
    modifiers = press.modifiers
    var phase: PiliKeyPressPhases = []
    if press.phase.contains(.down) { phase.insert(.down) }
    if press.phase.contains(.repeat) { phase.insert(.repeat) }
    if press.phase.contains(.up) { phase.insert(.up) }
    self.phase = phase
  }
}

extension View {
  /// `.onKeyPress(phases:action:)`（iOS 17）：17 以上照旧，16.4 上不挂观察者（没有硬件键盘入口）。
  @ViewBuilder
  func onKeyPress(
    phases: PiliKeyPressPhases, action: @escaping (PiliKeyPress) -> PiliKeyPressResult
  ) -> some View {
    if #available(iOS 17, *) {
      self.onKeyPress(phases: PiliKeyPressPhases.system(phases), action: { press in
        action(PiliKeyPress(press)) == .handled ? .handled : .ignored
      })
    } else {
      self
    }
  }
}

extension PiliKeyPressPhases {
  @available(iOS 17, *)
  fileprivate static func system(_ phases: PiliKeyPressPhases) -> KeyPress.Phases {
    var out: KeyPress.Phases = []
    if phases.contains(.down) { out.insert(.down) }
    if phases.contains(.repeat) { out.insert(.repeat) }
    if phases.contains(.up) { out.insert(.up) }
    return out
  }
}

// MARK: - 弹一下 (iOS 17 的 keyframeAnimator)

/// `keyframeAnimator`（iOS 17）的两处「按一下弹一下」：先到峰值，再弹簧回 1。
struct PiliPopModifier<T: Equatable>: ViewModifier {
  let trigger: T
  let peak: CGFloat
  let settle: Animation
  @Environment(\.accessibilityReduceMotion) private var reduce
  @State private var scale: CGFloat = 1

  func body(content: Content) -> some View {
    content
      .scaleEffect(scale)
      .onChange(of: trigger) { _ in
        guard !reduce else { return }
        withAnimation(.easeOut(duration: 0.12)) { scale = peak }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
          withAnimation(settle) { scale = 1 }
        }
      }
  }
}

extension View {
  func piliPop<T: Equatable>(
    trigger: T, peak: CGFloat, settle: Animation = .spring(response: 0.42, dampingFraction: 0.6)
  ) -> some View {
    modifier(PiliPopModifier(trigger: trigger, peak: peak, settle: settle))
  }
}
