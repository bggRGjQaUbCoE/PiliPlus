import Flutter
import UIKit

@objc(PiliPlusFlutterViewController)
final class PiliPlusFlutterViewController: FlutterViewController {
  var onNavigationLayout: (() -> Void)?

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    onNavigationLayout?()
  }

  override func viewSafeAreaInsetsDidChange() {
    super.viewSafeAreaInsetsDidChange()
    onNavigationLayout?()
  }

  #if canImport(SwiftUI, _version: 8.1)
  @available(iOS 27.1, *)
  override var childForPreferredVerticalBarBehavior: UIViewController? {
    children.first { $0 is SystemTabController } ?? super.childForPreferredVerticalBarBehavior
  }
  #endif
}

@available(iOS 26.0, *)
@MainActor
final class GlassTabBarFactory: NSObject, @preconcurrency FlutterPlatformViewFactory {
  static let viewType = "com.example.piliplus/glass_tab_bar"
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    GlassTabBarView(frame: frame, id: viewId, arguments: args, messenger: messenger)
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
}

@available(iOS 26.0, *)
@MainActor
private final class GlassTabBarView: NSObject, @preconcurrency FlutterPlatformView,
  UITabBarControllerDelegate
{
  private struct Item {
    let id: String
    let label: String
    let symbol: String
    let selected: Bool
    let badge: String?

    init?(_ values: [String: Any]) {
      guard let id = values["id"] as? String, let label = values["label"] as? String,
        let symbol = values["symbol"] as? String, let selected = values["selected"] as? Bool
      else { return nil }
      self.id = id
      self.label = label
      self.symbol = symbol
      self.selected = selected
      badge = values["badge"] as? String
    }
  }

  private let host: GlassTabBarHost
  private let channel: FlutterMethodChannel
  private var lastTouchRegion: CGRect?

  init(frame: CGRect, id: Int64, arguments: Any?, messenger: FlutterBinaryMessenger) {
    host = GlassTabBarHost(frame: frame)
    channel = FlutterMethodChannel(
      name: "\(GlassTabBarFactory.viewType)/\(id)", binaryMessenger: messenger
    )
    super.init()
    host.controller.delegate = self
    host.controller.onLayout = { [weak self] in self?.publishTouchRegion() }
    if !configure(arguments) {
      NSLog("PiliPlus: invalid initial system tab bar configuration")
    }
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self, self.configure(call.arguments) else {
        result(FlutterError(code: "TAB_BAR_CONFIG", message: "Invalid tab bar configuration", details: nil))
        return
      }
      result(self.touchRegionArguments)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { host }

  func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
    channel.invokeMethod("tap", arguments: tab.identifier)
    return true
  }

  private func configure(_ arguments: Any?) -> Bool {
    guard let arguments = arguments as? [String: Any],
      let dark = arguments["dark"] as? Bool, let hidden = arguments["hidden"] as? Bool,
      let rawItems = arguments["items"] as? [[String: Any]], !rawItems.isEmpty
    else { return false }
    let items = rawItems.compactMap(Item.init)
    guard items.count == rawItems.count,
      Set(items.map(\.id)).count == items.count,
      let selected = items.first(where: { $0.selected })
    else { return false }

    host.overrideUserInterfaceStyle = dark ? .dark : .light
    let controller = host.controller
    if controller.tabs.map(\.identifier) != items.map(\.id) {
      controller.setTabs(items.map { item in
        UITab(
          title: item.label,
          image: UIImage(systemName: item.symbol),
          identifier: item.id
        ) { _ in
          let content = UIViewController()
          content.view.backgroundColor = .clear
          content.view.isOpaque = false
          return content
        }
      }, animated: false)
    }

    for (tab, item) in zip(controller.tabs, items) {
      tab.title = item.label
      tab.image = UIImage(systemName: item.symbol)
      tab.badgeValue = item.badge
      if tab.identifier == selected.id, controller.selectedTab !== tab {
        controller.selectedTab = tab
      }
    }
    if controller.isTabBarHidden != hidden {
      controller.setTabBarHidden(hidden, animated: host.window != nil)
    }
    return true
  }

  private var touchRegion: CGRect {
    let controller = host.controller
    let bar = controller.tabBar
    let bounds = host.bounds
    guard bar.window != nil, !controller.isTabBarHidden, !bar.isHidden, !bounds.isEmpty
    else { return .zero }
    let frame = bar.convert(bar.bounds, to: host).intersection(bounds)
    guard !frame.isEmpty else { return .zero }
    return CGRect(
      x: (frame.minX - bounds.minX) / bounds.width,
      y: (frame.minY - bounds.minY) / bounds.height,
      width: frame.width / bounds.width,
      height: frame.height / bounds.height
    )
  }

  private var touchRegionArguments: [CGFloat] {
    let region = touchRegion
    return [region.minX, region.minY, region.maxX, region.maxY]
  }

  private func publishTouchRegion() {
    let region = touchRegion
    guard region != lastTouchRegion else { return }
    lastTouchRegion = region
    channel.invokeMethod("touchRegion", arguments: touchRegionArguments)
  }
}

@available(iOS 26.0, *)
private final class SystemTabController: UITabBarController {
  var onLayout: (() -> Void)?

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    onLayout?()
  }
}

@available(iOS 26.0, *)
@MainActor
private final class GlassTabBarHost: UIView {
  let controller = SystemTabController()

  override init(frame: CGRect) {
    super.init(frame: frame)
    isOpaque = false
    controller.mode = .tabBar
    controller.view.backgroundColor = .clear
    controller.view.isOpaque = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { return nil }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    let parent = window?.rootViewController
    guard controller.parent !== parent else { return }

    let previousParent = controller.parent
    if previousParent != nil {
      controller.willMove(toParent: nil)
      controller.view.removeFromSuperview()
      controller.removeFromParent()
    }
    if let parent {
      parent.addChild(controller)
      controller.view.frame = bounds
      controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      addSubview(controller.view)
      controller.didMove(toParent: parent)
    }
    #if canImport(SwiftUI, _version: 8.1)
    if #available(iOS 27.1, *) {
      previousParent?.setNeedsUpdateOfVerticalBarConfiguration()
      parent?.setNeedsUpdateOfVerticalBarConfiguration()
    }
    #endif
  }
}
