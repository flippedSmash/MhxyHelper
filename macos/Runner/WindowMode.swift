import AppKit
import FlutterMacOS

/// 桌面窗口控制桥 `mhxyhelper/window`：小窗模式（独立紧凑窗口）以及最小化 / 最大化 / 关闭。
final class WindowModeBridge {
  private static let channelName = "mhxyhelper/window"

  private struct SavedState {
    let frame: NSRect
    let contentMinSize: NSSize
    let contentMaxSize: NSSize
    let zoomEnabled: Bool
    let wasZoomed: Bool
  }

  private var channel: FlutterMethodChannel?
  private weak var window: NSWindow?
  private var saved: SavedState?

  func attach(messenger: FlutterBinaryMessenger, window: NSWindow) {
    self.window = window
    let channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "enterMini":
        guard let args = call.arguments as? [String: Any],
              let width = (args["width"] as? NSNumber)?.doubleValue,
              let height = (args["height"] as? NSNumber)?.doubleValue,
              width > 0, height > 0 else {
          result(FlutterError(code: "invalid_size", message: "小窗尺寸无效", details: nil))
          return
        }
        result(self.enterMini(width: width, height: height))
      case "exitMini":
        result(self.exitMini())
      case "minimize":
        result(self.minimize())
      case "toggleMaximize":
        result(self.toggleMaximize())
      case "close":
        result(self.close())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  @discardableResult
  private func enterMini(width: Double, height: Double) -> Bool {
    guard let window else { return false }
    guard saved == nil else { return true }
    let wasZoomed = window.isZoomed
    if wasZoomed {
      window.zoom(nil)
    }
    let state = SavedState(
      frame: window.frame,
      contentMinSize: window.contentMinSize,
      contentMaxSize: window.contentMaxSize,
      zoomEnabled: window.standardWindowButton(.zoomButton)?.isEnabled ?? true,
      wasZoomed: wasZoomed
    )

    let requestedContentSize = NSSize(width: width, height: height)
    let requestedOuterSize = window.frameRect(
      forContentRect: NSRect(origin: .zero, size: requestedContentSize)
    ).size
    let visible = window.screen?.visibleFrame
      ?? NSScreen.main?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let outerSize = NSSize(
      width: min(requestedOuterSize.width, visible.width),
      height: min(requestedOuterSize.height, visible.height)
    )
    let current = window.frame
    var origin = NSPoint(
      x: current.midX - outerSize.width / 2,
      y: current.maxY - outerSize.height
    )
    let maxX = max(visible.minX, visible.maxX - outerSize.width)
    let maxY = max(visible.minY, visible.maxY - outerSize.height)
    origin.x = min(max(origin.x, visible.minX), maxX)
    origin.y = min(max(origin.y, visible.minY), maxY)
    let targetFrame = NSRect(origin: origin, size: outerSize)
    let contentSize = window.contentRect(forFrameRect: targetFrame).size

    saved = state
    window.contentMinSize = NSSize(
      width: min(contentSize.width, max(320.0, width * 0.65)),
      height: min(contentSize.height, max(420.0, height * 0.65))
    )
    window.contentMaxSize = state.contentMaxSize
    window.standardWindowButton(.zoomButton)?.isEnabled = true
    window.setFrame(targetFrame, display: true, animate: false)
    return true
  }

  @discardableResult
  private func exitMini() -> Bool {
    guard let window, let state = saved else { return false }
    saved = nil
    if window.isZoomed {
      window.zoom(nil)
    }
    window.contentMinSize = state.contentMinSize
    window.contentMaxSize = state.contentMaxSize
    window.standardWindowButton(.zoomButton)?.isEnabled = state.zoomEnabled
    window.setFrame(state.frame, display: true, animate: false)
    if state.wasZoomed {
      window.zoom(nil)
    }
    return true
  }

  @discardableResult
  private func minimize() -> Bool {
    guard let window else { return false }
    window.miniaturize(nil)
    return true
  }

  @discardableResult
  private func toggleMaximize() -> Bool {
    guard let window else { return false }
    window.zoom(nil)
    return true
  }

  @discardableResult
  private func close() -> Bool {
    guard let window else { return false }
    window.performClose(nil)
    return true
  }
}
