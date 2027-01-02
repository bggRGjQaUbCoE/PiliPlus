import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var verticalBarChannel: FlutterEventChannel?
  private var verticalBarStream: VerticalBarLayoutStream?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    guard let controller = window?.rootViewController as? PiliPlusFlutterViewController else {
      NSLog("PiliPlus: cannot observe the vertical bar without a Flutter view controller")
      return
    }

    let channel = FlutterEventChannel(
      name: "com.example.piliplus/vertical_bar_edge",
      binaryMessenger: controller.binaryMessenger
    )
    let stream = VerticalBarLayoutStream(controller: controller)
    controller.onNavigationLayout = { [weak stream] in stream?.publish() }
    channel.setStreamHandler(stream)
    verticalBarStream = stream
    verticalBarChannel = channel
  }

  @available(iOS 26.0, *)
  override func windowScene(
    _ windowScene: UIWindowScene,
    didUpdateEffectiveGeometry previousEffectiveGeometry: UIWindowScene.Geometry
  ) {
    verticalBarStream?.publish()
  }

  override func sceneDidDisconnect(_ scene: UIScene) {
    verticalBarChannel?.setStreamHandler(nil)
    verticalBarChannel = nil
    verticalBarStream = nil
    super.sceneDidDisconnect(scene)
  }

  @available(iOS 26.0, *)
  override func preferredWindowingControlStyle(
    for windowScene: UIWindowScene
  ) -> UIWindowScene.WindowingControlStyle {
    return .minimal
  }
}

@MainActor
private final class VerticalBarLayoutStream: NSObject, @preconcurrency FlutterStreamHandler {
  private struct InlineHeader: Equatable {
    let status: CGRect
    let obstructions: [CGRect]

    var arguments: [String: Any] {
      [
        "status": [status.minX, status.minY, status.maxX, status.maxY],
        "obstructions": obstructions.map { [$0.minX, $0.minY, $0.maxX, $0.maxY] },
      ]
    }
  }

  private struct Layout: Equatable {
    let supportsGlassTabs: Bool
    let regularWidth: Bool
    var edge: String?
    var occlusion: CGRect = .zero
    var topObstruction: CGFloat?
    var inlineHeader: InlineHeader?

    var arguments: [String: Any] {
      var result: [String: Any] = [
        "supportsGlassTabs": supportsGlassTabs,
        "regularWidth": regularWidth,
      ]
      if let topObstruction { result["topObstruction"] = topObstruction }
      if let inlineHeader { result["inlineHeader"] = inlineHeader.arguments }
      if let edge {
        result["verticalBar"] = [
          "edge": edge,
          "occlusion": [occlusion.minX, occlusion.minY, occlusion.maxX, occlusion.maxY],
        ]
      }
      return result
    }
  }

  private weak var controller: UIViewController?
  private var sink: FlutterEventSink?
  private var lastLayout: Layout?

  init(controller: UIViewController) {
    self.controller = controller
    super.init()
    if #available(iOS 26.0, *) {
      controller.registerForTraitChanges([UITraitHorizontalSizeClass.self]) {
        [weak self] (_: UIViewController, _) in
        self?.publish()
      }
    }
    // SwiftUI 8.1 marks the first SDK with the UIKit vertical bar trait.
    #if canImport(SwiftUI, _version: 8.1)
    if #available(iOS 27.1, *) {
      controller.registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) {
        [weak self] (_: UIViewController, _) in
        self?.publish()
      }
    }
    #endif
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError? {
    sink = events
    lastLayout = currentLayout
    events(lastLayout?.arguments)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  func publish() {
    guard let sink else { return }
    let layout = currentLayout
    guard lastLayout != layout else { return }
    lastLayout = layout
    sink(layout.arguments)
  }

  private var currentLayout: Layout {
    let supportsGlassTabs: Bool
    if #available(iOS 26.0, *) {
      supportsGlassTabs = UIDevice.current.userInterfaceIdiom == .phone
    } else {
      supportsGlassTabs = false
    }
    var layout = Layout(
      supportsGlassTabs: supportsGlassTabs,
      regularWidth: controller?.traitCollection.horizontalSizeClass == .regular
    )
    #if canImport(SwiftUI, _version: 8.1)
    if #available(iOS 27.1, *), let controller, let view = controller.viewIfLoaded {
      let bounds = view.bounds
      guard !bounds.isEmpty else { return layout }
      let insets = view.safeAreaInsets
      let edge = controller.traitCollection.verticalBarEdge
      let reserved = view.reservedRegions(kind: .occlusion).map(\.frame)
      guard edge == .leading || edge == .trailing else {
        if supportsGlassTabs, layout.regularWidth, bounds.height > bounds.width, insets.top > 0 {
          let top = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: insets.top)
          let status = (view.window?.windowScene.flatMap { scene in
            scene.statusBarManager.map { view.convert($0.statusBarFrame, from: scene.coordinateSpace) }
          } ?? .zero).intersection(top)
          let occupied = (reserved + [status]).map { $0.intersection(top) }
            .reduce(CGRect.null) { $0.union($1) }
          if !occupied.isEmpty {
            layout.topObstruction = (occupied.maxY - bounds.minY) / bounds.height
          }

          if !status.isEmpty {
            let topRegions = reserved.map { $0.intersection(top) }.filter { !$0.isEmpty }
            let statusIsLocalized = status.width < top.width
            // A full-width status frame is only an envelope. Use its free space
            // only if UIKit also reports a localized top-edge obstruction.
            let reportedStatus = topRegions.filter {
              $0.width > $0.height && $0.width < top.width && $0.intersects(status) &&
                ($0.minX == top.minX || $0.maxX == top.maxX)
            }.max { $0.width < $1.width }
            if let localStatus = statusIsLocalized ? status : reportedStatus {
              let protected = view.reservedRegions(kind: .occlusion, options: [.includeInactive])
                + view.reservedRegions(kind: .division)
              let obstructions = protected.map { $0.frame.intersection(top) }
                .filter { !$0.isEmpty }
              layout.inlineHeader = InlineHeader(
                status: Self.normalized(localStatus, in: bounds),
                obstructions: obstructions.map { Self.normalized($0, in: bounds) }
              )
            }
          }
        }
        return layout
      }
      let isRTL = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
      let isRight = (edge == .trailing) != isRTL

      let sideWidth = isRight ? insets.right : insets.left
      let side = CGRect(
        x: isRight ? bounds.maxX - sideWidth : bounds.minX, y: bounds.minY,
        width: sideWidth, height: bounds.height
      )
      // The broad safe-area inset runs the full height; only this part is occluded.
      let occupied = reserved
        .map { $0.intersection(side) }
        .reduce(CGRect.null) { $0.union($1) }
      layout.edge = isRight ? "right" : "left"
      layout.occlusion = occupied.isNull ? .zero : Self.normalized(occupied, in: bounds)
    }
    #endif
    return layout
  }

  private static func normalized(_ rect: CGRect, in bounds: CGRect) -> CGRect {
    CGRect(
      x: (rect.minX - bounds.minX) / bounds.width,
      y: (rect.minY - bounds.minY) / bounds.height,
      width: rect.width / bounds.width, height: rect.height / bounds.height
    )
  }
}
